// Port of src/roof-pose.ts: hands and feet on the ladder to a flat roof. It has no clock, so going down or pausing shows
// exactly the frame that the ascent gives.
import Foundation

/// How a hand closes on wood: from wrist to axis, across the palm, roll, and the bend of the five fingers in degrees.
private struct WoodGrip { let depth, palm, roll: Double; let fingers: [Double] }
private let leftBar = WoodGrip(depth: 0.116, palm: 0.066, roll: 0.40, fingers: [48, 36, 30, 21, 54])
private let leftPost = WoodGrip(depth: 0.120, palm: 0.074, roll: 0.32, fingers: [36, 24, 15, 6, 63])
private let rightBar = WoodGrip(depth: 0.130, palm: 0.069, roll: -0.16, fingers: [36, 39, 30, 33, 49])
private let rightPost = WoodGrip(depth: 0.138, palm: 0.076, roll: 0.08, fingers: [27, 21, 6, 6, 56])
private let postBasis = Rotation3(right: .up, up: .ahead, back: Triple(-1, 0, 0))
/// Height of the stones around the roof, and from the middle of the ladder to an upright.
private let parapet = 0.238, railHalf = 0.385

final class RoofLayer {
    private struct Finger { let joint: Joint, index: Int, rest: Rotation3; var saved = Rotation3() }
    private struct Side {
        let limb: Limb, bar, post: WoodGrip, rungBasis: Rotation3
        /// From the ankle to the ball of the foot, standing.
        let ball: Triple
        let thigh, shin, upper, lower: Double
        var fingers: [Finger]
        var ankle = Triple(), idle = Triple(), shoe = Rotation3(), tip = Rotation3()
    }
    private let body: GoalBody
    private var sides: [Side]
    private var isActive = false

    init(_ body: GoalBody) {
        self.body = body
        sides = body.sides.map { l in
            let s = l.sign
            func gap(_ a: GoalJoint, _ b: GoalJoint) -> Double { body.point(a).distance(to: body.point(b)) }
            let fingers = ["Index", "Middle", "Ring", "Pinky", "Thumb"].enumerated().compactMap { i, name in
                l.finger(name).map { Finger(joint: $0, index: i, rest: $0.turn) }
            }
            return Side(limb: l, bar: s > 0 ? rightBar : leftBar, post: s > 0 ? rightPost : leftPost,
                        rungBasis: Rotation3(right: Triple(-s, 0, 0), up: .ahead, back: Triple(0, -s, 0)),
                        ball: body.point(l.toe) - body.point(l.foot), thigh: gap(l.thigh, l.calf), shin: gap(l.calf, l.foot),
                        upper: gap(l.arm, l.fore), lower: gap(l.fore, l.hand), fingers: fingers)
        }
    }

    func restore() {
        guard isActive else { return }
        for side in sides { for f in side.fingers { f.joint.turn = f.saved } }
        isActive = false
    }

    private func point(_ j: GoalJoint) -> Triple { j.joint.refreshAlone(); return body.point(j) }
    private func orient(_ j: GoalJoint, _ goal: Rotation3, _ w: Double) {
        let above = body.home.turn * j.joint.parent!.world.turn
        j.joint.turn = j.joint.turn.slerp(to: (above.inverse * goal).normalized, w).normalized
        j.joint.refreshAlone()
    }
    @discardableResult
    private func incline(_ j: GoalJoint, _ pitch: Double, yaw: Double = 0, roll: Double = 0, _ w: Double) -> Rotation3 {
        let goal = .aroundZ(roll) * Rotation3(yaw: yaw) * .aroundX(pitch) * j.neutral
        orient(j, goal, w)
        return goal
    }
    private func aim(_ j: GoalJoint, _ target: Triple, _ w: Double, isForearm: Bool = false) {
        let d = (target - point(j)).unit
        // A forearm that reaches up goes by way of straight ahead, or it could twist half a turn.
        let turn = isForearm ? Rotation3(from: .ahead, to: d) * Rotation3(from: j.axis, to: .ahead) : Rotation3(from: j.axis, to: d)
        orient(j, turn * j.neutral, w)
    }
    private func solve(_ j: GoalJoint, _ k: GoalJoint, _ end: Triple, _ upper: Double, _ lower: Double, pole: Triple, _ w: Double, isArm: Bool = false) {
        let base = point(j), reach = end - base, d = clamp(reach.length, abs(upper - lower) + 0.012, upper + lower - 0.002)
        aim(j, bentJoint(base, along: reach.unit, d, upper, lower, pole: pole), w)
        aim(k, end, w, isForearm: isArm)
    }

