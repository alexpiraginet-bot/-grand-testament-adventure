// The roads as a picture for the shader of the ground: port of `paintRoads` in src/galilee-land-surface.ts. Only the squares of
// the map that a road crosses have a page in the picture, so the 30 km fit in one texture and no path is drawn over the ground.
import Foundation

public struct RoadField: Sendable {
    /// Side of a square in metres, squares on each side of the map, texels of a page without and with its margin.
    public let page, count, resolution, stride: Int
    /// Half the side of the map. Beyond it there is no road.
    public let half: Double
    /// `count` x `count`, two bytes: column and row of the page. Zero has no road. Read it without filtering.
    public private(set) var lookup: [UInt8]
    /// `size` x `size`, one byte: how much road. Read it with linear filtering and without smaller levels.
    public let size: Int
    public private(set) var coverage: [UInt8]
    public let segments, pages: Int
    static let gutter = 2
    /// The margin that this picture has.
    private var margin: Int { (stride - resolution) / 2 }
    /// Trodden bare up to `near` metres from a wall, and no more at `far`.
    private static let yard = (near: 3.5, far: 13.0)

    /// Two bytes for each texel: road and trodden ground.
    public var picture: [UInt8] {
        guard !trodden.isEmpty else { return coverage.flatMap { [$0, 0] } }
        return [UInt8](unsafeUninitializedCapacity: coverage.count * 2) { out, n in
            for i in coverage.indices { (out[i * 2], out[i * 2 + 1]) = (coverage[i], trodden[i]) }
            n = coverage.count * 2
        }
    }

    /// Beside `coverage`, on the same pages: the ground trodden around the houses. Empty when no yards were given.
    public private(set) var trodden: [UInt8] = []

    /// `lines` are the roads, the trails and the lanes of the towns; `yards` what people live around, which the web version does not
    /// have. Nil when there are no lines.
    public init?(_ lines: [(width: Double, points: [Vec2])], yards: [Obstacle] = [], mobile: Bool, half: Double = GalileeLand.half) {
        if let small = RoadField(lines, yards, mobile, half, page: 64) { self = small }
        else if let large = RoadField(lines, yards, mobile, half, page: 192) { self = large }
        else { return nil }
    }

    private struct Span { let ax, az, bx, bz, r: Double }

