// Where the body, the hands and the feet are at each instant of a ladder: port of the pose of src/roof-ascent.ts, and of the goals of
// src/roof-pose.ts without its solver for the skeleton of the web version.
import Foundation

/// Points are in the world. `at` is the body as the physics knows it, at the feet.
public struct RoofPose: Equatable, Sendable {
    public struct Contact: Equatable, Sendable {
        /// Hands: the middle of the wood. Feet: what is under the ball of the foot.
        public var point: Point3
        /// How much the limb follows the point, and how much of the body it carries: 0 while it swings.
        public var weight, hold: Double
        /// 1 on a rung; 0 on an upright, for a hand, or on the ground and the stones, for a foot.
        public var rung: Double
    }
    public var at: Point3
    public var heading: Double
    public var dx, dz: Double
    public var leftHand, rightHand, leftFoot, rightFoot: Contact
    /// Strength of the whole pose over the ordinary walk.
    public var blend: Double
    /// The rung under the body, with its fraction.
    public var rung: Double
    /// Radians bent forward, and metres of the hips to the right.
    public var lean, sway: Double
}

private let reachTime = 0.69, stepTime = 0.46, crossTime = 0.65, standTime = 0.34

private func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { ease((t - a) / (b - a)) }
/// 1 at both ends of a step, 0 while the limb is in the air.
private func planted(_ s: Double) -> Double { 1 - ramp(s, 0, 0.14) * ramp(1 - s, 0, 0.14) }
private func arc(_ s: Double) -> Double { let v = sin(.pi * clamp(s)); return v * v }

extension RoofLadder {
    /// Seconds from the street to the terrace.
    var duration: Double { reachTime + Double(count) * stepTime + 3 * crossTime + standTime }

    /// Seconds before the landing within which he waits for a free place, while both feet can still carry him.
    static let gateAbove = 3 * crossTime + standTime + 2 * stepTime, gateBelow = reachTime + 5 * stepTime

    /// The pose of the climb at an instant. The descent plays the same path backwards.
    func pose(_ time: Double) -> RoofPose {
        let t = clamp(time, 0, duration), n = Double(count), reach = clamp(t / reachTime), top = reachTime + n * stepTime
        let k = max(0, (t - top) / crossTime), stride = max(0, (t - reachTime) / stepTime)
        // Slower at each change of support; hands and feet follow the same clock.
        let p = t < top ? stride - 0.016 * sin(2 * .pi * stride) : n + min(3, k)
        let blend = ease(reach) * (1 - ramp(t, top + 3 * crossTime, duration))

        // The hips follow the lower foot, and slow down on the last rung before the body meets the curb.
        let low = p - 1, s = clamp(k / 0.72), v = 0.72 * crossTime / stepTime * (1 - 0.032 * .pi)
        let entry = clamp((low + 0.31) / 0.62)
        let q = k > 0 ? n - 1 + ease(s) + v * s * (1 - s) * (1 - s) : low < 0.31 ? 0.31 * entry * entry : low
        let ahead = mix(-Self.startBack, -0.295, ease(reach)) + 0.12 * ramp(k, 0, 1) + (Self.endForward + 0.175) * ramp(k, 0.6, 2.7)
        let rise = start.y + q * step + (foot.y + Self.rungRadius - start.y) * ease(q)
        return RoofPose(at: point(q * run / n + ahead, y: mix(rise, end.y, ramp(k, 2.20, 2.94))), heading: heading, dx: dx, dz: dz,
                        leftHand: hand(p, k, reach, -1), rightHand: hand(p, k, reach, 1), leftFoot: sole(p, -1), rightFoot: sole(p, 1),
                        blend: blend, rung: q, lean: 0.37 * (1 - ramp(k, 0.42, 2.47)), sway: 0.036 * sin(.pi * p))
    }

    /// The left foot takes the odd rungs. Each one passes the rung between with its toes drawn out, and then stays for one step.
    private func sole(_ p: Double, _ sign: Double) -> RoofPose.Contact {
        func tread(_ i: Int) -> (d: Double, y: Double, rung: Double) {
            if i <= 0 { return (-Self.startBack + 0.126, start.y, 0) }
            if i <= count { return (run * Double(i) / Double(count), height(i) + Self.rungRadius, 1) }
            if i == count + 1 { return (run + 0.295, height(count) + Self.rungRadius, 0) }
            return (run + (i == count + 2 ? 0.794 : Self.endForward + 0.126), end.y, 0)
        }
        let n = min(count + 3, Int(p.rounded(.down)) + 1), i = n - (sign == (n % 2 != 0 ? -1 : 1) ? 0 : 1)
        let a = tread(i - 2), b = tread(i), s = clamp((p - Double(i) + 1 - 0.035) / 0.92), u = ease(s)
        var d = mix(a.d, b.d, u), y = mix(a.y, b.y, u)
        if i <= count {
            d -= (i > 2 ? 0.182 : 0.074) * arc(s)
            y += 0.043 * arc(s) + 0.026 * arc((s - 0.66) / 0.34)
        } else if i == count + 1 {
            // Clear of the last rung before it passes over the stone.
            d = mix(a.d, b.d, ramp(s, 0.37, 0.97)) - 0.145 * arc(s / 0.76)
            y = mix(a.y, b.y, ramp(s, 0, 0.58)) + 0.139 * arc(s)
        } else {
            d = mix(a.d, b.d, ramp(s, 0, 0.878))
            y = mix(a.y, b.y, ramp(s, 0.59, 1)) + 0.13 * arc(s)
        }
        return RoofPose.Contact(point: point(d, y: y, right: 0.119 * sign), weight: 1, hold: planted(s), rung: mix(a.rung, b.rung, u))
    }

