// From the person of the recordings to a body of other bones.
import Foundation

/// How a body at rest differs from the one of the recordings. Everything in the axes of the model: x to its left, y up, z ahead.
public struct WalkFit: Sendable {
    /// For each part, from how it rests to how the one of the recordings rests.
    private let rest: [SIMD4<Double>]
    /// Hip to knee and knee to ankle at rest, left and right.
    private let thigh, shin: [SIMD3<Double>]
    /// From the joint of the pelvis to the middle between the hips.
    private let seat: SIMD3<Double>, side: [SIMD3<Double>]
    /// The ankle over the ground, and hip to ankle.
    let ankle: Double
    public let leg: Double
    /// From the ankle to the joint of the toes, at rest.
    let ball: [SIMD3<Double>]

    /// Places and turns for one moment, against the way that is walked and the ground under it.
    public struct Body {
        /// By part. Multiply from the left with the turn at rest.
        public var turns: [SIMD4<Double>]
        /// The joint of the pelvis.
        public var pelvis: SIMD3<Double>
    }

    /// `at` tells the place of a joint at rest, over the ground.
    public init(_ library: WalkLibrary, _ at: (WalkPose.Part) -> SIMD3<Double>) {
        func along(_ a: WalkPose.Part, _ b: WalkPose.Part, _ goal: SIMD3<Double>) -> SIMD4<Double> { shortest(from: at(b) - at(a), to: goal) }
        let left = SIMD3(1.0, 0, 0), right = SIMD3(-1.0, 0, 0), down = SIMD3(0.0, -1, 0)
        rest = WalkPose.Part.allCases.map { part in
            switch part {
            // The arms of the recordings rest stretched to the sides, the legs straight.
            case .leftArm: return along(.leftArm, .leftFore, left)
            case .leftFore, .leftHand: return along(.leftFore, .leftHand, left)
            case .rightArm: return along(.rightArm, .rightFore, right)
            case .rightFore, .rightHand: return along(.rightFore, .rightHand, right)
            case .leftThigh: return along(.leftThigh, .leftShin, down)
            case .leftShin: return along(.leftShin, .leftFoot, down)
            case .rightThigh: return along(.rightThigh, .rightShin, down)
            case .rightShin: return along(.rightShin, .rightFoot, down)
            // Trunk, head and feet rest as somebody does who just stands.
            default:
                let q = library.neutral[part.rawValue]
                return SIMD4(-q.x, -q.y, -q.z, q.w)
            }
        }
        thigh = [at(.leftShin) - at(.leftThigh), at(.rightShin) - at(.rightThigh)]
        shin = [at(.leftFoot) - at(.leftShin), at(.rightFoot) - at(.rightShin)]
        side = [at(.leftThigh) - at(.hips), at(.rightThigh) - at(.hips)]
        seat = (side[0] + side[1]) / 2
        ankle = (at(.leftFoot).y + at(.rightFoot).y) / 2
        ball = [at(.leftToes) - at(.leftFoot), at(.rightToes) - at(.rightFoot)]
        leg = (length(thigh[0]) + length(thigh[1]) + length(shin[0]) + length(shin[1])) / 2
    }

    /// For somebody who gives a part a direction of his own: a turn of the recorded person times this is the turn of the same part of this body.
    func atRest(_ part: WalkPose.Part) -> Rotation3 { let q = rest[part.rawValue]; return Rotation3(x: q.x, y: q.y, z: q.z, w: q.w) }

    /// The joint of the left or the right hip.
    func hip(_ i: Int, of body: Body) -> SIMD3<Double> { body.pelvis + turned(body.turns[0], side[i]) }