    private init?(_ lines: [(width: Double, points: [Vec2])], _ yards: [Obstacle], _ mobile: Bool, _ half: Double, page: Int) {
        let side = Double(page), count = Int(half * 2) / page
        func cell(_ v: Double) -> Int { min(count - 1, max(0, Int(((v + half) / side).rounded(.down)))) }
        var order: [Int] = [], spans: [Int: [Span]] = [:], segments = 0
        for line in lines where line.width.isFinite && line.width > 0 {
            let r = min(32, line.width / 2)
            for (a, b) in zip(line.points, line.points.dropFirst()) where a.isFinite && b.isFinite {
                let vx = b.x - a.x, vz = b.z - a.z
                var lo = 0.0, hi = 1.0
                for (p, v) in [(a.x, vx), (a.z, vz)] {
                    if v == 0 { if abs(p) > half { hi = -1 }; continue }
                    let t0 = (-half - p) / v, t1 = (half - p) / v
                    (lo, hi) = (max(lo, min(t0, t1)), min(hi, max(t0, t1)))
                }
                guard hi > lo else { continue }
                let ax = a.x + vx * lo, az = a.z + vz * lo, dx = vx * (hi - lo), dz = vz * (hi - lo), n = Int((hypot(dx, dz) / 64).rounded(.up))
                if n == 0 { continue }
                segments += 1
                for k in 0..<n {
                    let u = Double(k) / Double(n), v = Double(k + 1) / Double(n), pad = r + 8
                    let s = Span(ax: ax + dx * u, az: az + dz * u, bx: ax + dx * v, bz: az + dz * v, r: r)
                    for z in cell(min(s.az, s.bz) - pad)...cell(max(s.az, s.bz) + pad) { for x in cell(min(s.ax, s.bx) - pad)...cell(max(s.ax, s.bx) + pad) {
                        let key = x + z * count
                        if spans[key] == nil { order.append(key) }
                        spans[key, default: []].append(s)
                    } }
                }
            }
        }
        if order.isEmpty { return nil }
        var around: [Int: [Obstacle]] = [:]
        for y in yards {
            let pad = hypot(y.hx, y.hz) + Self.yard.far + 4
            for z in cell(y.z - pad)...cell(y.z + pad) { for x in cell(y.x - pad)...cell(y.x + pad) {
                let key = x + z * count
                if spans[key] == nil && around[key] == nil { order.append(key) }
                around[key, default: []].append(y)
            } }
        }
        let across = Int(Double(order.count + 1).squareRoot().rounded(.up))
        if across > 240 { return nil }
        let stride = min((mobile ? page / 2 : page) + 2 * Self.gutter, (half > GalileeLand.half ? (mobile ? 3072 : 5120) : (mobile ? 2048 : 4096)) / across), size = stride * across, res = stride - 2 * Self.gutter
        let step = side / Double(res)
        var lookup = [UInt8](repeating: 0, count: count * count * 2), coverage = [UInt8](repeating: 0, count: size * size), trodden = [UInt8](repeating: 0, count: yards.isEmpty ? 0 : size * size)
        for (i, key) in order.enumerated() {
            let col = (i + 1) % across, row = (i + 1) / across
            lookup[key * 2] = UInt8(col)
            lookup[key * 2 + 1] = UInt8(row)
            let margin = Double(Self.gutter) * step, x0 = Double(key % count) * side - half - margin, z0 = Double(key / count) * side - half - margin
            for s in spans[key] ?? [] {
                let dx = s.bx - s.ax, dz = s.bz - s.az, inv = 1 / (dx * dx + dz * dz), soft = max(0.72, step * 0.75), pad = s.r + soft
                let left = max(0, Int(((min(s.ax, s.bx) - x0 - pad) / step).rounded(.down))), right = min(stride, Int(((max(s.ax, s.bx) - x0 + pad) / step).rounded(.up)))
                let top = max(0, Int(((min(s.az, s.bz) - z0 - pad) / step).rounded(.down))), bottom = min(stride, Int(((max(s.az, s.bz) - z0 + pad) / step).rounded(.up)))
                if left >= right { continue }
                for j in top..<max(top, bottom) { for i in left..<right {
                    let x = x0 + (Double(i) + 0.5) * step - s.ax, z = z0 + (Double(j) + 0.5) * step - s.az
                    let u = clamp((dx * x + dz * z) * inv), px = x - dx * u, pz = z - dz * u, d = (px * px + pz * pz).squareRoot()
                    let value = 1 - ease((d - (s.r - soft)) / (2 * soft)), p = col * stride + row * stride * size + i + j * size
                    coverage[p] = max(coverage[p], UInt8((255 * value + 0.5).rounded(.down)))
                } }
            }
            for y in around[key] ?? [] {
                let c = cos(y.rot), s = sin(y.rot), reach = hypot(y.hx, y.hz) + Self.yard.far
                let left = max(0, Int((y.x - x0 - reach) / step)), right = min(stride, Int((y.x - x0 + reach) / step) + 1)
                let top = max(0, Int((y.z - z0 - reach) / step)), bottom = min(stride, Int((y.z - z0 + reach) / step) + 1)
                for j in top..<max(top, bottom) { for i in left..<max(left, right) {
                    let x = x0 + (Double(i) + 0.5) * step - y.x, z = z0 + (Double(j) + 0.5) * step - y.z
                    let d = hypot(max(0, abs(x * c - z * s) - y.hx), max(0, abs(x * s + z * c) - y.hz))
                    let value = 1 - ease((d - Self.yard.near) / (Self.yard.far - Self.yard.near)), p = col * stride + row * stride * size + i + j * size
                    trodden[p] = max(trodden[p], UInt8((255 * value + 0.5).rounded(.down)))
                } }
            }
        }
        (self.page, self.count, self.half, resolution, self.stride, self.size) = (page, count, half, res, stride, size)
        (self.lookup, self.coverage, self.trodden, self.segments, pages) = (lookup, coverage, trodden, segments, order.count)
    }

    private init(_ f: RoadField, stride: Int, size: Int, pages: Int, lookup: [UInt8], coverage: [UInt8], trodden: [UInt8]) {
        (page, count, half, resolution, segments) = (f.page, f.count, f.half, f.resolution, f.segments)
        (self.stride, self.size, self.pages, self.lookup, self.coverage, self.trodden) = (stride, size, pages, lookup, coverage, trodden)
    }

