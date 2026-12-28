// Trees, rocks, bushes, wild oats, field walls, crops and roadside plants of the region: port of src/galilee-grove-trails.ts,
// galilee-grove-layout.ts, galilee-fields-layout.ts and of the choice of shapes in galilee-grove.ts. The same square of the map
// always grows the same plants, so only the squares around the player exist. The shapes are baked in galileia.bin ("Bosque / olive 0").
import Foundation

public enum GroveKind: Int, CaseIterable, Sendable {
    case olive, palm, basalt, brush, oats, course, contact, grain, rush, verge, shingle
    public var name: String { String(describing: self) }
    var isTree: Bool { self == .olive || self == .palm }
    var isCrop: Bool { rawValue >= GroveKind.grain.rawValue }
}

/// One plant or rock. `radius` is what stops a walker: trunks and rocks only.
public struct Stand: Sendable {
    public let kind: GroveKind
    public let x, y, z: Double
    /// Height on the coarser ground that is drawn there from afar.
    let distantY: Double
    let dx, dz, yaw, wide, tall, deep: Double
    let hue: UInt32
    let light: Double
    public let radius: Double
    /// Where in the last stretch of its range it starts to shrink.
    let reach: Double
}

private func smooth(_ lo: Double, _ hi: Double, _ t: Double) -> Double { ease((t - lo) / (hi - lo)) }
private func key(_ x: Int, _ z: Int) -> Int { x + z * 65536 }
private func bin(_ v: Double, _ size: Double) -> Int { Int((v / size).rounded(.down)) }

/// Roads by squares of 48 m, for the plants that must stay clear of them.
struct TrailIndex {
    private var bins: [Int: [Segment]] = [:]

    init(_ lines: [(width: Double, points: [Vec2])]) {
        for line in lines where line.width.isFinite && line.width >= 0 {
            let r = line.width / 2, margin = r + 7
            for (a, b) in zip(line.points, line.points.dropFirst()) where a.isFinite && b.isFinite {
                let dx = b.x - a.x, dz = b.z - a.z, n = max(1, Int((hypot(dx, dz) / 48).rounded(.up)))
                for i in 0..<n {
                    let u = Double(i), v = Double(i + 1), m = Double(n)
                    let s = Segment(ax: a.x + dx * u / m, az: a.z + dz * u / m, bx: a.x + dx * v / m, bz: a.z + dz * v / m, r: r)
                    for z in bin(min(s.az, s.bz) - margin, 48)...bin(max(s.az, s.bz) + margin, 48) {
                        for x in bin(min(s.ax, s.bx) - margin, 48)...bin(max(s.ax, s.bx) + margin, 48) { bins[key(x, z), default: []].append(s) }
                    }
                }
            }
        }
    }

    func at(_ x: Double, _ z: Double) -> [Segment]? { bins[key(bin(x, 48), bin(z, 48))] }
    func isClear(_ x: Double, _ z: Double, _ margin: Double) -> Bool {
        guard let paths = at(x, z) else { return true }
        return !paths.contains { s in
            let dx = s.bx - s.ax, dz = s.bz - s.az, l = dx * dx + dz * dz
            let u = l != 0 ? clamp(((x - s.ax) * dx + (z - s.az) * dz) / l) : 0
            let px = x - s.ax - u * dx, pz = z - s.az - u * dz
            return px * px + pz * pz < (s.r + margin) * (s.r + margin)
        }
    }
}

/// The drawn triangles of one square of 96 m and of 24 m around it.
struct FloorCell {
    struct Foot { let x, z, y, dx, dz, slope, distantY: Double }
    private static let row = 13
    let isLand: Bool, lowest, highest: Double
    private let x0, z0: Double, isCore: (Double, Double) -> Bool
    private var heights: [Double] = [], dry = [Int8](repeating: 0, count: 64)

    init(_ terrain: Terrain, _ ix: Int, _ iz: Int) {
        (x0, z0) = (Double(ix) * 96, Double(iz) * 96)
        let half = terrain.size / 2
        isCore = { max(abs($0), abs($1)) < half }
        for j in 0..<Self.row { for i in 0..<Self.row { heights.append(terrain.heightAt(x0 - 24 + Double(i) * 12, z0 - 24 + Double(j) * 12)) } }
        (lowest, highest) = (heights.min()!, heights.max()!)
        isLand = highest > 0.5
    }

    private func height(_ x: Double, _ z: Double, _ s: Int) -> Double {
        let step = Double(12 * s), u = (x - x0 + 24) / step, v = (z - z0 + 24) / step, i = Int(u.rounded(.down)), j = Int(v.rounded(.down)), k = (j * Self.row + i) * s
        let a = heights[k], b = heights[k + s], c = heights[k + Self.row * s], d = heights[k + (Self.row + 1) * s], fu = u - Double(i), fv = v - Double(j)
        return fu + fv <= 1 ? a + fu * (b - a) + fv * (c - a) : d + (1 - fv) * (b - d) + (1 - fu) * (c - d)
    }
    func ground(_ x: Double, _ z: Double) -> Double { height(x, z, 1) }

