// What the layers with exact goals for a hand measure on the standing figure, and how they bring an arm there. The same code
// is written out in src/well-pose.ts, src/pat-pose.ts, src/rider-pose.ts and src/polite-pose.ts.
import Foundation

/// Turn and place of a joint while he stands, in his own frame: right +x, up +y, his face towards -z.
struct StandingJoint {
    let joint: Joint, rest: Rotation3, point: Triple
}

struct StandingFigure {
    let rig: Rig, away: Placement
    init(_ rig: Rig) {
        rig.root.refresh()
        self.rig = rig
        away = rig.root.world.inverse
    }
    private func measured(_ joint: Joint) -> StandingJoint {
        StandingJoint(joint: joint, rest: away.turn * joint.world.turn, point: away.point(joint.world.position))
    }
    subscript(_ name: String) -> StandingJoint? { rig[name].map(measured) }
    subscript(_ name: String, under parent: Joint?) -> StandingJoint? { rig[name, under: parent].map(measured) }
    subscript(_ name: String, under parent: StandingJoint?) -> StandingJoint? { self[name, under: parent?.joint] }
}

extension Joint {
    /// Bends it on top of what it has: roll, then pitch, then yaw, in the frame of `root`.
    func bend(pitch: Double = 0, yaw: Double = 0, roll: Double = 0, in root: Joint) {
        let above = root.world.turn.inverse * parent!.liveTurn
        turnBy(above.inverse * Rotation3(yaw: yaw) * .aroundX(pitch) * .aroundZ(roll) * above)
    }
    func blend(_ goal: Rotation3, _ weight: Double) { turn = turn.slerp(to: goal, weight) }
}

struct StandingArm {
    /// 1 right, -1 left.
    let side: Double
    let shoulder, upper, lower, hand: StandingJoint
    /// Index, middle, ring, little finger and thumb: three links and the tip.
    let digits: [[StandingJoint]]
    let upperAxis, lowerAxis: Triple, upperLength, lowerLength: Double

    init?(_ figure: StandingFigure, side: Double) {
        let name = side > 0 ? "Right" : "Left"
        guard let shoulder = figure[name + "Shoulder"], let upper = figure[name + "Arm", under: shoulder],
              let lower = figure[name + "ForeArm", under: upper], let hand = figure[name + "Hand", under: lower] else { return nil }
        var digits: [[StandingJoint]] = []
        for finger in ["Index", "Middle", "Ring", "Pinky", "Thumb"] {
            var row: [StandingJoint] = []
            for i in 1...4 {
                guard let link = figure["\(name)Hand\(finger)\(i)", under: row.last ?? hand] else { return nil }
                row.append(link)
            }
            digits.append(row)
        }
        // One body has the names of the four fingers the other way round on one hand. The index is the one beside the thumb.
        let thumb = digits[4][1].point
        if digits[0][0].point.distance(to: thumb) > digits[3][0].point.distance(to: thumb) { digits[0...3].reverse() }
        let a = lower.point - upper.point, b = hand.point - lower.point
        self.side = side
        self.shoulder = shoulder; self.upper = upper; self.lower = lower; self.hand = hand
        self.digits = digits
        upperAxis = a.unit; lowerAxis = b.unit; upperLength = a.length; lowerLength = b.length
    }
    var joints: [Joint] { [shoulder.joint, upper.joint, lower.joint, hand.joint] + digits.flatMap { $0.prefix(3).map(\.joint) } }
    /// From the wrist to the middle of the four knuckles.
    private var knuckles: Triple {
        (digits[0][0].point + digits[1][0].point + digits[2][0].point + digits[3][0].point) * 0.25 - hand.point
    }
    /// From the index to the little finger of the right hand, the other way on the left.
    private var span: Triple { ((digits[3][0].point - digits[0][0].point + digits[2][0].point - digits[1][0].point) * side).unit }

    /// An open hand. `palm` undoes the axes across the fingers, along them and out of the palm; `links` are the turns of the
    /// fingers, each link bent by one more of `curl` and the fingers `spread` apart. Without `thumb` that one stays.
    func opened(curl: [Double], spread: Double, thumb: [(curl: Double, spread: Double)] = []) -> (palm: Rotation3, links: [(joint: Joint, turn: Rotation3)]) {
        let along = knuckles.unit, normal = along.cross(span).unit, across = normal.cross(along)
        var links: [(Joint, Rotation3)] = []
        for (digit, row) in digits.enumerated() where digit < 4 || !thumb.isEmpty {
            var change = Rotation3(), parent = hand.rest
            for i in 0..<3 {
                let axis = change.turning((row[i + 1].point - row[i].point).unit)
                let (bent, wide) = digit == 4 ? thumb[i] : (curl[i], (Double(digit) - 1.5) * spread)
                change = Rotation3(from: axis, to: (along + normal * bent + across * (wide * side)).unit) * change
                let end = change * row[i].rest
                links.append((row[i].joint, (parent.inverse * end).normalized))
                parent = end
            }
        }
        return (Rotation3(right: across, up: along, back: normal * -1).inverse, links)
    }

