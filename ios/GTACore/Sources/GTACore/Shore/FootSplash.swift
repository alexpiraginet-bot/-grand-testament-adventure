// What the feet themselves do to shallow water, out of where they are and how fast they go: each that comes down through the surface throws up a crown
// of spray, ahead and to the sides, one that ploughs on under it pushes a small wave before it, and one that leaves it drips. Where it struck, a lace
// of foam lies on the water that opens, tears and is gone after two seconds.
import Foundation

/// A puff of fine spray: 32 bytes as in Shaders.metal. `place` has its size in w, `way` its speed, with a number of its own and how much is left behind the point.
public struct WaterPuff: Equatable, Sendable { public var place: Float4, way: Float4 }

public struct FootSplash {
    private struct Puff { var at = Triple(), way = Triple(), birth = 0.0, life = 0.0, size = 0.0, seed = 0.0, thick = 0.0 }
    private struct Lace { var at = Vec2(0, 0), drift = Vec2(0, 0), birth = 0.0, life = 0.0, size = 0.0, thick = 0.0, turn = 0.0, seed = 0.0, isRing = false }
    /// The ball of a foot in the frame before.
    private struct Foot { var at: Triple, isUnder: Bool, entered = -10.0, owed = 0.0 }

    static let puffs = 120, laces = 12, corners = 14
    /// A middle and two rings around it.
    static let laceVertices = corners * 9
    public static let mostVertices = laces * laceVertices, mostSpray = puffs

    private var cloud = [Puff](repeating: Puff(), count: FootSplash.puffs), nextPuff = 0
    private var nets = [Lace](repeating: Lace(), count: FootSplash.laces), nextLace = 0
    private var feet: [Foot] = []
    private var random = SeededRandom(5531)
    private var now = 0.0, pace = 0.0

    private(set) var entries = 0

    private(set) var spray: [WaterPuff] = [], foam: [BoatWake.Vertex] = []

    /// What this frame adds to the lake itself: drops that are large enough to be seen alone, and rings.
    private(set) var flung: [(at: Triple, way: Triple, radius: Double)] = [], rung: [(at: Vec2, power: Double)] = []

    mutating func clear() {
        feet = []
        for i in cloud.indices { cloud[i].life = 0 }
        for i in nets.indices { nets[i].life = 0 }
        spray.removeAll(keepingCapacity: true)
        foam.removeAll(keepingCapacity: true)
    }

    private mutating func one() -> Double { random.next() }
    private mutating func swing() -> Double { random.next() * 2 - 1 }

    private mutating func puff(_ at: Triple, _ way: Triple, _ size: Double, _ thick: Double, life: Double) {
        cloud[nextPuff] = Puff(at: at, way: way, birth: now, life: life, size: size, seed: (one() * 64).rounded(.down), thick: thick)
        nextPuff = (nextPuff + 1) % cloud.count
    }
    private mutating func lace(_ at: Vec2, drift: Vec2, size: Double, thick: Double, isRing: Bool = false) {
        nets[nextLace] = Lace(at: at, drift: drift, birth: now, life: 1.7 + 0.9 * one(), size: size * (0.85 + 0.3 * one()), thick: thick, turn: one() * 6.28, seed: one(), isRing: isRing)
        nextLace = (nextLace + 1) % nets.count
    }

