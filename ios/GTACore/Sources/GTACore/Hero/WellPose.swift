// Port of src/well-pose.ts: drawing water. The left hand holds the loop of the flask, the right one the rope and then the
// wooden grip of the pail, and the back and the eyes follow. When he leaves, both let go without crossing the rope, and for a
// moment the arms and a sandal keep clear of the kerb. What the web version does to the cloth of the mesh is not here.
import Foundation

/// A well and the side of it where he stands.
public struct WellSpot: Equatable {
    /// Middle of the well on its floor; `turn` is its yaw.
    public var center: Point3, turn: Double
    /// 1 in front of it, -1 behind.
    public var side: Double
    public init(center: Point3, turn: Double, side: Double) { self.center = center; self.turn = turn; self.side = side }
}

/// One moment of the draw. Points are in the frame of the well, seen from his side.
public struct WellHold {
    public var spot: WellSpot
    /// Seconds since he took the rope, and the height of his feet over the floor of the well.
    public var t, floor: Double
    /// Flask, loop of the flask, rope or grip of the pail, and the mouth of the flask.
    public var jar, left, right, mouth: Point3
    public var leftGrip, rightGrip, jarTilt: Double
    /// 1 at the rope, and down to 0 while the hands let go; `isWalking` when he leaves on foot and not with a jump.
    public var weight: Double, isWalking: Bool
    public init(spot: WellSpot, t: Double, floor: Double, jar: Point3, left: Point3, right: Point3, mouth: Point3,
                leftGrip: Double, rightGrip: Double, jarTilt: Double, weight: Double = 1, isWalking: Bool = false) {
        self.spot = spot; self.t = t; self.floor = floor
        self.jar = jar; self.left = left; self.right = right; self.mouth = mouth
        self.leftGrip = leftGrip; self.rightGrip = rightGrip; self.jarTilt = jarTilt
        self.weight = weight; self.isWalking = isWalking
    }
}

/// The kerb that he has just left, for 1.25 s after a jump and half a second on foot.
public struct WellGuard {
    public var spot: WellSpot, floor: Double, isWalking: Bool
    public init(spot: WellSpot, floor: Double, isWalking: Bool) { self.spot = spot; self.floor = floor; self.isWalking = isWalking }
}

final class WellPose {
    private static let duration = 6.4, jarHandle = 0.136, jarHandleY = 0.091
    /// The loop of the flask, the free rope and the wooden grip have radii of 14, 12 and 15 mm.
    private static let loop = StandingArm.Bar(y: 32.2, z: -11.1, pad: [35.2, 33.7, 33.1, 40.7], wrap: [2, -4.5, -0.6, 0.3], thumb: [47.8, 27.8, 6.8, -28.4])
    private static let line = StandingArm.Bar(y: 34.7, z: -8, pad: [31.5, 33.7, 32.8, 35.1], wrap: [-2.3, -6.8, -6.2, 1.1], thumb: [47, 26.2, 5.2, -28.7])
    private static let wood = StandingArm.Bar(y: 32.6, z: -10.2, pad: [33.9, 34, 31.4, 37.9], wrap: [1, -3.2, -2.6, 4.2], thumb: [47.5, 30.1, 9.1, -29.7])

    /// An arm with what it holds first and what it holds at the end.
    private struct Side {
        let arm: StandingArm, rope, bail: StandingArm.Hold
        func open(_ i: Int, _ bow: Double) -> Rotation3 { rope.links[i].open.slerp(to: bail.links[i].open, bow) }
        func closed(_ i: Int, _ bow: Double) -> Rotation3 { rope.links[i].closed.slerp(to: bail.links[i].closed, bow) }
    }
    private struct Sandal { let hip, knee, foot, tip: Joint }

    private let root: Joint
    private let spine, mid, chest, neck, head: Joint
    private let left, right: Side
    private let controls: [Joint]
    private var below: KeptTurns
    private var isActive = false, weight = 0.0

