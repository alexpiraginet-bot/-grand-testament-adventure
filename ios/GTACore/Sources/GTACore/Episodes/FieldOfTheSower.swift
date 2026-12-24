// The field of mc-semeador between the last houses and the beach, with its four soils: a trodden way, stones under a hand of earth,
// thorns, and deep earth in furrows. It lies there for everybody. After the mission the seed comes up, on each soil in its own way.
import Foundation

/// The four soils of Mark 4:4-8, in the order in which they are told.
enum Soil: String, CaseIterable {
    case path = "caminho", stones = "pedras", thorns = "espinhos", good = "boa"
    var at: Vec2 {
        switch self {
        case .path: return Vec2(39, 312.5)
        case .stones: return Vec2(45.2, 307.6)
        case .thorns: return Vec2(53.4, 309.6)
        case .good: return Vec2(48.6, 316.2)
        }
    }
    /// Half as wide and half as long, from west to east and from north to south.
    var half: Vec2 {
        switch self {
        case .path: return Vec2(0.95, 8.5)
        case .stones: return Vec2(3.4, 2.7)
        case .thorns: return Vec2(2.9, 3.0)
        case .good: return Vec2(6.2, 3.1)
        }
    }
    func holds(_ p: Vec2, _ more: Double = 0.4) -> Bool {
        let x = abs(p.x - at.x) / (half.x + more), z = abs(p.z - at.z) / (half.z + more)
        return self == .path || self == .good ? x < 1 && z < 1 : x * x + z * z < 1
    }
    /// Which soil is under his feet.
    static func under(_ p: Vec2) -> Soil? { allCases.first { $0.holds(p, 0) } ?? allCases.first { $0.holds(p) } }

    /// The furrows run from west to east.
    static let furrow = 0.62, furrows = 10
    static func furrow(_ i: Int) -> Double { good.at.z - good.half.z + 0.3 + furrow * Double(i) }
}

