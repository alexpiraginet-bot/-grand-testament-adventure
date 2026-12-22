// Port of src/pat-pose.ts: he bends down and strokes the neck of an animal with the nearer hand. The palm lies along the coat,
// the thumb towards the muzzle, clear of the eye. The web version also opens the seam between the left sleeve and the red
// mantle of the mesh; that is not here.
import Foundation

/// A hand on the neck of an animal.
public struct PettingHand {
    /// 1 for his right hand, -1 for his left.
    public var side: Double
    /// Seconds since he reached out.
    public var t: Double
    /// Where the palm lies, and the way out of the coat, in the world.
    public var point, normal: Point3
    /// 1, and down to 0 when he leaves early.
    public var scale: Double
    public init(side: Double, t: Double, point: Point3, normal: Point3, scale: Double = 1) {
        self.side = side; self.t = t; self.point = point; self.normal = normal; self.scale = scale
    }
}

final class PettingPose {
    private static let seconds = 3.6
    private struct Side {
        let arm: StandingArm
        /// Undoes the axes of the open palm.
        let palm: Rotation3
        let links: [(joint: Joint, turn: Rotation3)]
    }
    private let root: Joint
    private let spine, mid, chest, neck, head: Joint
    private let left, right: Side
    private var below: KeptTurns, isActive = false
    /// The last touch with his full weight, in his own frame, and where he stood.
    private var last: (side: Double, point: Triple, normal: Triple, root: Triple)?

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let spine = rig["Spine"], let mid = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck", under: chest],
              let head = rig["Head", under: neck] else { return nil }
        func side(_ sign: Double) -> Side? {
            guard let arm = StandingArm(figure, side: sign), arm.upper.point.x * sign >= 0.11, abs(arm.upperLength - 0.275) <= 0.02,
                  abs(arm.lowerLength - 0.235) <= 0.02 else { return nil }
            let open = arm.opened(curl: [0.035, 0.135, 0.26], spread: 0.070, thumb: [(-0.47, -0.58), (-0.19, -0.23), (0.07, 0.01)])
            return Side(arm: arm, palm: open.palm, links: open.links)
        }
        guard let left = side(-1), let right = side(1) else { return nil }
        root = rig.root
        self.spine = spine; self.mid = mid; self.chest = chest; self.neck = neck; self.head = head
        self.left = left; self.right = right
        below = KeptTurns([spine, mid, chest, neck, head] + left.arm.joints + right.arm.joints)
    }

    func restore() {
        guard isActive else { return }
        below.giveBack()
        root.refresh()
        isActive = false
    }

    func apply(_ hand: PettingHand?) {
        restore()
        guard let hand, hand.t > 0, hand.t < Self.seconds, hand.scale > 0 else { last = nil; return }
        root.refresh()
        let away = root.world.inverse, isRight = hand.side > 0, side = isRight ? 1.0 : -1.0
        let target = away.point(Triple(hand.point))
        var point = target, out = away.turn.turning(Triple(hand.normal)).unit
        // While he leaves, the touch goes with him and not with the animal.
        let from = hand.scale < 1 && last?.side == side ? last : nil
        if let from { (point, out) = (from.point, from.normal) }
        guard (point + out).length.isFinite, out.length > 0.99, point.z <= -0.18, point.z >= -0.95 else { last = nil; return }
        if hand.scale >= 1 { last = (side, point, out, root.world.position) }
        isActive = true
        below.keep()

        let t = hand.t, u = min(t / 0.70, (Self.seconds - t) / 0.72, 1), gain = min(hand.scale, 1)
        let arm = smoothstep(u, 0.07, 0.88) * gain, body = smoothstep(u, 0, 1) * gain, gaze = smoothstep(u, 0, 0.61) * gain
        let weight = smoothstep(u, 0.26, 1) * gain * (isRight ? gain * gain : 1)
        let near = isRight ? right : left, other = isRight ? left : right

        // How far down he has to bend.
        let low = smoothstep(1.26 - point.y, 0, 0.46), deep: Double = 0.108 * smoothstep(-point.z, 0.54, 0.66) + 0.055 * smoothstep(-point.y, -0.87, -0.72)
        let lean = (0.137 + 0.456 * low + 0.78 * (-point.z - 0.50) + deep) * body, twist = side * (0.089 + 0.093 * low) * body
        spine.bend(pitch: -lean * 0.63, yaw: twist * 0.43, in: root)
        mid.bend(pitch: -lean * 0.27, yaw: twist * 0.34, in: root)
        chest.bend(pitch: -lean * 0.10, yaw: twist * 0.23, roll: -0.018 * side * body, in: root)
        near.arm.shoulder.joint.bend(yaw: side * (0.17 + 0.25 * low) * body, roll: -side * (0.07 + 0.09 * low) * body, in: root)
        other.arm.upper.joint.bend(pitch: 0.74 * lean, roll: -side * 0.068 * body, in: root)
        let seen = away.point(head.livePosition) - point
        let tilt = clamp(0.76 * atan2(seen.y - 0.095, hypot(seen.x, seen.z)), 0.15, 0.92) * gaze
        let yaw = clamp(atan2(seen.x - side * 0.125, seen.z), -0.72, 0.72) * 0.69 * gaze - twist
        neck.bend(pitch: (lean - tilt) * 0.42, yaw: yaw * 0.38, roll: 0.035 * side * gaze, in: root)
        head.bend(pitch: (lean - tilt) * 0.58, yaw: yaw * 0.62, roll: -0.03 * side * gaze, in: root)

        var (end, grip) = contact(near, isRight, point, out)
        end += out * ((isRight ? 0.185 : 0.238) * (1 - weight))
        if !isRight { end.x += 0.07 * (1 - weight) }
        var release = 0.0
        if gain < 1, let from {
            release = leave(from.root, advance: clamp(target.z - point.z, 0, 0.142), isRight, gain, u, near, other, &end)
        }
        let high = smoothstep(point.y, 0.935, 1.22), pole = Triple(isRight ? -1 : -0.18, isRight ? 0.309 + 0.718 * high : 0.28 + 1.04 * high, 0.04)
        near.arm.place(end, grip: grip, pole: pole, slack: (0.003, 0.0015), .init(upper: 0.44, lower: 0.79, haste: 0.26), arm, in: root)
        for link in near.links { link.joint.blend(link.turn, smoothstep(u, 0, 0.75) * gain) }
        // Carries the returning forearm around the belt.
        if release != 0 { near.arm.upper.joint.bend(roll: release, in: root) }
        root.refresh()
    }

    /// Wrist and turn of a palm that lies on the coat, with the fingers diagonally down it.
    private func contact(_ s: Side, _ isRight: Bool, _ point: Triple, _ out: Triple) -> (Triple, Rotation3) {
        let curl = (isRight ? 0.126 : 0.061) + (isRight ? 0.067 : 0.103) * smoothstep(-point.y, -0.965, -0.82)
        let fingers = (Triple(isRight ? 0.743 : -0.050, -1, 0).across(out).unit + out * curl).unit
        let across = (fingers.cross(out).unit + out * (isRight ? -0.157 : 0.104)).unit
        let grip = Rotation3(right: across, up: fingers, back: across.cross(fingers)) * s.palm
        let wrist = point + out * (isRight ? 0.03571 : 0.0374) + fingers * (isRight ? -0.071 : -0.081)
        return (wrist + across * (isRight ? 0.0104 : -0.027), grip)
    }

    /// Pulls the arm clear when a step carries the shoulder past the touch. Returns how far the arm still has to swing out.
    private func leave(_ from: Triple, advance: Double, _ isRight: Bool, _ gain: Double, _ u: Double, _ near: Side, _ other: Side, _ end: inout Triple) -> Double {
        let now = root.world.position, travel = hypot(now.x - from.x, now.z - from.z), start = root.world.inverse.point(from)
        let lift = (1 - pow(gain, 4)).squareRoot(), behind = smoothstep(start.z, -0.15, -0.01), fade = smoothstep(travel, 0, 0.012) * smoothstep(u, 0.2, 0.72)
        guard isRight else {
            end.z += (advance + 0.155 * lift) * fade
            end.x += 0.054 * fade
            return 0
        }
        end.z += (min(0.08, advance + 0.04 * (1 - gain).squareRoot()) * gain + 0.112 * lift * behind) * fade
        // The walk swings the leading arm across the flank when he leaves sideways: that shoulder folds back for half a step.
        let fold = (start.x > 0 ? 1.64 * gain : 0.84 * gain.squareRoot()) * fade * (1 - gain) * behind
        (start.x > 0 ? near : other).arm.upper.joint.bend(pitch: -fold * smoothstep(abs(start.x), 0, 0.08), in: root)
        return fade * gain * (1 - gain)
    }
}
