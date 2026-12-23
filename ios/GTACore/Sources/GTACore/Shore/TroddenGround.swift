// The ground that feet have worn bare. The web version (src/ground-village.ts) wears 24 m to both sides of every way, also out in the
// open country between the two callings, which leaves a plain of sand where the spring of Galilee has grass. Here the ways beyond the
// beach of the village are paths, with the grass up to their edge; the streets, the walls and the doors keep what they had.
import Foundation

public struct TroddenGround: Sendable {
    public let area: SceneryFile.Soil
    /// Two bytes a texel, as in the file: soil and road, shelter of walls and roots.
    public let texels: [UInt8]

    /// `country`: the ways that become paths. `places`: where people work, bare to a wider reach.
    init(_ file: SceneryFile, streets: [Segment], country: [Segment], places: [Vec2]) {
        area = file.soil
        var texels = [UInt8](file.body[(file.body.startIndex + file.soilTexels.lowerBound)..<(file.body.startIndex + file.soilTexels.upperBound)])
        if !country.isEmpty {
            var fresh = Wear(file.soil, around: country, pad: 45)
            for s in streets { fresh.path(s, 24, 42) }
            // The hamlet by the way of the fishermen has fewer feet than the streets of the village.
            func isTown(_ x: Double, _ z: Double) -> Bool { streets.contains { pathDistance($0, Vec2(x, z)) < 75 } }
            for s in districtStreets {
                if isTown((s.ax + s.bx) / 2, (s.az + s.bz) / 2) { fresh.path(s, 4, 13) } else { fresh.path(s, 0.7, 4.6, torn: 4) }
            }
            for s in country { fresh.path(s, 0.9, 5.4, torn: 5) }
            for p in places { fresh.path(Segment(ax: p.x, az: p.z, bx: p.x, bz: p.z, r: 0), 9, 21, torn: 9) }
            let s = file.solids
            for b in [s.homes, s.village, s.harbor, s.loose, s.later].joined() where b[2] >= 2 && b[3] >= 2 {
                if isTown(b[0], b[1]) { fresh.wall(b, 2.3, 8) } else { fresh.wall(b, 0.5, 3.2, torn: 2.6) }
            }
            for d in s.doors {
                let frame = Frame(x: d[0], z: d[1], rot: d[4]), a = buildingPoint(frame, 0, -d[3]), b = buildingPoint(frame, 0, d[3] + 1.43)
                fresh.path(Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: min(0.78, d[2] * 0.85)), 1.28, 2.44)
            }
            // Never barer than the web version has it.
            for j in fresh.rows {
                for i in fresh.columns {
                    let k = 2 * (j * area.columns + i)
                    if texels[k] <= 127 { texels[k] = min(texels[k], fresh[i, j]) }
                }
            }
        }
        self.texels = texels
    }

    /// From 0 to 1, as the shader reads it.
    public func worn(_ p: Vec2) -> Double {
        let u = (p.x - area.x) / area.width * Double(area.columns) - 0.5, v = (p.z - area.z) / area.depth * Double(area.rows) - 0.5
        let i = Int(u.rounded(.down)), j = Int(v.rounded(.down))
        func texel(_ i: Int, _ j: Int) -> Double { Double(texels[2 * (min(area.rows - 1, max(0, j)) * area.columns + min(area.columns - 1, max(0, i)))]) }
        let fx = u - Double(i), north = mix(texel(i, j), texel(i + 1, j), fx), south = mix(texel(i, j + 1), texel(i + 1, j + 1), fx)
        return clamp(mix(north, south, v - Double(j)) / 127)
    }
}

/// A part of the map, drawn again with the rules of src/ground-village.ts.
private struct Wear {
    let columns, rows: Range<Int>
    private let area: SceneryFile.Soil, step: Double
    private var values: [UInt8]