    /// The feet of this frame at their balls. `heading` and `speed` are those of the body, `depth` the water that it stands in, `wave` the height of the
    /// surface and `bed` that of the ground.
    mutating func update(_ dt: Double, balls: [Point3], heading: Double, speed: Double, depth: Double, isWet: Bool,
                         wave: (Double, Double) -> Double, bed: (Double, Double) -> Double) {
        now += dt
        flung.removeAll(keepingCapacity: true)
        rung.removeAll(keepingCapacity: true)
        let ahead = Triple(sin(heading), 0, -cos(heading)), across = Triple(cos(heading), 0, sin(heading))
        if isWet, balls.count == 2 {
            if feet.count != 2 { feet = balls.map { Foot(at: Triple($0), isUnder: $0.y - 0.018 < wave($0.x, $0.z)) } }
            // Whoever bursts off out of a stance leaves the hole that he stood in, a wide ring, and throws the first water far ahead of him.
            if speed > 0.9, pace <= 0.9 {
                let k = smoothstep(depth, 0.03, 0.12)
                let at = (feet[0].at + feet[1].at) * 0.5
                if k > 0.1, now - max(feet[0].entered, feet[1].entered) > 0.8 {
                    rung.append((Vec2(at.x, at.z), k))
                    lace(Vec2(at.x, at.z), drift: Vec2(0, 0), size: 1.15, thick: k, isRing: true)
                    for (i, f) in feet.enumerated() { strike(Triple(f.at.x, wave(f.at.x, f.at.z), f.at.z), 0.85 * k, ahead, across, side: i == 0 ? -1 : 1, 3.2) }
                }
            }
            for i in 0..<2 {
                let p = Triple(balls[i]), v = (p - feet[i].at) * (1 / dt)
                // Somebody who was put elsewhere has no speed.
                guard v.length < 14 else { feet[i] = Foot(at: p, isUnder: true); continue }
                let top = wave(p.x, p.z), water = top - bed(p.x, p.z), thin = smoothstep(water, 0.006, 0.07), isUnder = p.y - 0.018 < top
                let level = Triple(v.x, 0, v.z), fast = level.length
                if isUnder, !feet[i].isUnder, thin > 0 {
                    // The body comes down with the foot, so that it strikes harder the faster he goes.
                    let force = clamp((0.55 * max(0, -v.y) + 0.22 * fast + 0.17 * speed) / 1.7 - 0.12) * thin
                    if force > 0.05 { strike(Triple(p.x, top, p.z), force, ahead, across, side: i == 0 ? -1 : 1, speed); feet[i].entered = now; entries += 1 }
                } else if isUnder, fast > 0.7, thin > 0.2 {
                    // Some at a time, however long the frame is.
                    feet[i].owed += dt * 26 * smoothstep(fast, 0.7, 2.6) * thin
                    let way = level * (1 / fast)
                    while feet[i].owed > 1 {
                        feet[i].owed -= 1
                        let k = 0.35 + 0.5 * one(), side = way.cross(.up) * (0.9 * swing())
                        puff(Triple(p.x, top + 0.01, p.z) + way * 0.05, (way + side) * (fast * 0.5 * k) + Triple(0, 0.5 + 0.35 * fast * one(), 0), 0.03 + 0.025 * one(), 0.5 * thin, life: 0.26 + 0.2 * one())
                    }
                } else if !isUnder, feet[i].isUnder, fast > 0.8, thin > 0.05 {
                    // What the foot takes along falls off behind it.
                    for _ in 0..<3 { puff(p + Triple(0.04 * swing(), -0.03, 0.04 * swing()), v * (0.35 + 0.25 * one()) + Triple(0, 0.5 * one(), 0), 0.03 + 0.02 * one(), 0.55 * thin, life: 0.3 + 0.15 * one()) }
                    for _ in 0..<2 { flung.append((p, v * (0.4 + 0.3 * one()) + Triple(0.4 * swing(), 0.5 + 0.6 * one(), 0.4 * swing()), 0.004 + 0.004 * one())) }
                }
                (feet[i].at, feet[i].isUnder) = (p, isUnder)
            }
        } else { feet.removeAll(keepingCapacity: true) }
        pace = speed
        show(wave, bed)
    }

    /// One foot comes down with a `force` of 0…1.
    private mutating func strike(_ at: Triple, _ force: Double, _ ahead: Triple, _ across: Triple, side: Double, _ speed: Double) {
        let run = smoothstep(speed, 0.8, 3.6), whole = Int((4 + 18 * force).rounded())
        for _ in 0..<whole {
            // Ahead and to both sides, more to the side where he stands on that foot, and hardly behind.
            let a = 1.9 * swing() + 0.35 * side, way = ahead * (cos(a) + 0.35 * run) + across * sin(a), k = 0.45 + 0.75 * one(), up = (0.6 + 2.3 * one()) * (0.45 + 1.35 * force)
            puff(at + way * (0.04 + 0.06 * one()), way * ((0.5 + 2.7 * force) * k) + Triple(0, up, 0), (0.035 + 0.05 * one()) * (0.7 + 0.5 * force), 0.35 + 0.55 * force * (0.6 + 0.4 * one()), life: 0.34 + 0.32 * force + 0.14 * one())
        }
        for _ in 0..<Int((2 + 9 * force).rounded()) {
            let a = 1.7 * swing() + 0.35 * side, way = ahead * (cos(a) + 0.4 * run) + across * sin(a), k = 0.6 + 0.8 * one()
            flung.append((at + way * 0.05, way * ((0.6 + 1.9 * force) * k) + Triple(0, (0.8 + 1.2 * one()) * (0.5 + 1.1 * force), 0), (0.0035 + 0.0065 * one()) * (0.7 + 0.5 * force)))
        }
        lace(Vec2(at.x + ahead.x * 0.1, at.z + ahead.z * 0.1), drift: Vec2(ahead.x * 0.16 * run, ahead.z * 0.16 * run), size: 0.42 + 0.42 * force, thick: 0.4 + 0.5 * force)
    }