    /// The last moment with both hands on it: the layers below, and this layer on top. He lets go from there.
    private var base, held: [Rotation3]
    private var holding: (spot: WellSpot, at: Triple, reach: Double)?

    private let sandals: [Sandal], fingertips: [[Joint]]
    private var guarded: KeptTurns, isGuarding = false

    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let spine = rig["Spine"], let mid = rig["Spine1", under: spine], let chest = rig["Spine2", under: mid],
              let neck = rig["Neck", under: chest], let head = rig["Head", under: neck],
              let left = StandingArm(figure, side: -1), let right = StandingArm(figure, side: 1) else { return nil }
        for arm in [left, right] {
            guard arm.upper.point.x * arm.side >= 0.11, abs(arm.upperLength - 0.275) <= 0.02, abs(arm.lowerLength - 0.235) <= 0.02 else { return nil }
        }
        let loop = left.hold(Self.loop)
        root = rig.root
        self.spine = spine; self.mid = mid; self.chest = chest; self.neck = neck; self.head = head
        self.left = Side(arm: left, rope: loop, bail: loop)
        self.right = Side(arm: right, rope: right.hold(Self.line), bail: right.hold(Self.wood))
        controls = [spine, mid, chest, neck, head] + left.joints + right.joints
        below = KeptTurns(controls)
        base = controls.map(\.turn)
        held = base
        sandals = ["Left", "Right"].compactMap { name in
            guard let hip = rig[name + "UpLeg"], let knee = rig[name + "Leg", under: hip], let foot = rig[name + "Foot", under: knee],
                  let tip = rig[name + "ToeBase"]?.children.first else { return nil }
            return Sandal(hip: hip, knee: knee, foot: foot, tip: tip)
        }
        fingertips = [left, right].map { [$0.hand.joint] + $0.digits.map { $0[3].joint } }
        guarded = KeptTurns(sandals.flatMap { [$0.hip, $0.knee, $0.foot] } + [left.upper.joint, right.upper.joint])
    }

    func restore() {
        release()
        guard isActive else { return }
        below.giveBack()
        isActive = false
        weight = 0
        root.refresh()
    }

    private func rise(_ t: Double, _ a: Double, _ b: Double) -> Double { smoothstep(t, a, b) }
    /// Up between `a` and `b`, down between `c` and `d`.
    private func pulse(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { smoothstep(t, a, b) * (1 - smoothstep(t, c, d)) }

    func apply(_ hold: WellHold?) {
        restore()
        guard let hold, hold.weight > 0, hold.t > 0, hold.t < Self.duration else { holding = nil; return }
        root.refresh()
        if hold.weight < 1, let from = holding, from.spot == hold.spot {
            letGo(hold, from.at, from.reach)
        } else {
            reach(hold)
        }
    }

    // MARK: At the rope

    private func reach(_ f: WellHold) {
        let away = root.world.inverse
        let place = away * Placement(position: Triple(f.spot.center), turn: Rotation3(yaw: f.spot.turn + (f.spot.side > 0 ? 0 : .pi)))
        guard abs(place.position.x) <= 0.24, abs(place.position.z + 1.185) <= 0.24, abs(place.position.y + f.floor) <= 0.19,
              abs(place.turn.w) >= 0.98 else { return }
        below.keep()
        isActive = true
        let t = f.t, floor = f.floor, gain = min(f.weight, 1)
        weight = pulse(t, 0, 0.61, 5.24, 6.21) * gain
        let l = pulse(t, 0, 0.30, 6.09, 6.4) * gain, r = pulse(t, 0, 0.46, 5.61, 6.26) * gain, bow = pulse(t, 2.658, 2.945, 5.28, 5.94)
        let draw = pulse(t, 0.77, 1.44, 1.44, 1.94) + pulse(t, 1.96, 2.48, 2.48, 2.94), pour = pulse(t, 2.47, 3.32, 4.65, 5.28)
        let low = rise(-floor, 0, 0.316), carry = rise(-f.left.x, 0.16, 0.42)
        let lean = weight * (0.40 + 0.14 * draw - 0.067 * pour - 0.07 * low - 0.19 * carry - 0.16 * pulse(t, 2.57, 2.87, 3.03, 3.34))
        let twist = weight * (0.095 + 0.07 * draw + 0.048 * pour)
        spine.bend(pitch: -lean * 0.61, yaw: twist * 0.45, roll: -0.024 * weight, in: root)
        mid.bend(pitch: -lean * 0.28, yaw: twist * 0.35, roll: -0.008 * weight, in: root)
        chest.bend(pitch: -lean * 0.11, yaw: twist * 0.20, roll: 0.035 * draw * weight, in: root)
        right.arm.shoulder.joint.bend(yaw: (0.24 + 0.12 * pour) * r, roll: (0.04 - 0.12 * draw) * r, in: root)
        left.arm.shoulder.joint.bend(yaw: (-0.21 + 0.39 * carry) * l, roll: (0.13 + 0.16 * carry) * l, in: root)

        let gaze = pulse(t, 0, 0.42, 5.50, 6.30) * gain, water = pulse(t, 2.32, 3.49, 4.83, 5.58)
        let look = place.point(Triple(0.18, 1.06, 0.31).mixed(with: Triple(f.mouth), water)), seen = away.point(head.livePosition) - look
        let tilt = clamp(atan2(seen.y, hypot(seen.x, seen.z)), 0.15, 0.90) * gaze, yaw = clamp(atan2(seen.x, seen.z), -0.70, 0.70) * 0.82 * gaze - twist
        neck.bend(pitch: (lean - tilt) * 0.42, yaw: yaw * 0.42, in: root)
        head.bend(pitch: (lean - tilt) * 0.58, yaw: yaw * 0.58, roll: 0.026 * weight, in: root)

        let loop = Triple(f.jar) + Triple(-Self.jarHandle, Self.jarHandleY, 0)
        solve(left, t < 0.30 || t > 6.08 ? loop : Triple(f.left), place, l, curl: mix(0.47, 1, clamp(f.leftGrip)), bow: 0, tilt: f.jarTilt)
        solve(right, rightHand(f, low), place, r, curl: mix(0.30, 1, clamp(f.rightGrip)), bow: bow, pitch: 0.35 * pulse(t, 3.1, 3.53, 4.65, 5.14))
        if gain == 1 {
            holding = (f.spot, root.world.position, l)
            base = below.kept
            held = controls.map(\.turn)
        }
        root.refresh()
    }

    /// The fingers go around the hanging rope, change to the pail without crossing it, and leave over the stone.
    private func rightHand(_ f: WellHold, _ low: Double) -> Triple {
        let t = f.t, grab = pulse(t, 0.21, 0.42, 0.42, 0.55)
        var aim = Triple(f.right) + Triple(0.084 * grab, 0.036 * grab * low, 0)
        if t < 0.55 { aim.z = mix(f.right.z, 0.635 - 0.235 * (aim.x - 0.24), rise(t, 0.33, 0.45)) }
        if t > 2.55 && t < 2.95 {
            let free = rise(t, 2.55, 2.665), aside = rise(t, 2.613, 2.721)
            aim.x = mix(0.240 + 0.074 * free, 0.060, rise(t, 2.645, 2.938))
            aim.y += 0.086 * pulse(t, 2.55, 2.791, 2.791, 2.95)
            aim.z = mix(0.635 - 0.01702 * free + 0.166 * aside, 0.525, rise(t, 2.744, 2.889))
        } else if t > 5.26 {
            let clear = rise(t, 5.26, 5.64), down = rise(t, 5.57, 6.17), high = mix(1.319, 1.226 + 0.17 * f.floor, clear)
            aim.x = mix(mix(0.060, 0.158, clear), 0.34, down)
            aim.y = mix(high, 1.025 + 0.85 * f.floor, down) + 0.102 * sin(clear * .pi)
            aim.z = mix(mix(0.522, 0.918, clear), 1.020, down)
        }
        return aim
    }

    private func solve(_ s: Side, _ point: Triple, _ place: Placement, _ weight: Double, curl: Double, bow: Double, tilt: Double = 0, pitch: Double = 0) {
        guard weight > 0 else { return }
        let isLeft = s.arm.side < 0, tip = place.point(point), high = rise(tip.y, 1.04, 1.46), waist = rise(-point.x, 0.16, 0.42)
        var hold = .aroundX(tilt) * Rotation3(yaw: isLeft ? -0.41 + 1.38 * waist : 0.28) * .aroundZ(-s.arm.side * .pi / 2)
        if bow > 0 { hold = hold.slerp(to: .aroundX(0.12 + 0.82 * high + pitch), bow) }
        hold = place.turn * hold
        let pole = isLeft ? Triple(-0.8 + 0.78 * waist, -0.74 + 0.67 * high, 0.31 + 1.40 * waist)
            : Triple(0.80 + 0.27 * high - 0.19 * bow, -0.74 + 0.67 * high - 0.53 * bow, 0.31 + 0.05 * bow)
        s.arm.place(hold.turning(s.rope.wrist.mixed(with: s.bail.wrist, bow)) + tip, grip: hold * s.rope.change, pole: pole, slack: (0.002, 0.001),
                    .init(upper: 0.46, lower: 0.84, haste: 0.15), weight, in: root)
        for (i, link) in s.rope.links.enumerated() { link.joint.blend(s.open(i, bow).slerp(to: s.closed(i, bow), curl), weight) }
    }

    // MARK: Letting go

    /// From the pose that he had at the rope to whatever the layers below do now. A new solution for the arms against a
    /// shoulder in the air could turn an elbow around.
    private func letGo(_ f: WellHold, _ at: Triple, _ reached: Double) {
        let scale = f.weight
        isActive = true
        weight = pulse(f.t, 0, 0.61, 5.24, 6.21) * scale
        below.keep()
        for (i, joint) in controls.enumerated() {
            let moved = joint.turn * base[i].inverse
            joint.turn = Rotation3().slerp(to: moved, 1 - scale) * base[i].slerp(to: held[i], scale)
        }
        let lift = root.world.position.y - f.spot.center.y - f.floor, aside = -root.world.inverse.point(at).x
        if f.isWalking { leaveOnFoot(f, scale, reached, aside) } else if lift > 0 { leaveWithAJump(f, scale, lift, aside) }
        root.refresh()
    }

    private func open(_ s: Side, _ bow: Double, _ amount: Double) {
        for (i, link) in s.rope.links.enumerated() { link.joint.blend(s.open(i, bow), amount) }
    }

    /// Both hands rise over the stone before he turns away.
    private func leaveOnFoot(_ f: WellHold, _ scale: Double, _ reached: Double, _ aside: Double) {
        // The time of the arc: smoothstep backwards.
        let t = f.t, u = 0.5 - sin(asin(2 * scale - 1) / 3)
        let reach = pulse(t, 0.06, 0.42, 5.61, 6.26), turn = pulse(u, 0, 0.36, 0.39, 1), opening = pulse(u, 0, 0.175, 0.43, 0.95)
        let belt = rise(f.jar.z, 0.78, 0.98), wood = pulse(t, 2.62, 2.88, 5.38, 5.68)
        let over = (1 - belt) * turn * reached, hip = belt * turn * reached, bail = wood * turn, rope = (1 - wood) * turn * reach
        let retract = pulse(u, 0.14, 0.53, 0.53, 0.98), drift = clamp(aside, -0.12, 0.12) * retract, pulled = wood * retract
        left.arm.upper.joint.bend(pitch: 0.09 * over, yaw: 0.49 * over + 0.16 * hip + 1.6 * reached * max(0, drift), roll: -0.18 * over - 0.23 * hip, in: root)
        left.arm.lower.joint.bend(pitch: 0.57 * over, yaw: -0.11 * over - 0.04 * hip, in: root)
        let swing: Double = -0.42 * rope - 0.33 * bail - 0.64 * pulled + 1.65 * reach * min(0, drift)
        right.arm.upper.joint.bend(pitch: 0.14 * rope, yaw: swing, roll: 0.05 * rope + 0.06 * bail, in: root)
        right.arm.lower.joint.bend(pitch: 0.41 * bail + 0.27 * pulled, yaw: 0.80 * bail - 0.12 * rope - 0.12 * pulled, in: root)
        right.arm.hand.joint.bend(pitch: 0.28 * pulled, yaw: 0.40 * bail - 0.22 * pulled, in: root)
        open(left, 0, 0.78 * opening * reached)
        open(right, wood, 0.78 * opening * reach)
    }

    /// The hand trails a step aside and does not go back through the free rope. First the thumb rises over the wood, then the
    /// shoulder comes back, so that the forearm passes behind the slack line.
    private func leaveWithAJump(_ f: WellHold, _ scale: Double, _ lift: Double, _ aside: Double) {
        let t = f.t, trace = clamp(aside, -0.095, 0.095) * rise(scale, 0, aside < 0 ? 0.15 : 0.23)
        if trace < -0.000001 {
            right.arm.upper.joint.bend(yaw: trace * 2.5, in: root)
        } else if trace > 0.000001 {
            left.arm.upper.joint.bend(pitch: -0.8 * trace, yaw: trace * 1.55, in: root)
        }
        let line = pulse(t, 0.36, 0.59, 2.54, 2.69), bow = pulse(t, 2.70, 2.91, 5.33, 5.65), tucked = rise(f.jar.z, 0.78, 0.94)
        let reach = (1 - tucked) * rise(lift, 0, 0.143) * scale, belt = tucked * rise(lift, 0, 0.165 + 0.025 * rise(f.jar.z, 0.936, 0.985)) * scale
        // The hand at the belt follows the flask. A hand over the stone opens, turns its palm out and leaves it on the ledge.
        left.arm.shoulder.joint.bend(yaw: 0.04 * reach, in: root)
        left.arm.upper.joint.bend(pitch: 0.04 * reach + 0.025 * belt, yaw: 0.146 * reach + 0.18 * belt, roll: -0.03 * reach + 0.036 * belt, in: root)
        left.arm.lower.joint.bend(pitch: -0.05 * reach, yaw: 0.09 * reach, roll: -0.11 * reach, in: root)
        let detach = rise(lift, 0, 0.13 - 0.015 * line) * scale, trail = rise(lift, 0.132, 0.305) * scale
        let curve = rise(lift, 0, 0.33) * scale * pulse(t, 2.72, 2.92, 5.52, 5.68)
        right.arm.shoulder.joint.bend(yaw: -0.10 * (line + bow) * detach - (0.20 * line + 0.09 * bow) * trail, in: root)
        let pitch: Double = (0.01 * line + 0.126 * bow) * detach - (0.08 * line + 0.06 * bow) * trail
        let yaw: Double = (0.01 * bow - 0.10 * line) * detach + (0.12 * line - 0.09 * bow) * trail
        right.arm.upper.joint.bend(pitch: pitch, yaw: yaw, roll: (0.006 * line + 0.03 * bow) * detach, in: root)
        let fold: Double = (0.016 * bow - 0.104 * line) * detach + 0.84 * curve, out: Double = (0.018 * line + 0.053 * bow) * detach + 0.19 * curve
        right.arm.lower.joint.bend(pitch: fold, yaw: out, roll: (0.077 * line + 0.035 * bow) * detach + 0.14 * (line + bow) * trail, in: root)
        open(left, 0, 0.32 * reach + 0.62 * belt)
        open(right, bow, (0.26 * line + 0.46 * bow) * rise(lift, 0, 0.19) * scale)
    }

    // MARK: Clear of the kerb

    private func release() {
        guard isGuarding else { return }
        guarded.giveBack()
        isGuarding = false
        root.refresh()
    }

    /// After every other layer. The kerb can stand 1.24 m above a sole on a slope.
    func brace(_ g: WellGuard?) {
        release()
        guard let g else { return }
        root.refresh()
        let c = Triple(g.spot.center), away = root.world.position - c
        guard hypot(away.x, away.z) <= 1.65, abs(away.y - g.floor) <= 1.3 else { return }
        guarded.keep()
        isGuarding = true
        if g.isWalking { for s in sandals { shorten(s, c) } }
        for (i, side) in [left, right].enumerated() { lift(side.arm.upper.joint, fingertips[i], g, c, isLeft: i == 0) }
    }

    /// A step that would swing the sandal into the wall ends earlier, at the same height and angle.
    private func shorten(_ s: Sandal, _ c: Triple) {
        let tip = s.tip.world.position - c, r = hypot(tip.x, tip.z)
        guard r < 0.921, r >= 0.05, tip.y <= 0.92 else { return }
        let pressure = (0.921 - r) * (0.921 - r) / (0.936 - r)
        let start = s.hip.world.position, knee = s.knee.world.position, end = s.foot.world.position
        let upper = start.distance(to: knee), lower = knee.distance(to: end), bent = (knee - start).across((end - start).unit)
        guard bent.dot(bent) >= 1e-6 else { return }
        let goal = end + Triple(tip.x, 0, tip.z) * (pressure / r), way = goal - start, distance = way.length
        guard distance <= upper + lower, distance >= 0.25 else { return }
        let sole = s.foot.liveTurn
        aim(s.hip, s.knee, bentJoint(start, along: way.unit, distance, upper, lower, pole: bent))
        aim(s.knee, s.foot, goal)
        s.foot.face(sole)
        s.foot.refresh()
    }
    private func aim(_ joint: Joint, _ next: Joint, _ goal: Triple) {
        let above = joint.parent!.liveTurn.inverse
        joint.turnBy(Rotation3(from: joint.turn.turning(next.position.unit), to: above.turning((goal - joint.livePosition).unit)))
        joint.refreshAlone()
        next.refreshAlone()
    }

    /// Swings an arm away from the middle of the well, so far that no fingertip dips into the kerb.
    private func lift(_ upper: Joint, _ tips: [Joint], _ g: WellGuard, _ c: Triple, isLeft: Bool) {
        let from = upper.world.position, isLanding = !isActive
        var angle = 0.0, axis = Triple()
        if isLanding || g.isWalking {
            for tip in tips {
                let p = tip.world.position, x = p.x - c.x, z = p.z - c.z, d = hypot(x, z)
                if d > 0.934 || d < 0.01 || p.y > from.y - (g.isWalking ? 0.04 : 0.23) { continue }
                let load = 1 - (g.isWalking ? rise(p.y - c.y, 1.005, 1.195) : rise(p.y - c.y, 0.958, 1.065))
                let next = load * (0.934 - d) / max(0.34, from.y - p.y) * (g.isWalking ? rise(from.y - p.y, 0.04, 0.25) : 1)
                if next > angle {
                    angle = next
                    axis = Triple(-z / d, 0, x / d)
                }
            }
        }
        if g.isWalking {
            axis = Triple(c.z - from.z, 0, from.x - c.x).unit
            angle = min(0.33, angle) * (1 - rise(weight, 0.48, 0.82))
        } else {
            angle = min(0.32, angle)
            if angle == 0, isLeft, from.y > c.y + 1.48 {
                // A jump to the right turns the left sleeve across the hanging rope: that arm stays close to the body.
                let u = g.spot.side * cos(g.spot.turn), w = g.spot.side * sin(g.spot.turn), p = from - c
                let x = p.x * u - p.z * w - 0.24, near = p.x * w + p.z * u
                angle = 0.83 * rise(p.y, 1.48, 1.73) * (1 - rise(near, 1.08, 1.30)) * rise(x, -0.36, -0.018) * (1 - rise(x, 0.12, 0.56))
                axis = Triple(-u, 0, w)
            }
        }
        guard angle > 0 else { return }
        upper.turnBy(Rotation3(axis: upper.parent!.liveTurn.inverse.turning(axis), angle))
        upper.refresh()
    }
}