    /// Nil outside the square, or less than twenty metres from the water unless `shore`.
    mutating func sample(_ x: Double, _ z: Double, shore: Bool = false) -> Foot? {
        let u = (x - x0) / 12, v = (z - z0) / 12, i = Int(u.rounded(.down)), j = Int(v.rounded(.down)), id = i + 8 * j
        if i < 0 || i >= 8 || j < 0 || j >= 8 { return nil }
        if !shore {
            if dry[id] == 0 { dry[id] = (j...j + 5).allSatisfy { r in (i...i + 5).allSatisfy { heights[r * Self.row + $0] >= 0.12 } } ? 1 : -1 }
            if dry[id] < 0 { return nil }
        }
        let k = i + 2 + (j + 2) * Self.row, a = heights[k], b = heights[k + 1], c = heights[k + Self.row], d = heights[k + Self.row + 1]
        let first = u - Double(i) + v - Double(j) <= 1, dx = (first ? b - a : d - c) / 12, dz = (first ? c - a : d - b) / 12, y = height(x, z, 1)
        return Foot(x: x, z: z, y: y, dx: dx, dz: dz, slope: (dx * dx + dz * dz).squareRoot(), distantY: isCore(x, z) ? y : height(x, z, 2))
    }
}

public final class GroveField {
    public static let cell = 96.0
    final class Cell {
        let ix, iz: Int, roots: [Stand]
        var low: [Stand]?, rows: [Stand]?, edge: [Stand]?
        init(_ ix: Int, _ iz: Int, _ roots: [Stand]) { (self.ix, self.iz, self.roots) = (ix, iz, roots) }
    }
    private struct House { let x, z, hx, hz, c, s: Double }

    let terrain: Terrain, trails: TrailIndex, half: Double, sites: [GalileeSite]
    let occupied: (Double, Double, Double) -> Bool
    private var houses: [Int: [House]] = [:]
    var active: [Int: Cell] = [:]
    // What walkers ask about far from the player must not push out what he sees.
    private var asked: [Int: Cell] = [:], order: [Int] = []

    init(_ terrain: Terrain, lanes: [(width: Double, points: [Vec2])], obstacles: [Obstacle], occupied: @escaping (Double, Double, Double) -> Bool) {
        (self.terrain, self.occupied) = (terrain, occupied)
        trails = TrailIndex(lanes)
        // A whole number of squares that nobody walks to the end of.
        half = terrain.wider != nil ? 96 * 16384 : terrain.extent / 2
        sites = GalileeSite.known(on: terrain)
        for b in obstacles {
            let house = House(x: b.x, z: b.z, hx: b.hx, hz: b.hz, c: cos(b.rot), s: sin(b.rot)), pad = hypot(b.hx + 13, b.hz + 13)
            for z in bin(b.z - pad, 48)...bin(b.z + pad, 48) { for x in bin(b.x - pad, 48)...bin(b.x + pad, 48) { houses[key(x, z), default: []].append(house) } }
        }
    }

    func isClear(_ x: Double, _ z: Double, road: Double, house: Double) -> Bool {
        for site in sites {
            let dx = site.square.x - x, dz = site.square.z - z
            if dx * dx + dz * dz < (14 + road) * (14 + road) { return false }
        }
        for b in houses[key(bin(x, 48), bin(z, 48))] ?? [] {
            let dx = x - b.x, dz = z - b.z
            if abs(dx * b.c - dz * b.s) < b.hx + house && abs(dx * b.s + dz * b.c) < b.hz + house { return false }
        }
        return trails.isClear(x, z, road)
    }

    private static func seed(_ x: Int, _ z: Int) -> UInt32 {
        UInt32(truncatingIfNeeded: x) &* 0x6a16_5313 ^ UInt32(truncatingIfNeeded: z) &* 0x2c1b_3c6d ^ 0xed5a_d4bb
    }
    private static func value(_ x: Int, _ z: Int) -> Double {
        var a = seed(x, z)
        a = (a ^ (a >> 16)) &* 0x7feb_352d
        a = (a ^ (a >> 15)) &* 0x846c_a68b
        return Double(a ^ (a >> 16)) / 4294967296
    }
    private static func patch(_ x: Double, _ z: Double, _ span: Double) -> Double {
        let a = x / span, b = z / span, i = Int(a.rounded(.down)), j = Int(b.rounded(.down)), u = ease(a - Double(i)), v = ease(b - Double(j))
        return (value(i, j) * (1 - u) + value(i + 1, j) * u) * (1 - v) + (value(i, j + 1) * (1 - u) + value(i + 1, j + 1) * u) * v
    }