extension Furnisher {
    private static let earth: [UInt32] = [0xffc894, 0xf2b680, 0xffd6a6, 0xe4a874]
    mutating func fieldOfTheSower() {
        var dice = SeededRandom(40_304)
        func round(_ s: Soil, _ k: Double) -> Vec2 {
            let a = dice.next() * 2 * .pi, r = k * dice.next().squareRoot()
            return Vec2(s.at.x + cos(a) * r * s.half.x, s.at.z + sin(a) * r * s.half.z)
        }
        for s in Soil.allCases { plot.take(Footprint(x: s.at.x, z: s.at.z, hx: s.half.x, hz: s.half.z, rot: 0)) }

        // Deep earth, dark and broken by the plough: ridges of clods, half under the ground.
        let good = Soil.good
        for x in [-3.6, 0, 3.6] { shade(Vec2(good.at.x + x, good.at.z), 0, good.half.x * 1.5, good.half.z * 2.9) }
        for i in 0..<Soil.furrows {
            var x = good.at.x - good.half.x + dice.next() * 0.3
            let z = Soil.furrow(i), bend = dice.next() * 6
            while x < good.at.x + good.half.x {
                let s = 0.1 + 0.09 * dice.next(), p = Vec2(x, z + 0.05 * sin(x * 0.9 + bend) + (dice.next() - 0.5) * 0.12)
                let size = Float3(Float(s * 1.25), Float(s * 0.72), Float(s))
                rest("Feira / rocha \(1 + Int(dice.next() * 3.99))", p, dice.next() * 6.28, size, tone: Self.earth[Int(dice.next() * 3.99)], lift: -s * 0.1, far: 90)
                x += s * (0.95 + 0.7 * dice.next())
            }
        }
        for _ in 0..<150 {
            let p = Vec2(good.at.x + (dice.next() * 2 - 1) * good.half.x, good.at.z + (dice.next() * 2 - 1) * good.half.z), s = Float(0.022 + 0.045 * dice.next())
            rest("Feira / rocha \(1 + Int(dice.next() * 3.99))", p, dice.next() * 6.28, Float3(s, s, s), tone: Self.earth[Int(dice.next() * 3.99)], lift: 0.005, far: 26)
        }

        // Flat rock close under the ground, broken stones, and what came up last year and dried.
        let stones = Soil.stones
        for (i, k) in [(-1.5, 0.3, 0.3), (1.3, -0.8, 2.6), (0.3, 1.5, 1.4)].enumerated() {
            let p = Vec2(stones.at.x + k.0, stones.at.z + k.1)
            rest("Feira / afloramento \(1 + i % 2)", p, k.2, Float3(0.52, 0.2, 0.62), tone: 0xe0d2bd, lift: -0.02, far: 110)
        }
        for i in 0..<58 {
            let p = round(stones, 1.12), s = Float(i % 7 == 0 ? 0.2 + 0.1 * dice.next() : 0.05 + 0.1 * dice.next())
            rest("Feira / rocha \(1 + i % 4)", p, dice.next() * 6.28, Float3(s * 1.2, s, s), tone: [0xf2e6d4, 0xd9cfc0, 0xe8dcc8][i % 3], far: s > 0.18 ? 90 : 42)
        }
        for _ in 0..<16 { rest("Lascas de basalto", round(stones, 1), dice.next() * 6.28, Float3(1, 1, 1), tone: 0xf0e6d6, lift: 0.012, far: 40) }
        for _ in 0..<20 { let s = Float(0.34 + 0.3 * dice.next()); rest("grass-lane", round(stones, 1), dice.next() * 6.28, Float3(s, s, s), tone: 0xffd27a, far: 45) }

        // Thorns: bushes that nobody pulled out, with dry thistles between them.
        let thorns = Soil.thorns
        for i in 0..<15 {
            let p = i == 0 ? thorns.at : round(thorns, 1), s = Float(0.36 + 0.34 * dice.next())
            shade(p, 0, Double(s) * 1.9, Double(s) * 1.8)
            rest(i % 3 == 0 ? "bush-detail" : "bush-lane", p, dice.next() * 6.28, Float3(s, s * 1.05, s), tone: [0xffffff, 0xfff2c4, 0xffe6a8][i % 3], lift: Double(s) * 0.3, far: 140)
        }
        for i in 0..<64 { let s = Float(0.9 + 0.9 * dice.next()); rest("grass-lane", round(thorns, 1.15), dice.next() * 6.28, Float3(s * 0.8, s, s * 0.8), tone: i % 3 == 0 ? 0xffc860 : 0xffe08c, lift: 0.04, far: 60) }

        // The way of everybody through the field: trodden bare between the weeds of its two sides, with what feet have pushed out of it.
        let path = Soil.path
        for i in 0..<170 {
            let side = i % 2 == 0 ? 1.0 : -1.0, z = path.at.z + (dice.next() * 2 - 1) * path.half.z, out = dice.next()
            let p = Vec2(path.at.x + 0.12 * sin(z * 0.8) + side * (path.half.x - 0.05 + 1.25 * out * out), z), s = Float(0.34 + 0.5 * dice.next())
            rest("grass-lane", p, dice.next() * 6.28, Float3(s, s, s), tone: [0xffffff, 0xffe6a0, 0xffd27a][i % 3], lift: 0.02, far: 60)
        }
        for i in 0..<22 {
            let side = i % 2 == 0 ? 1.0 : -1.0, z = path.at.z + (dice.next() * 2 - 1) * path.half.z
            let p = Vec2(path.at.x + side * (path.half.x + 0.7 * dice.next()), z), s = Float(0.04 + 0.08 * dice.next() * dice.next())
            rest("Feira / rocha \(1 + i % 4)", p, dice.next() * 6.28, Float3(s * 1.2, s, s), tone: 0xe8dcc8, far: 40)
        }
        for _ in 0..<5 { rest("Palha e folhas secas", round(path, 0.9), dice.next() * 6.28, Float3(0.9, 1, 0.9), tone: 0xffffff, lift: 0.012, far: 36) }
    }
    private mutating func rest(_ shape: String, _ p: Vec2, _ yaw: Double, _ size: Float3, tone: UInt32, lift: Double = 0, far: Double) {
        dressing.lay(shape, at: Point3(p, y: terrain.heightAt(p) + lift), plot.slope(p, 0.4) * Rotation3(yaw: yaw), size: size, tone: tone, far: far)
    }
}

