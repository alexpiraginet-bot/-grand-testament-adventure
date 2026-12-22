// Port of src/polite-pose.ts: a word with somebody in the street. He looks at the other person and lifts his right hand to
// make way, to say sorry, to ask or to thank. Head, neck and that arm only.
import Foundation

public struct Courtesy {
    public enum Kind: String, CaseIterable {
        case excuse, sorry, ask, thanks
        public var seconds: Double {
            switch self {
            case .excuse: return 0.90
            case .sorry: return 1.10
            case .ask: return 1.65
            case .thanks: return 1.90
            }
        }
    }
    public var kind: Kind
    /// Seconds since it began.
    public var t: Double
    /// Where the other person is, in radians to his right.
    public var turn: Double
    /// 0…1, how much of the gesture he makes.
    public var strength: Double
    public init(kind: Kind, t: Double, turn: Double, strength: Double) {
        self.kind = kind; self.t = t; self.turn = turn; self.strength = strength
    }
}

final class PolitePose {
    /// Turn and place while he stands, in his own frame.
    private struct Part {
        let joint: Joint, rest: Rotation3, point: Triple
    }
    private let root: Joint
    private let neck, head, chest, shoulder, upper, lower, hand: Part
    private let knees: [Joint], fingertip: Joint
    private let opened: [(joint: Joint, turn: Rotation3)]
    /// Undoes the axes of the open palm.
    private let palmBasis: Rotation3
    private let upperAxis, lowerAxis: Triple, upperLength, lowerLength: Double
    private var gaze, all: KeptTurns
    private var isActive = false, usesArm = false

    /// On the standing pose.
    init?(_ rig: Rig) {
        rig.root.refresh()
        let away = rig.root.world.inverse
        func part(_ name: String, under parent: Joint?) -> Part? {
            guard let j = rig[name, under: parent] else { return nil }
            return Part(joint: j, rest: away.turn * j.world.turn, point: away.point(j.world.position))
        }
        guard let spine = rig["Spine1"], let chest = part("Spine2", under: spine), let neck = part("Neck", under: chest.joint),
              let head = part("Head", under: neck.joint), let shoulder = part("RightShoulder", under: chest.joint),
              let upper = part("RightArm", under: shoulder.joint), let lower = part("RightForeArm", under: upper.joint),
              let hand = part("RightHand", under: lower.joint), let leftKnee = rig["LeftLeg"], let rightKnee = rig["RightLeg"],
              upper.point.x - chest.point.x >= 0.1 else { return nil }
        var rows: [[Part]] = []
        for finger in ["Index", "Middle", "Ring", "Pinky"] {
            var row: [Part] = []
            for i in 1...4 {
                guard let link = part("RightHand\(finger)\(i)", under: row.last?.joint ?? hand.joint) else { return nil }
                row.append(link)
            }
            rows.append(row)
        }
        let first = rows.map { $0[0].point }
        let along = ((first[0] + first[1] + first[2] + first[3]) * 0.25 - hand.point).unit
        let normal = along.cross((first[3] - first[0] + first[2] - first[1]).unit).unit, span = normal.cross(along)
        // Straight fingers, a little apart, each link bent somewhat more than the one before.
        var opened: [(Joint, Rotation3)] = []
        for (digit, row) in rows.enumerated() {
            var change = Rotation3(), parent = hand.rest
            for i in 0..<3 {
                let axis = change.turning((row[i + 1].point - row[i].point).unit)
                let goal = along + normal * [0.08, 0.23, 0.42][i] + span * ((Double(digit) - 1.5) * 0.072)
                change = Rotation3(from: axis, to: goal.unit) * change
                let end = change * row[i].rest
                opened.append((row[i].joint, (parent.inverse * end).normalized))
                parent = end
            }
        }
        let a = lower.point - upper.point, b = hand.point - lower.point
        guard abs(a.length - 0.275) <= 0.02, abs(b.length - 0.239) <= 0.02 else { return nil }
        root = rig.root
        self.neck = neck; self.head = head; self.chest = chest; self.shoulder = shoulder
        self.upper = upper; self.lower = lower; self.hand = hand
        self.opened = opened
        knees = [leftKnee, rightKnee]
        fingertip = rows[1][3].joint
        palmBasis = Rotation3(right: span, up: along, back: normal * -1).inverse
        upperAxis = a.unit; lowerAxis = b.unit; upperLength = a.length; lowerLength = b.length
        gaze = KeptTurns([neck.joint, head.joint])
        all = KeptTurns([neck.joint, head.joint, upper.joint, lower.joint, hand.joint] + opened.map { $0.0 })
    }

