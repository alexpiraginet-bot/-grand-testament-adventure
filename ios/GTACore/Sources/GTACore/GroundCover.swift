// Port of src/ground-cover-layout.ts: stones, straw, leaves, grass and herbs at the edges of the paths. The same tile always grows the same pieces.
import Foundation

public enum CoverKind: Int, CaseIterable, Sendable { case stone, straw, leaf, grass, herb
    public var isPlant: Bool { self == .grass || self == .herb }
    public var name: String { ["stone", "straw", "leaf", "grass", "herb"][rawValue] }
}

public struct CoverSample: Sendable {
    public var kind: CoverKind
    public var x, y, z, slopeX, slopeZ, heading, width, height, depth: Double
    public var hex: UInt32
    public var value: Double
}

/// What keeps the cover away: walls and harbour, doors with their approach, roots and paths.
public struct CoverSite: Sendable {
    public var obstacles, doors: [[Double]]
    public var roots: [[Double]]
    public var routes: [Segment]
    public init(obstacles: [[Double]], doors: [[Double]], roots: [[Double]], routes: [Segment]) {
        (self.obstacles, self.doors, self.roots, self.routes) = (obstacles, doors, roots, routes)
    }
}

public final class CoverField {
    public static let tile = 4.0, spread = 0.4

    private struct Wall { let x, z, hx, hz, c, s: Double; let door: Bool }
    private struct Root { let x, z, r: Double }
    private final class Bin {
        var walls: [Wall] = [], roots: [Root] = [], paths: [Segment] = []
        init(_ b: Bin? = nil) { if let b { (walls, roots, paths) = (b.walls, b.roots, b.paths) } }
    }
    private struct Floor { let y, dx, dz, seam: Double }
    private struct Key: Hashable { let x, z: Int }
    private static let bin = 8.0

    private let terrain: Terrain
    private var bins: [Key: Bin] = [:]
    /// The roads of the region and the lanes of its towns, too long to be kept by squares of 8 m.
    private let lanes: TrailIndex?

    public init(_ terrain: Terrain, _ site: CoverSite, region: Galilee? = nil) {
        self.terrain = terrain
        lanes = region.map { TrailIndex($0.lanes) }
        if let region {
            let count = region.homes.count
            for (i, b) in region.footprints.enumerated() {
                let box = [b.x, b.z, b.hx, b.hz, b.rot]
                if i < count { wall(box, door: false) } else { entry(box) }
            }
            for b in region.stations.flatMap(\.colliders) { wall([b.x, b.z, b.hx, b.hz, b.rot], door: false) }
        }
        for o in site.obstacles { wall(o, door: false) }
        for r in site.roots { insert(r[0], r[1], 4.5, 4.5) { $0.roots.append(Root(x: r[0], z: r[1], r: r[2])) } }
        for s in site.routes + districtStreets { path(s) }
        for y in yards { path(Segment(ax: y.x, az: y.z, bx: y.x, bz: y.z, r: y.radius * 0.91)) }
        for d in site.doors { entry(d) }
        // The approach behind the first bread stall is part of the worn lane.
        path(Segment(ax: -9.46, az: 26.24, bx: -9.1, bz: 35.1, r: 1.12))
    }

    private func insert(_ x: Double, _ z: Double, _ rx: Double, _ rz: Double, _ add: (Bin) -> Void) {
        let size = Self.bin
        for j in Int(floor((z - rz) / size))...Int(floor((z + rz) / size)) {
            for i in Int(floor((x - rx) / size))...Int(floor((x + rx) / size)) {
                let key = Key(x: i, z: j)
                if bins[key] == nil { bins[key] = Bin() }
                add(bins[key]!)
            }
        }
    }

    private func wall(_ o: [Double], door: Bool) {
        let c = cos(o[4]), s = sin(o[4]), hx = o[2], hz = o[3]
        let b = Wall(x: o[0], z: o[1], hx: hx, hz: hz, c: c, s: s, door: door)
        let pad = door ? 1 : hx >= 2 && hz >= 2 ? 8 : 2.6
        insert(b.x, b.z, abs(c) * hx + abs(s) * hz + pad, abs(s) * hx + abs(c) * hz + pad) { $0.walls.append(b) }
    }