    private func make(_ ix: Int, _ iz: Int, detail: Bool, roots: [Stand] = []) -> [Stand] {
        let size = Self.cell, x0 = Double(ix) * size, z0 = Double(iz) * size
        if terrain.region == nil || x0 >= half || z0 >= half || x0 + size <= -half || z0 + size <= -half { return [] }
        if hypot(abs(x0 + size / 2) + size / 2, abs(z0 + size / 2) + size / 2) < 510 { return [] }
        var tile = FloorCell(terrain, ix, iz), points: [Stand] = []
        if !tile.isLand { return [] }
        var random = SeededRandom(Self.seed(ix, iz) ^ (detail ? 0x9e37_79b9 : 0))
        func next() -> Double { random.next() }
        func add(_ p: FloorCell.Foot, _ kind: GroveKind, _ radius: Double, _ yaw: Double, _ wide: Double, _ tall: Double, _ deep: Double, _ hue: UInt32, _ light: Double, _ reach: Double) {
            points.append(Stand(kind: kind, x: p.x, y: p.y, z: p.z, distantY: p.distantY, dx: p.dx, dz: p.dz, yaw: yaw, wide: wide, tall: tall, deep: deep, hue: hue, light: light, radius: radius, reach: reach))
        }
        // Rows in the lower country alternate with loose pockets of bushes and weathered basalt.
        let span = detail ? 4.0 : 12, side = Int(size / span)
        for j in 0..<side { for i in 0..<side {
            let roll = next(), jitterX = next() - 0.5, jitterZ = next() - 0.5
            let a = x0 + (Double(i) + 0.5) * span, b = z0 + (Double(j) + 0.5) * span
            let woodland = Self.patch(a, b, 155), meadow = Self.patch(a + 2831, b - 1105, 49)
            let field = woodland > 0.58 && meadow > 0.24, row = field && !detail
            let x = a + (row ? jitterX * 1.4 + 1.82 * sin(b * 0.033 + a * 0.009) : jitterX * span * 0.64)
            let z = b + (row ? jitterZ * 1.2 + 1.61 * sin(a * 0.04 + b * 0.007) : jitterZ * span * 0.64)
            let strength = smooth(510, 842, (x * x + z * z).squareRoot())
            if roll >= strength || abs(x) > half - 4 || abs(z) > half - 4 { continue }
            guard let p = tile.sample(x, z), p.y >= 0.6, p.slope <= 0.57 else { continue }
            let damp = 0.6 * woodland + 0.38 * meadow + p.dz * 0.32
            let moisture = clamp(damp + 0.12 * (1 - smooth(5, 180, p.y)))
            let fertile = (1 - smooth(380, 1050, p.y)) * (1 - smooth(0.16, 0.37, p.slope)), chance = roll / strength, yaw = next() * 2 * .pi
            if detail {
                let bush = chance < 0.046 + 0.31 * smooth(0.31, 0.79, moisture)
                if !bush && (chance > 0.17 + 0.71 * smooth(0.13, 0.8, meadow) || p.slope > 0.38) { continue }
                let wide = bush ? 0.52 + 0.86 * next() : 0.93 + next() * 0.61
                if !isClear(x, z, road: 2.36 * wide, house: bush ? 10.8 : 4.9) { continue }
                let hue: UInt32 = bush ? (meadow > 0.64 ? 0xf3fcda : 0xe4d6ac) : (next() < 0.4 ? 0xe1dbbb : 0xffebc0)
                let tall = wide * (0.68 + next() * 0.52), deep = wide * (0.86 + next() * 0.25), light = 0.71 + 0.46 * next()
                add(p, bush ? .brush : .oats, 0, yaw, wide, tall, deep, hue, light, next())
                continue
            }
            if max(abs(x), abs(z)) < 1542 && occupied(x, z, 4.25) { continue }
            let treeChance = (0.039 + 0.32 * smooth(0.24, 0.75, moisture) + (field ? 0.17 : 0)) * fertile
            let rockChance = 0.035 + 0.31 * smooth(0.12, 0.37, p.slope) + 0.068 * (1 - moisture)
            if chance < treeChance {
                let palm = p.y < 112 && p.slope < 0.21 && next() < (1 - p.y / 130) * 0.31, wide = palm ? 0.77 + next() * 0.53 : 0.64 + 0.73 * next()
                if !isClear(x, z, road: wide * (palm ? 4.12 : 3.64), house: 10 + wide) { continue }
                let tall = wide * (palm ? 0.89 + next() * 0.26 : 0.84 + next() * 0.43)
                let hue: UInt32 = palm ? 0xfff5cc : moisture < 0.45 ? 0xeddbb2 : next() < 0.46 ? 0xc0d4b4 : 0xf9f3dd
                let deep = wide * (0.83 + 0.25 * next()), light = 0.83 + next() * 0.36
                add(p, palm ? .palm : .olive, wide * (palm ? 0.33 : 0.425), yaw, wide, tall, deep, hue, light, next())
            } else if chance < treeChance + rockChance {
                let wide = 0.47 + next() * 0.86
                if !isClear(x, z, road: wide * 1.48, house: 10 + wide) { continue }
                let tall = wide * (0.63 + next() * 0.54), deep = wide * (0.64 + next() * 0.28), light = 0.74 + next() * 0.45
                add(p, .basalt, wide * 0.74, yaw, wide, tall, deep, p.y > 560 ? 0xf8e7c3 : 0xddd8ce, light, next())
            }
        } }
        if !detail || next() >= 0.47 { return points }
        // A low broken wall along the contour, in short straight courses, that stops before a path or a door.
        let x = x0 + 22 + next() * 52, z = z0 + 22 + next() * 52
        guard let c = tile.sample(x, z), c.y > 6, c.y < 495, c.slope > 0.037, c.slope < 0.212 else { return points }
        let yaw = atan2(c.dx, c.dz), a = cos(yaw), b = -sin(yaw)
        for k in -3...3 {
            guard let p = tile.sample(x + Double(k) * 3.77 * a, z + Double(k) * 3.77 * b), p.slope <= 0.263, next() >= 0.12, isClear(p.x, p.z, road: 2.55, house: 12.5) else { continue }
            if next() > smooth(510, 842, hypot(p.x, p.z)) { continue }
            if roots.contains(where: { q in (p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z) < (q.radius + 2) * (q.radius + 2) }) { continue }
            let start = tile.sample(p.x - 1.94 * a, p.z - 1.94 * b), end = tile.sample(p.x + 1.94 * a, p.z + 1.94 * b), change = 1.94 * (p.dx * a + p.dz * b)
            guard let start, let end, abs(start.y - p.y + change) <= 0.05, abs(end.y - p.y - change) <= 0.05 else { continue }
            let tall = 0.84 + next() * 0.18, light = 0.89 + next() * 0.22
            add(p, .course, 0, yaw, 1, tall, 1, 0xf3ece2, light, next())
        }
        return points
    }

