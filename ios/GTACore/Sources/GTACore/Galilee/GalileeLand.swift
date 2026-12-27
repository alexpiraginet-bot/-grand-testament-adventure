// The ground of the region around the square of the village: port of src/galilee-land-grid.ts, galilee-land.ts and
// galilee-land-scenery.ts. 1584 patches of 768 m in 100 sections, each patch with a cell of 12 to 192 m by its distance.
// Neighbours meet without cracks or skirts, and a vertex slides to the coarser shape before its patch changes.
// With the wider land there is no such square: 56 by 56 patches go with him, one level coarser at the far end, and what he leaves
// behind is built again before him.
import Foundation

/// Seventy-two bytes, eighteen floats. Colours are linear.
public struct LandVertex: Equatable, Sendable {
    public var px, py, pz, nx, ny, nz, u, v, r, g, b: Float
    /// Colour of the slope seen from afar, and how much of it: zero at the lake.
    public var hillR, hillG, hillB, hillA: Float
    /// The vertex shader adds `rise * smoothstep(start, end, d)` to `py`, with d the distance on the plane to the eye.
    public var rise, start, end: Float
    static let zero = LandVertex(px: 0, py: 0, pz: 0, nx: 0, ny: 1, nz: 0, u: 0, v: 0, r: 0, g: 0, b: 0, hillR: 0, hillG: 0, hillB: 0, hillA: 0, rise: 0, start: 0, end: 1)
}

/// Distances of a level of detail: where its vertices begin and end sliding, and up to where its patches are kept.
public struct LandBand: Sendable {
    public let start, end, load: Double
    /// `mobile` is the profile of the web version on telephones.
    public static func all(mobile: Bool) -> [LandBand] {
        let v: [(Double, Double, Double)] = mobile ? [(172, 258, 372), (580, 855, 1005), (1700, 2250, 2450), (3860, 4920, 5200)]
            : [(310, 530, 656), (1040, 1550, 1740), (2580, 3750, 4060), (5900, 7900, 8300)]
        return v.map { LandBand(start: $0.0, end: $0.1, load: $0.2) }
    }
    /// The far end of the wider land, where the haze already hides most of it.
    static func last(mobile: Bool) -> LandBand { mobile ? LandBand(start: 7800, end: 9400, load: 9900) : LandBand(start: 11200, end: 13400, load: 14000) }
}

public final class GalileeLand {
    public static let half = 15360.0, core = 1536.0, patch = 768.0, scenery = 3072.0
    static let steps = [12, 24, 48, 96, 192, 384], rings = [72.0, 216, 432, 792, 1176, 1632, 2256, 3072], group = 4

    /// Sixteen patches, drawn at once. Upload it again when `revision` changes.
    public struct Section: Sendable {
        public let id: Int
        public fileprivate(set) var vertices: [LandVertex] = []
        public fileprivate(set) var indices: [UInt32] = []
        public fileprivate(set) var low = Float3(0, 0, 0), high = Float3(0, 0, 0)
        /// The ground of each few cells, wherever it slides.
        public fileprivate(set) var parts = MeshParts()
        /// Only the near sections cast shadows.
        public fileprivate(set) var castsShadow = false
        public fileprivate(set) var revision = 0
        var tiles: [Int] = []
    }

    struct Patch {
        let id, section: Int
        var x, z: Int
        var level = 4, next = 4, sides = -1
        var vertices: [LandVertex] = [], indices: [UInt32] = []
        var parts: [MeshParts.Part] = []
        var bottom = Double.infinity, top = -Double.infinity
    }

    public private(set) var sections: [Section] = []
    public let bands: [LandBand]
    private let terrain: Terrain, hills: [[Int16]], budget: Int
    /// Patches on a side, and whether they go with him.
    private let width: Int, isEndless: Bool
    /// Column and row of the first patch, counted from the middle of the world.
    private var first = (x: 0, z: 0)
    private var rim: [Int: LandVertex] = [:]
    private(set) var grid: [Patch?] = []
    private var x = 0.0, z = 0.0, queue: [Int] = [], cursor = 0
    /// Patches that still have to change; a finished land has none.
    var pending: Int { queue.count - cursor }

