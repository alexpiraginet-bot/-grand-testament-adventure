// The wide sleeves of the main figure: rings of joints `cloth_sleeve_L_CC_R` around his arms (manga.py of the character workshop).
// A sleeve hangs from its arm. Each ring keeps its girth and lies on top of the arm; the rest falls the way a weight on a short
// thread would, which swings late and gives in to the air. An arm that is let down stands in a round sleeve, a level one carries a
// deep fold, and from a forearm that points up the cuff slides to the elbow. No grid of cloth: ten threads and a table.
import Foundation

final class SleeveCloth {
    private struct Knot { let joint: Joint, parent: Joint, angle: Double, fix: Rotation3, step: Triple }
    private struct Ring {
        let arm: Int, along: Double, girth: Double, lies: Double, thread: Double
        /// How far it may hang flat, and how far it slides down a raised forearm.
        let slack: Double, slides: Double
        let knots: [Knot]
        /// Side and height of the cloth over the arm in even steps of its length, from the top to the bottom: round, and hanging from a level arm.
        let round: [SIMD2<Double>], flat: [SIMD2<Double>]
    }
    private struct Arm {
        let shoulder, elbow, wrist: Joint, side: Double, long: Double
        /// Up from the arm, against the axes of the upper arm, and the arm itself in the bind pose.
        let top: Triple, way: Triple
        /// The mantle lies over this arm: which way is out through it, in the axes of the chest.
        let mantle: Triple?
    }
    private struct Line { var s = Triple(), e = Triple(), w = Triple(), a = Triple(), b = Triple(), top = Triple() }
    private struct Bob { var at = Triple(), before = Triple() }

    private static let steps = 48, bend = 0.06
    private let arms: [Arm], rings: [Ring], chest: Joint?
    private var lines: [Line], oldLines: [Line], bobs: [Bob]

    init?(_ rig: Rig, bind: Rig) {
        var arms: [Arm] = [], rings: [Ring] = [], lines: [Line] = []
        let isUnder = bind.joints.contains { $0.name.hasPrefix("cloth_mantle") }
        chest = rig["Spine2"]
        for (letter, name, side) in [("L", "Left", 1.0), ("R", "Right", -1.0)] {
            guard let s = rig[name + "Arm"], let e = rig[name + "ForeArm"], let w = rig[name + "Hand"],
                  let s0 = bind[name + "Arm"]?.world, let e0 = bind[name + "ForeArm"]?.world, let w0 = bind[name + "Hand"]?.world,
                  bind["cloth_sleeve_\(letter)_00_1"] != nil else { return nil }
            let way = (e0.position - s0.position).unit, top = (Triple.up - way * way.y).unit
            let arm = Arm(shoulder: s, elbow: e, wrist: w, side: side, long: (e0.position - s0.position).length, top: s0.turn.inverse.turning(top), way: s0.turn.inverse.turning(way),
                          mantle: isUnder && side > 0 ? bind["Spine2"]?.world.turn.inverse.turning(Triple(0.45, 0, -0.9).unit) : nil)
            let still = Line(s: s0.position, e: e0.position, w: w0.position, a: way, b: (w0.position - e0.position).unit, top: top)
            var r = 1
            while bind[String(format: "cloth_sleeve_%@_00_%d", letter, r)] != nil {
                var own: [(Joint, Placement)] = []
                while let j = rig[String(format: "cloth_sleeve_%@_%02d_%d", letter, own.count, r)], let b = bind[j.name] { own.append((j, b.world)) }
                let c = own.reduce(Triple()) { $0 + $1.1.position } * (1 / Double(own.count)), before = (c - still.s).dot(way), beyond = (c - still.e).dot(still.b)
                let along = beyond > 0 ? arm.long + beyond : min(before, arm.long), (p, d) = Self.axis(still, arm.long, along)
                let girth = own.reduce(0) { $0 + $1.1.position.distance(to: c) } / Double(own.count), lies = max(0.02, girth - (c - p).length)
                let bare = Ring(arm: arms.count, along: along, girth: girth, lies: lies, thread: 0.10 + 0.05 * along, slack: smoothstep(along, 0.02, 0.24), slides: smoothstep(along, 0.30, 0.47),
                                knots: [], round: Self.round(girth), flat: Self.flat(girth, lies))
                var knots: [Knot] = []
                for (k, (j, b)) in own.enumerated() {
                    let angle = Double(k) / Double(own.count) * 2 * .pi, f = Self.place(bare, still, arm, p, d, -Triple.up, angle), turn = Self.frame(d, f.out)
                    knots.append(Knot(joint: j, parent: j.parent!, angle: angle, fix: (turn.inverse * b.turn).normalized, step: turn.inverse.turning(b.position - f.at)))
                }
                rings.append(Ring(arm: bare.arm, along: along, girth: girth, lies: lies, thread: bare.thread, slack: bare.slack, slides: bare.slides, knots: knots, round: bare.round, flat: bare.flat))
                r += 1
            }
            arms.append(arm); lines.append(still)
        }
        guard !rings.isEmpty else { return nil }
        (self.arms, self.rings, self.lines, oldLines) = (arms, rings, lines, lines)
        bobs = Array(repeating: Bob(), count: rings.count)
    }

