// What stands behind the walls of the houses is not drawn. The walls are drawn first by the processor into a small picture that keeps
// only how far away they are; whatever lies behind them in all of its squares cannot be seen. The same picture taken from the sun tells
// what throws its shadow only into the shadow of a wall.
import Foundation

/// A piece of wall that nothing shows through, a little smaller than the real one.
public struct Blind: Sendable {
    var middle, half: Float3
    /// Cosine and sine of its turn.
    var turn: SIMD2<Float>

    /// Stones laid by eye stand up to this far from the straight wall (`bulge` of Homes/Mason.swift).
    public static let loose = 0.035

    public init(_ o: Obstacle, less d: Double = Blind.loose) {
        middle = Float3(Float(o.x), Float((o.bottom + o.top) / 2), Float(o.z))
        half = Float3(Float(o.hx - d), Float((o.top - o.bottom) / 2 - d), Float(o.hz - d))
        turn = SIMD2(Float(cos(o.rot)), Float(sin(o.rot)))
    }

    /// The walls of a room or a house. Where two of them touch, each reaches into the other, so that no line of light is left between them.
    public static func of(_ walls: [Block], in plan: Building) -> [Blind] {
        let reach = 0.3, all = walls.map { b -> Block in
            var b = b
            // They stand on their foundation.
            if b.bottom == 0 { b.bottom = -plan.foundation }
            return b
        }
        func isWall(_ x: Double, _ y: Double, _ z: Double, besides k: Int) -> Bool {
            for (i, b) in all.enumerated() where i != k && abs(x - b.x) < b.w / 2 + 0.002 && abs(z - b.z) < b.d / 2 + 0.002 && y > b.bottom - 0.002 && y < b.top + 0.002 { return true }
            return false
        }
        /// Is all of this box inside other walls?
        func isInside(_ x: (Double, Double), _ y: (Double, Double), _ z: (Double, Double), besides k: Int) -> Bool {
            func marks(_ r: (Double, Double)) -> [Double] { let n = max(2, Int(((r.1 - r.0) / 0.15).rounded(.up))); return (0...n).map { r.0 + (r.1 - r.0) * Double($0) / Double(n) } }
            let ys = marks(y), zs = marks(z)
            return marks(x).allSatisfy { u in ys.allSatisfy { v in zs.allSatisfy { isWall(u, v, $0, besides: k) } } }
        }
        return all.enumerated().compactMap { k, b in
            var x = (b.x - b.w / 2, b.x + b.w / 2), y = (b.bottom, b.top), z = (b.z - b.d / 2, b.z + b.d / 2)
            if isInside((x.0 - reach, x.0), y, z, besides: k) { x.0 -= reach }
            if isInside((x.1, x.1 + reach), y, z, besides: k) { x.1 += reach }
            if isInside(x, y, (z.0 - reach, z.0), besides: k) { z.0 -= reach }
            if isInside(x, y, (z.1, z.1 + reach), besides: k) { z.1 += reach }
            if isInside(x, (y.0 - reach, y.0), z, besides: k) { y.0 -= reach }
            if isInside(x, (y.1, y.1 + reach), z, besides: k) { y.1 += reach }
            let made = Blind(solid(plan, Block(x: (x.0 + x.1) / 2, z: (z.0 + z.1) / 2, w: x.1 - x.0, d: z.1 - z.0, bottom: y.0, top: y.1)))
            return made.half.min() > 0.02 ? made : nil
        }
    }
}

/// The small picture of the walls. A wall fills only the squares that it covers whole, with the furthest of what it shows there: what
/// `hides` answers is never too much.
public final class Veil {
    public private(set) var columns = 0, rows = 0
    /// The squares, eight side by side, and the least of each eight by eight of them. A larger number is nearer; nothing is there at `none`.
    private var cells: [SIMD8<Float>] = [], tiles: [Float] = []
    /// Where the middles of the squares of a row are, from -1 to 1, and where eight rows and more begin and end.
    private var middles: [SIMD8<Float>] = [], starts: [SIMD8<Float>] = [], ends: [SIMD8<Float>] = []
    private static let tile = 8, none = -Float.infinity
    private var across = 0