    /// `village` is the drawn ground of the village (`WorldMeshes.ground`): its outer vertices give the light and the colour of the
    /// common border. `eye` is where the player begins.
    public init(_ galilee: Galilee, village: [MeshChunk], mobile: Bool, at eye: Vec2 = Vec2(0, 0)) {
        terrain = galilee.terrain
        hills = galilee.hills
        isEndless = terrain.wider != nil
        bands = LandBand.all(mobile: mobile) + (isEndless ? [LandBand.last(mobile: mobile)] : [])
        budget = mobile ? 550 : 980
        width = isEndless ? 56 : 40
        readRim(village)
        let w = width
        first = isEndless ? (Self.first(eye.x, w), Self.first(eye.z, w)) : (-20, -20)
        for row in 0..<w { for col in 0..<w {
            let x = Self.place(col, from: first.x, w) * 768, z = Self.place(row, from: first.z, w) * 768
            grid.append(Self.isVillage(x, z) ? nil : Patch(id: row * w + col, section: row / Self.group * (w / Self.group) + col / Self.group, x: x, z: z))
        } }
        (x, z) = (eye.x, eye.z)
        var known: [Int: Int] = [:]
        for i in grid.indices {
            guard let t = grid[i] else { continue }
            grid[i]!.level = level(distance(t, x, z))
            grid[i]!.next = grid[i]!.level
            if known[t.section] == nil {
                known[t.section] = sections.count
                sections.append(Section(id: t.section))
            }
            sections[known[t.section]!].tiles.append(i)
        }
        // A section that lies under the village now may lie elsewhere later.
        if isEndless {
            sections = (0..<w / Self.group * (w / Self.group)).map { Section(id: $0) }
            for i in 0..<w * w { sections[i / w / Self.group * (w / Self.group) + i % w / Self.group].tiles.append(i) }
        }
        for i in grid.indices where grid[i] != nil { build(i, sides: edgeCode(i)) }
        for i in sections.indices { join(i) }
    }

    /// Call it every frame. Returns the positions in `sections` of those that changed.
    public func update(_ p: Vec2) -> [Int] {
        guard p.x.isFinite, p.z.isFinite else { return [] }
        var touched: [Int] = [], dirty = Set<Int>()
        func change(_ i: Int) {
            guard var t = grid[i], t.level != t.next else { return }
            t.level = t.next
            (t.vertices, t.indices, t.sides) = ([], [], -1)
            grid[i] = t
            touched.append(i)
            for side in 0..<4 { if let o = neighbour(i, side), grid[o] != nil { touched.append(o) } }
        }
        let emptied = isEndless ? slide(p, &touched) : []
        if !((x - p.x) * (x - p.x) + (z - p.z) * (z - p.z) < 256) { select(p, change) }
        var left = budget
        while cursor < queue.count {
            let i = queue[cursor], n = 768 / Self.steps[grid[i]!.next] + 1, cost = n * n
            if !touched.isEmpty && cost > left { break }
            change(i)
            cursor += 1
            left -= cost
        }
        if touched.isEmpty && emptied.isEmpty { return [] }
        dirty.formUnion(emptied)
        for i in Set(touched) {
            let sides = edgeCode(i)
            if grid[i]!.sides == sides { continue }
            build(i, sides: sides)
            dirty.insert(grid[i]!.section)
        }
        // Both sides of a changed border appear in the same frame.
        let changed = sections.indices.filter { dirty.contains(sections[$0].id) }
        for i in changed { join(i) }
        return changed
    }

    // MARK: The land that goes with him

    /// Whole sections, so that one is drawn again only when all of it moved.
    private static func first(_ v: Double, _ width: Int) -> Int { Int((v / (patch * Double(group))).rounded()) * group - width / 2 }
    private static func wrap(_ v: Int, _ width: Int) -> Int { ((v % width) + width) % width }
    /// The column of the world that a column of the grid holds: the same patch keeps its place while it is in reach.
    private static func place(_ slot: Int, from first: Int, _ width: Int) -> Int { first + wrap(slot - width / 2 - first, width) }
    private static func isVillage(_ x: Int, _ z: Int) -> Bool { x >= -1536 && z >= -1536 && x < 1536 && z < 1536 }