    // MARK: shape

    private static func round(_ r: Double) -> [SIMD2<Double>] { (0...steps).map { let a = Double($0) / Double(steps) * .pi; return SIMD2(r * sin(a), r * cos(a)) } }

    /// Over the arm like a cloth over a pole, then down on both sides to a fold as thick as two fingers. As long as the round one.
    private static func flat(_ r: Double, _ pole: Double) -> [SIMD2<Double>] {
        let foot = 0.55 * pole, fall = max(0.01, .pi * r - .pi / 2 * (pole + foot)), half = 24
        var line: [SIMD2<Double>] = (0...half).map { let a = Double($0) / Double(half) * .pi / 2; return SIMD2(pole * sin(a), pole * cos(a)) }
        for k in 1...half { let t = Double(k) / Double(half); line.append(SIMD2(mix(pole, foot, t) + 0.10 * r * sin(.pi * t), -fall * t)) }
        for k in 1...half { let a = Double(k) / Double(half) * .pi / 2; line.append(SIMD2(foot * cos(a), -fall - foot * sin(a))) }
        var far = [0.0]
        for k in 1..<line.count { let d = line[k] - line[k - 1]; far.append(far[k - 1] + (d.x * d.x + d.y * d.y).squareRoot()) }
        var k = 1
        return (0...steps).map { i in
            let at = far.last! * Double(i) / Double(steps)
            while k < line.count - 1, far[k] < at { k += 1 }
            let t = (at - far[k - 1]) / max(1e-9, far[k] - far[k - 1])
            return line[k - 1] + (line[k] - line[k - 1]) * t
        }
    }

    /// The middle of the arm, rounded at the elbow, and its direction.
    private static func axis(_ l: Line, _ long: Double, _ s: Double) -> (at: Triple, way: Triple) {
        let k = s - long
        if k <= -bend { return (l.e + l.a * k, l.a) }
        if k >= bend { return (l.e + l.b * k, l.b) }
        let t = (k + bend) / (2 * bend)
        return (l.e - l.a * (bend * (1 - t) * (1 - t)) + l.b * (bend * t * t), (l.a * (1 - t) + l.b * t).unit)
    }

    private static func frame(_ way: Triple, _ out: Triple) -> Rotation3 {
        let up = -way, right = up.cross(out).unit
        return Rotation3(right: right, up: up, back: right.cross(up))
    }

    /// Where the cloth with this angle on the ring lies, and which way is out, when its weight pulls along `hang`.
    @inline(__always)
    private static func place(_ r: Ring, _ l: Line, _ arm: Arm, _ p: Triple, _ d: Triple, _ hang: Triple, _ angle: Double) -> (at: Triple, out: Triple) {
        let g = Self.ground(r, l, arm, d, hang)
        return Self.on(r, g, p, angle)
    }
    private struct Ground { var top = Triple(), side = Triple(), turn = 0.0, flat = 0.0, sag = 0.0 }

    private static func ground(_ r: Ring, _ l: Line, _ arm: Arm, _ d: Triple, _ hang: Triple) -> Ground {
        // The cloth goes with the twist of the upper arm, where it is sewn, and round the elbow without a twist of its own.
        let e = Rotation3(from: l.a, to: d).turning(l.top), across = hang - d * hang.dot(d), sine = across.length
        let top = sine > 1e-4 ? across * (-1 / sine) : e, side = d.cross(top) * arm.side
        return Ground(top: top, side: side, turn: atan2(e.dot(side), e.dot(top)), flat: r.slack * smoothstep(sine, 0.45, 0.95), sag: (r.girth - r.lies) * smoothstep(sine, 0.02, 0.38))
    }