    /// The hands move between two steps, the opposite arm first, and leave the uprights one at a time.
    private func hand(_ p: Double, _ k: Double, _ reach: Double, _ sign: Double) -> RoofPose.Contact {
        func grip(_ i: Int) -> (d: Double, y: Double, side: Double, rung: Double) {
            let j = min(i, count), above = i - j
            return (run * Double(j) / Double(count), height(j) + (above >= 3 ? Self.handPost - 0.06 : Double(above) * step),
                    above > 0 ? Self.halfWidth : 0.198, above > 0 ? 0 : 1)
        }
        let first = sign > 0 ? 3 : 4, i = first + 2 * max(0, Int(((p - Double(first) + 2.5) / 2).rounded(.down)))
        let a = grip(max(4, i)), b = grip(i + 2), s = clamp((p - Double(i) + 2.5) / 0.8), u = ease(s), stays = a.y == b.y
        let active = sign > 0 ? ramp(reach, 0.28, 0.95) : ramp(reach, 0.1, 0.84)
        let leave = k - (sign == (count % 2 != 0 ? 1 : -1) ? 0.38 : 0.77), release = ramp(leave, 0.04, 0.38)
        let d = mix(a.d, b.d, u) - (stays ? 0 : 0.122 * arc(s)) - 0.11 * release, side = mix(a.side, b.side, u) - 0.105 * release
        return RoofPose.Contact(point: point(d, y: mix(a.y, b.y, u), right: side * sign), weight: active * (1 - ramp(leave, 0.23, 0.77)),
                                hold: active * (1 - ramp(leave, 0, 0.11)) * (stays ? 1 : planted(s)), rung: mix(a.rung, b.rung, u))
    }
}

/// What the trunk and the legs of the hero do with a `RoofPose`. Mix it with the walk by `RoofPose.blend`. The hands follow their contacts,
/// with the elbows out and down, along (±0.62, −0.83, 0.65).
public struct RoofBody: Equatable, Sendable {
    /// Turns from the bind pose in his own frame: X right, Y up, −Z ahead. Each one replaces the turn that the joint had, parents included.
    public var hips, waist, ribs, chest, neck, head, leftSole, rightSole: Rotation3
    /// Where the joint of the hips goes, from `RoofPose.at`. Lower when a leg would not reach its foot.
    public var pelvis: Point3
    /// Where the knees point.
    public var leftKnee, rightKnee: Point3

    public init(_ p: RoofPose) {
        func turn(_ pitch: Double, _ yaw: Double, _ roll: Double = 0) -> Rotation3 { .aroundZ(roll) * Rotation3(yaw: yaw) * .aroundX(pitch) }
        let l = p.leftFoot, r = p.rightFoot, lean = clamp(1.30 * p.lean, 0, 0.98), sway = p.sway
        let stride = clamp((r.point.y - l.point.y) * 2.8, -1, 1), pull = clamp((p.rightHand.point.y - p.leftHand.point.y) * 2.8, -1, 1)
        let wood = max(l.rung, r.rung), first = min(l.rung, r.rung), uprights = 1 - max(p.leftHand.rung, p.rightHand.rung)
        // He looks at the stone under his feet, and up again on level ground.
        let glance = uprights * (1 - ramp(first, 0.42, 1)) * ramp(lean, 0, 0.13)
        hips = turn(-lean * 0.31, stride * 0.093, -sway)
        waist = turn(-lean, stride * 0.035, sway)
        ribs = turn(-lean * 1.09, pull * 0.048, sway * 1.5)
        chest = turn(-lean, pull * 0.095, sway)
        neck = turn(-lean * 0.26 - 0.10 * glance, pull * 0.045)
        head = turn(0.15 - 0.4 * lean - 0.29 * glance, pull * 0.035)

        // The knee that carries him bends before the other foot goes down, and follows the floor as the body steps from the curb.
        let crossing = uprights * (1 - ramp(first, 0.68, 0.77)), ground = clamp(p.at.y - min(l.point.y, r.point.y), 0, RoofLadder.parapet)
        let depth = mix(ground, RoofLadder.parapet, ramp(p.lean, 0.025, 0.055)), lower = 1 - ramp(p.lean, 0.065, 0.22)
        let crown = max(p.leftHand.point.y, p.rightHand.point.y) - mix(p.at.y, max(l.point.y, r.point.y), 0.25)
        let brace = uprights * (1 - ramp(crown, 1.05, 1.165)), w = p.blend
        let settling = (0.009 + uprights * (0.006 + 0.010 * w)) * 4 * (1 - w) * (1 - wood)
        pelvis = Point3(x: sway, y: 0.925 + (0.055 - 0.087 * brace) * wood - 0.90 * crossing * lower * depth + settling, z: 0.134 * wood)

        // The foot behind rolls over its toes while the other one takes the lower floor.
        func sole(_ f: RoofPose.Contact, _ other: RoofPose.Contact, _ yaw: Double) -> Rotation3 {
            let drop = f.point.y - other.point.y
            let heel = (1 - f.rung) * mix(0.63 * ramp(drop, 0.015, 0.21), 0.71 * ramp(drop, 0, 0.215), uprights)
            return .aroundX(-heel) * Rotation3(yaw: yaw) * .aroundX(0.125 - 0.16 * f.rung - 0.16 * (1 - f.hold))
        }
        leftSole = sole(l, r, -0.19); rightSole = sole(r, l, 0.10)
        // Outside the next rung, and then together between the uprights.
        let flare = ramp(p.lean, 0.30, 0.36)
        leftKnee = Point3(x: -0.21 - 0.43 * l.rung * flare, y: 0.19, z: -1)
        rightKnee = Point3(x: 0.21 + 0.835 * r.rung * flare, y: 0.19, z: -1)
    }
}