    func cell(_ ix: Int, _ iz: Int, keep: Bool = false) -> Cell {
        let k = key(ix, iz), known = active[k] ?? asked[k], c = known ?? Cell(ix, iz, make(ix, iz, detail: false))
        if keep {
            if asked.removeValue(forKey: k) != nil { order.removeAll { $0 == k } }
            active[k] = c
        } else if known == nil {
            if order.count >= 64 { asked[order.removeFirst()] = nil }
            asked[k] = c
            order.append(k)
        }
        return c
    }
    func carpet(_ c: Cell) -> [Stand] {
        if c.low == nil { c.low = make(c.ix, c.iz, detail: true, roots: c.roots) }
        return c.low!
    }

    /// The trees whose leaves or trunks are less than `r` metres away, as large as the baked shapes are. A palm has its leaves high above everybody.
    func crowns(near p: Vec2, within r: Double) -> [Foliage] {
        if terrain.region == nil || hypot(p.x, p.z) < 500 { return [] }
        let reach = r + 4.5
        var out: [Foliage] = []
        for j in bin(p.z - reach, Self.cell)...bin(p.z + reach, Self.cell) { for i in bin(p.x - reach, Self.cell)...bin(p.x + reach, Self.cell) {
            for t in cell(i, j).roots where t.kind.isTree && hypot(t.x - p.x, t.z - p.z) < reach {
                out.append(Foliage(x: t.x, y: t.y + 1.4 * t.tall, z: t.z, wide: 1.6 * t.radius, tall: 4 * t.tall, deep: 1.6 * t.radius, yaw: 0))
                if t.kind == .olive { out.append(Foliage(x: t.x, y: t.y + 3.14 * t.tall, z: t.z, wide: 5.29 * t.wide, tall: 3.26 * t.tall, deep: 6.21 * t.deep, yaw: t.yaw)) }
            }
        } }
        return out
    }

    /// A trunk or a rock within `r` metres. The same far from the player as beside him.
    public func blocked(_ x: Double, _ z: Double, _ r: Double = 0) -> Bool {
        if terrain.region == nil || !(x + z + r).isFinite || r < 0 || abs(x) > half + r || abs(z) > half + r { return false }
        if r < 509 && x * x + z * z < (509 - r) * (509 - r) { return false }
        let reach = r + 1, side = Int(half / Self.cell)
        let left = max(-side, bin(x - reach, Self.cell)), right = min(side - 1, bin(x + reach, Self.cell))
        let top = max(-side, bin(z - reach, Self.cell)), bottom = min(side - 1, bin(z + reach, Self.cell))
        for j in stride(from: top, through: bottom, by: 1) { for i in stride(from: left, through: right, by: 1) {
            for p in cell(i, j).roots where (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) < (p.radius + r) * (p.radius + r) { return true }
        } }
        return false
    }
}