    /// Gives the patches that he left behind their new places before him. Returns the sections that changed.
    private func slide(_ p: Vec2, _ touched: inout [Int]) -> Set<Int> {
        let w = width, next = (x: Self.first(p.x, w), z: Self.first(p.z, w))
        // Half a section of play: walking to and fro over a border does not build it again each time.
        let far = max(abs(p.x - Double(first.x + w / 2) * 768), abs(p.z - Double(first.z + w / 2) * 768))
        if next == first || far < 2300 { return [] }
        first = next
        var moved = Set<Int>(), ids: [Int] = []
        for row in 0..<w { for col in 0..<w {
            let x = Self.place(col, from: next.x, w) * 768, z = Self.place(row, from: next.z, w) * 768, i = row * w + col
            if let t = grid[i], t.x == x, t.z == z { continue }
            if grid[i] == nil && Self.isVillage(x, z) { continue }
            let section = row / Self.group * (w / Self.group) + col / Self.group
            moved.insert(section)
            ids.append(i)
            guard !Self.isVillage(x, z) else { grid[i] = nil; continue }
            var t = Patch(id: i, section: section, x: x, z: z)
            t.level = level(distance(t, p.x, p.z))
            t.next = t.level
            grid[i] = t
        } }
        for i in ids {
            if grid[i] != nil { touched.append(i) }
            for side in 0..<4 { if let o = neighbour(i, side), grid[o] != nil { touched.append(o) } }
        }
        // What was waiting may be another place now.
        x = .infinity
        return moved
    }

    private func level(_ d: Double) -> Int { bands.firstIndex { d < $0.load } ?? bands.count }

    private func distance(_ t: Patch, _ x: Double, _ z: Double) -> Double {
        let dx = max(Double(t.x) - x, x - Double(t.x) - Self.patch, 0), dz = max(Double(t.z) - z, z - Double(t.z) - Self.patch, 0)
        return (dx * dx + dz * dz).squareRoot()
    }

    private func select(_ p: Vec2, _ change: (Int) -> Void) {
        (x, z) = (p.x, p.z)
        cursor = 0
        var waiting: [(id: Int, priority: Double)] = []
        for i in grid.indices {
            guard let t = grid[i] else { continue }
            let d = distance(t, x, z), next = level(d)
            grid[i]!.next = next
            if next == t.level || (next > t.level && d < bands[t.level].load + 96) { continue }
            // After a jump the ground under him is exact at once, and fine patches left far behind go at once.
            if d < 160 || (t.level < 2 && next >= t.level + 2) { change(i); continue }
            waiting.append((i, next < t.level ? d : next >= t.level + 2 ? -d : 100_000 - d))
        }
        queue = waiting.sorted { ($0.priority, $0.id) < ($1.priority, $1.id) }.map(\.id)
    }

    // MARK: Patches

    /// West, south, east, north; nil beyond the map.
    private func neighbour(_ id: Int, _ side: Int) -> Int? {
        if isEndless {
            // The two edges of the grid touch in memory, not in the world.
            let col = Self.place(id % width, from: first.x, width) + [-1, 0, 1, 0][side], row = Self.place(id / width, from: first.z, width) + [0, 1, 0, -1][side]
            guard col >= first.x, col < first.x + width, row >= first.z, row < first.z + width else { return nil }
            return Self.wrap(row + width / 2, width) * width + Self.wrap(col + width / 2, width)
        }
        switch side {
        case 0: return id % width > 0 ? id - 1 : nil
        case 1: return id < width * (width - 1) ? id + width : nil
        case 2: return id % width < width - 1 ? id + 1 : nil
        default: return id >= width ? id - width : nil
        }
    }

    /// How many levels finer each neighbour is. The village counts as the finest.
    private func edgeCode(_ i: Int) -> Int {
        var packed = 0
        for side in 0..<4 {
            guard let o = neighbour(i, side) else { continue }
            packed |= max(0, grid[i]!.level - (grid[o]?.level ?? 0)) << (side * 3)
        }
        return packed
    }