    /// Fine drops lose their speed to the air at once and then sink, which the exact solution gives for any frame rate.
    private mutating func show(_ wave: (Double, Double) -> Double, _ bed: (Double, Double) -> Double) {
        spray.removeAll(keepingCapacity: true)
        for i in cloud.indices where cloud[i].life > 0 {
            let p = cloud[i], age = now - p.birth, drag = 2.6
            if age >= p.life { cloud[i].life = 0; continue }
            let decay = exp(-age * drag), travel = (1 - decay) / drag, g = 9.81 / drag
            let at = Triple(p.at.x + p.way.x * travel, p.at.y + (p.way.y + g) * travel - g * age, p.at.z + p.way.z * travel), k = age / p.life
            if at.y < wave(at.x, at.z) - 0.02 { cloud[i].life = 0; continue }
            let size = p.size * (0.7 + 1.9 * k.squareRoot()), left = p.thick * (1 - k) * smoothstep(k, 0, 0.06)
            spray.append(WaterPuff(place: Float4(Float(at.x), Float(at.y), Float(at.z), Float(size)),
                               way: Float4(Float(p.way.x * decay), Float((p.way.y + g) * decay - g), Float(p.way.z * decay), Float(p.seed + min(0.98, left)))))
        }
        foam.removeAll(keepingCapacity: true)
        for l in nets where l.life > 0 && now - l.birth < l.life {
            let age = now - l.birth, k = age / l.life, r = l.size * (0.5 + 0.95 * (1 - exp(-2.4 * age))), left = l.thick * (1 - k) * smoothstep(age, 0, 0.05)
            let x = l.at.x + l.drift.x * age, z = l.at.z + l.drift.z * age
            func corner(_ share: Double, _ i: Int) -> BoatWake.Vertex {
                let a = l.turn + 2 * .pi * Double(i % Self.corners) / Double(Self.corners), ragged = share * r * (1 + 0.2 * sin(3 * a + 9 * l.seed) + 0.1 * sin(5 * a - 4 * l.seed))
                let px = x + cos(a) * ragged, pz = z + sin(a) * ragged
                // The lace moves out with its patch.
                let wide = 0.75 + 0.4 * r, u = cos(a) * ragged / wide + 3 * l.seed, v = sin(a) * ragged / wide + 7 * l.seed
                let y = wave(px, pz), wet = smoothstep(y - bed(px, pz), 0, 0.03)
                return BoatWake.Vertex(place: Float4(Float(px), Float(y + 0.012), Float(pz), Float(wet * (share == 1 ? 0 : l.isRing ? left * (share == 0 ? 0.12 : 0.95) : left * (share == 0 ? 1 : 0.8)))), uv: Float4(Float(u), Float(v), 0, 0))
            }
            let middle = corner(0, 0), rim = l.isRing ? 0.84 : 0.55
            var a = corner(rim, 0), c = corner(1, 0)
            for i in 1...Self.corners {
                let b = corner(rim, i), d = corner(1, i)
                foam.append(middle); foam.append(a); foam.append(b)
                foam.append(a); foam.append(c); foam.append(b)
                foam.append(b); foam.append(c); foam.append(d)
                (a, c) = (b, d)
            }
        }
    }

    public static let side = 256
    /// Foam as it lies on moved water: strands of fine bubbles that the water has drawn out and curled, with open places between them. RGBA8 in sRGB,
    /// `side` by `side`, that repeats. Its alpha says how long a place holds.
    public static func texels() -> [UInt8] {
        let n = side
        var random = SeededRandom(9127), data = [UInt8](repeating: 255, count: n * n * 4)
        func field(_ count: Int) -> [Double] { (0..<count * count).map { _ in random.next() } }
        /// Smooth noise of 0…1 that repeats after `count` cells.
        func smooth(_ x: Double, _ y: Double, _ f: [Double], _ count: Int) -> Double {
            let u = (x - x.rounded(.down)) * Double(count), v = (y - y.rounded(.down)) * Double(count), i = Int(u), j = Int(v)
            let a = u - Double(i), b = v - Double(j), s = a * a * (3 - 2 * a), t = b * b * (3 - 2 * b)
            func at(_ i: Int, _ j: Int) -> Double { f[j % count * count + i % count] }
            return (at(i, j) * (1 - s) + at(i + 1, j) * s) * (1 - t) + (at(i, j + 1) * (1 - s) + at(i + 1, j + 1) * s) * t
        }
        let bendX = field(4), bendY = field(4), curlX = field(11), curlY = field(11), strand = field(9), thread = field(21), bubble = field(64), froth = field(110), open = field(5)
        /// Bright where the noise passes its middle, so that it makes lines.
        func line(_ v: Double, _ width: Double) -> Double { let d = abs(v - 0.5) / width; return 1 / (1 + d * d) }
        for y in 0..<n {
            for x in 0..<n {
                let u = (Double(x) + 0.5) / Double(n), v = (Double(y) + 0.5) / Double(n)
                let p = u + 0.2 * (smooth(u, v, bendX, 4) - 0.5) + 0.07 * (smooth(u, v, curlX, 11) - 0.5), q = v + 0.2 * (smooth(u, v, bendY, 4) - 0.5) + 0.07 * (smooth(u, v, curlY, 11) - 0.5)
                let web = max(line(smooth(p, q, strand, 9), 0.05), 0.85 * line(smooth(p, q, thread, 21), 0.075)), fine = 0.55 * smooth(p, q, bubble, 64) + 0.45 * smooth(u, v, froth, 110)
                let hold = clamp((0.2 + 0.85 * web) * (0.45 + 0.9 * fine) * (0.55 + 0.75 * smooth(u, v, open, 5))), k = 4 * (y * n + x)
                data[k] = UInt8(208 + 40 * fine)
                data[k + 1] = UInt8(219 + 32 * fine)
                data[k + 2] = UInt8(219 + 31 * fine)
                data[k + 3] = UInt8((hold * 255).rounded())
            }
        }
        return data
    }
}