    func restore() {
        guard isActive else { return }
        (usesArm ? all : gaze).giveBack()
        root.refresh()
        isActive = false
    }

    /// With his hands full he only looks and nods.
    func apply(_ event: Courtesy?, isLoaded: Bool) {
        restore()
        guard let e = event, e.t >= 0, e.t < e.kind.seconds, e.strength > 0, (e.strength + e.turn).isFinite else { return }
        let t = e.t, amount = clamp(e.strength), turn = clamp(e.turn, -.pi, .pi)
        func pulse(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { smoothstep(t, a, b) * (1 - smoothstep(t, c, d)) }
        // The gaze lets go before the other person passes behind him.
        let side = clamp(turn, -1, 1) * (1 - smoothstep(abs(turn), 2.14, .pi)), beat = pulse(0.31, 0.68, 0.86, 1.32)
        var focus: Double, arm: Double, nod: Double
        let tilt: Double
        switch e.kind {
        case .excuse:
            focus = pulse(0, 0.17, 0.44, 0.89)
            arm = pulse(0.015, 0.405, 0.44, 0.90)
            nod = 0.116 * pulse(0.06, 0.28, 0.31, 0.63)
            tilt = 0.024
        case .sorry:
            focus = pulse(0.12, 0.39, 0.61, 1.10)
            arm = pulse(0.12, 0.55, 0.63, 1.10)
            nod = 0.158 * pulse(0.18, 0.49, 0.54, 0.87)
            tilt = 0.031
        case .ask:
            focus = pulse(0, 0.27, 1.15, 1.63)
            arm = pulse(0.105, 0.59, 1.02, 1.65)
            nod = 0.058 * pulse(0.075, 0.30, 0.34, 0.59) - 0.042 * beat
            tilt = -0.04
        case .thanks:
            focus = pulse(0, 0.28, 1.41, 1.89)
            arm = pulse(0.065, 0.61, 1.19, 1.90)
            nod = 0.244 * pulse(0.43, 0.88, 0.98, 1.51) - 0.022 * pulse(1.39, 1.56, 1.60, 1.86)
            tilt = 0.016
        }
        if isLoaded { arm = 0 }
        arm *= amount; nod *= amount; focus *= amount
        guard max(focus, arm) > 0 else { return }
        isActive = true
        usesArm = arm > 0
        if usesArm { all.keep() } else { gaze.keep() }
        root.refresh()
        let look = side * focus * (e.kind == .sorry ? 0.44 : 0.65)
        for (part, share) in [(neck, 0.38), (head, 0.62)] {
            let roll = tilt * side * focus * (share == 0.38 ? 0.35 : 0.65)
            let swing = Rotation3(yaw: -look * share) * .aroundX(-nod * share) * .aroundZ(roll)
            let above = root.world.turn.inverse * part.joint.parent!.liveTurn
            part.joint.turnBy(above.inverse * swing * above)
        }
        if usesArm { gesture(e.kind, side, beat, arm) }
        root.refresh()
    }

    /// Wrist, fingers and palm in the frame of the ribs.
    private static func shape(_ kind: Courtesy.Kind, _ side: Double, _ beat: Double) -> (wrist: Triple, fingers: Triple, palm: Triple) {
        switch kind {
        case .excuse: return (Triple(0.193, -0.165, -0.220), Triple(-0.30, 0.78, -0.59), Triple(-0.84, -0.34, -0.45))
        case .sorry: return (Triple(0.175, -0.087, -0.187), Triple(-0.71, 0.69, 0.09), Triple(-0.21, -0.12, 0.98))
        case .ask:
            return (Triple(0.149 + 0.046 * side, -0.135 + 0.032 * beat, -0.262 - 0.017 * beat),
                    Triple(-0.33 + 0.24 * side, 0.18 + 0.09 * beat, -1), Triple(-0.23, 0.93, 0.19))
        case .thanks: return (Triple(0.114, -0.044, -0.216), Triple(-0.84, 0.52, 0.14), Triple(-0.11, -0.08, 0.98))
        }
    }

    private func gesture(_ kind: Courtesy.Kind, _ side: Double, _ beat: Double, _ arm: Double) {
        let away = root.world.inverse, origin = away.point(chest.joint.world.position)
        let space = away.turn * chest.joint.liveTurn * chest.rest.inverse
        func inRibs(_ p: Triple) -> Triple { space.inverse.turning(away.point(p) - origin) }
        let start = inRibs(upper.joint.world.position)
        var (end, fingers, palm) = Self.shape(kind, side, beat)
        // The elbow goes out before the wrist crosses the front of the robe.
        end.x += 0.062 * (1 - arm)
        end.z -= 0.021 * (1 - arm)
        let way = end - start
        let reach = clamp(way.length, abs(upperLength - lowerLength) + 0.002, upperLength + lowerLength - 0.001)
        let bend = bentJoint(start, along: way.unit, reach, upperLength, lowerLength, pole: Triple(1, -0.74, 0.22))
        let a = (bend - start).unit, b = (end - bend).unit
        fingers = fingers.unit
        let across = palm.cross(fingers).unit
        palm = across.cross(fingers)
        let grip = Rotation3(right: across, up: fingers, back: palm) * palmBasis
        let goalA = Rotation3(from: upperAxis, to: a) * upper.rest
        // The forearm takes part of the turn of the palm, or the narrow wrist takes all of it.
        let swing = Rotation3(from: .ahead, to: b) * Rotation3(from: lowerAxis, to: .ahead)
        let twisted = Rotation3(from: grip.turning(lowerAxis), to: b) * grip
        let goalB = swing.slerp(to: twisted, 0.63) * lower.rest, goalC = grip * hand.rest
        let above = away.turn * shoulder.joint.liveTurn
        func blend(_ joint: Joint, _ goal: Rotation3, _ weight: Double) { joint.turn = joint.turn.slerp(to: goal, weight) }
        blend(upper.joint, above.inverse * space * goalA, arm * (1 + 0.44 * (1 - arm)))
        blend(lower.joint, goalA.inverse * goalB, arm)
        blend(hand.joint, goalB.inverse * goalC, arm * (1 - 0.22 * (1 - arm)))
        for f in opened { blend(f.joint, f.turn, arm) }
        guard arm < 0.82 else { return }
        // On its way up and down the hand swings wide of the robe, which reaches as far forward as the knees push it.
        let ahead = -inRibs((knees[0].world.position + knees[1].world.position) * 0.5).z
        let stride = smoothstep(ahead, 0.04, 0.105), sprint = smoothstep(ahead, 0.22, 0.31)
        let arc = (kind == .excuse ? 0.084 : 0.139) + 0.155 * stride + 0.156 * sprint, low = max(0, 1 - arm / 0.20)
        let angle = arc * (1 - low * low) * (1 - smoothstep(arm, 0.40, 0.82))
        upper.joint.turnBy(Rotation3(axis: above.inverse.turning(space.turning(.back)), angle))
        upper.joint.refresh()
        // But not into the space of whoever stands there.
        let tip = away.point(fingertip.world.position), radius = hypot(tip.x, tip.z)
        guard radius > 0.47 else { return }
        let drop = 0.205 * smoothstep(radius, 0.47, 0.675) * smoothstep(arm, 0, 0.12) * (1 - smoothstep(arm, 0.61, 0.82))
        upper.joint.turnBy(Rotation3(axis: above.inverse.turning(Triple(tip.z, 0, -tip.x).unit), drop))
    }
}