    /// Two triangles in a regular cell, as in the village. Next to a finer neighbour a fan of triangles meets all its points.
    private func build(_ id: Int, sides: Int) {
        var t = grid[id]!
        let step = Self.steps[t.level], n = 768 / step, row = n + 1
        let split = (0..<4).map { 1 << ((sides >> (3 * $0)) & 7) }
        t.sides = sides
        t.indices.removeAll(keepingCapacity: true)
        func point(_ x: Int, _ z: Int) -> Int {
            let v = vertex(x, z), y = Double(v.py), other = Double(v.py + v.rise)
            (t.bottom, t.top) = (min(t.bottom, y, other), max(t.top, y, other))
            t.vertices.append(v)
            return t.vertices.count - 1
        }
        if t.vertices.isEmpty {
            (t.bottom, t.top) = (.infinity, -.infinity)
            t.vertices.reserveCapacity(row * row + 4 * n)
            for z in 0...n { for x in 0...n { _ = point(t.x + x * step, t.z + z * step) } }
        } else {
            t.vertices.removeSubrange((row * row)...)
        }
        // Sixteen cells on a side go together, and the hills around the map by themselves.
        let across = max(1, n / 16)
        var squares = [[UInt32]](repeating: [], count: across * across + 1), square = 0
        for i in squares.indices.dropLast() { squares[i].reserveCapacity(6 * 16 * 16) }
        func add(_ a: Int, _ b: Int, _ c: Int) {
            squares[square].append(UInt32(a)); squares[square].append(UInt32(b)); squares[square].append(UInt32(c))
        }
        func fan(_ mid: Int, _ a: Int, _ b: Int, _ count: Int, _ dx: Int, _ dz: Int) {
            var last = a
            let x = Int(t.vertices[a].px), z = Int(t.vertices[a].pz)
            for k in 1...count {
                let v = k == count ? b : point(x + dx * k / count, z + dz * k / count)
                add(mid, last, v)
                last = v
            }
        }
        for z in 0..<n { for x in 0..<n {
            let a = z * row + x, b = a + 1, c = a + row, d = c + 1
            square = z * across / n * across + x * across / n
            let west = x == 0 ? split[0] : 1, south = z == n - 1 ? split[1] : 1, east = x == n - 1 ? split[2] : 1, north = z == 0 ? split[3] : 1
            if west + south + east + north == 4 {
                add(a, c, b)
                add(c, d, b)
                continue
            }
            let mid = point(t.x + x * step + step / 2, t.z + z * step + step / 2)
            fan(mid, a, c, west, 0, step)
            fan(mid, c, d, south, step, 0)
            fan(mid, d, b, east, 0, -step)
            fan(mid, b, a, north, -step, 0)
        } }
        // Beyond the surveyed square: eight rings of hills, only seen.
        square = across * across
        let border = [t.x == -15360, t.z + 768 == 15360, t.x + 768 == 15360, t.z == -15360]
        for side in 0..<4 where border[side] && !isEndless {
            let start = [0, n * row, row * row - 1, n][side], delta = [row, 1, -row, -1][side]
            var inner = start, stride = delta
            for ring in Self.rings.indices {
                let next = t.vertices.count
                for k in 0...n {
                    let a = inner + k * stride, b = t.vertices.count, v = scenic(t.vertices[start + k * delta], ring, side)
                    (t.bottom, t.top) = (min(t.bottom, Double(v.py)), max(t.top, Double(v.py)))
                    t.vertices.append(v)
                    if k == 0 { continue }
                    add(a, a - stride, b - 1)
                    add(a, b - 1, b)
                }
                (inner, stride) = (next, 1)
            }
        }
        t.parts.removeAll(keepingCapacity: true)
        for s in squares where !s.isEmpty {
            var low = Float3(repeating: .infinity), high = Float3(repeating: -.infinity)
            for i in s {
                let v = t.vertices[Int(i)]
                low = pointwiseMin(low, Float3(v.px, min(v.py, v.py + v.rise), v.pz))
                high = pointwiseMax(high, Float3(v.px, max(v.py, v.py + v.rise), v.pz))
            }
            t.parts.append(.init(t.indices.count..<t.indices.count + s.count, Bulk(low: low - Float3(repeating: 0.02), high: high + Float3(repeating: 0.02))))
            t.indices += s
        }
        grid[id] = t
    }

