// What moves and burns in the houses, after src/village-furnishings.ts and src/domestic-pose-mill.ts: the upper stone and
// its lever, the grain, the fire of the oven and of the lamps, and the light they throw in the room.
import Foundation

public final class Hearths {
    private enum Shape: String, CaseIterable { case rotor, lever, flame, embers, kernels }
    /// The stand of a lamp, which the houses have in fixed places and a scene puts where it needs one.
    private static let stand = "Casa / lamp"
    private let shapes: [String: Int]
    private let stand: Int?
    private struct Mount { let house: Int, kind: Fixture.Kind; var x, y, z, rot: Double; var unrest = 0.0, isFire = false }

    /// A round glow that always faces the camera. Same layout as `Halo` in Shaders.metal.
    public struct Halo: Sendable {
        public var at: Float3
        public var size: Float
        /// 0 for a room, 1 for a lamp of the piers, 2 for a fire of wood; then its strength; for the fire also the time and a number of its own.
        public var look: SIMD4<Float>
    }

    private let chunks: [Shape: Int]
    private let mounts: [Mount]
    private let piers: [Float3]

    public init(_ s: SceneryFile, homes: [Dwelling]) throws {
        var found: [Shape: Int] = [:]
        for (i, c) in s.chunks.enumerated() where c.isPlaced {
            if let shape = Shape.allCases.first(where: { c.name == "Casa / " + $0.rawValue }) { found[shape] = i }
        }
        guard found.count == Shape.allCases.count else { throw SceneryError.damaged("fogo e moinho") }
        chunks = found
        stand = s.chunks.firstIndex { $0.name == Self.stand }
        shapes = Dictionary(s.chunks.enumerated().filter { $0.element.isPlaced || $0.element.isMovable || StageGood.shapes.contains($0.element.name) }.map { ($0.element.name, $0.offset) }) { a, _ in a }
        piers = s.quay.lamps.map { Float3(Float($0[0]), Float($0[1]), Float($0[2])) }
        mounts = homes.flatMap { h in
            h.fixtures.filter { [.mill, .oven, .lamp].contains($0.kind) }.map { f in
                let p = buildingPoint(h.plan, f.x, f.z)
                return Mount(house: h.id, kind: f.kind, x: p.x, y: h.plan.y, z: p.z, rot: h.plan.rot + atan2(-f.x, -f.z))
            }
        }
    }

    /// Takes hold, turns once and lets go.
    static func millAngle(_ rest: Double, _ progress: Double) -> Double {
        let t = max(0, min(1, (progress - 0.175) / 0.65))
        return rest + 2 * .pi * t * t * (3 - 2 * t)
    }

    private static func flicker(_ m: Mount, _ t: Double) -> Double {
        let quick = 0.063 * sin(t * 24.63 + m.z), calm = 0.96 + 0.055 * sin(t * 13 + m.x) + quick
        if m.unrest <= 0 { return calm }
        // It ducks, leaps up again and never goes out.
        let gust = 0.5 + 0.5 * sin(t * 7.1 + 2.4 * sin(t * 1.9 + m.z)), dip = gust * gust * gust
        return max(0.18, calm * (1 - m.unrest * (0.72 * dip + 0.12)))
    }

