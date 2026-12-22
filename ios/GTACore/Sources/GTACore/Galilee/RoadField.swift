// The roads as a picture for the shader of the ground: port of `paintRoads` in src/galilee-land-surface.ts. Only the squares of
// the map that a road crosses have a page in the picture, so the 30 km fit in one texture and no path is drawn over the ground.
import Foundation

public struct RoadField: Sendable {
    /// Side of a square in metres, squares on each side of the map, texels of a page without and with its margin of two.
    public let page, count, resolution, stride: Int
    /// `count` x `count`, two bytes: column and row of the page. Zero has no road. Read it without filtering.
    public private(set) var lookup: [UInt8]
    /// `size` x `size`, one byte: how much road. Read it with linear filtering and without smaller levels.
    public let size: Int
    public private(set) var coverage: [UInt8]
    public let segments, pages: Int
    static let gutter = 2

    /// `lines` are the roads, the trails and the lanes of the towns. Nil when there are none.
    public init?(_ lines: [(width: Double, points: [Vec2])], mobile: Bool) {
        if let small = RoadField(lines, mobile, page: 64) { self = small }
        else if let large = RoadField(lines, mobile, page: 192) { self = large }
        else { return nil }
    }

    private struct Span { let ax, az, bx, bz, r: Double }

    private init?(_ lines: [(width: Double, points: [Vec2])], _ mobile: Bool, page: Int) {
        let half = GalileeLand.half, side = Double(page), count = Int(half * 2) / page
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
                    func cell(_ v: Double) -> Int { min(count - 1, max(0, Int(((v + half) / side).rounded(.down)))) }
                    for z in cell(min(s.az, s.bz) - pad)...cell(max(s.az, s.bz) + pad) { for x in cell(min(s.ax, s.bx) - pad)...cell(max(s.ax, s.bx) + pad) {
                        let key = x + z * count
                        if spans[key] == nil { order.append(key) }
                        spans[key, default: []].append(s)
                    } }
                }
            }
        }
        let across = Int(Double(order.count + 1).squareRoot().rounded(.up))
        if order.isEmpty || across > 240 { return nil }
        let stride = min((mobile ? page / 2 : page) + 2 * Self.gutter, (mobile ? 2048 : 4096) / across), size = stride * across, res = stride - 2 * Self.gutter
        let step = side / Double(res)
        var lookup = [UInt8](repeating: 0, count: count * count * 2), coverage = [UInt8](repeating: 0, count: size * size)
        for (i, key) in order.enumerated() {
            let col = (i + 1) % across, row = (i + 1) / across
            lookup[key * 2] = UInt8(col)
            lookup[key * 2 + 1] = UInt8(row)
            let margin = Double(Self.gutter) * step, x0 = Double(key % count) * side - half - margin, z0 = Double(key / count) * side - half - margin
            for s in spans[key]! {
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
        }
        (self.page, self.count, resolution, self.stride, self.size) = (page, count, res, stride, size)
        (self.lookup, self.coverage, self.segments, pages) = (lookup, coverage, segments, order.count)
    }

    /// What the shader reads at a place, from 0 to 1. The same steps as `roadMask` in the original.
    public func mask(_ x: Double, _ z: Double) -> Double {
        let limit = Double(count) - 0.0001, u = clamp((x + GalileeLand.half) / Double(page), 0, limit), v = clamp((z + GalileeLand.half) / Double(page), 0, limit)
        let key = (Int(u) + Int(v) * count) * 2, g = Double(Self.gutter)
        let s = Double(Int(lookup[key]) * stride) + (u - u.rounded(.down)) * Double(resolution) + g - 0.5
        let t = Double(Int(lookup[key + 1]) * stride) + (v - v.rounded(.down)) * Double(resolution) + g - 0.5
        let i = Int(s.rounded(.down)), j = Int(t.rounded(.down))
        func texel(_ i: Int, _ j: Int) -> Double { Double(coverage[min(size - 1, max(0, i)) + min(size - 1, max(0, j)) * size]) / 255 }
        let fx = s - Double(i), fz = t - Double(j)
        return mix(mix(texel(i, j), texel(i + 1, j), fx), mix(texel(i, j + 1), texel(i + 1, j + 1), fx), fz)
    }
}

extension Galilee {
    /// Everything painted on the ground: roads, trails and the lanes of the towns.
    public var lanes: [(width: Double, points: [Vec2])] {
        (roads + GalileeRoad.access).map { ($0.width, $0.points) } + towns.flatMap(\.streets)
    }
}