    /// The same roads in less room. A square gets its page 8 m before a road reaches it: those without paint share the first page, as all
    /// the squares without a road do. And of the margin of two texels linear filtering reads only the inner one.
    public func trimmed() -> RoadField {
        let cut = margin - 1, thin = stride - 2 * cut
        func row(_ from: Int, _ j: Int) -> Range<Int> { let at = from + (j + cut) * size + cut; return at..<at + thin }
        var painted: [(key: Int, from: Int)] = []
        for key in 0..<count * count where lookup[key * 2] != 0 || lookup[key * 2 + 1] != 0 {
            let from = (Int(lookup[key * 2]) + Int(lookup[key * 2 + 1]) * size) * stride
            let isPainted = (0..<thin).contains { j in
                coverage[row(from, j)].contains { $0 != 0 } || (!trodden.isEmpty && trodden[row(from, j)].contains { $0 != 0 })
            }
            if isPainted { painted.append((key, from)) }
        }
        let across = Int(Double(painted.count + 1).squareRoot().rounded(.up)), side = thin * across
        var lookup = [UInt8](repeating: 0, count: lookup.count)
        var lists = [coverage, trodden].map { [UInt8](repeating: 0, count: $0.isEmpty ? 0 : side * side) }
        for (i, own) in painted.enumerated() {
            let (down, right) = (i + 1).quotientAndRemainder(dividingBy: across)
            (lookup[own.key * 2], lookup[own.key * 2 + 1]) = (UInt8(right), UInt8(down))
            for j in 0..<thin {
                let to = right * thin + (down * thin + j) * side
                lists[0].replaceSubrange(to..<to + thin, with: coverage[row(own.from, j)])
                if !trodden.isEmpty { lists[1].replaceSubrange(to..<to + thin, with: trodden[row(own.from, j)]) }
            }
        }
        return RoadField(self, stride: thin, size: side, pages: painted.count, lookup: lookup, coverage: lists[0], trodden: lists[1])
    }

    /// What the shader reads at a place, from 0 to 1. The same steps as `roadMask` in the original.
    public func mask(_ x: Double, _ z: Double) -> Double { read(coverage, x, z) }
    /// The same for the ground trodden around the houses.
    public func yard(_ x: Double, _ z: Double) -> Double { trodden.isEmpty ? 0 : read(trodden, x, z) }

    private func read(_ list: [UInt8], _ x: Double, _ z: Double) -> Double {
        if max(abs(x), abs(z)) > half { return 0 }
        let limit = Double(count) - 0.0001, u = clamp((x + half) / Double(page), 0, limit), v = clamp((z + half) / Double(page), 0, limit)
        let key = (Int(u) + Int(v) * count) * 2, g = Double(margin)
        let s = Double(Int(lookup[key]) * stride) + (u - u.rounded(.down)) * Double(resolution) + g - 0.5
        let t = Double(Int(lookup[key + 1]) * stride) + (v - v.rounded(.down)) * Double(resolution) + g - 0.5
        let i = Int(s.rounded(.down)), j = Int(t.rounded(.down))
        func texel(_ i: Int, _ j: Int) -> Double { Double(list[min(size - 1, max(0, i)) + min(size - 1, max(0, j)) * size]) / 255 }
        let fx = s - Double(i), fz = t - Double(j)
        return mix(mix(texel(i, j), texel(i + 1, j), fx), mix(texel(i, j + 1), texel(i + 1, j + 1), fx), fz)
    }
}

extension Galilee {
    /// The same as segments, for the animals, without what lies inside the square of the village, which has its own list.
    func waysOutside(_ half: Double) -> [Segment] {
        var out: [Segment] = []
        for l in lanes {
            for (a, b) in zip(l.points, l.points.dropFirst()) {
                let x = abs(a.x + b.x) / 2, z = abs(a.z + b.z) / 2
                if max(x, z) > half { out.append(Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: l.width / 2)) }
            }
        }
        return out
    }

    /// Everything painted on the ground: roads, trails and the lanes of the towns.
    public var lanes: [(width: Double, points: [Vec2])] {
        (roads + GalileeRoad.access).map { ($0.width, $0.points) } + towns.flatMap(\.streets)
    }

    /// What people live around: the houses and the squares where the streets meet.
    public var yards: [Obstacle] {
        towns.flatMap { t in t.homes.map { Obstacle(x: $0.plan.x, z: $0.plan.z, hx: $0.plan.w / 2, hz: $0.plan.d / 2, rot: $0.plan.rot) } + [Obstacle(x: t.center.x, z: t.center.z, hx: 9, hz: 9, rot: 0)] }
    }
}