/// What came up some days later: green in the furrows, yellow and bent on the rock, thin between the thorns, and nothing on the way.
enum Sprouts {
    static func cords(_ floor: (Double, Double) -> Double) -> [CordSegment] {
        var out: [CordSegment] = [], dice = SeededRandom(40_820)
        let green = [0x7c9a3c, 0x8fae4a, 0x6d8c35].map(colorBytes), dry = [0xc9a24c, 0xb58d3e].map(colorBytes), pale = colorBytes(0xa9b36a)
        func blade(_ p: Vec2, _ high: Double, _ lean: Double, _ thick: Double, _ color: UInt32) {
            let a = dice.next() * 2 * .pi, y = floor(p.x, p.z), knee = Point3(x: p.x + sin(a) * lean * 0.3, y: y + high * 0.62, z: p.z - cos(a) * lean * 0.3)
            out.append(CordSegment(Point3(x: p.x, y: y - 0.01, z: p.z), knee, thick, color: color))
            out.append(CordSegment(knee, Point3(x: p.x + sin(a) * lean, y: y + high, z: p.z - cos(a) * lean), thick * 0.62, color: color))
        }
        let good = Soil.good
        for i in 0..<Soil.furrows {
            var x = good.at.x - good.half.x + 0.2
            while x < good.at.x + good.half.x - 0.2 {
                x += 0.2 + 0.1 * dice.next()
                // The corner of his own handful, in the west, stands thickest.
                let own = x < good.at.x - good.half.x + 2.6, p = Vec2(x, Soil.furrow(i) + 0.24 + (dice.next() - 0.5) * 0.1)
                for _ in 0..<(own ? 4 : 2) { blade(Vec2(p.x + (dice.next() - 0.5) * 0.05, p.z + (dice.next() - 0.5) * 0.05), (own ? 0.2 : 0.14) * (0.8 + 0.4 * dice.next()), 0.05, 0.0052, green[Int(dice.next() * 2.99)]) }
            }
        }
        for (s, n, high, lean, colors) in [(Soil.stones, 60, 0.13, 0.11, dry), (.thorns, 34, 0.24, 0.05, [pale])] {
            for _ in 0..<n {
                let a = dice.next() * 2 * .pi, r = dice.next().squareRoot()
                for _ in 0..<2 { blade(Vec2(s.at.x + cos(a) * r * s.half.x + (dice.next() - 0.5) * 0.05, s.at.z + sin(a) * r * s.half.z), high * (0.6 + 0.5 * dice.next()), lean, 0.0042, colors[Int(dice.next() * Double(colors.count) * 0.99)]) }
            }
        }
        return out
    }
}

/// Seed in the air, and for a while where it fell.
struct ThrownSeed {
    private struct Grain { var at, way: Point3; var age = 0.0, isDown = false }
    private var grains: [Grain] = []
    var isEmpty: Bool { grains.isEmpty }
    /// How many lie on the ground.
    var fallen: Int { grains.filter(\.isDown).count }