    private func join(_ i: Int) {
        var s = sections[i], bottom = Double.infinity, top = -Double.infinity
        var x0 = Double.infinity, z0 = Double.infinity, x1 = -Double.infinity, z1 = -Double.infinity
        s.vertices.removeAll(keepingCapacity: true)
        s.indices.removeAll(keepingCapacity: true)
        s.castsShadow = false
        var parts: [MeshParts.Part] = []
        for id in s.tiles {
            guard let t = grid[id] else { continue }
            let first = UInt32(s.vertices.count), before = s.indices.count
            for p in t.parts { parts.append(.init(p.indices.lowerBound + before..<p.indices.upperBound + before, p.bulk)) }
            s.vertices += t.vertices
            for k in t.indices { s.indices.append(k + first) }
            (bottom, top) = (min(bottom, t.bottom), max(top, t.top))
            (x0, z0) = (min(x0, Double(t.x)), min(z0, Double(t.z)))
            (x1, z1) = (max(x1, Double(t.x) + Self.patch), max(z1, Double(t.z) + Self.patch))
            s.castsShadow = s.castsShadow || t.level <= 1
        }
        if !isEndless && (x0 == -Self.half || z0 == -Self.half || x1 == Self.half || z1 == Self.half) {
            let k = 1 + Self.scenery / Self.half
            (x0, z0, x1, z1) = (min(x0, x0 * k), min(z0, z0 * k), max(x1, x1 * k), max(z1, z1 * k))
        }
        s.low = Float3(Float(x0), Float(bottom - 0.02), Float(z0))
        s.high = Float3(Float(x1), Float(top + 0.02), Float(z1))
        s.parts = MeshParts(parts)
        s.revision += 1
        sections[i] = s
    }

    // MARK: Vertices

    /// Both sides of a border use the same samples, so light, colour and sliding agree there.
    private func vertex(_ x: Int, _ z: Int) -> LandVertex {
        let px = Double(x), pz = Double(z), y = terrain.heightAt(px, pz), far = max(abs(x), abs(z)), edge = far == 1536
        let west = terrain.heightAt(px - 24, pz), east = terrain.heightAt(px + 24, pz)
        let north = terrain.heightAt(px, pz - 24), south = terrain.heightAt(px, pz + 24)
        var v: LandVertex
        if edge, let own = rim[x + z * 65536] {
            v = own
        } else {
            let dx = (east - west) / (abs(x) == 15360 && !isEndless ? 24 : 48), dz = (south - north) / (abs(z) == 15360 && !isEndless ? 24 : 48)
            v = Self.shade(px, y, pz, dx, dz, (west + east + north + south - 4 * y) / 96)
        }
        let gx = x / 12, gz = z / 12, q = gx | gz, b = q & -q
        (v.rise, v.start, v.end) = (0, 0, 1)
        // The coarsest points belong to every level: 192 m on the closed land, 384 m on the endless one.
        if edge || b == 0 || b >= 1 << bands.count { return v }
        // Born at this step, the point is the middle of a coarser edge or of its diagonal.
        let step = Double(b * 12), band = bands[b.trailingZeroBitCount]
        let sx = gx & b != 0 ? step : 0, sz = gz & b != 0 ? step : 0
        let parent: Double
        if step == 24 && sz == 0 { parent = (west + east) * 0.5 }
        else if step == 24 && sx == 0 { parent = (north + south) * 0.5 }
        else { parent = (terrain.heightAt(px - sx, pz + sz) + terrain.heightAt(px + sx, pz - sz)) * 0.5 }
        (v.rise, v.start, v.end) = (Float(parent - y), Float(band.start), Float(band.end))
        return v
    }

    static func shade(_ x: Double, _ y: Double, _ z: Double, _ dx: Double, _ dz: Double, _ hollow: Double) -> LandVertex {
        func smooth(_ v: Double, _ lo: Double, _ hi: Double) -> Double { ease((v - lo) / (hi - lo)) }
        let slope2 = dx * dx + dz * dz, inv = 1 / (1 + slope2).squareRoot(), slope = slope2.squareRoot()
        // From the place alone, never from the patch or its level.
        var seed = UInt32(truncatingIfNeeded: Int(x)) &* 0x27d4_eb2d ^ UInt32(truncatingIfNeeded: Int(z)) &* 0x85eb_ca6b
        seed = (seed ^ (seed >> 15)) &* 0x7feb_352d
        let patch = Double(Int32(bitPattern: seed ^ (seed >> 16))) / 2147483648
        let grass = smooth(hollow * 0.64 + dz * 0.115 + 0.015 * patch, -0.036, 0.023)
        let rock = smooth(slope - 0.1 * grass - 0.47 * hollow, 0.115, 0.325)
        let high = smooth(y, 110, 690), dry = smooth(y, 1, 6)
        let scale = 1 + patch * 0.065 - min(0.18, max(-0.16, hollow * 2.7))
        let r = mix(0.57, mix(0.428 - 0.168 * grass, 0.115, rock * 0.85), dry) * scale
        let g = mix(0.464, mix(0.342 - 0.10 * grass, 0.091, rock * 0.85), dry) * scale
        let b = mix(0.274, mix(0.15 - 0.065 * grass, 0.075, rock * 0.85), dry) * scale
        let hr = mix(mix(0.19 - 0.024 * high, 0.054, grass), 0.273, rock) * scale
        let hg = mix(mix(0.13 + 0.011 * high, 0.08, grass), 0.206, rock) * scale
        let hb = mix(mix(0.071 - 0.012 * high, 0.035, grass), 0.138, rock) * scale
        return LandVertex(px: Float(x), py: Float(y), pz: Float(z), nx: Float(-dx * inv), ny: Float(inv), nz: Float(-dz * inv),
                          u: Float(x / 3.6), v: Float(-z / 3.6), r: Float(r), g: Float(g), b: Float(b),
                          hillR: Float(hr), hillG: Float(hg), hillB: Float(hb), hillA: Float(smooth(y, 1.2, 4.7 + patch * 1.6)), rise: 0, start: 0, end: 1)
    }