/// Plots of grain beside the roads, and what grows on the verges and at the edge of the lake.
struct FarmField {
    static let range = 232.0, length = 4.8, width = 4.4, edgeStep = 3.0
    private struct Plot { let x, z, ax, az: Double, along, across: Int, hue: UInt32, rise, light: Double, seed: Int32 }
    private var around: [Int: [Plot]] = [:]
    private(set) var count = 0
    private let sites: [GalileeSite]

    private static func seed(_ x: Double, _ z: Double) -> Int32 {
        func whole(_ v: Double) -> UInt32 { UInt32(truncatingIfNeeded: Int((v * 10 + 0.5).rounded(.down))) }
        return Int32(bitPattern: whole(x) &* 0x7feb_352d ^ whole(z) &* 0x846c_a68b)
    }
    private static func isRural(_ x: Double, _ z: Double, _ sites: [GalileeSite]) -> Bool {
        if x * x + z * z < 538 * 538 { return false }
        return !sites.contains { site in
            let d = site.id == "tiberias" || site.id == "gadara" ? 247.0 : site.id == "chorazin" ? 213 : 190, dx = x - site.square.x, dz = z - site.square.z
            return dx * dx + dz * dz < d * d
        }
    }

    init(_ lines: [(width: Double, points: [Vec2])], sites: [GalileeSite] = GalileeSite.all) {
        self.sites = sites
        for line in lines where line.width >= 3 && line.points.count >= 2 {
            let first = line.points.first!, last = line.points.last!
            var random = SeededRandom(UInt32(bitPattern: Self.seed(first.x, first.z) ^ Self.seed(last.z, last.x)) ^ 0xa52b_b316), next = 40 + random.next() * 49
            for (a, b) in zip(line.points, line.points.dropFirst()) {
                let dx = b.x - a.x, dz = b.z - a.z, d = hypot(dx, dz)
                if !d.isFinite || d == 0 || d > 45000 { continue }
                let ax = dx / d, az = dz / d
                while next < d {
                    let x = a.x + ax * next, z = a.z + az * next
                    let approach = x * x + z * z < 1650 * 1650 || sites.contains { s in (s.square.x - x) * (s.square.x - x) + (s.square.z - z) * (s.square.z - z) < 1180 * 1180 }
                    let side = random.next() < 0.5 ? -1.0 : 1
                    if random.next() < (approach ? 0.94 : 0.39) { add(x, z, ax, az, side, &random) }
                    if approach && random.next() < 0.45 { add(x, z, ax, az, -side, &random) }
                    next += 75 + random.next() * (approach ? 28 : 100)
                }
                next -= d
            }
        }
    }

    private mutating func add(_ px: Double, _ pz: Double, _ ax: Double, _ az: Double, _ side: Double, _ random: inout SeededRandom) {
        let across = 5 + Int(random.next() * 4), along = 10 + Int(random.next() * 6), turn = (random.next() - 0.5) * 0.31, s = sin(turn), c = cos(turn)
        let distance = Double(across) * Self.width * 0.5 + 8.2 + random.next() * 5, x = px - az * side * distance, z = pz + ax * side * distance
        if !Self.isRural(x, z, sites) { return }
        func size(_ across: Int, _ along: Int) -> Double { hypot(Double(across) * Self.width, Double(along) * Self.length) * 0.5 }
        let extent = size(across, along), xs = bin(x - extent, 96)...bin(x + extent, 96), zs = bin(z - extent, 96)...bin(z + extent, 96)
        for j in zs { for i in xs { for p in around[key(i, j)] ?? [] {
            let r = extent + size(p.across, p.along)
            if (x - p.x) * (x - p.x) + (z - p.z) * (z - p.z) < r * r { return }
        } } }
        let tone = random.next(), rise = 0.72 + random.next() * 0.32, light = 0.82 + random.next() * 0.31
        let plot = Plot(x: x, z: z, ax: ax * c - az * s, az: ax * s + az * c, along: along, across: across,
                        hue: tone < 0.27 ? 0xadac71 : tone < 0.58 ? 0xe7c68b : tone < 0.81 ? 0xceab6a : 0xc5b878, rise: rise, light: light, seed: Self.seed(x, z))
        count += 1
        for j in zs { for i in xs { around[key(i, j), default: []].append(plot) } }
    }

    private static func isFlat(_ soil: FloorCell, _ p: FloorCell.Foot, _ ax: Double, _ az: Double, _ r: Double, _ b: Double, _ most: Double) -> Bool {
        for i in [-r, r] { for j in [-b, b] {
            let x = ax * i - az * j, z = az * i + ax * j
            if abs(soil.ground(p.x + x, p.z + z) - (p.y + x * p.dx + z * p.dz)) > most { return false }
        } }
        return true
    }
    private static func shoot(_ p: FloorCell.Foot, _ kind: GroveKind, _ yaw: Double, _ wide: Double, _ tall: Double, _ deep: Double, _ hue: UInt32, _ light: Double, _ reach: Double) -> Stand {
        Stand(kind: kind, x: p.x, y: p.y, z: p.z, distantY: p.y, dx: p.dx, dz: p.dz, yaw: yaw, wide: wide, tall: tall, deep: deep, hue: hue, light: light, radius: 0, reach: reach)
    }

