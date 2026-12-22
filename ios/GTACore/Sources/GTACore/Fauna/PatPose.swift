// How he lays his hand on the neck of the donkey: the goals of src/pat-pose.ts for whoever moves his bones. Everything is in
// the frame of the hero: metres, right +x, up +y, his face towards -z.
import Foundation

/// A turn of one bone in the frame of the hero, `yaw * pitch * roll`, before the turn that it has from his walk.
public struct Bend: Equatable, Sendable {
    public let bone: String
    public let pitch, yaw, roll: Double
}

public struct PatReach {
    /// 1 the right hand, -1 the left.
    public let side: Double
    /// Where the wrist goes, and how the hand lies there: along the fingers, across them, and away from the coat.
    public internal(set) var wrist: Point3
    public let fingers, across, away: Point3
    /// The elbow points here, as seen from the shoulder.
    public let elbow: Point3
    /// Shares of the arm on its way to the wrist and of the fingers on their way to an open hand.
    public let arm, opening: Double
    /// Spine, chest and shoulders, in this order and before the arm.
    public let body: [Bend]
    /// While he walks off with the hand still there: the upper arm folds before the arm is placed, and is carried around the
    /// belt by this angle afterwards.
    public internal(set) var fold: Bend?
    public internal(set) var carry = 0.0

    fileprivate let lean, twist, gaze: Double, point: Double3

    /// Neck and head follow the hand with the eyes. `head` is where the head is after `body`.
    public func look(from head: Point3) -> [Bend] {
        let p = Double3(head.x, head.y, head.z) - point
        let tilt = min(0.92, max(0.15, 0.76 * atan2(p.y - 0.095, hypot(p.x, p.z)))) * gaze
        let yaw = min(0.72, max(-0.72, atan2(p.x - side * 0.125, p.z))) * 0.69 * gaze - twist
        return [Bend(bone: "Neck", pitch: (lean - tilt) * 0.42, yaw: yaw * 0.38, roll: 0.035 * side * gaze),
                Bend(bone: "Head", pitch: (lean - tilt) * 0.58, yaw: yaw * 0.62, roll: -0.03 * side * gaze)]
    }
}

/// It remembers the last touch, because the hand leaves the coat while he already walks.
public struct PatPose {
    private var last: (side: Double, point: Double3, away: Double3, root: Double3)?
    public init() {}

    /// Once per frame while there is a touch. `palm` lies on the coat, in the world.
    mutating func update(_ touch: NeckTouch, palm: (point: Double3, normal: Double3), hero: Frame3) -> PatReach? {
        let side = touch.side, t = touch.t, scale = touch.scale, gain = min(scale, 1)
        guard t > 0, t < DonkeyBond.end, scale > 0 else { last = nil; return nil }
        let there = hero.inside(palm.point), isKept = scale < 1 && last?.side == side
        let point = isKept ? last!.point : there, out = isKept ? last!.away : hero.turn.inverse.turned(palm.normal).unit
        guard point.z <= -0.18, point.z >= -0.95 else { last = nil; return nil }
        if scale >= 1 { last = (side, point, out, hero.at) }
        let u = min(t / 0.70, (DonkeyBond.end - t) / 0.72, 1), isRight = side > 0
        let arm = smoothstep(u, 0.07, 0.88) * gain, body = smoothstep(u, 0, 1) * gain, weight = smoothstep(u, 0.26, 1) * gain * (isRight ? gain * gain : 1)

        // The fingers lie diagonally down the coat, the thumb towards the muzzle and clear of the eye.
        var fingers = Double3(isRight ? 0.743 : -0.050, -1, 0)
        fingers = (fingers - out * fingers.dot(out)).unit
        let curl: Double = (isRight ? 0.126 : 0.061) + (isRight ? 0.067 : 0.103) * smoothstep(-point.y, -0.965, -0.82)
        fingers = (fingers + out * curl).unit
        let across = (fingers.cross(out).unit - out * ((isRight ? 0.157 : 0.104) * side)).unit
        var wrist = point + out * (isRight ? 0.03571 : 0.0374) + fingers * (isRight ? -0.071 : -0.081)
        wrist += across * (isRight ? 0.0104 : -0.027) + out * ((isRight ? 0.185 : 0.238) * (1 - weight))
        if !isRight { wrist.x += 0.07 * (1 - weight) }

        let low = smoothstep(1.26 - point.y, 0, 0.46), high = smoothstep(point.y, 0.935, 1.22)
        let bow: Double = 0.137 + 0.456 * low + 0.78 * (-point.z - 0.50) + 0.108 * smoothstep(-point.z, 0.54, 0.66)
        let lean = (bow + 0.055 * smoothstep(-point.y, -0.87, -0.72)) * body, twist = side * (0.089 + 0.093 * low) * body
        let (own, other) = isRight ? ("Right", "Left") : ("Left", "Right")
        let bends = [Bend(bone: "Spine", pitch: -lean * 0.63, yaw: twist * 0.43, roll: 0), Bend(bone: "Spine1", pitch: -lean * 0.27, yaw: twist * 0.34, roll: 0),
                     Bend(bone: "Spine2", pitch: -lean * 0.10, yaw: twist * 0.23, roll: -0.018 * side * body),
                     Bend(bone: own + "Shoulder", pitch: 0, yaw: side * (0.17 + 0.25 * low) * body, roll: -side * (0.07 + 0.09 * low) * body),
                     Bend(bone: other + "Arm", pitch: 0.74 * lean, yaw: 0, roll: -side * 0.068 * body)]
        var fold: Bend?, carry = 0.0
        if gain < 1, isKept, let last {
            // The arm comes clear when a step carries the shoulder past the place that he touched.
            let travel = hypot(hero.at.x - last.root.x, hero.at.z - last.root.z), advance = min(0.142, max(0, there.z - point.z))
            let from = hero.inside(last.root), near = smoothstep(from.z, -0.15, -0.01), fade = smoothstep(travel, 0, 0.012) * smoothstep(u, 0.2, 0.72)
            let isLateral = from.x > 0
            if isRight {
                wrist.z += (min(0.08, advance + 0.04 * (1 - gain).squareRoot()) * gain + 0.112 * (1 - pow(gain, 4)).squareRoot() * near) * fade
                carry = fade * gain * (1 - gain)
                let pitch = (isLateral ? 1.64 * gain : 0.84 * gain.squareRoot()) * fade * (1 - gain) * near
                fold = Bend(bone: (isLateral ? own : other) + "Arm", pitch: -pitch * smoothstep(abs(from.x), 0, 0.08), yaw: 0, roll: 0)
            } else {
                wrist.z += (advance + 0.155 * (1 - pow(gain, 4)).squareRoot()) * fade
                wrist.x += 0.054 * fade
            }
        }
        return PatReach(side: side, wrist: wrist.point, fingers: fingers.point, across: across.point, away: across.cross(fingers).point,
                        elbow: Point3(x: isRight ? -1 : -0.18, y: isRight ? 0.309 + 0.718 * high : 0.28 + 1.04 * high, z: 0.04), arm: arm,
                        opening: smoothstep(u, 0, 0.75) * gain, body: bends, fold: fold, carry: carry, lean: lean, twist: twist, gaze: smoothstep(u, 0, 0.61) * gain, point: point)
    }
}
