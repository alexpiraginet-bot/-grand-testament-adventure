// Dry dust that feet and hooves lift from bare ground: a small puff at each step, more of it when somebody runs or stops hard.
import Foundation

public struct StepDust {
    struct Puff {
        /// Where it left the ground, how fast it goes on along it, and how far it rises.
        var at: Point3, way: Vec2, rise: Double, birth, life: Double
        /// Half its width when it is new and when it has spread, and how thick it is.
        var small, wide, much: Double, seed: Double
    }
    static let room = 64
    private(set) var puffs: [Puff] = []
    private var random = SeededRandom(4127), fast = 0.0, ways: [String: Vec2] = [:]

    public init() {}

    /// A foot comes down. Heels throw the dust back and a little to their side.
    mutating func step(_ f: Footfall, time: Double) {
        let run = smoothstep(f.speed, 1.9, 3.4), size = f.length / 0.28 * (f.sole == .hoof ? 0.85 : 1)
        guard f.speed > 0.25 else { return }
        let side = f.sole == .left ? -1.0 : f.sole == .right ? 1 : 0
        add(f.at, f.heading, away: (-0.10 - 0.3 * run, 0.12 * side), size, much: mix(0.52, 0.60, run) * smoothstep(f.speed, 0.25, 1.1), run: run, time)
        guard run > 0.3 else { return }
        // Clods of it fly on behind him, one to each side.
        add(f.at, f.heading, away: (-1.0 * run, -0.35 * side), size * 0.8, much: 0.5 * run, run: run, time)
        add(f.at, f.heading, away: (-1.7 * run, 0.30 * side), size * 0.65, much: 0.45 * run, run: run, time)
    }

    /// He stops out of a run: what he slid over goes on before him. No speed where he is not on bare ground. `wanted` is how fast he would go on: somebody in his way does not make him slide.
    mutating func brake(at p: Point3, heading: Double, speed: Double?, wanted: Double = 0, dt: Double, time: Double) {
        guard let speed else { fast = 0; return }
        // He comes to a stand in three quarters of a second, and what he slid over rises while he still slides.
        fast = max(speed, fast - 1.2 * dt)
        guard fast > 2.4, max(speed, wanted) < 0.55 * fast else { return }
        for k in 0..<5 { add(p, heading, away: (0.9 + 0.3 * Double(k % 3), 0.45 * (Double(k) - 2)), 1.15, much: 0.6, run: 1, time) }
        fast = 0
    }

    /// An animal that walks without steps that the game knows: something for each half metre of its way.
    mutating func trample(_ id: String, at p: Point3, heading: Double, size: Double, time: Double) {
        let here = Vec2(p.x, p.z), way = ways[id].map { hypot($0.x - here.x, $0.z - here.z) }
        if let way, way < 0.5 { return }
        ways[id] = here
        // Who came from somewhere else at once has not walked there.
        if let way, way < 1 { add(p, heading, away: (-0.1, 0), size, much: 0.5, run: 0.2, time) }
    }

    private mutating func add(_ p: Point3, _ heading: Double, away: (Double, Double), _ size: Double, much: Double, run: Double, _ time: Double) {
        let s = sin(heading), c = cos(heading), a = away.0 + 0.14 * (random.next() - 0.5), b = away.1 + 0.22 * (random.next() - 0.5), own = 0.8 + 0.4 * random.next()
        if puffs.count >= Self.room { puffs.removeFirst(puffs.count - Self.room + 1) }
        puffs.append(Puff(at: Point3(x: p.x - 0.05 * s, y: p.y, z: p.z + 0.05 * c), way: Vec2(s * a + c * b, -c * a + s * b), rise: mix(0.06, 0.20, run) * own,
                          birth: time, life: mix(1.6, 2.4, run) * own, small: 0.09 * size, wide: mix(0.24, 0.44, run) * size * own, much: much * own, seed: random.next() * 50))
    }

    mutating func update(time: Double) { if puffs.contains(where: { time - $0.birth >= $0.life || time < $0.birth }) { puffs.removeAll { time - $0.birth >= $0.life || time < $0.birth } } }

    /// For the shader, the oldest first: the middle and half the width; then how thick it is, its own number, the height of its ground, and how old it is from 0 to 1.
    /// `wind`, in metres per second, carries it off as soon as it has left the ground.
    public func picture(time: Double, wind: Double) -> [SIMD8<Float>] {
        // Near the ground there is only a little of it.
        let blown = 0.1 * wind
        return puffs.map { p in
            let t = time - p.birth, age = clamp(t / p.life), slow = (1 - exp(-3.2 * t)) / 3.2, air = 0.5 * t * t / (0.7 + t)
            let half = mix(p.small, p.wide, 1 - exp(-4 * t)), high = p.rise * (1 - exp(-2 * t))
            return SIMD8(Float(p.at.x + p.way.x * slow + blown * Air.heading.x * air), Float(p.at.y + 0.25 * half + high), Float(p.at.z + p.way.z * slow + blown * Air.heading.z * air), Float(half),
                         Float(p.much * smoothstep(t, 0, 0.1) * pow(1 - age, 1.3)), Float(p.seed), Float(p.at.y), Float(age))
        }
    }

    /// The newest `most` of a picture. Those that are next to go are thin already, so that none is seen to vanish.
    public static func newest(_ picture: [SIMD8<Float>], most: Int) -> [SIMD8<Float>] {
        let kept = picture.suffix(most), spare = most - kept.count
        return kept.enumerated().map { i, p in
            var p = p
            p[4] *= min(1, Float(i + spare + 1) / 8)
            return p
        }
    }
}