    private func hill(_ ring: Int, _ side: Int, _ x: Double, _ z: Double) -> Double {
        let u = clamp(((side % 2 == 0 ? z : x) + 15360) / 96, 0, 320), i = min(319, Int(u)), line = hills[4 * ring + side]
        return Double(line[i]) + (Double(line[i + 1]) - Double(line[i])) * (u - Double(i))
    }

    private func scenic(_ base: LandVertex, _ ring: Int, _ edge: Int) -> LandVertex {
        let x = Double(base.px), y = Double(base.py), z = Double(base.pz), d = Self.rings[ring], scale = 1 + d / Self.half
        let side = abs(x) == Self.half && abs(z) == Self.half ? (x < 0 ? 0 : 2) : edge
        let profile = hill(ring, side, x, z)
        let slope = -(Double(base.nx) * x + Double(base.nz) * z) / (Self.half * Double(base.ny))
        let tangent = y + clamp(slope * d, -24, 24), height = ring == 0 ? mix(tangent, profile, 0.7) : profile
        let inner = ring > 0 ? hill(ring - 1, side, x, z) : y, outer = ring < 7 ? hill(ring + 1, side, x, z) : profile
        let previous = d - (ring > 0 ? Self.rings[ring - 1] : 0), next = (ring < 7 ? Self.rings[ring + 1] : d + previous) - d
        let alongX = side % 2 == 1
        let before = hill(ring, side, alongX ? x - 96 : x, alongX ? z : z - 96), after = hill(ring, side, alongX ? x + 96 : x, alongX ? z : z + 96)
        let across = (after - before) / (192 * scale), radial = (outer - inner) / (previous + next)
        let dx = alongX ? across : (radial * Self.half - z * across) / x
        let dz = alongX ? (radial * Self.half - x * across) / z : across
        let bend = (after + before - profile * 2) / (96 * scale)
        let hollow = (bend + (outer - profile) / next - (profile - inner) / previous) * 0.25
        return Self.shade(Double(Float(x * scale)), height, Double(Float(z * scale)), dx, dz, hollow)
    }

    // MARK: The border with the village

    private func readRim(_ village: [MeshChunk]) {
        let tint = villageHillside(terrain), n = terrain.n
        for v in village.lazy.flatMap(\.vertices) {
            let x = Int(v.px), z = Int(v.pz)
            guard max(abs(x), abs(z)) == 1536 else { continue }
            let i = ((z + 1536) / 12 * n + (x + 1536) / 12) * 4
            func hill(_ k: Int) -> Float { Float(tint[i + k]) / 255 }
            rim[x + z * 65536] = LandVertex(px: v.px, py: v.py, pz: v.pz, nx: v.nx, ny: v.ny, nz: v.nz, u: v.px / 3.6, v: -v.pz / 3.6, r: v.r, g: v.g, b: v.b,
                                            hillR: hill(0), hillG: hill(1), hillB: hill(2), hillA: hill(3), rise: 0, start: 0, end: 1)
        }
    }
}

/// A piece of ground ready for `landVertex` in Shaders.metal.
public struct LandMesh: Sendable {
    public let vertices: [LandVertex], indices: [UInt32]
    public let bulk: Bulk
}

