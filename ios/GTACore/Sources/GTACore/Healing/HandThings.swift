// What the sick have with them: a staff, a crutch, a mat. While they need it, it is in their hands; afterwards the staff lies on
// the ground and the mat is rolled up under an arm. All of it is drawn by the painter of cords.
import Foundation

enum HandThings {
    private static let wood = colorBytes(0x8a6a45), knob = colorBytes(0x7a5a38), worn = colorBytes(0x6f5233)

    /// A forked branch from the armpit to the ground, with a wrapped rest on top.
    static func crutch(of p: StagedPerson, _ ground: StageGround) -> [CordSegment] {
        guard p.isVisible, p.actor.level >= 0 else { return [] }
        let arm = p.actor.part(24, up: -0.035, ahead: 0), hand = p.actor.part(27, up: 0, ahead: 0)
        let f = Vec2(sin(p.heading), -cos(p.heading)), r = Vec2(cos(p.heading), sin(p.heading))
        let top = Point3(x: arm.x + r.x * 0.035, y: arm.y - 0.035, z: arm.z + r.z * 0.035)
        let foot = Point3(x: top.x + r.x * 0.12 + f.x * 0.05, y: ground.floor(top.x, top.z), z: top.z + r.z * 0.12 + f.z * 0.05)
        return crutch(top, foot, along: f, hand: hand.y)
    }
    private static func crutch(_ top: Point3, _ foot: Point3, along f: Vec2, hand: Double) -> [CordSegment] {
        let up = top - foot, fork = foot + up * 0.62
        func side(_ k: Double) -> Point3 { Point3(x: top.x + f.x * k, y: top.y, z: top.z + f.z * k) }
        let grip = clamp((hand - foot.y) / max(0.1, up.y), 0.5, 0.72)
        return [CordSegment(foot, fork, 0.017, color: wood), CordSegment(fork, side(0.075), 0.013, color: wood), CordSegment(fork, side(-0.075), 0.013, color: wood),
                CordSegment(side(0.1), side(-0.1), 0.023, color: colorBytes(0xb9a583)),
                CordSegment(foot + up * grip + Point3(x: f.x * 0.05, y: 0, z: f.z * 0.05), foot + up * grip + Point3(x: f.x * -0.05, y: 0, z: f.z * -0.05), 0.016, color: worn)]
    }

    /// It leaves the hand, tips over and stays on the ground beside him. `clock` is the time of the game.
    static func dropped(from p: StagedPerson, isCrutch: Bool, _ ground: StageGround, away: Vec2, since start: Double, _ clock: @escaping () -> Double) -> () -> [CordSegment] {
        let grip = p.actor.level >= 0 ? p.actor.part(isCrutch ? 24 : 27, up: 0, ahead: 0) : Point3(p.pos, y: p.y + 0.9)
        let foot = Point3(x: grip.x, y: ground.floor(grip.x, grip.z), z: grip.z), length = isCrutch ? max(1.05, grip.y - foot.y) : 1.42
        // It falls away from him, to where the ground bears it.
        let d = max(0.01, hypot(away.x, away.z)), way = Vec2(away.x / d, away.z / d)
        let end = Vec2(foot.x + way.x * length, foot.z + way.z * length), low = Point3(end, y: ground.floor(end.x, end.z) + 0.02)
        return {
            let t = clamp((clock() - start) / 0.72), bounce = t < 1 ? 0 : max(0, 0.05 * sin((clock() - start - 0.72) * 14) * exp(-7 * (clock() - start - 0.72)))
            // Falls faster and faster.
            let a = (t * t) * (.pi / 2 - 0.05) + 0.05, flat = low - Point3(x: foot.x, y: foot.y + 0.02, z: foot.z), run = hypot(flat.x, flat.z)
            let lean = Point3(x: flat.x / run * sin(a) * length, y: cos(a) * length + flat.y * sin(a) + bounce, z: flat.z / run * sin(a) * length)
            let base = Point3(x: foot.x, y: foot.y + 0.018, z: foot.z), top = base + lean
            return isCrutch ? crutch(top, base, along: Vec2(-way.z, way.x), hand: base.y + lean.y * 0.6)
                : [CordSegment(base, top, 0.015, color: wood), CordSegment(top, top + lean * 0.03, 0.021, color: knob)]
        }
    }

    /// A mat rolled up: under his left arm while he walks, or on the ground.
    static func roll(under p: StagedPerson) -> [CordSegment] {
        guard p.isVisible, p.actor.level >= 0 else { return [] }
        let elbow = p.actor.part(13, up: 0, ahead: 0), hand = p.actor.part(14, up: 0, ahead: 0), r = Vec2(cos(p.heading), sin(p.heading)), f = Vec2(sin(p.heading), -cos(p.heading))
        // Between the arm and the ribs, a little lower in front.
        let c = Point3(x: elbow.x * 0.6 + hand.x * 0.4 + r.x * 0.05, y: elbow.y * 0.75 + hand.y * 0.25 - 0.035, z: elbow.z * 0.6 + hand.z * 0.4 + r.z * 0.05)
        return roll(at: c, along: Point3(x: f.x, y: -0.16, z: f.z), length: 0.76)
    }
    static func roll(at c: Point3, along way: Point3, length: Double) -> [CordSegment] {
        let l = max(0.01, way.size), d = way * (1 / l), side = Point3(x: -d.z, y: 0, z: d.x), up = Point3(x: 0, y: 1, z: 0)
        let tones: [UInt32] = [0xc2a468, 0xb39457, 0xcbb077, 0xa98a50, 0xbd9f63]
        var out: [CordSegment] = []
        for (n, r) in [(1, 0.0), (6, 0.031), (12, 0.061)] {
            for i in 0..<n {
                let a = Double(i) / Double(n) * 2 * .pi, o = side * (cos(a) * r) + up * (sin(a) * r), end = length / 2 - 0.012 * abs(sin(Double(i) * 2.7))
                out.append(CordSegment(c + o + d * -end, c + o + d * end, 0.0165, color: colorBytes(tones[(i * 3 + n) % 5])))
            }
        }
        // Tied in two places.
        for v in [-0.27, 0.27] {
            let k = 10
            for i in 0..<k {
                func p(_ j: Int) -> Point3 { let a = Double(j) / Double(k) * 2 * .pi; return c + d * (v * length) + side * (cos(a) * 0.08) + up * (sin(a) * 0.08) }
                out.append(CordSegment(p(i), p(i + 1), 0.0065, color: colorBytes(0x7c6238)))
            }
        }
        return out
    }
}