    /// The steps of a door and the ground that is trodden in front of them.
    private func entry(_ d: [Double]) {
        wall(d, door: true)
        let frame = Frame(x: d[0], z: d[1], rot: d[4])
        let a = buildingPoint(frame, 0, -d[3]), b = buildingPoint(frame, 0, d[3] + 1.5)
        path(Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: d[2] * 0.92))
    }

    private func path(_ s: Segment) {
        insert((s.ax + s.bx) * 0.5, (s.az + s.bz) * 0.5, abs(s.bx - s.ax) * 0.5 + s.r + 3, abs(s.bz - s.az) * 0.5 + s.r + 3) { $0.paths.append(s) }
    }

    /// The two triangles drawn in each cell, and the distance to the nearest crease.
    private func floorAt(_ x: Double, _ z: Double) -> Floor {
        let t = terrain, u = (x + t.size / 2) / t.step, v = (z + t.size / 2) / t.step
        var i = Int(floor(u)), j = Int(floor(v))
        let wider = t.region != nil && (i < 0 || j < 0 || i >= t.n - 1 || j >= t.n - 1)
        if !wider { (i, j) = (min(t.n - 2, max(0, i)), min(t.n - 2, max(0, j))) }
        let fx = u - Double(i), fz = v - Double(j)
        let a, b, c, d: Double
        if wider {
            let x0 = Double(i) * t.step - t.size / 2, z0 = Double(j) * t.step - t.size / 2
            (a, b) = (t.heightAt(x0, z0), t.heightAt(x0 + t.step, z0))
            (c, d) = (t.heightAt(x0, z0 + t.step), t.heightAt(x0 + t.step, z0 + t.step))
        } else {
            let k = j * t.n + i
            (a, b, c, d) = (Double(t.h[k]), Double(t.h[k + 1]), Double(t.h[k + t.n]), Double(t.h[k + t.n + 1]))
        }
        let lower = fx + fz <= 1
        let dx = lower ? b - a : d - c, dz = lower ? c - a : d - b
        let y = lower ? a + fx * dx + fz * dz : d - (1 - fx) * dx - (1 - fz) * dz
        let seam = min(fx, fz, 1 - fx, 1 - fz, abs(1 - fx - fz) * 0.5.squareRoot()) * t.step
        return Floor(y: y, dx: dx / t.step, dz: dz / t.step, seam: seam)
    }

    private func supported(_ x: Double, _ z: Double, _ p: Floor, _ r: Double, _ tolerance: Double) -> Bool {
        if p.seam >= r { return true }
        for a in [-r, r] {
            for b in [-r, r] where abs(renderedGroundHeight(terrain, x + a, z + b) - (p.y + a * p.dx + b * p.dz)) > tolerance { return false }
        }
        return true
    }

    private func distance(_ x: Double, _ z: Double, _ w: Wall) -> Double {
        let u = x - w.x, v = z - w.z
        let dx = max(0, abs(u * w.c - v * w.s) - w.hx), dz = max(0, abs(u * w.s + v * w.c) - w.hz)
        return (dx * dx + dz * dz).squareRoot() - (w.door ? 0.24 : 0)
    }

    private func fits(_ b: Bin?, _ x: Double, _ z: Double, _ r: Double, plant: Bool) -> Bool {
        guard let b else { return true }
        for w in b.walls where distance(x, z, w) < r { return false }
        for t in b.roots where (t.x - x) * (t.x - x) + (t.z - z) * (t.z - z) < (t.r + r) * (t.r + r) { return false }
        if plant { for s in b.paths where distanceToSegment(x, z, s) < s.r + r { return false } }
        return true
    }

    private static let basalt: [UInt32] = [0x8e877a, 0x817e76, 0xb9a389, 0x716c62, 0x71685e, 0xb19c80, 0xc1b4a1]
    private static let beach: [UInt32] = [0x69635d, 0x4f5352, 0x928c7d, 0x77695c, 0xaba696, 0x7e7568, 0x595552]
    private static let cane: [UInt32] = [0xb78d59, 0xd2af73, 0xa87c49, 0xcba565, 0x977043, 0xc69653]
    private static let leaf: [UInt32] = [0x936132, 0x7f672e, 0x945533, 0x906c38, 0xb17a37, 0x6a6036]
    private static let amber: [UInt32] = [0xb09052, 0xbf9f62, 0x907b47, 0xb29554, 0x947641, 0xcaa967]
    private static let blade: [UInt32] = [0x78783e, 0x858142, 0x6d7334, 0x928d4a, 0x77773b]
    private static let herb: [UInt32] = [0x787c45, 0x5e683a, 0x70783e, 0x696e3b, 0x5d6537, 0x7d7c42]

    private static func smooth(_ a: Double, _ b: Double, _ t: Double) -> Double {
        if t <= a { return 0 }
        if t >= b { return 1 }
        let f = (t - a) / (b - a)
        return f * f * (3 - 2 * f)
    }
    private static func fades(_ a: Double, _ b: Double, _ t: Double) -> Double { 1 - smooth(a, b, t) }

    public func tile(_ ix: Int, _ iz: Int) -> [CoverSample] {
        typealias F = CoverField
        var points: [CoverSample] = []
        let size = F.tile
        let seed = UInt32(truncatingIfNeeded: ix &* 73856093) ^ UInt32(truncatingIfNeeded: iz &* 19349663) ^ 0x5a7de6
        var random = SeededRandom(seed)
        var b = bins[Key(x: Int(floor(Double(ix) * size / F.bin)), z: Int(floor(Double(iz) * size / F.bin)))]
        let middle = Vec2((Double(ix) + 0.5) * size, (Double(iz) + 0.5) * size)
        // A square of four metres, with the whole verge and what its plants spread.
        if let near = lanes?.at(middle.x, middle.z)?.filter({ distanceToSegment(middle.x, middle.z, $0) <= $0.r + 7 }), !near.isEmpty {
            let own = Bin(b)
            own.paths += near
            b = own
        }
        for j in 0..<8 {
            for i in 0..<8 {
                let x = (Double(ix) + (Double(i) + random.next()) / 8) * size, z = (Double(iz) + (Double(j) + random.next()) / 8) * size
                let chance = random.next(), choice = random.next(), big = random.next(), yaw = random.next(), aspect = random.next()
                let tint = random.next(), light = random.next()
                guard terrain.inside(x, z, margin: 1) else { continue }
                let floor_ = floorAt(x, z)
                if floor_.y < 0.024 || floor_.dx * floor_.dx + floor_.dz * floor_.dz > 0.28 * 0.28 { continue }
                var frontage = 10.0, post = 4.0, tree = 5.0, pathway = 4.0, available = 5.0
                if let b {
                    for w in b.walls {
                        let d = distance(x, z, w)
                        available = min(available, d)
                        if available < 0.068 { break }
                        if w.hx >= 2 && w.hz >= 2 { frontage = min(frontage, d) } else if !w.door { post = min(post, d) }
                    }
                    if available < 0.068 { continue }
                    for r in b.roots { tree = min(tree, ((x - r.x) * (x - r.x) + (z - r.z) * (z - r.z)).squareRoot() - r.r) }
                    available = min(available, tree)
                    if available < 0.068 { continue }
                    for s in b.paths { pathway = min(pathway, distanceToSegment(x, z, s) - s.r) }
                }
                // Changes along the wind and across it break up the apron of every building.
                let wave = sin(0.94 * x + 0.66 * z) + 0.63 * sin(2.18 * z - 0.71 * x) + 0.35 * sin(x * 3.9 + 4.77 * z)
                let patch = F.smooth(-0.79, 0.96, wave)
                let shore = F.fades(0.21, 0.96, floor_.y), wash = F.fades(0.055, 0.33, floor_.y)
                let verge = F.fades(0.35, 1.82, abs(pathway - 0.49))
                let root = F.fades(0.25, 3.35, tree), wall = F.fades(0.17, 1.32, frontage), stall = F.fades(0.36, 2.14, post)
                let rural = F.smooth(2, 7.4, frontage) * (1 - stall)
                let sheltered = max(wall, root, stall * 0.7)
                let drift = 0.23 + 0.77 * patch
                let edge = F.smooth(-0.45, 0.48, pathway)
                let growth = F.smooth(0.18, 0.68, pathway) * F.smooth(0.29, 0.86, floor_.y)
                let broken = edge * 0.039 + 0.195 * sheltered + 0.23 * shore + 0.19 * verge
                let stones = 0.028 + broken * (0.48 + 0.52 * patch)
                let stalks = (0.014 + 0.285 * stall + 0.081 * wall + 0.079 * verge + 0.143 * shore) * drift * (1 - wash)
                let leaves = (0.014 + 0.216 * root + 0.096 * wall + 0.027 * edge) * (0.65 + 0.35 * patch) * (1 - shore)
                let sprouts = 0.019 + 0.237 * wall + 0.145 * root + 0.085 * rural + 0.221 * verge
                let green = growth * sprouts * drift * (1 - 0.83 * stall)
                let sum = stones + stalks + leaves + green
                if chance >= sum { continue }
                let s = choice * sum
                let kind: CoverKind = s < stones ? .stone : s < stones + stalks ? .straw : s < stones + stalks + leaves ? .leaf
                    : s < sum - green * (0.16 + 0.17 * root + 0.14 * wall) ? .grass : .herb
                let plant = kind.isPlant, stone = kind == .stone
                let damp = F.fades(0.68, 1.53, floor_.y)
                let dry = light * 0.7 + patch * 0.22 + frontage * 0.012 > 0.3 + 0.42 * damp + 0.16 * root
                let palette: [UInt32]
                switch kind {
                case .stone: palette = shore > 0.42 ? F.beach : F.basalt
                case .grass: palette = dry ? F.amber : F.blade
                case .herb: palette = F.herb
                case .leaf: palette = F.leaf
                case .straw: palette = F.cane
                }
                let hex = palette[min(palette.count - 1, Int(tint * Double(palette.count)))]
                // Smaller, flatter chips survive on the tread. Larger ones collect on the shoulders and above the wet sand.
                let width: Double
                if stone { width = (0.62 + 1.18 * big * big) * (0.73 + 0.37 * edge + 0.26 * shore + 0.14 * sheltered) }
                else if plant { width = (0.73 + 0.83 * big) * (0.96 + 0.12 * rural + 0.11 * verge + 0.06 * wall) }
                else { width = 0.76 + 0.83 * big + 0.29 * stall }
                let depth = width * (0.71 + 0.45 * aspect)
                let height = stone ? width * (0.55 + 0.42 * aspect) : plant ? width * (0.71 + 0.47 * aspect) : width
                let radius = max(width, depth) * (stone ? 0.084 : kind == .straw ? 0.123 : plant ? 0.163 : 0.087)
                let free = plant ? min(available, pathway) : available
                let tolerance = plant ? 0.018 : stone ? 0.007 : 0.002
                if radius > free || !supported(x, z, floor_, radius, tolerance) { continue }
                let heading = kind == .straw ? 0.56 + 0.24 * wave + (yaw - 0.5) * 3.14 : yaw * 2 * .pi
                let value = (0.78 + 0.45 * light) * (1 - 0.29 * wash)
                points.append(CoverSample(kind: kind, x: x, y: floor_.y, z: z, slopeX: floor_.dx, slopeZ: floor_.dz, heading: heading,
                                          width: width, height: height, depth: depth, hex: hex, value: value))
                // Seed heads shed close to the parent and dry fragments settle along the same lee.
                var group = SeededRandom(seed ^ UInt32(truncatingIfNeeded: (j * 8 + i + 1) &* 2654435761))
                let gathered: Double
                if plant { gathered = 0.92 }
                else if stone { gathered = 0.09 + 0.31 * shore + 0.25 * verge }
                else if kind == .straw { gathered = 0.11 + 0.49 * stall + 0.25 * shore }
                else { gathered = 0.16 + 0.54 * root }
                if group.next() > gathered { continue }
                let count = 1 + Int(group.next() * (plant ? 4.4 : stone ? 1.3 : 2.1))
                var angle = group.next() * 2 * .pi
                for _ in 0..<count {
                    angle += 1.67 + group.next() * 1.29
                    let offset = (plant ? 0.106 : stone ? 0.073 : 0.081) + group.next() * (plant ? 0.282 : 0.15)
                    let f = 0.53 + 0.394 * group.next(), r = radius * f
                    let px = x + cos(angle) * offset, pz = z + sin(angle) * offset
                    if offset + r > free && !fits(b, px, pz, r, plant: plant) { continue }
                    let bed = floorAt(px, pz)
                    if bed.y < (plant ? 0.29 : kind == .leaf ? 0.27 : 0.024) || bed.dx * bed.dx + bed.dz * bed.dz > 0.28 * 0.28
                        || !supported(px, pz, bed, r, tolerance) { continue }
                    let spin = (group.next() - 0.5) * (kind == .straw ? 1.95 : 2 * .pi)
                    let color = plant || group.next() > 0.43 ? hex : palette[Int(group.next() * Double(palette.count))]
                    let tall = height * f * (plant ? 0.73 + 0.35 * group.next() : 1)
                    points.append(CoverSample(kind: kind, x: px, y: bed.y, z: pz, slopeX: bed.dx, slopeZ: bed.dz, heading: heading + spin,
                                              width: width * f, height: tall, depth: depth * f, hex: color, value: value * (0.72 + 0.43 * group.next())))
                }
            }
        }
        return points
    }
}

