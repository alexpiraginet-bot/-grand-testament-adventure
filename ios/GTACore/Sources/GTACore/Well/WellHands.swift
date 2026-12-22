// What the body does at the well: the goals of src/well-pose.ts, without its solver for the skeleton of the web version.
import Foundation

/// Goals for the arms, the back and the eyes in one frame. Points are in the world; weights go from 0 to 1.
public struct WellHands: Equatable, Sendable {
    public struct Hand: Equatable, Sendable {
        /// The middle of what the fingers close around.
        public var point: Point3
        /// Share of the arm that follows the goal, and of the fingers that are closed.
        public var reach, curl: Double
        /// Where the middle of the four knuckles goes.
        public var knuckles: Point3
        /// Turn of the palm in the world. Before it, X runs from the index to the little finger of the right hand (the other way on the
        /// left), Y leaves the back of the hand and Z goes from the knuckles to the wrist.
        public var turn: Rotation3
        /// Where the elbow points, in the world. Only its part across the arm counts.
        public var elbow: Point3
    }
    /// The left holds the loop of the flask; the right holds the rope and then the wooden grip of the pail.
    public var left, right: Hand
    /// 0 fingers for the rope (radius 12 mm), 1 for the grip of the pail (15 mm).
    public var bow: Double
    /// Radians that the back bends forward and turns, shared among its three joints: 0.61, 0.28, 0.11 and 0.45, 0.35, 0.20.
    public var lean, twist: Double
    /// What he looks at, and how much the head follows it.
    public var look: Point3
    public var gaze: Double

    /// Nil while there is nothing to hold. `rig` and `weight` come from `WellDraw.hands`.
    public init?(_ rig: WellDraw.Rig, weight scale: Double = 1) {
        let f = rig.frame, t = f.t, floor = f.floor, place = WellPlace(rig.station, side: rig.side)
        guard scale > 0, t > 0, t < Winch.duration else { return nil }
        func up(_ a: Double, _ b: Double) -> Double { Winch.rise(a, b, t) }
        func on(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { up(a, b) * (1 - up(c, d)) }
        let gain = min(scale, 1), l = on(0, 0.30, 6.09, 6.4) * gain, r = on(0, 0.46, 5.61, 6.26) * gain, body = on(0, 0.61, 5.24, 6.21) * gain
        bow = on(2.658, 2.945, 5.28, 5.94)

        let pull = on(0.77, 1.44, 1.44, 1.94) + on(1.96, 2.48, 2.48, 2.94), pour = on(2.47, 3.32, 4.65, 5.28)
        let low = Winch.rise(0, 0.316, -floor), carry = Winch.rise(0.16, 0.42, -f.left.x)
        let bend = 0.40 + 0.14 * pull - 0.067 * pour - 0.07 * low - 0.19 * carry
        lean = body * (bend - 0.16 * on(2.57, 2.87, 3.03, 3.34))
        twist = body * (0.095 + 0.07 * pull + 0.048 * pour)
        gaze = on(0, 0.42, 5.50, 6.30) * gain
        let water = on(2.32, 3.49, 4.83, 5.58)
        look = place.point(Point3(x: mix(0.18, f.mouth.x, water), y: mix(1.06, f.mouth.y, water), z: mix(0.31, f.mouth.z, water)))

        func hand(_ p: Point3, _ sign: Double, _ reach: Double, _ curl: Double, _ bow: Double, _ pitch: Double) -> Hand {
            let high = Winch.rise(1.04, 1.46, p.y - floor), waist = Winch.rise(0.16, 0.42, -p.x)
            var turn = Rotation3(yaw: sign < 0 ? -0.41 + 1.38 * waist : 0.28) * .aroundZ(-sign * .pi / 2)
            if bow > 0 { turn = turn.arc(to: .aroundX(0.12 + 0.82 * high + pitch), bow) }
            let elbow = sign < 0 ? Point3(x: -0.8 + 0.78 * waist, y: -0.74 + 0.67 * high, z: 0.31 + 1.40 * waist)
                : Point3(x: 0.80 + 0.27 * high - 0.19 * bow, y: -0.74 + 0.67 * high - 0.53 * bow, z: 0.31 + 0.05 * bow)
            let world = place.turn * turn, point = place.point(p)
            let off = world.turning(sign < 0 ? Point3(x: 0, y: 0.0322, z: -0.0111) : Point3(x: 0, y: mix(0.0347, 0.0326, bow), z: mix(-0.008, -0.0102, bow)))
            return Hand(point: point, reach: reach, curl: curl, knuckles: Point3(x: point.x + off.x, y: point.y + off.y, z: point.z + off.z),
                        turn: world * .aroundX(-0.32), elbow: place.vector(elbow))
        }
        let loop = Point3(x: f.jar.x - Winch.jarHandle, y: f.jar.y + Winch.jarHandleY, z: f.jar.z)
        left = hand(t < 0.30 || t > 6.08 ? loop : f.left, -1, l, mix(0.47, 1, clamp(f.leftGrip)), 0, 0)

        // The fingers go around the hanging strand, change to the pail without crossing it, and leave over the stone.
        let grab = on(0.21, 0.42, 0.42, 0.55), lift = on(2.55, 2.791, 2.791, 2.95)
        var aim = Point3(x: f.right.x + 0.084 * grab, y: f.right.y + 0.036 * grab * low, z: f.right.z)
        if t < 0.55 { aim.z = mix(f.right.z, 0.635 - 0.235 * (aim.x - 0.24), up(0.33, 0.45)) }
        if t > 2.55 && t < 2.95 {
            let free = up(2.55, 2.665), away = up(2.613, 2.721)
            aim.x = mix(0.240 + 0.074 * free, 0.060, up(2.645, 2.938))
            aim.y += 0.086 * lift
            aim.z = mix(0.635 - 0.01702 * free + 0.166 * away, 0.525, up(2.744, 2.889))
        } else if t > 5.26 {
            let clear = up(5.26, 5.64), down = up(5.57, 6.17), high = mix(1.319, 1.226 + 0.17 * floor, clear)
            aim.x = mix(mix(0.060, 0.158, clear), 0.34, down)
            aim.y = mix(high, 1.025 + 0.85 * floor, down) + 0.102 * sin(clear * .pi)
            aim.z = mix(mix(0.522, 0.918, clear), 1.020, down)
        }
        right = hand(aim, 1, r, mix(0.30, 1, clamp(f.rightGrip)), bow, 0.35 * on(3.1, 3.53, 4.65, 5.14))
    }
}

extension Rotation3 {
    /// Along the arc between two turns, at an even speed (`slerp` of three.js).
    fileprivate func arc(to b: Rotation3, _ t: Double) -> Rotation3 {
        let d = x * b.x + y * b.y + z * b.z + w * b.w, sign = d < 0 ? -1.0 : 1.0, angle = acos(min(1, abs(d))), s = sin(angle)
        guard s > 1e-6 else { return t < 0.5 ? self : b }
        let u = sin((1 - t) * angle) / s, v = sin(t * angle) / s * sign
        return Rotation3(x: u * x + v * b.x, y: u * y + v * b.y, z: u * z + v * b.z, w: u * w + v * b.w)
    }
}