    // A place on the picture, from -1 to 1 both ways, is the line `from + base + x * right + y * up`, drawn out from there along `ahead`
    // when the light is parallel; seen by an eye at `from` it is that much of the way for each metre of depth.
    private var isFlat = false
    private var origin = Float3(0, 0, 0), from = Float3(0, 0, 0), base = Float3(0, 0, 0), right = Float3(0, 0, 0), up = Float3(0, 0, 0), ahead = Float3(0, 0, 0)
    /// The rows of the matrix without their lengths, with these beside them.
    private var a = Float3(0, 0, 0), b = Float3(0, 0, 0), d = Float3(0, 0, 0), wide = Float(0), high = Float(0), deep = Float(0)
    private var offset = Float3(0, 0, 0)
    private var slack: (slope: Float, most: Float) = (0, 0), ground = -Float.infinity
    public private(set) var walls = 0

    public init() {}

    /// Begins a new picture. `m` takes places counted from `origin` to the screen, as in the shaders. For a map of shadows, `slack` is how much
    /// further than it stands a wall is written, for each unit of slope over the map, and the most. Of the walls only what is higher than `over` counts.
    public func begin(_ m: Mat4, origin: Float3, columns: Int, rows: Int, slack: (slope: Float, most: Float)? = nil, over: Float = -.infinity) {
        let t = Self.tile
        (self.columns, self.rows, across) = ((columns + t - 1) / t * t, (rows + t - 1) / t * t, (columns + t - 1) / t)
        let n = across * self.rows, empty = SIMD8<Float>(repeating: Self.none)
        if cells.count != n { cells = [SIMD8<Float>](repeating: empty, count: n); tiles = [Float](repeating: Self.none, count: n / t) } else {
            cells.withUnsafeMutableBufferPointer { $0.update(repeating: empty) }
        }
        if middles.count != across || starts.count != self.rows / t {
            let dx = 1 / Float(self.columns), dy = 1 / Float(self.rows)
            func eights(_ n: Int, _ at: (Float) -> Float) -> [SIMD8<Float>] { (0..<n / t).map { q in SIMD8<Float>((0..<t).map { at(Float(q * t + $0)) }) } }
            middles = eights(self.columns) { ($0 + 0.5) * 2 * dx - 1 }
            starts = eights(self.rows) { $0 * 2 * dy - 1 }
            ends = eights(self.rows) { ($0 + 1) * 2 * dy - 1 }
        }
        walls = 0
        self.origin = origin
        self.slack = slack ?? (0, 0)
        ground = over - origin.y
        isFlat = slack != nil
        func row(_ i: Int) -> Float4 { Float4(m.c0[i], m.c1[i], m.c2[i], m.c3[i]) }
        let p = row(0), q = row(1), r = row(isFlat ? 2 : 3)
        let A = Float3(p.x, p.y, p.z), B = Float3(q.x, q.y, q.z), D = Float3(r.x, r.y, r.z)
        // The columns of the inverse of these three rows.
        let one = 1 / dot(A, cross(B, D)), X = cross(B, D) * one, Y = cross(D, A) * one, Z = cross(A, B) * one
        let zero = X * -p.w + Y * -q.w + Z * -r.w
        (right, up) = (X, Y)
        if isFlat { (from, base, ahead) = (Float3(0, 0, 0), zero, Z) } else { (from, base, ahead) = (zero, Z, Z) }
        (wide, high, deep) = (dot(A, A).squareRoot(), dot(B, B).squareRoot(), dot(D, D).squareRoot())
        (a, b, d, offset) = (A, B, D, Float3(p.w, q.w, r.w))
    }