    init(_ area: SceneryFile.Soil, around ways: [Segment], pad: Double) {
        self.area = area
        step = area.width / Double(area.columns)
        let xs = ways.flatMap { [$0.ax, $0.bx] }, zs = ways.flatMap { [$0.az, $0.bz] }, step = self.step
        func span(_ low: Double, _ high: Double, _ from: Double, _ count: Int) -> Range<Int> {
            let a = max(0, min(count, Int((low - pad - from) / step))), b = max(a, min(count, Int((high + pad - from) / step) + 1))
            return a..<b
        }
        columns = span(xs.min()!, xs.max()!, area.x, area.columns)
        rows = span(zs.min()!, zs.max()!, area.z, area.rows)
        values = [UInt8](repeating: 0, count: columns.count * rows.count)
    }

    subscript(_ i: Int, _ j: Int) -> UInt8 { values[(j - rows.lowerBound) * columns.count + i - columns.lowerBound] }

    private static func fade(_ from: Double, _ to: Double, _ d: Double) -> Double { 1 - ease((d - from) / (to - from)) }

    private mutating func wear(_ x: Double, _ z: Double, _ rx: Double, _ rz: Double, _ depth: (Double, Double) -> Double) {
        let left = max(columns.lowerBound, Int((x - rx - area.x) / step)), right = min(columns.upperBound, Int((x + rx - area.x) / step) + 2)
        let top = max(rows.lowerBound, Int((z - rz - area.z) / step)), bottom = min(rows.upperBound, Int((z + rz - area.z) / step) + 2)
        guard left < right, top < bottom else { return }
        for j in top..<bottom {
            for i in left..<right {
                let k = (j - rows.lowerBound) * columns.count + i - columns.lowerBound
                let value = UInt8(127 * max(0, min(1, depth(area.x + (Double(i) + 0.5) * step, area.z + (Double(j) + 0.5) * step))))
                if value > values[k] { values[k] = value }
            }
        }
    }

    /// Bare up to `core` metres from the edge of a way and overgrown from `outer` on. `torn`: by how much that edge wanders.
    mutating func path(_ s: Segment, _ core: Double, _ outer: Double, torn: Double = 0) {
        let dx = s.bx - s.ax, dz = s.bz - s.az, inverse = 1 / max(1e-6, dx * dx + dz * dz), pad = s.r + outer + torn / 2
        wear((s.ax + s.bx) / 2, (s.az + s.bz) / 2, abs(dx) / 2 + pad, abs(dz) / 2 + pad) { x, z in
            let t = max(0, min(1, ((x - s.ax) * dx + (z - s.az) * dz) * inverse)), u = x - s.ax - dx * t, v = z - s.az - dz * t
            let d = (u * u + v * v).squareRoot() - s.r
            return d >= outer + torn / 2 ? 0 : Self.fade(core, outer, Self.tear(d, x, z, torn))
        }
    }

    mutating func wall(_ o: [Double], _ core: Double, _ outer: Double, torn: Double = 0) {
        let c = cos(o[4]), s = sin(o[4]), hx = o[2], hz = o[3], pad = outer + torn / 2
        wear(o[0], o[1], abs(c) * hx + abs(s) * hz + pad, abs(s) * hx + abs(c) * hz + pad) { x, z in
            let dx = x - o[0], dz = z - o[1], u = max(0, abs(dx * c - dz * s) - hx), v = max(0, abs(dx * s + dz * c) - hz)
            return Self.fade(core, outer, Self.tear((u * u + v * v).squareRoot(), x, z, torn))
        }
    }

    private static func tear(_ d: Double, _ x: Double, _ z: Double, _ torn: Double) -> Double {
        torn == 0 ? d : d + (Meadow.noise(Vec2(x, z), 0.17, 311) * 0.7 + Meadow.noise(Vec2(x, z), 0.61, 59) * 0.3 - 0.5) * torn
    }
}

extension Cafarnaum {
    /// The worn ground of the village, with paths instead of plains where the story leaves it.
    public func trodden(_ file: SceneryFile) -> TroddenGround {
        let points = terrain.meta.points, beach = WorldMeta.point(points.beach)
        let last = routes.firstIndex { $0.bx == beach.x && $0.bz == beach.z } ?? routes.count - 1
        return TroddenGround(file, streets: Array(routes[...last]), country: Array(routes[(last + 1)...]), places: [points.simao, points.barco_margem].map(WorldMeta.point))
    }
}