    /// Fills the square with its rows and, when he is close, with its verges.
    func prepare(_ c: GroveField.Cell, edge: Bool, _ field: GroveField) {
        let plots = around[key(c.ix, c.iz)]
        if c.rows != nil && (!edge || c.edge != nil) { return }
        if plots == nil && !edge { c.rows = []; return }
        var soil = FloorCell(field.terrain, c.ix, c.iz)
        if c.rows == nil {
            c.rows = []
            if soil.isLand { for p in plots ?? [] { cultivate(p, c, &soil, field) } }
        }
        if edge { c.edge = Self.edges(c, &soil, field) }
    }

    private func cultivate(_ plot: Plot, _ c: GroveField.Cell, _ soil: inout FloorCell, _ field: GroveField) {
        let (ax, az) = (plot.ax, plot.az), yaw = atan2(-az, ax)
        for j in 0..<plot.across {
            let side = (Double(j) - Double(plot.across - 1) * 0.5) * Self.width, shift = 0.51 * sin(Double(plot.seed) + Double(j) * 1.72)
            for i in 0..<plot.along {
                let along = (Double(i) - Double(plot.along - 1) * 0.5) * Self.length + shift, x = plot.x + ax * along - az * side, z = plot.z + az * along + ax * side
                if bin(x, 96) != c.ix || bin(z, 96) != c.iz { continue }
                guard let p = soil.sample(x, z), p.y >= 2.1, p.y <= 480, p.slope <= 0.197, Self.isRural(x, z, sites) else { continue }
                if !field.isClear(x, z, road: 3.49, house: 13) || field.occupied(x, z, 1.88) { continue }
                if c.roots.contains(where: { t in (t.x - x) * (t.x - x) + (t.z - z) * (t.z - z) < (t.radius + 1.6) * (t.radius + 1.6) }) { continue }
                if !Self.isFlat(soil, p, ax, az, 2.34, 1.96, 0.119) { continue }
                var random = SeededRandom(UInt32(bitPattern: plot.seed ^ Self.seed(Double(i), Double(j))))
                if (i == 0 || i == plot.along - 1) && random.next() < 0.24 { continue }
                let gain = 0.94 + 0.074 * sin(Double(i) * 0.94 + Double(j) * 0.43) + random.next() * 0.075, light = plot.light * (0.9 + 0.16 * random.next())
                c.rows!.append(Self.shoot(p, .grain, yaw, Self.length, plot.rise * gain, Self.width, plot.hue, light, random.next()))
            }
        }
    }

    private static func edges(_ c: GroveField.Cell, _ soil: inout FloorCell, _ field: GroveField) -> [Stand] {
        var out: [Stand] = []
        let shore = soil.lowest < 1.7, step = edgeStep
        if soil.highest < 0.13 { return out }
        for qz in 0...1 { for qx in 0...1 {
            let left = Double(c.ix) * 96 + Double(qx) * 48, top = Double(c.iz) * 96 + Double(qz) * 48, paths = field.trails.at(left + 24, top + 24)
            if paths == nil && !shore { continue }
            var random = SeededRandom(UInt32(bitPattern: seed(left, top)) ^ 0x9312_7f3b)
            for j in stride(from: 0.0, to: 48, by: step) { for i in stride(from: 0.0, to: 48, by: step) {
                let x = left + i + (0.1 + 0.8 * random.next()) * step, z = top + j + (0.1 + 0.8 * random.next()) * step, chance = random.next()
                var road = Double.infinity
                for s in paths ?? [] { road = min(road, distanceToSegment(x, z, s) - s.r) }
                if road < 1.32 || (!shore && road > 6.8) { continue }
                guard let p = soil.sample(x, z, shore: true), p.y >= 0.14 + 1.58 * p.slope, p.slope <= 0.214 else { continue }
                let coast = p.y < 1.66
                if !coast && road > 6.8 { continue }
                let band = 0.5 + 0.29 * sin(x * 0.171 + z * 0.35) + 0.21 * sin(z * 0.156 - x * 0.36)
                if chance > (coast ? 0.16 + 0.88 * band : 0.42 + 0.58 * band) || !isRural(x, z, field.sites) { continue }
                if !field.isClear(x, z, road: 1.32, house: 11) || field.occupied(x, z, 1.15) { continue }
                if coast && PortSite.all.contains(where: { q in (q.at.x - x) * (q.at.x - x) + (q.at.z - z) * (q.at.z - z) < 3.6 * 3.6 }) { continue }
                let pebble = random.next() < (coast ? 0.22 + 0.38 * (1 - band) : 0.32), size = pebble ? 0.48 + random.next() * 0.74 : 0.64 + random.next() * 0.62
                let kind: GroveKind = pebble ? .shingle : coast ? .rush : .verge
                // A gust carries the outer shoots to 1.17 times the width: they still stay off the road.
                let width = kind == .rush ? min(size, (road - 0.2) / 1.18) : size
                let tint: UInt32 = pebble ? (random.next() > 0.42 ? 0xe2c39d : 0xbcb8ad) : coast ? (band > 0.54 ? 0xd7e4a4 : 0xf9dfac) : 0xe0c27e
                let rise = pebble ? 0.63 + 0.27 * random.next() : coast ? 0.32 + 0.54 * band + 0.32 * random.next() : 0.38 + 0.42 * random.next()
                let yaw = 2 * .pi * random.next(), depth = width * (0.83 + 0.2 * random.next()), light = 0.76 + 0.38 * random.next(), reach = random.next()
                if max(abs(x), abs(z)) > field.half - 1.6 || !isFlat(soil, p, 1, 0, 1.5, 1.5, 0.054) { continue }
                out.append(shoot(p, kind, yaw, width, rise, depth, tint, light, reach))
            } }
        } }
        return out
    }
}