    public func add(_ w: Blind) {
        var c = w.middle - origin, h = w.half
        if c.y - h.y < ground {
            let top = c.y + h.y
            if top < ground + 0.05 { return }
            (c.y, h.y) = ((top + ground) / 2, (top - ground) / 2)
        }
        let axes = (Float3(w.turn.x, 0, -w.turn.y), Float3(0, 1, 0), Float3(w.turn.y, 0, w.turn.x))
        // Which side of each pair looks here: 1, -1 or neither.
        let look = isFlat ? ahead * -1 : from - c
        let l = Float3(dot(look, axes.0), dot(look, axes.1), dot(look, axes.2))
        let edge = isFlat ? Float3(repeating: 0) : h
        let side = Float3(l.x > edge.x ? 1 : l.x < -edge.x ? -1 : 0, l.y > edge.y ? 1 : l.y < -edge.y ? -1 : 0, l.z > edge.z ? 1 : l.z < -edge.z ? -1 : 0)
        if side == Float3(0, 0, 0) { return }
        let u = axes.0 * h.x, v = axes.1 * h.y, t = axes.2 * h.z

        // The rows that it may cover.
        var low = Float.infinity, top = -Float.infinity
        for i in 0..<8 {
            let k = c + (i & 1 == 0 ? u : u * -1) + (i & 2 == 0 ? v : v * -1) + (i & 4 == 0 ? t : t * -1)
            let y = dot(b, k) + offset.y, deep = isFlat ? 1 : dot(d, k) + offset.z
            if deep < 0.05 { (low, top) = (-1, 1); break }
            low = min(low, y / deep); top = max(top, y / deep)
        }
        let half = Float(rows) * 0.5, first = max(0, Int(((max(low, -1) + 1) * half).rounded(.up))), last = min(rows, Int(((min(top, 1) + 1) * half).rounded(.down)))
        if first >= last { return }

        // The outline: the edges between a side that looks here and one that does not. Each keeps what lies on its inner side.
        var edges = (SIMD8<Float>(repeating: 0), SIMD8<Float>(repeating: 0), SIMD8<Float>(repeating: 1)), count = 0
        func outline(_ along: Float3, _ p: Float3, _ q: Float3, _ sp: Float, _ sq: Float) {
            for corner in 0..<4 {
                let i: Float = corner & 1 == 0 ? -1 : 1, j: Float = corner & 2 == 0 ? -1 : 1
                if (sp == i) != (sq == j) && count < 8 {
                    let at = c + p * i + q * j
                    var n = isFlat ? cross(along, ahead) : cross(at - from, along)
                    if dot(n, isFlat ? c - at : c - from) < 0 { n = n * -1 }
                    edges.0[count] = dot(n, right); edges.1[count] = dot(n, up); edges.2[count] = dot(n, isFlat ? base - at : base)
                    count += 1
                }
            }
        }
        outline(axes.0, v, t, side.y, side.z)
        outline(axes.1, u, t, side.x, side.z)
        outline(axes.2, u, v, side.x, side.y)

        // How near each side that looks here is over the picture, less what one square and the slack take away.
        let dx = 1 / Float(columns), dy = 1 / Float(rows)
        var near = (Float4(repeating: 0), Float4(repeating: 0), Float4(repeating: .infinity)), faces = 0
        for k in 0..<3 where side[k] != 0 {
            let n = (k == 0 ? axes.0 : k == 1 ? axes.1 : axes.2) * side[k], wall = dot(n, c) + h[k]
            var x = dot(n, right), y = dot(n, up), z = dot(n, base)
            if isFlat {
                let one = 1 / dot(n, ahead)
                (x, y, z) = (x * one, y * one, (z - wall) * one)
                z -= min(slack.most, slack.slope * max(abs(x), abs(y)))
            } else {
                let one = 1 / (wall - dot(n, from))
                (x, y, z) = (x * one, y * one, z * one)
            }
            near.0[faces] = x; near.1[faces] = y; near.2[faces] = z - abs(x) * dx - abs(y) * dy
            faces += 1
        }
        walls += 1
        let wideHalf = Float(columns) * 0.5, columns = columns, slopes = near.0, tile = Self.tile, one = SIMD8<Float>(repeating: 1)
        let starts = starts, ends = ends, middles = middles
        cells.withUnsafeMutableBytes { raw in
            let cells = raw.bindMemory(to: Float.self).baseAddress!
            for eight in first / tile...(last - 1) / tile {
                // Where these rows begin and end, eight at once.
                let y0 = starts[eight], y1 = ends[eight]
                var from = one * -1, to = one
                for k in 0..<count {
                    let x = edges.0[k], r0 = y0 * edges.1[k], r1 = y1 * edges.1[k], r = r0.replacing(with: r1, where: r1 .< r0) + edges.2[k]
                    if x > 0 { let at = r / -x; from.replace(with: at, where: at .> from) } else if x < 0 { let at = r / -x; to.replace(with: at, where: at .< to) } else { to.replace(with: -2, where: r .< 0) }
                }
                let begins = (from + 1) * wideHalf, stops = (to + 1) * wideHalf
                for row in max(first - eight * tile, 0)..<min(last - eight * tile, tile) where to[row] > from[row] {
                    var i = Int(begins[row].rounded(.up))
                    let end = Int(stops[row])
                    if i >= end { continue }
                    let start = near.1 * ((y0[row] + y1[row]) * 0.5) + near.2, line = cells + (eight * tile + row) * columns
                    while i < end {
                        if i % tile == 0 && i + tile <= end {
                            let x = middles[i / tile], place = UnsafeMutableRawPointer(line + i), old = place.load(as: SIMD8<Float>.self)
                            var g = start.x + x * slopes.x
                            if faces > 1 { let h = start.y + x * slopes.y; g.replace(with: h, where: h .< g) }
                            if faces > 2 { let h = start.z + x * slopes.z; g.replace(with: h, where: h .< g) }
                            place.storeBytes(of: old.replacing(with: g, where: g .> old), as: SIMD8<Float>.self)
                            i += tile
                        } else {
                            let g = (start + slopes * middles[i / tile][i % tile]).min()
                            if g > line[i] { line[i] = g }
                            i += 1
                        }
                    }
                }
            }
        }
    }