    /// From an open hand that swings by, into the direction of `heading`.
    mutating func cast(from p: Point3, heading: Double, count: Int = 12, _ dice: inout SeededRandom) {
        for _ in 0..<count {
            let a = heading + (dice.next() - 0.5) * 0.9, v = 1.5 + 1.5 * dice.next()
            grains.append(Grain(at: Point3(x: p.x + (dice.next() - 0.5) * 0.06, y: p.y, z: p.z + (dice.next() - 0.5) * 0.06), way: Point3(x: sin(a) * v, y: 0.5 + 0.9 * dice.next(), z: -cos(a) * v)))
        }
        if grains.count > 160 { grains.removeFirst(grains.count - 160) }
    }
    mutating func update(_ dt: Double, _ floor: (Double, Double) -> Double) {
        for i in grains.indices {
            grains[i].age += dt
            if grains[i].isDown { continue }
            grains[i].way.y -= 9.8 * dt
            let v = grains[i].way
            grains[i].at = grains[i].at + v * dt
            let y = floor(grains[i].at.x, grains[i].at.z) + 0.006
            if grains[i].at.y <= y { grains[i].at.y = y; grains[i].isDown = true }
        }
        grains.removeAll { $0.age > 9 }
    }
    private static let tones = [0xd9b45c, 0xc99f48, 0xe6c678].map(colorBytes)
    var cords: [CordSegment] {
        grains.enumerated().map { i, g in
            let l = max(0.01, g.way.size), d = g.isDown ? Point3(x: 0.006, y: 0, z: 0.004) : g.way * (0.008 / l)
            return CordSegment(g.at - d, g.at + d, 0.0034, color: Self.tones[i % 3])
        }
    }
}

/// Sparrows that come down to the way as soon as something lies there, and fly up when somebody comes near.
final class Sparrows {
    private struct Bird { var at: Point3; var heading, wait, peck: Double; var from: Point3, to: Point3; var way = 1.0, isAway = true; var flap = 0.0 }
    private var birds: [Bird] = [], dice = SeededRandom(1029)
    private let home: Vec2, half: Vec2, perch: Vec2, high: Double, floor: (Double, Double) -> Double
    /// Something lies on the ground for them.
    var isFed = false
    /// How many sit on the ground.
    var down: Int { birds.filter { !$0.isAway && $0.way >= 1 }.count }

    init(_ n: Int, over home: Vec2, half: Vec2, perch: Vec2, high: Double, _ floor: @escaping (Double, Double) -> Double) {
        (self.home, self.half, self.perch, self.high, self.floor) = (home, half, perch, high, floor)
        for i in 0..<n {
            let p = Point3(x: perch.x + 0.3 * Double(i) - 0.15 * Double(n), y: high, z: perch.z + 0.1 * sin(Double(i) * 2.4))
            birds.append(Bird(at: p, heading: 3 + sin(Double(i)), wait: 0.4 + 0.45 * Double(i), peck: Double(i) * 0.7, from: p, to: p))
        }
    }

    private func fly(_ i: Int, to p: Point3, away: Bool) {
        (birds[i].from, birds[i].to, birds[i].way, birds[i].isAway) = (birds[i].at, p, 0, away)
        birds[i].heading = heading(from: Vec2(birds[i].at.x, birds[i].at.z), to: Vec2(p.x, p.z))
    }
    func update(_ dt: Double, near people: [Vec2]) {
        for i in birds.indices {
            birds[i].wait -= dt
            birds[i].peck += dt
            if birds[i].way < 1 {
                let long = max(0.3, (birds[i].to - birds[i].from).size)
                birds[i].way = min(1, birds[i].way + dt * 6.4 / long)
                birds[i].flap += dt * 62
                let k = birds[i].way, s = k * k * (3 - 2 * k), rise = 4 * k * (1 - k) * min(1.6, long * 0.16)
                birds[i].at = birds[i].from + (birds[i].to - birds[i].from) * s
                birds[i].at.y += rise
                continue
            }
            let p = Vec2(birds[i].at.x, birds[i].at.z), scare = people.contains { distance($0, p) < 2.3 }
            if birds[i].isAway {
                guard isFed, birds[i].wait <= 0, !people.contains(where: { distance($0, home) < 3 }) else { continue }
                let q = Vec2(home.x + (dice.next() * 2 - 1) * half.x, home.z + (dice.next() * 2 - 1) * half.z)
                fly(i, to: Point3(q, y: floor(q.x, q.z)), away: false)
            } else if scare || !isFed {
                fly(i, to: Point3(x: perch.x + 0.32 * Double(i) - 1, y: high, z: perch.z + 0.1 * sin(Double(i) * 2.4)), away: true)
                birds[i].wait = 5 + 3 * dice.next()
            } else if birds[i].wait <= 0 {
                // A hop, and a look somewhere else.
                birds[i].wait = 0.5 + 1.6 * dice.next()
                birds[i].heading += (dice.next() - 0.5) * 2.2
                let d = 0.06 + 0.12 * dice.next(), q = Vec2(p.x + sin(birds[i].heading) * d, p.z - cos(birds[i].heading) * d)
                if abs(q.x - home.x) < half.x, abs(q.z - home.z) < half.z { birds[i].at = Point3(q, y: floor(q.x, q.z)) }
            }
        }
    }