/// What grows around the player now, in lists ready for the shader of the ground cover.
public final class GalileeGrove {
    /// One shape of `galileia.bin` and where to draw it. Trees have two chunks (bark and leaves) with the same places.
    public struct Batch: Sendable {
        public let kind: GroveKind
        /// 0 is the finest.
        public let tier: Int
        public let castsShadow: Bool
        /// The instances shrink to nothing just before this distance.
        public let limit: Double
        public fileprivate(set) var pieces: [CoverInstance] = []
        /// Baked chunks with this name.
        public var name: String { "Bosque / \(kind.name) \(tier)" }
    }

    public let field: GroveField
    public private(set) var batches: [Batch] = []
    /// Changes whenever the pieces do.
    public private(set) var version = 0
    private let ranges: [[Double]], farms: FarmField?, morph: LandBand, radius, lowRadius, edgeRadius: Double, mobile: Bool
    private var first: [Int] = []
    private struct Job { let ix, iz: Int, range: Double, ground, cultivate, edge: Bool }
    private var queue: [Job] = [], cursor = 0, origin = Vec2(.infinity, .infinity), last = Vec2(.infinity, .infinity), changed = false, frames = 0
    var pending: Int { queue.count - cursor }

    /// `mobile` is the profile of the web version on telephones: 378 m of trees instead of 672 m, and no grain fields, which
    /// `fields` turns on by itself. `obstacles` are all houses, doors and stalls; `occupied` says where the trees of the village stand.
    public init(_ galilee: Galilee, obstacles: [Obstacle], mobile: Bool, fields: Bool, occupied: @escaping (_ x: Double, _ z: Double, _ r: Double) -> Bool) {
        self.mobile = mobile
        field = GroveField(galilee.terrain, lanes: galilee.lanes, obstacles: obstacles, occupied: occupied)
        farms = fields ? FarmField(galilee.lanes, sites: field.sites) : nil
        morph = LandBand.all(mobile: mobile)[0]
        radius = mobile ? 378 : 672
        let crops: [[Double]] = fields ? [[28, 78, FarmField.range], [63], [58], [39]] : [[], [], [], []]
        ranges = (mobile ? [[14, 45, 119, 378], [16, 50, 138, 378], [28, 122], [14, 78], [38], [76], [95]]
            : [[24, 79, 203, 672], [27, 88, 226, 672], [47, 206], [27, 142], [69], [138], [184]]) + crops
        lowRadius = max(ranges[GroveKind.brush.rawValue].max()!, ranges[GroveKind.course.rawValue].max()!)
        edgeRadius = 63
        for kind in GroveKind.allCases {
            first.append(batches.count)
            for (tier, range) in ranges[kind.rawValue].enumerated() {
                let shadow: Bool
                switch kind {
                case .olive, .palm: shadow = tier == 0 || (!mobile && tier == 1)
                case .basalt, .grain: shadow = tier == 0
                case .brush, .course: shadow = !mobile && tier == 0
                case .rush: shadow = true
                default: shadow = false
                }
                // Only the last tier shrinks: the longer reach keeps a close crown whole while its shape changes.
                batches.append(Batch(kind: kind, tier: tier, castsShadow: shadow, limit: tier == ranges[kind.rawValue].count - 1 ? range : range * 1.34))
            }
        }
    }