    /// Everything within `range`, chunk by chunk, for the list that is written in every frame. `lever` is the one he holds, and where it points.
    public func drawn(_ life: Household, hero: Vec2, time: Double, range: Double, limit: Int, lever held: (house: Int, axis: Point3)? = nil, stands: [StageLamp] = [], goods: [StageGood] = []) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Shape: [SceneryInstance]] = [:]
        func put(_ shape: Shape, _ m: Mount, up: Double, out: Double = 0, turn: Double, scale: Double = 1) {
            var i = SceneryInstance(x: Float(m.x + sin(m.rot) * out), y: Float(m.y + up), z: Float(m.z + cos(m.rot) * out), turn: Float(remainder(turn, 2 * .pi)))
            let h = halfFloat(Float(scale))
            i.scale = [h, h, h, 0]
            lists[shape, default: []].append(i)
        }
        for m in mounts where hypot(m.x - hero.x, m.z - hero.z) < range {
            let work = life.job.flatMap { $0.house == m.house && $0.kind.rawValue == m.kind.rawValue ? $0 : nil }
            switch m.kind {
            case .mill:
                let progress = work.map { 1 - $0.remaining / $0.kind.seconds } ?? 0, angle = Self.millAngle(m.rot, progress)
                put(.rotor, m, up: 0, turn: angle)
                var lever = SceneryInstance(x: Float(m.x + 0.214 * cos(angle)), y: Float(m.y + 0.445), z: Float(m.z - 0.214 * sin(angle)), turn: 0)
                // Leans a little into the yard: the shortest turn from upright to that direction.
                let lean = 0.17, w = 1 + (1 - lean * lean).squareRoot(), size = (w * w + lean * lean).squareRoot()
                lever.rotation = SIMD4([lean * cos(m.rot), 0, -lean * sin(m.rot), w].map { Int16($0 / size * 32767) })
                if let held, held.house == m.house { lever.rotation = Rotation3(fromUp: held.axis).packed }
                lists[.lever, default: []].append(lever)
                if work != nil { put(.kernels, m, up: 0.436 - 0.053 * progress, turn: m.rot, scale: 1 - 0.39 * progress) }
            case .lamp:
                if life.lamps.contains(m.house) { put(.flame, m, up: 0.797, turn: m.rot, scale: Self.flicker(m, time)) }
            case .oven:
                if work != nil { put(.embers, m, up: 0.16, out: 0.48, turn: m.rot, scale: 0.38 + 0.64 * Self.flicker(m, time)) }
            default: break
            }
        }
        var all: [SceneryInstance] = [], runs: [LoosePieces.Run] = []
        let near = stands.filter { !$0.isFire && hypot($0.at.x - hero.x, $0.at.z - hero.z) < range }.map(Self.mount)
        for m in near { put(.flame, m, up: 0.797, turn: m.rot, scale: Self.flicker(m, time)) }
        // A fire of wood: the embers. Its flames are painted (`fires`).
        for m in stands.filter({ $0.isFire && hypot($0.at.x - hero.x, $0.at.z - hero.z) < range * 3 }).map(Self.mount) {
            put(.embers, m, up: 0.05, turn: m.rot, scale: 0.9 + 0.12 * Self.flicker(m, time))
        }
        if let stand, !near.isEmpty {
            all = near.prefix(limit).map { SceneryInstance(x: Float($0.x), y: Float($0.y), z: Float($0.z), turn: Float(remainder($0.rot, 2 * .pi))) }
            runs.append(LoosePieces.Run(chunk: stand, instances: 0..<all.count))
        }
        for (shape, list) in Dictionary(grouping: goods, by: \.shape).sorted(by: { $0.key < $1.key }) {
            let near = list.filter { hypot(Double($0.instance.x) - hero.x, Double($0.instance.z) - hero.z) < 1.6 * range }.prefix(max(0, limit - all.count))
            guard let chunk = shapes[shape], !near.isEmpty else { continue }
            runs.append(LoosePieces.Run(chunk: chunk, instances: all.count..<all.count + near.count))
            all += near.map(\.instance)
        }
        for shape in Shape.allCases {
            let list = (lists[shape] ?? []).prefix(max(0, limit - all.count))
            if list.isEmpty { continue }
            runs.append(LoosePieces.Run(chunk: chunks[shape]!, instances: all.count..<all.count + list.count))
            all += list
        }
        return (all, runs)
    }

    private static func mount(_ l: StageLamp) -> Mount { Mount(house: -1, kind: .lamp, x: l.at.x, y: l.at.y, z: l.at.z, rot: .pi - l.heading, unrest: l.unrest, isFire: l.isFire) }

    /// The flames of the fires of wood, which are seen from far away in the evening.
    public func fires(_ stands: [StageLamp], hero: Vec2, time: Double) -> [Halo] {
        stands.filter { $0.isFire && hypot($0.at.x - hero.x, $0.at.z - hero.z) < 160 }.map(Self.mount).map { m in
            let own = Float(abs(m.x * 3.7 + m.z * 1.9).truncatingRemainder(dividingBy: 31)), t = Float(time.truncatingRemainder(dividingBy: 900))
            return Halo(at: Float3(Float(m.x), Float(m.y + 0.04 + Self.fireSize / 2), Float(m.z)), size: Float(Self.fireSize), look: [2, Float(0.8 + 0.2 * Self.flicker(m, time)), t, own])
        }
    }
    /// The square that a fire is painted on, in metres. The tongues take the lower half of it.
    private static let fireSize = 1.5

    /// The light of the nearest fire of wood. It reaches the faces of those who stand around it (13 m in the shader) and grows as he
    /// comes near. Like a lamp it does not shine into the houses.
    public func blaze(_ life: Household, _ stands: [StageLamp], hero: Vec2, time: Double) -> (at: Float3, strength: Float, halo: Halo)? {
        func away(_ l: StageLamp) -> Double { hypot(l.at.x - hero.x, l.at.z - hero.z) }
        let home = life.physics.home(at: hero)?.id
        guard let l = stands.filter({ $0.isFire && away($0) < 30 && life.physics.home(at: Vec2($0.at.x, $0.at.z))?.id == home }).min(by: { away($0) < away($1) }) else { return nil }
        let m = Self.mount(l), glow = Float3(Float(m.x), Float(m.y + 0.42), Float(m.z)), near = 1 - smoothstep(away(l), 18, 30)
        let wave = near * (Self.flicker(m, time) + 0.09 * sin(time * 9.7) * sin(time * 3.1))
        return (glow + Float3(0, 0.3, 0), Float(7.6 * wave), Halo(at: glow, size: 2.2, look: [0, Float(0.4 * near), 0, 0]))
    }

    /// The nearest lamp or oven of the house he is in. It never shines through the walls of another one. Outside only the lamps of a scene count.
    public func light(_ life: Household, hero: Vec2, time: Double, stands: [StageLamp] = []) -> (at: Float3, strength: Float, halo: Halo)? {
        let home = life.physics.home(at: hero)?.id
        // Out in the open a lamp shows the faces around it from farther away.
        let near = stands.filter { !$0.isFire && hypot($0.at.x - hero.x, $0.at.z - hero.z) < (home == nil ? 26 : 9) && life.physics.home(at: Vec2($0.at.x, $0.at.z))?.id == home }.map(Self.mount)
        guard let here = home ?? (near.isEmpty ? nil : -1) else { return nil }
        let baking = life.job.map { $0.house == here && $0.kind == .oven } ?? false, burning = life.lamps.contains(here)
        let lit = mounts.filter { $0.house == here && (($0.kind == .lamp && burning) || ($0.kind == .oven && baking)) } + near
        func away(_ m: Mount) -> Double { hypot(m.x - hero.x, m.z - hero.z) }
        guard let m = lit.min(by: { away($0) < away($1) }) else { return nil }
        let wick = m.kind == .lamp, out = wick ? 0 : 0.48, up = (wick ? 0.797 : 0.21) + 0.08
        let halo = Float3(Float(m.x + sin(m.rot) * out), Float(m.y + up), Float(m.z + cos(m.rot) * out))
        let at = wick ? halo + Float3(0, 0.14, 0) : halo + Float3(Float(sin(m.rot) * 0.31), 0, Float(cos(m.rot) * 0.31))
        let height = wick ? life.flame : 1
        return (at, Float((wick ? 3.4 : 1.8) * height * Self.flicker(m, time)), Halo(at: halo, size: Float(0.56 * (0.35 + 0.65 * height)), look: [0, 0.6, 0, 0]))
    }

    /// How strongly the lamps of the doors, their light on the walls and the lamps of the piers burn.
    public static func glow(_ day: DayLight, time t: Double) -> Float3 {
        let slow = 0.056 * sin(7.47 * t), wave = 1 + slow + 0.048 * sin(13.171 * t + 0.17) + 0.029 * cos(29.429 * t)
        // They are lit by the hour and not by the brightness: a full moon does not put them out.
        let open = Double(day.environment) * (1 - Double(day.sky.z)) + 0.171 * Double(day.sky.z)
        let k = max(0, min(1, (open - 0.13) / 0.42)), dark = 1 - k * k * (3 - 2 * k)
        let pier = dark * (0.5 + 0.028 * sin(13 * t) + 0.021 * sin(6.41 * t))
        let evening = Double(day.sky.y + day.sky.z), wall = 0.21 * Double(day.sky.y) + 0.35 * Double(day.sky.z)
        return Float3(Float(1.46 * wave * evening), Float(wall * wave), day.sky.x > 0.98 ? 0 : Float(pier))
    }

    public func pierHalos(_ strength: Float, hero: Vec2) -> [Halo] {
        guard strength > 0.005, hypot(hero.x - 23, hero.z - 351) < 178 else { return [] }
        return piers.map { Halo(at: $0, size: 0.99, look: [1, min(1, 1.36 * strength), 0, 0]) }
    }

    /// The lamps of a scene from far away in the dark, when only their light is left to see, such as a boat out on the lake.
    public func farHalos(_ strength: Float, _ stands: [StageLamp], eye: Vec2) -> [Halo] {
        guard strength > 0.005 else { return [] }
        return stands.compactMap { l in
            let d = hypot(l.at.x - eye.x, l.at.z - eye.z), k = smoothstep(d, 16, 40) * (1 - smoothstep(d, 420, 620))
            guard k > 0 else { return nil }
            return Halo(at: Float3(Float(l.at.x), Float(l.at.y + 0.88), Float(l.at.z)), size: Float(0.6 + 0.017 * d), look: [1, min(1, 1.8 * strength) * Float(k), 0, 0])
        }
    }
}

/// Positive numbers of ordinary size only.
/// Of a half float that is not negative.
func halfValue(_ h: UInt16) -> Float {
    let exponent = Int32(h >> 10 & 31), fraction = Float(h & 1023) / 1024
    return exponent == 0 ? fraction * Float(sign: .plus, exponent: -14, significand: 1) : Float(sign: .plus, exponent: Int(exponent) - 15, significand: 1 + fraction)
}
func halfFloat(_ v: Float) -> UInt16 {
    guard v > 6.2e-5 else { return 0 }
    let bits = v.bitPattern, exponent = Int(bits >> 23) - 127 + 15
    return UInt16(min(exponent, 30) << 10) + UInt16((bits & 0x7fffff) >> 13)
}