    @inline(__always)
    private static func on(_ r: Ring, _ g: Ground, _ p: Triple, _ angle: Double) -> (at: Triple, out: Triple) {
        var a = (angle + g.turn) / (2 * .pi)
        a -= a.rounded()
        let sign = a < 0 ? -1.0 : 1.0, x = min(abs(a) * 2, 1) * Double(steps), i = min(steps - 1, Int(x)), t = x - Double(i)
        // Round and flat are equally long: between them it stays the same cloth.
        let u0 = r.round[i], u1 = r.round[i + 1], f0 = r.flat[i], f1 = r.flat[i + 1], q0 = u0 + (f0 - u0) * g.flat, q1 = u1 + (f1 - u1) * g.flat
        let q = q0 + (q1 - q0) * t, w = q1 - q0, down = g.sag * (1 - g.flat)
        // Both lie on the arm at the top.
        return (p + g.top * (q.y - down) + g.side * (sign * q.x), g.top * w.x - g.side * (sign * w.y))
    }

    // MARK: movement

    /// Reads where the arms are. True when they jumped.
    func look() -> Bool {
        var jumped = false
        for i in arms.indices {
            let a = arms[i], turn = a.shoulder.world.turn
            var l = Line(s: a.shoulder.world.position, e: a.elbow.world.position, w: a.wrist.world.position)
            l.a = (l.e - l.s).unit; l.b = (l.w - l.e).unit
            let way = turn.turning(a.way)
            l.top = Rotation3(from: way, to: l.a).turning(turn.turning(a.top))
            lines[i] = l
            if l.s.distance(to: oldLines[i].s) > 0.9 { jumped = true }
        }
        return jumped
    }

    /// The lines of this frame become those of the last one.
    func keep() { oldLines = lines }

    func settle() {
        oldLines = lines
        for i in rings.indices {
            let p = Self.axis(lines[rings[i].arm], arms[rings[i].arm].long, rings[i].along).at
            bobs[i].at = p - Triple.up * rings[i].thread; bobs[i].before = bobs[i].at
        }
    }

    /// What he did more suddenly than cloth may feel, it does with him.
    func carry(_ push: Triple, _ turn: Rotation3, around c: Triple, _ g: Triple, _ h: Double) {
        for i in bobs.indices {
            let v = (bobs[i].at - bobs[i].before) * (1 / h) + push
            bobs[i].at = c + turn.turning(bobs[i].at - c)
            bobs[i].before = bobs[i].at - (g + turn.turning(v - g)) * h
        }
    }

    func advance(_ from: Double, _ to: Double, _ wind: Triple, _ late: Triple, _ h: Double) {
        for i in rings.indices {
            let r = rings[i], long = arms[r.arm].long, o = oldLines[r.arm], n = lines[r.arm]
            func at(_ t: Double) -> Triple { Self.axis(o, long, r.along).at.mixed(with: Self.axis(n, long, r.along).at, t) }
            let a = at(to), carried = (a - at(from)) * (1 / h), p = bobs[i].at, v = (p - bobs[i].before) * (1 / h)
            // Linen is light and rough: the air slows it, and so does its own rubbing on the arm.
            var pull = (wind - v - late) * 1.5 + (carried - v) * 3.5
            pull.y -= 9.81
            var step = v * h + pull * (h * h)
            let far = step.length, most = 9 * h
            if far > most { step = step * (most / far) }
            bobs[i].before = p
            let q = p + step - a
            bobs[i].at = a + q * (r.thread / max(1e-6, q.length))
        }
    }

    func write() {
        for i in rings.indices {
            let r = rings[i], arm = arms[r.arm], l = lines[r.arm], old = Self.axis(oldLines[r.arm], arm.long, r.along).at
            let hang = (bobs[i].at - old).unit, up = smoothstep(-hang.dot(l.b), 0.15, 0.85)
            let (p, d) = Self.axis(l, arm.long, r.along - 0.105 * r.slides * up), g = Self.ground(r, l, arm, d, hang)
            // Under the mantle it is pressed flat against the arm, and freer towards the cuff.
            var press = Triple(), room = 0.0
            if let m = arm.mantle, let c = chest { let n = c.world.turn.turning(m), flat = n - d * n.dot(d); press = flat.length > 0.2 ? flat.unit : Triple(); room = r.lies + 0.004 + 0.030 * smoothstep(r.along, 0.26, 0.47) }
            for k in r.knots {
                var f = Self.on(r, g, p, k.angle)
                let over = (f.at - p).dot(press) - room
                if over > 0 { f.at -= press * over }
                let turn = Self.frame(d, f.out), parent = k.parent.world, back = parent.turn.inverse
                k.joint.position = back.turning(f.at + turn.turning(k.step) - parent.position) * (1 / parent.scale)
                k.joint.turn = (back * turn * k.fix).normalized
                k.joint.refreshAlone()
            }
        }
    }
}