    private func sole(_ i: Int, _ c: HeroMotion.Roof.Contact, _ other: HeroMotion.Roof.Contact, _ post: Double) {
        let side = sides[i], s = side.limb.sign, bar = clamp(c.bar), flight = 1 - clamp(c.hold), drop = c.point.y - other.point.y
        // On the stones the heel behind rolls over the ball of its foot while the other leg takes the lower floor.
        let heel = (1 - bar) * mix(0.63 * smoothstep(drop, 0.015, 0.21), 0.71 * smoothstep(drop, 0, 0.215), post)
        var tilt = Rotation3(yaw: s * (s < 0 ? 0.19 : 0.1)) * .aroundX(0.125 - 0.16 * bar - 0.16 * flight)
        sides[i].tip = tilt * side.limb.toe.neutral
        // The joint of the toes is above the wood. Turn about the ball of the sandal, which stays on its rung.
        let press = Triple(s * (s < 0 ? 0.038 : 0.022), -0.125 + (s < 0 ? 0.002 : 0.007) * bar, -0.15 - (s > 0 ? 0.040 : 0.032) * bar)
        var a = tilt.turning(press)
        if heel > 0 {
            let b = tilt.turning(side.ball), lift = Rotation3.aroundX(-heel)
            tilt = lift * tilt
            a = a - b + lift.turning(b)
        }
        sides[i].shoe = tilt * side.limb.foot.neutral
        sides[i].ankle = body.home.point(Triple(c.point)) - a
    }

    private func reach(_ i: Int, _ c: HeroMotion.Roof.Contact, _ w: Double, _ lean: Double, release: Double, _ sway: Double) {
        let l = sides[i].limb, s = l.sign, bar = sides[i].bar, onPost = sides[i].post
        let post = clamp(c.post), hold = clamp(c.hold), load = w * clamp(c.weight)
        // The forearm has time to swing out before the fingers close.
        let weight = mix(load.squareRoot(), load, post), close = hold * smoothstep(weight, 0.91, 1)
        for k in sides[i].fingers.indices {
            let f = sides[i].fingers[k], n = f.index, curl = mix(bar.fingers[n], onPost.fingers[n], post)
            sides[i].fingers[k].saved = f.joint.turn
            let goal = .aroundX(s * curl.radians * (n == 4 ? 1.26 - 0.26 * close : 0.32 + 0.68 * close)) * f.rest
            f.joint.turn = f.joint.turn.slerp(to: goal, weight).normalized
        }
        let base = point(l.shoulder)
        // After the last hold the hand follows the trunk as it moves.
        var balance = Rotation3()
        if release > 0 {
            let forward = smoothstep(lean, 0.09, 0.4), swing = s * sway * 3.4
            incline(l.arm, 0.15 * forward + swing, roll: s * (0.165 - 0.065 * forward), w * release)
            incline(l.fore, 0.3 + 1.065 * forward + swing, roll: s * 0.165, w * release)
            balance = incline(l.hand, 0.22 + 0.87 * forward + swing, roll: s * 0.14, w * release)
            sides[i].idle = point(l.hand)
        }
        guard weight > 0 else { return }
        let idle = sides[i].idle
        var wrist = body.home.point(Triple(c.point))
        wrist.z += 0.034 * (1 - hold)
        wrist.y += 0.034 * (1 - hold) * (1 - post)
        let depth = base.z - wrist.z, pitch = clamp(0.48 + atan2(wrist.y - base.y, max(0.21, depth)), -0.36, 1.45)
        // A released hand is drawn 10.5 cm inwards. That distance is its clock, also backwards.
        let slide = release > 0 ? clamp((railHalf - s * wrist.x) / 0.105) : 0
        let angle = mix(clamp(0.49 + atan2(max(0.1, s * (wrist.x - base.x)), depth), 0.68, 2.36), 1.84, slide)
        var basis = (.aroundX(pitch) * sides[i].rungBasis).slerp(to: Rotation3(yaw: -s * angle) * postBasis, post)
        wrist -= basis.turning(Triple(0, mix(bar.depth, onPost.depth, post), s * (mix(bar.palm, onPost.palm, post) + 0.023 * (1 - hold))))
        basis = basis * Rotation3(yaw: mix(bar.roll, onPost.roll, post))
        // The collarbone rises with the higher hand.
        let lift = clamp((wrist.y - base.y) * 1.8, -0.26, 0.65)
        incline(l.shoulder, -0.2, yaw: s * clamp(depth * 0.84, -0.13, 0.65), roll: s * (0.17 + lift), weight)
        let pole = Triple(s * 0.62, -0.83, 0.65), upper = sides[i].upper, lower = sides[i].lower
        if release > 0 {
            // The little finger clears the top first, then the bent elbow carries the hand forward.
            wrist = wrist.mixed(with: Triple(s * 0.285, 0.18, -0.31) + point(body.hips), slide)
            wrist.y += (0.06 * (1 - hold) + 0.365 * slide) * (1 - slide)
            wrist = wrist.mixed(with: idle, 1 - weight)
            solve(l.arm, l.fore, wrist, upper, lower, pole: pole, smoothstep(weight, 0, 0.7), isArm: true)
            orient(l.hand, balance.slerp(to: basis, 0.35 * (1 - slide) + 0.65 * weight), 1)
            return
        }
        // Over the rung on the way in.
        let open = 4 * weight * (1 - weight)
        wrist = wrist.mixed(with: idle, 1 - weight)
        let over: Double = 0.095 * open * (1 - post) * (1 - smoothstep(weight, 0.84, 0.98))
        wrist += Triple(s * (0.056 - 0.193 * post) * open, (0.193 - 0.078 * post) * open, over)
        let influence = weight * (1.5 - 0.5 * weight)
        solve(l.arm, l.fore, wrist, upper, lower, pole: pole, influence, isArm: true)
        orient(l.hand, l.hand.neutral.slerp(to: basis, influence), smoothstep(weight, 0, 0.22))
    }

