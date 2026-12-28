// He sits on the ground with his legs crossed, wherever it is firm: the ankles cross beneath him, the hips go straight down between
// them and the knees open to the sides. The back stays long and upright on the whole way, and his hands come to rest on the knees.
import Foundation

final class GroundSeatPose {
    private struct Leg {
        let side: Double
        let thigh, calf, foot, toe: StandingJoint
        let upperAxis, lowerAxis: Triple, upper, lower: Double
        init?(_ f: StandingFigure, _ side: Double) {
            let name = side > 0 ? "Right" : "Left"
            guard let thigh = f[name + "UpLeg"], let calf = f[name + "Leg"], let foot = f[name + "Foot"], let toe = f[name + "ToeBase"] else { return nil }
            (self.side, self.thigh, self.calf, self.foot, self.toe) = (side, thigh, calf, foot, toe)
            let a = calf.point - thigh.point, b = foot.point - calf.point
            (upperAxis, lowerAxis, upper, lower) = (a.unit, b.unit, a.length, b.length)
        }
        var joints: [Joint] { [thigh.joint, calf.joint, foot.joint, toe.joint] }
    }
    private struct Side { let arm: StandingArm, palm: Rotation3, links: [(joint: Joint, turn: Rotation3)] }

    private let root, hips, spine, mid, chest, neck, head: Joint
    /// How the trunk is turned while he stands: upright, and he keeps it.
    private let trunk: [(joint: Joint, turn: Rotation3)]
    private let legs: [Leg], arms: [Side]
    private var below: KeptTurns, isActive = false

    /// From the middle of his hips to the ground, with his clothes under him.
    private static let deep = 0.125

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let hips = rig["Hips"], let spine = rig["Spine"], let mid = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck", under: chest], let head = rig["Head", under: neck],
              let left = Leg(figure, -1), let right = Leg(figure, 1) else { return nil }
        func side(_ sign: Double) -> Side? {
            guard let arm = StandingArm(figure, side: sign) else { return nil }
            let open = arm.opened(curl: [0.12, 0.3, 0.46], spread: 0.045, thumb: [(-0.30, -0.44), (-0.06, -0.2), (0.12, 0)])
            return Side(arm: arm, palm: open.palm, links: open.links)
        }
        guard let one = side(-1), let two = side(1) else { return nil }
        root = rig.root
        (self.hips, self.spine, self.mid, self.chest, self.neck, self.head) = (hips, spine, mid, chest, neck, head)
        trunk = [hips, spine, mid, chest, neck, head].map { ($0, $0.turn) }
        (legs, arms) = ([left, right], [one, two])
        below = KeptTurns([hips, spine, mid, chest, neck, head] + legs.flatMap(\.joints) + arms.flatMap(\.arm.joints))
    }

    func restore() { below.giveBack(&isActive, under: root) }

    /// From here on the hem is on the ground, and his shins are under the robe to the ankles.
    static func coversShins(_ u: Double) -> Bool { u > 0.03 }

    /// `u`: 0 on his feet, 1 on the ground.
    func apply(_ u: Double) {
        restore()
        guard u > 0 else { return }
        isActive = true
        below.keep()
        root.refresh()
        let u = clamp(u), cross = smoothstep(u, 0, 0.7), down = smoothstep(u, 0.1, 1), rest = smoothstep(u, 0.4, 1)
        for (joint, turn) in trunk { joint.turn = joint.turn.slerp(to: turn, min(1, u * 5)) }
        root.refresh()
        let away = root.world.inverse, floor = away.point(Triple(root.world.position)).y, hip = away.point(hips.livePosition)
        let before = legs.map { away.point($0.foot.joint.livePosition) }
        // The seat goes a little behind the feet, as the weight needs it.
        let goal = Triple(0, floor + Self.deep, 0.1), now = Triple(mix(hip.x, goal.x, down), mix(hip.y, goal.y, down), mix(hip.z, goal.z, smoothstep(u, 0.05, 0.9)))
        root.position = root.position + root.world.turn.turning(now - hip)
        root.refresh()
        let moved = hip - now, hold = min(1, u * 6)
        for (leg, start) in zip(legs, before) {
            // The right shin lies in front of the left one.
            let ankle = Triple(-leg.side * 0.075, floor + 0.072, leg.side > 0 ? -0.36 : -0.25)
            var at = start.mixed(with: ankle, leg.side > 0 ? smoothstep(u, 0, 0.7) : smoothstep(u, 0.06, 0.78))
            at.y += 0.035 * sin(.pi * cross)
            place(leg, at + moved, open: down, hold)
        }
        root.refresh()
        for (arm, leg) in zip(arms, legs) { lay(arm, on: leg, rest) }
        root.refresh()
    }

    /// The ankle at a place in the frame of `root`. The knee goes forward while he comes down, then out to its side.
    private func place(_ leg: Leg, _ ankle: Triple, open: Double, _ w: Double) {
        let away = root.world.inverse, start = away.point(leg.thigh.joint.livePosition), way = ankle - start, axis = way.unit
        let d = clamp(way.length, abs(leg.upper - leg.lower) + 0.01, leg.upper + leg.lower - 0.002)
        let pole = Triple(0, 0.25, -1).mixed(with: Triple(leg.side * 0.75, 0.16, -0.55), open)
        let knee = bentJoint(start, along: axis, d, leg.upper, leg.lower, pole: pole)
        let a = (knee - start).unit, b = (start + axis * d - knee).unit
        let raised = Rotation3(from: leg.upperAxis, to: a), shin = Rotation3(from: raised.turning(leg.lowerAxis), to: b) * raised
        // On its outer edge the foot lies along the ground under the other knee.
        let flat = Rotation3(yaw: leg.side * 0.95) * Rotation3.aroundZ(leg.side * 0.9) * Rotation3.aroundX(-0.5)
        let one = raised * leg.thigh.rest, two = shin * leg.calf.rest, three = Rotation3().slerp(to: flat, open) * leg.foot.rest
        leg.thigh.joint.blend((away.turn * leg.thigh.joint.parent!.liveTurn).inverse * one, w)
        leg.calf.joint.blend(one.inverse * two, w)
        leg.foot.joint.blend(two.inverse * three, w)
        leg.toe.joint.blend(leg.foot.rest.inverse * leg.toe.rest, w)
    }

    /// The palm comes to rest on the thigh, just above the knee.
    private func lay(_ s: Side, on leg: Leg, _ w: Double) {
        guard w > 0 else { return }
        root.refresh()
        let away = root.world.inverse, k = s.arm.side
        let hip = away.point(leg.thigh.joint.livePosition), knee = away.point(leg.calf.joint.livePosition), along = (knee - hip).unit
        let palm = Triple(k * -0.1, -1, 0.05).unit, out = palm * -1, f = (along + Triple(-k * 0.35, 0, -0.3)).across(out).unit, over = f.cross(out).unit
        let grip = Rotation3(right: over, up: f, back: out) * s.palm, wrist = hip.mixed(with: knee, 0.86) + Triple(0, 0.105, 0) - f * 0.07
        s.arm.place(wrist, grip: grip, pole: Triple(k * 0.9, -0.5, 0.5), slack: (0.01, 0.004), .init(upper: 0.42, lower: 0.76, haste: 0.2), w, in: root)
        for link in s.links { link.joint.blend(link.turn, w) }
    }
}