    /// A bar that a hand closes around, in millimetres from the middle of the bar: the knuckles, how far in front of it each
    /// finger begins, how much further its last links go around, and the thumb against them.
    struct Bar { var y: Double, z: Double, pad: [Double], wrap: [Double], thumb: [Double] }
    struct Hold {
        /// Wrist from the middle of the bar, which lies along x with the fingers over it.
        let wrist: Triple
        /// From the hanging hand to the closed one.
        let change: Rotation3
        /// Turns of the links: almost open around the bar, and closed on it.
        let links: [(joint: Joint, open: Rotation3, closed: Rotation3)]
    }

    /// The two hands of the figure are not mirror images. Every link is solved with its own axis and length.
    func hold(_ bar: Bar) -> Hold {
        let back = knuckles * -1, up = back.cross(span).unit
        let change = .aroundX(-0.32) * Rotation3(right: span, up: up, back: span.cross(up)).inverse
        let wrist = change.turning(knuckles) * -1 + Triple(0, bar.y, bar.z) * 0.001, grip = change * hand.rest
        var links: [(Joint, Rotation3, Rotation3)] = []
        for (column, row) in digits.enumerated() {
            var parent = grip, swing = change, origin = change.turning(row[0].point - hand.point) + wrist
            let isThumb = column == 4, x = origin.x * 1000
            let goals = isThumb
                ? [Triple(-side * 28, 22, bar.thumb[0]), Triple(-side * 42, -10, bar.thumb[1]), Triple(-side * 49, bar.thumb[3], bar.thumb[2])]
                : [Triple(x, 6, -bar.pad[column]), Triple(x, -22 - bar.wrap[column], 11 - bar.pad[column]), Triple(x, -30 - bar.wrap[column], 7)]
            for i in 0..<3 {
                let axis = swing.turning(row[i + 1].point - row[i].point), way = (goals[i] * 0.001 - origin).unit
                origin += way * axis.length
                swing = (Rotation3(from: axis.unit, to: way) * swing).normalized
                let end = swing * row[i].rest, before = parent.inverse
                links.append((row[i].joint, before * .aroundX(isThumb ? [-0.52, -0.22, -0.12][i] : [0.36, 0.56, 0.61][i]) * end, before * end))
                parent = end
            }
        }
        return Hold(wrist: wrist, change: change, links: links)
    }

    /// How the turn of the palm is shared: the upper arm takes `upper` of it and the forearm goes `lower` of the way, so that the
    /// narrow wrist does not twist. `haste` lets the upper arm lead while the weight grows.
    struct Shares { let upper, lower, haste: Double }

    /// Brings the wrist to `end`, or as near as the arm can, with the elbow towards `pole`. `grip` turns the hand from where it
    /// hangs. All in the frame of `root`, which was refreshed.
    func place(_ end: Triple, grip: Rotation3, pole: Triple, slack: (short: Double, long: Double), _ shares: Shares, _ weight: Double, in root: Joint) {
        let away = root.world.inverse, start = away.point(upper.joint.livePosition), way = end - start, axis = way.unit
        let distance = clamp(way.length, abs(upperLength - lowerLength) + slack.short, upperLength + lowerLength - slack.long)
        let elbow = bentJoint(start, along: axis, distance, upperLength, lowerLength, pole: pole)
        let a = (elbow - start).unit, b = (start + axis * distance - elbow).unit
        let raised = Rotation3(from: upperAxis, to: a)
        let swing = Rotation3(from: raised.turning(lowerAxis), to: b) * raised, rolled = Rotation3(from: grip.turning(lowerAxis), to: b) * grip
        let rest = rolled * swing.inverse, half = atan2(Triple(rest.x, rest.y, rest.z).dot(b), rest.w), twist = atan2(sin(2 * half), cos(2 * half))
        let goalA = Rotation3(axis: a, twist * shares.upper) * raised * upper.rest
        let goalB = swing.slerp(to: rolled, shares.lower) * lower.rest, goalC = grip * hand.rest
        let above = away.turn * shoulder.joint.liveTurn
        upper.joint.blend(above.inverse * goalA, weight * (1 + shares.haste * (1 - weight)))
        lower.joint.blend(goalA.inverse * goalB, weight)
        hand.joint.blend(goalB.inverse * goalC, weight)
    }
}