    private static let back = colorBytes(0x8c6a48), wing = colorBytes(0x5e4632), belly = colorBytes(0xc8b89c), crown = colorBytes(0x76604c), beak = colorBytes(0x3a3028)
    var cords: [CordSegment] {
        var out: [CordSegment] = []
        for b in birds {
            let f = Vec2(sin(b.heading), -cos(b.heading)), isFlying = b.way < 1
            // Down to the seed and up again, twice in a row.
            let t = b.peck.truncatingRemainder(dividingBy: 2.3), dip = isFlying || b.isAway || t > 0.9 ? 0 : max(0, sin(t / 0.9 * 4 * .pi)) * 0.9, stand = isFlying ? 0.0 : 0.032
            func p(_ ahead: Double, _ up: Double, _ aside: Double = 0) -> Point3 {
                let a = ahead * cos(dip) + (up - 0.02) * sin(dip), u = (up - 0.02) * cos(dip) - ahead * sin(dip) + 0.02
                return Point3(x: b.at.x + f.x * a - f.z * aside, y: b.at.y + stand + u, z: b.at.z + f.z * a + f.x * aside)
            }
            out.append(CordSegment(p(-0.03, 0.022), p(0.024, 0.036), 0.0235, color: Self.back))
            out.append(CordSegment(p(-0.012, 0.012), p(0.026, 0.024), 0.0205, color: Self.belly))
            out.append(CordSegment(p(0.044, 0.062), p(0.05, 0.063), 0.0155, color: Self.crown))
            out.append(CordSegment(p(0.062, 0.06), p(0.073, 0.057), 0.0035, color: Self.beak))
            out.append(CordSegment(p(-0.045, 0.024), p(-0.092, 0.018), 0.0075, color: Self.wing))
            for side in [-1.0, 1.0] {
                if isFlying {
                    let up = 0.055 * sin(b.flap)
                    out.append(CordSegment(p(0.012, 0.045, side * 0.02), p(0, 0.045 + up, side * 0.075), 0.0095, color: Self.wing))
                    out.append(CordSegment(p(0, 0.045 + up, side * 0.075), p(-0.03, 0.045 + up * 1.5, side * 0.115), 0.0065, color: Self.wing))
                } else {
                    out.append(CordSegment(p(0.012, 0.036, side * 0.019), p(-0.052, 0.024, side * 0.01), 0.0105, color: Self.wing))
                    out.append(CordSegment(Point3(x: b.at.x - f.z * side * 0.01, y: b.at.y, z: b.at.z + f.x * side * 0.01), Point3(x: b.at.x - f.z * side * 0.008, y: b.at.y + 0.04, z: b.at.z + f.x * side * 0.008), 0.0022, color: Self.beak))
                }
            }
        }
        return out
    }
}