    /// Call it every frame. True when the pieces changed.
    @discardableResult public func update(_ eye: Vec2) -> Bool {
        guard eye.isFinite, field.terrain.region != nil else { return false }
        frames += 1
        if squared(eye, origin) > 23 * 23 { select(eye) }
        var budget = mobile ? 3 : 6, low = mobile ? 1 : 2
        while cursor < queue.count {
            let job = queue[cursor]
            // What is close appears at once, as after a jump.
            if job.range > 55 && (budget <= 0 || (job.ground && low <= 0)) { break }
            let c = field.cell(job.ix, job.iz, keep: true)
            if job.ground { _ = field.carpet(c); low -= 1 }
            if job.cultivate { farms?.prepare(c, edge: job.edge, field) }
            cursor += 1
            budget -= 1
            changed = true
        }
        if squared(eye, last) <= 2.5 * 2.5 && (!changed || (cursor < queue.count && frames % 4 != 0)) { return false }
        last = eye
        changed = false
        for i in batches.indices { batches[i].pieces.removeAll(keepingCapacity: true) }
        for c in field.active.values {
            for p in c.roots { show(p, eye) }
            let d = reach(eye, c.ix, c.iz)
            if let low = c.low, d < lowRadius { for p in low { show(p, eye) } }
            if let rows = c.rows, d < FarmField.range { for p in rows { show(p, eye) } }
            if let edge = c.edge, d < edgeRadius { for p in edge { show(p, eye) } }
        }
        version += 1
        return true
    }

    private func reach(_ p: Vec2, _ ix: Int, _ iz: Int) -> Double {
        let dx = max(0, abs(p.x - (Double(ix) + 0.5) * 96) - 48), dz = max(0, abs(p.z - (Double(iz) + 0.5) * 96) - 48)
        return (dx * dx + dz * dz).squareRoot()
    }

    private func select(_ eye: Vec2) {
        origin = eye
        cursor = 0
        queue.removeAll(keepingCapacity: true)
        let r = radius + 58, side = Int(field.half / 96)
        var kept: [Int: GroveField.Cell] = [:]
        for iz in stride(from: max(-side, bin(eye.z - r, 96)), through: min(side - 1, bin(eye.z + r, 96)), by: 1) {
            for ix in stride(from: max(-side, bin(eye.x - r, 96)), through: min(side - 1, bin(eye.x + r, 96)), by: 1) {
                let range = reach(eye, ix, iz)
                if range > r { continue }
                let ground = range < lowRadius + 48, cultivate = farms != nil && range < FarmField.range + 48, edge = farms != nil && range < edgeRadius + 40
                if let c = field.active[key(ix, iz)] {
                    kept[key(ix, iz)] = c
                    if !ground && range > lowRadius + 96 { c.low = nil }
                    if range > edgeRadius + 80 { c.edge = nil }
                    if (!ground || c.low != nil) && (!cultivate || c.rows != nil) && (!edge || c.edge != nil) { continue }
                }
                queue.append(Job(ix: ix, iz: iz, range: range, ground: ground, cultivate: cultivate, edge: edge))
            }
        }
        field.active = kept
        queue.sort { ($0.range, $0.iz, $0.ix) < ($1.range, $1.iz, $1.ix) }
    }

    private func show(_ p: Stand, _ eye: Vec2) {
        let d = squared(p.at, eye).squareRoot()
        guard let tier = ranges[p.kind.rawValue].firstIndex(where: { d < $0 }) else { return }
        batches[first[p.kind.rawValue] + tier].pieces.append(piece(p, d, batches[first[p.kind.rawValue] + tier].limit, shade: false))
        if p.radius > 0 && d < ranges[GroveKind.contact.rawValue][0] {
            let i = first[GroveKind.contact.rawValue]
            batches[i].pieces.append(piece(p, d, batches[i].limit, shade: true))
        }
    }

    private func piece(_ p: Stand, _ d: Double, _ limit: Double, shade: Bool) -> CoverInstance {
        let y = mix(p.y, p.distantY, smooth(morph.start, morph.end, d)), scale = max(0.015, 1 - smooth(limit * (0.78 + p.reach * 0.11), limit, d))
        let foot = p.kind == .grain ? 1 : scale * (shade ? (p.kind == .basalt ? 3.25 : 6.45) : 1), upright = p.kind.isTree && !shade
        let c = shade ? Float3(1, 1, 1) : linearColor(p.hue) * Float(p.light)
        return CoverInstance(x: Float(p.x), y: Float(y + (shade ? 0.003 : 0)), z: Float(p.z), heading: Float(p.yaw), width: Float(p.wide * foot), height: Float(shade ? 1 : p.tall * scale),
                             depth: Float(p.deep * foot), slopeX: Float(upright ? 0 : p.dx), slopeZ: Float(upright ? 0 : p.dz), r: c.x, g: c.y, b: c.z)
    }
}

extension Stand {
    var at: Vec2 { Vec2(x, z) }
}

extension CoverInstance {
    init(x: Float, y: Float, z: Float, heading: Float, width: Float, height: Float, depth: Float, slopeX: Float, slopeZ: Float, r: Float, g: Float, b: Float) {
        (self.x, self.y, self.z, self.heading, self.width, self.height, self.depth) = (x, y, z, heading, width, height, depth)
        (self.slopeX, self.slopeZ, self.r, self.g, self.b) = (slopeX, slopeZ, r, g, b)
    }
}