/// 48 bytes, twelve floats: one piece on the ground.
public struct CoverInstance: Sendable {
    public var x, y, z, heading, width, height, depth, slopeX, slopeZ, r, g, b: Float

    init(_ s: CoverSample) {
        let c = linearColor(s.hex) * Float(s.value)
        (x, y, z, heading) = (Float(s.x), Float(s.y), Float(s.z), Float(s.heading))
        (width, height, depth, slopeX, slopeZ) = (Float(s.width), Float(s.height), Float(s.depth), Float(s.slopeX), Float(s.slopeZ))
        (r, g, b) = (c.x, c.y, c.z)
    }
}

/// The pieces around the hero, by kind. New tiles are grown a few at a time, before they come into sight.
public final class GroundCover {
    public let plantRange, dryRange: Double
    public private(set) var pieces = [[CoverInstance]](repeating: [], count: CoverKind.allCases.count)
    /// Changes whenever `pieces` does.
    public private(set) var version = 0
    /// Where the hero stepped a moment ago: the plants there are still pressed.
    public private(set) var wake = Vec2(0, 0)

    private let field: CoverField
    private struct Key: Hashable { let x, z: Int }
    private var tiles: [Key: [(kind: Int, piece: CoverInstance)]] = [:]
    private var drawn: Vec2?
    private var missing = false