    /// The body in that moment, with its own legs reaching the ground where those of the recordings did.
    public func body(_ pose: WalkPose) -> Body {
        var out = Body(turns: pose.turns, pelvis: SIMD3(0, 0, 0))
        put(pose, into: &out)
        return out
    }
    /// The same into a body that is there already.
    func put(_ pose: WalkPose, into body: inout Body) {
        for j in pose.turns.indices { body.turns[j] = WalkPose.above[j] < 0 ? pose.turns[j] : times(body.turns[WalkPose.above[j]], pose.turns[j]) }
        for j in pose.turns.indices { body.turns[j] = times(body.turns[j], rest[j]) }
        // The pelvis is as high over the ankles as the legs are long, and its hips come to where the recorded ones were.
        let source = WalkPose.ankle / WalkPose.leg
        var middle = pose.hips * leg
        middle.y = ankle + (pose.hips.y - source) * leg
        let pelvis = middle - turned(body.turns[0], seat)
        for i in 0..<2 {
            let foot = i == 0 ? pose.left : pose.right
            var goal = foot * leg
            goal.y = ankle + (foot.y - source) * leg
            reach(&body.turns, i, from: pelvis + turned(body.turns[0], side[i]), to: goal)
        }
        body.pelvis = pelvis
    }

    /// The same with other turns at rest for each part, steps that are `long` times as long, and the legs not yet put to the ankles.
    func put(_ pose: WalkPose, _ held: [SIMD4<Double>], long: Double, into m: inout WalkMoment) {
        for j in pose.turns.indices { m.body.turns[j] = WalkPose.above[j] < 0 ? pose.turns[j] : times(m.body.turns[WalkPose.above[j]], pose.turns[j]) }
        for j in pose.turns.indices { m.body.turns[j] = times(m.body.turns[j], held[j]) }
        let source = WalkPose.ankle / WalkPose.leg
        func place(_ p: SIMD3<Double>, _ stretch: Double) -> SIMD3<Double> { SIMD3(p.x * leg, ankle + (p.y - source) * leg, p.z * leg * stretch) }
        m.body.pelvis = place(pose.hips, 1) - turned(m.body.turns[0], seat)
        (m.feet[0], m.feet[1]) = (place(pose.left, long), place(pose.right, long))
    }

    /// Bends one leg so that its ankle comes to `goal`, with the knee on the side where it is.
    func reach(_ world: inout [SIMD4<Double>], _ i: Int, from hip: SIMD3<Double>, to goal: SIMD3<Double>) {
        let t = (i == 0 ? WalkPose.Part.leftThigh : .rightThigh).rawValue, a = turned(world[t], thigh[i]), b = turned(world[t + 1], shin[i])
        let l1 = length(a), l2 = length(b), way = goal - hip, d = min(max(length(way), 0.2 * (l1 + l2)), 0.9995 * (l1 + l2)), axis = way / max(length(way), 1e-9)
        let along = (l1 * l1 - l2 * l2 + d * d) / (2 * d), out = max(0, l1 * l1 - along * along).squareRoot()
        // Where the knee points. A straight leg does not tell, but its foot does.
        let ahead = turned(world[t + 2], SIMD3(0, 0, 1)), bend = a - axis * dotted(a, axis) + (ahead - axis * dotted(ahead, axis)) * 0.02
        let knee = axis * along + bend / max(length(bend), 1e-9) * out
        world[t] = times(shortest(from: a, to: knee), world[t])
        world[t + 1] = times(shortest(from: b, to: axis * d - knee), world[t + 1])
    }
}

private func dotted(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
private func length(_ a: SIMD3<Double>) -> Double { dotted(a, a).squareRoot() }

func times(_ a: SIMD4<Double>, _ b: SIMD4<Double>) -> SIMD4<Double> {
    let x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x
    let z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
    return SIMD4(x, y, z, w)
}
func turned(_ q: SIMD4<Double>, _ v: SIMD3<Double>) -> SIMD3<Double> {
    let x = 2 * (q.y * v.z - q.z * v.y), y = 2 * (q.z * v.x - q.x * v.z), z = 2 * (q.x * v.y - q.y * v.x)
    return SIMD3(v.x + q.w * x + q.y * z - q.z * y, v.y + q.w * y + q.z * x - q.x * z, v.z + q.w * z + q.x * y - q.y * x)
}
/// The shortest turn from one direction to another.
func shortest(from a: SIMD3<Double>, to b: SIMD3<Double>) -> SIMD4<Double> {
    let la = length(a), lb = length(b)
    guard la > 0, lb > 0 else { return SIMD4(0, 0, 0, 1) }
    let u = a / la, v = b / lb, d = dotted(u, v)
    guard d > -0.99999 else { return SIMD4(0, 0, 1, 0) }
    let q = SIMD4(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x, 1 + d)
    return q / (q * q).sum().squareRoot()
}