    /// Call it when all walls are there.
    public func close() {
        let t = Self.tile, across = across
        cells.withUnsafeBufferPointer { cells in
            tiles.withUnsafeMutableBufferPointer { tiles in
                for k in tiles.indices {
                    let start = k / across * t * across + k % across
                    var least = cells[start]
                    for j in 1..<t { let row = cells[start + j * across]; least.replace(with: row, where: row .< least) }
                    tiles[k] = least.min()
                }
            }
        }
    }

    public func hides(_ center: Float3, _ radius: Float) -> Bool { hides(Bulk(center, radius)) }

    /// Is all of it behind walls?
    public func hides(_ b: Bulk) -> Bool {
        if walls == 0 { return false }
        let c = b.center - origin
        var x = (-Float.infinity, Float.infinity), y = x, near = Float.infinity
        if isFlat {
            let u = dot(a, c) + offset.x, v = dot(self.b, c) + offset.y, du = b.reach(a, wide), dv = b.reach(self.b, high)
            (x, y, near) = ((u - du, u + du), (v - dv, v + dv), b.reach(d, deep) - dot(d, c) - offset.z)
        } else {
            let away = c - from, radius = b.radius, w = dot(d, away) / deep
            if w - radius > 0.1 {
                func span(_ u: Float, _ lens: Float) -> (Float, Float) {
                    let q = 1 / (w * w - radius * radius), s = radius * (u * u + w * w - radius * radius).squareRoot()
                    return ((u * w - s) * q * lens, (u * w + s) * q * lens)
                }
                (x, y, near) = (span(dot(a, away) / wide, wide / deep), span(dot(self.b, away) / high, high / deep), 1 / ((w - radius) * deep))
            }
            if w * deep - (abs(d.x) * b.half.x + abs(d.y) * b.half.y + abs(d.z) * b.half.z) > 0.1 {
                // What the eight corners of its box take in.
                var p = (Float.infinity, -Float.infinity), q = p, first = Float.infinity
                for i in 0..<8 {
                    let k = away + Float3(i & 1 == 0 ? b.half.x : -b.half.x, i & 2 == 0 ? b.half.y : -b.half.y, i & 4 == 0 ? b.half.z : -b.half.z)
                    let deep = dot(d, k), one = 1 / deep, u = dot(a, k) * one, v = dot(self.b, k) * one
                    p = (min(p.0, u), max(p.1, u)); q = (min(q.0, v), max(q.1, v)); first = min(first, deep)
                }
                (x, y, near) = ((max(x.0, p.0), min(x.1, p.1)), (max(y.0, q.0), min(y.1, q.1)), min(near, 1 / first))
            }
            if near == .infinity { return false }
        }
        // What lies outside of the picture is not for the walls to say.
        guard x.1 > -1, x.0 < 1, y.1 > -1, y.0 < 1 else { return false }
        func square(_ t: Float, _ n: Int) -> Int { min(n - 1, max(0, Int((min(max(t, -1), 1) + 1) * 0.5 * Float(n)))) }
        let i0 = square(x.0, columns), i1 = square(x.1, columns), j0 = square(y.0, rows), j1 = square(y.1, rows), t = Self.tile
        return tiles.withUnsafeBufferPointer { tiles in
            cells.withUnsafeBufferPointer { cells in
                for tj in j0 / t...j1 / t {
                    for ti in i0 / t...i1 / t where !(tiles[tj * across + ti] > near) {
                        for j in max(j0, tj * t)...min(j1, tj * t + t - 1) {
                            for i in max(i0, ti * t)...min(i1, ti * t + t - 1) where !(cells[j * across + ti][i - ti * t] > near) { return false }
                        }
                    }
                }
                return true
            }
        }
    }
}