    public init(_ field: CoverField, plantRange: Double, dryRange: Double) {
        (self.field, self.plantRange, self.dryRange) = (field, plantRange, dryRange)
    }

    public func update(_ p: Vec2, _ dt: Double) {
        let step = Vec2(p.x - wake.x, p.z - wake.z)
        if dt <= 0 || dt > 0.28 || step.x * step.x + step.z * step.z > 4 { wake = p }
        else {
            let follow = 1 - exp(-dt / 0.155)
            wake = Vec2(wake.x + step.x * follow, wake.z + step.z * follow)
        }
        let first = drawn == nil || distance(drawn!, p) > plantRange
        guard first || missing || distance(drawn!, p) >= 1.45 else { return }
        let radius = plantRange + 1.65 + CoverField.spread, size = CoverField.tile, margin = radius + size
        var budget = first ? Int.max : 3, complete = true, changed = first || distance(drawn!, p) >= 1.45
        for iz in Int(floor((p.z - margin) / size))...Int(floor((p.z + margin) / size)) {
            for ix in Int(floor((p.x - margin) / size))...Int(floor((p.x + margin) / size)) where tiles[Key(x: ix, z: iz)] == nil {
                if budget == 0 { complete = false; continue }
                budget -= 1
                tiles[Key(x: ix, z: iz)] = field.tile(ix, iz).map { ($0.kind.rawValue, CoverInstance($0)) }
                changed = true
            }
        }
        missing = !complete
        guard changed else { return }
        drawn = p
        version += 1
        for k in pieces.indices { pieces[k].removeAll(keepingCapacity: true) }
        let x = Float(p.x), z = Float(p.z)
        let limits = CoverKind.allCases.map { k in Float(pow((k.isPlant ? plantRange : dryRange) + 1.65, 2)) }
        for (key, tile) in tiles {
            let dx = abs(p.x - (Double(key.x) + 0.5) * size), dz = abs(p.z - (Double(key.z) + 0.5) * size)
            if max(dx, dz) > margin + 3 * size { tiles[key] = nil; continue }
            if max(dx, dz) - size > radius { continue }
            for t in tile {
                let u = t.piece.x - x, v = t.piece.z - z
                if u * u + v * v <= limits[t.kind] { pieces[t.kind].append(t.piece) }
            }
        }
    }
}