extension WorldMeshes {
    /// The ground of the village in the records of the region, with the colour of its slopes seen from afar. It never changes shape.
    public static func land(_ chunks: [MeshChunk], _ t: Terrain) -> [LandMesh] {
        let tint = villageHillside(t), half = Float(t.size / 2), step = Float(t.step)
        return chunks.map { chunk in
            let vertices = chunk.vertices.map { v -> LandVertex in
                let col = Int(((v.px + half) / step).rounded()), row = Int(((v.pz + half) / step).rounded()), i = (row * t.n + col) * 4
                func hill(_ k: Int) -> Float { Float(tint[i + k]) / 255 }
                return LandVertex(px: v.px, py: v.py, pz: v.pz, nx: v.nx, ny: v.ny, nz: v.nz, u: v.u, v: v.v, r: v.r, g: v.g, b: v.b,
                                  hillR: hill(0), hillG: hill(1), hillB: hill(2), hillA: hill(3), rise: 0, start: 0, end: 1)
            }
            return LandMesh(vertices: vertices, indices: chunk.indices, bulk: chunk.bulk)
        }
    }
}

/// Colour of the slopes of the village seen from afar, four bytes for each point of its grid: linear colour and amount. Port of
/// `terrainHills` in src/far-surface.ts. The original mixes it in from 152 to 390 m, by at most 75 %.
public func villageHillside(_ t: Terrain) -> [UInt8] {
    let n = t.n, step = t.step
    let dry = linearColor(0x76634a), leaf = linearColor(0x414f36), stone = linearColor(0x8f7e68), high = linearColor(0x776947)
    var random = SeededRandom(6248), out = [UInt8](repeating: 0, count: n * n * 4)
    func h(_ i: Int) -> Double { Double(t.h[i]) }
    func smooth(_ v: Double, _ lo: Double, _ hi: Double) -> Double { ease((v - lo) / (hi - lo)) }
    func gradient(_ a: Double, _ y: Double, _ b: Double) -> Double { a < 0 ? (b < 0 ? 0 : b - y) : b < 0 ? y - a : (b - a) * 0.5 }
    func trough(_ a: Double, _ y: Double, _ b: Double) -> Double { min(a, b) < 0 ? 0 : a + b - 2 * y }
    for i in 0..<n * n {
        let y = h(i), patch = random.next() * 2 - 1
        if y < 0 { continue }
        let cx = i % n, cz = i / n
        let left = cx > 0 ? h(i - 1) : -1, right = cx < n - 1 ? h(i + 1) : -1, north = cz > 0 ? h(i - n) : -1, south = cz < n - 1 ? h(i + n) : -1
        let dx = gradient(left, y, right) / step, dz = gradient(north, y, south) / step, slope = (dx * dx + dz * dz).squareRoot()
        let local = (trough(left, y, right) + trough(north, y, south)) / (4 * step)
        var basin = local
        if cx >= 4 && cz >= 4 && cx < n - 4 && cz < n - 4 {
            basin = (trough(h(i - 4), y, h(i + 4)) + trough(h(i - n * 4), y, h(i + n * 4))) / (16 * step)
        }
        let hollow = 0.35 * local + 0.42 * basin, uplands = smooth(y, 110, 690)
        let wet = hollow + 0.12 * dz + 0.008 * uplands + patch * 0.018 + 0.004 * (1 - smooth(y, 7, 90))
        let greens = smooth(wet, -0.034, 0.027), rock = smooth(slope - 0.093 * greens - 0.5 * hollow, 0.13, 0.33)
        var c = dry + (high - dry) * Float(uplands * 0.8)
        c += (leaf - c) * Float(greens)
        c += (stone - c) * Float(rock * 0.84)
        c *= Float(1 + clamp(-2.7 * hollow + patch * 0.07, -0.23, 0.22))
        // Clear of the floor of the village, which has its own soil: x -432, z -176, 608 by 768 m.
        let x = Double(cx) * step - t.size / 2, z = Double(cz) * step - t.size / 2
        let away = max(-432 - x, x - 176, -176 - z, z - 592), amount = smooth(y, 1.2, 4.7 + patch * 1.6) * smooth(away, step, step + 80)
        for (k, v) in [Double(c.x), Double(c.y), Double(c.z), amount].enumerated() { out[i * 4 + k] = UInt8((clamp(v) * 255 + 0.5).rounded(.down)) }
    }
    return out
}