    func apply(_ p: HeroMotion.Roof, _ w: Double) {
        isActive = true
        let b = body, visual = b.rig.visual
        let lean = clamp(1.3 * p.lean, 0, 0.98), sway = clamp(p.sway, -0.075, 0.075)
        let stride = clamp((p.footR.point.y - p.footL.point.y) * 2.8, -1, 1), pull = clamp((p.handR.point.y - p.handL.point.y) * 2.8, -1, 1)
        for i in sides.indices { sides[i].idle = point(sides[i].limb.hand) }
        incline(b.hips, -lean * 0.31, yaw: stride * 0.093, roll: -sway, w)
        let pivot = point(b.hips)
        // The first sandal leaves the last rung while both hands are on top. The other one says when the hips can move in.
        let bar = clamp(max(p.footL.bar, p.footR.bar)), firstBar = clamp(min(p.footL.bar, p.footR.bar)), post = clamp(min(p.handL.post, p.handR.post))
        let crossing = post * (1 - smoothstep(firstBar, 0.68, 0.77)), back = 0.134 * bar
        // The loaded knee bends before the reaching foot drops.
        let ground = clamp(p.y - min(p.footL.point.y, p.footR.point.y), 0, parapet)
        let depth = mix(ground, parapet, smoothstep(p.lean, 0.025, 0.055)), lower = 1 - smoothstep(p.lean, 0.065, 0.22)
        let crown = max(p.handL.point.y, p.handR.point.y) - mix(p.y, max(p.footL.point.y, p.footR.point.y), 0.25)
        let brace = post * (1 - smoothstep(crown, 1.05, 1.165))
        var height: Double = 0.925 + (0.055 - 0.087 * brace) * bar - 0.9 * crossing * lower * depth
        for i in sides.indices {
            let right = sides[i].limb.sign > 0
            sole(i, right ? p.footR : p.footL, right ? p.footL : p.footR, post)
            let side = sides[i], hip = point(side.limb.thigh) - pivot + Triple(sway, 0, back), dx = hip.x - side.ankle.x, dz = hip.z - side.ankle.z
            let leg = side.thigh + side.shin - 0.007
            let limit = side.ankle.y - hip.y + max(0.04, leg * leg - dx * dx - dz * dz).squareRoot()
            let near = max(0, 0.054 - abs(height - limit))
            height = min(height, limit) - near * near / 0.216
        }
        visual.position += (Triple(sway, height, back) - pivot) * w
        b.rig.root.refresh()
        incline(b.spine, -lean, yaw: stride * 0.035, roll: sway, w)
        incline(b.mid, -lean * 1.09, yaw: pull * 0.048, roll: sway * 1.5, w)
        incline(b.chest, -lean, yaw: pull * 0.095, roll: sway, w)
        // He checks the stones underfoot and looks up again on level ground.
        let glance = post * (1 - smoothstep(firstBar, 0.42, 1)) * smoothstep(lean, 0, 0.13)
        incline(b.neck, -lean * 0.26 - 0.1 * glance, yaw: pull * 0.045, w)
        incline(b.head, 0.15 - 0.4 * lean - 0.29 * glance, yaw: pull * 0.035, w)
        for i in sides.indices {
            let side = sides[i], l = side.limb, s = l.sign, c = s > 0 ? p.footR : p.footL, weight = w * clamp(c.weight)
            // Bent knees stay outside the next rung; higher up the robe has to pass between the uprights.
            let flare = c.bar * smoothstep(p.lean, 0.3, 0.36), pole = Triple((0.21 + (s > 0 ? 0.835 : 0.43) * flare) * s, 0.19, -1)
            solve(l.thigh, l.calf, side.ankle, side.thigh, side.shin, pole: pole, weight)
            orient(l.foot, side.shoe, weight)
            orient(l.toe, side.tip, weight)
            reach(i, s > 0 ? p.handR : p.handL, w, lean, release: crossing, sway)
        }
        // Makes up for the arc of the heel on the way back to the ground.
        visual.position.y += (0.009 + post * (0.006 + 0.01 * w)) * 4 * w * (1 - w) * (1 - bar)
        b.rig.root.refresh()
    }
}
