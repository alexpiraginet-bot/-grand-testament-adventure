// Lays stone, mud, reed and timber in the frame of one house. Everything goes into one mesh whatever it is made of: each vertex
// says which of the photographed materials it has, which one may cover it, how much, and how much of the sky it sees.
import Foundation

/// The photographed materials (ios/tools/materiais), in the order of the layers of the texture arrays.
public enum Matter: Int, CaseIterable, Sendable {
    case basalt, plaster, earth, roof, cobbles, reed, shingle, hull, paving, wool, dressed, wood
    /// Name of the files in ios/Materiais.
    public var file: String { ["basalto", "reboco", "terra", "telhado", "patio", "junco", "praia", "casco", "calcada", "la", "cantaria", "madeira"][rawValue] }
}

/// A piece of town ready for `houseVertex`: records of 24 bytes inside a box, like those of the scenery, with the wind and the
/// alpha used for the material.
public struct HouseMesh: Sendable {
    /// `packed_ushort4` place and matter (material | cover << 4 | sky << 8), `packed_short2` octahedral normal, `packed_uchar4` root
    /// of the tint and how much is covered, `packed_float2` uv in metres.
    public let vertices: [UInt8]
    public let indices: [UInt32]
    public let low, size: Float3
    public let brightness: Float
    public let center: Float3
    public let radius: Float
    /// The triangles of each few metres of wall lie together.
    public let parts: MeshParts
    public var triangles: Int { indices.count / 3 }
    /// The indices in half the room, or nil when there are too many vertices. The last number would begin a new strip in Metal.
    public var shortIndices: [UInt16]? { vertices.count / SceneryFile.vertexStride <= 65535 ? indices.map { UInt16($0) } : nil }
}

/// How a surface looks: what it is, what lies over it, and its light.
struct Finish {
    var matter: Matter, over: Matter?
    var tint = Triple(1, 1, 1)
    init(_ matter: Matter, over: Matter? = nil, _ tint: Triple = Triple(1, 1, 1)) { (self.matter, self.over, self.tint) = (matter, over, tint) }
}

struct Mason {
    private(set) var positions: [Float3] = [], normals: [Float3] = [], tints: [Float3] = [], uvs: [SIMD2<Float>] = [], indices: [UInt32] = []
    /// material | cover << 4 | sky << 8, and how much is covered.
    private(set) var kinds: [UInt16] = [], covers: [Float] = []
    /// Close enough for uneven walls, single stones and loose reeds.
    let isFine: Bool
    private var x = 0.0, y = 0.0, z = 0.0, c = 1.0, s = 0.0
    private(set) var phase = Triple(), seed = 0.0
    private var isPale = false

    init(fine: Bool) { isFine = fine }

    mutating func setFrame(_ b: Building, _ id: Int) {
        (x, y, z, c, s) = (b.x, b.y, b.z, cos(b.rot), sin(b.rot))
        isPale = Bedrock.isPale(b.x, b.z)
        seed = Double(id) * 7.31
        phase = Triple(Double(id * 37 % 101) * 0.31, Double(id * 53 % 89) * 0.27, Double(id * 71 % 97) * 0.23)
    }

    // MARK: Uneven by hand

    private func lattice(_ i: Int, _ j: Int, _ k: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: i &* 374_761_393 &+ j &* 668_265_263 &+ k &* 2_147_483_647 &+ Int(seed * 100))
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Double((h ^ (h >> 16)) & 0xFFFF) / 65535 * 2 - 1
    }
    /// Smooth, between -1 and 1. The same at one place for every face that passes there, so that nothing opens at the edges.
    func swell(_ p: Triple, _ size: Double) -> Double {
        let u = p.x / size, v = p.y / size, w = p.z / size, i = u.rounded(.down), j = v.rounded(.down), k = w.rounded(.down)
        func soft(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        let a = soft(u - i), b = soft(v - j), d = soft(w - k), I = Int(i), J = Int(j), K = Int(k)
        func row(_ j: Int, _ k: Int) -> Double { let q = lattice(I, j, k); return q + (lattice(I + 1, j, k) - q) * a }
        let near = row(J, K) + (row(J + 1, K) - row(J, K)) * b, far = row(J, K + 1) + (row(J + 1, K + 1) - row(J, K + 1)) * b
        return near + (far - near) * d
    }
    /// How far a wall laid by eye is from the straight one.
    private func bulge(_ p: Triple) -> Triple {
        let q = Triple(p.x + 31.7, p.y + 11.3, p.z + 71.9), r = Triple(p.x + 5.1, p.y + 47.7, p.z + 23.3)
        return Triple(swell(p, 0.83) * 0.022 + swell(r, 0.31) * 0.009, swell(q, 0.7) * 0.01, swell(q, 0.83) * 0.022 + swell(p, 0.31) * 0.009)
    }

    // MARK: Faces

    mutating func vertex(_ p: Triple, _ n: Triple, _ u: Double, _ v: Double, _ f: Finish, sky: Double, cover: Double) {
        let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot(), k = l > 0 ? 1 / l : 1
        positions.append(Float3(Float(x + p.x * c + p.z * s), Float(y + p.y), Float(z - p.x * s + p.z * c)))
        normals.append(Float3(Float((n.x * c + n.z * s) * k), Float(n.y * k), Float((n.z * c - n.x * s) * k)))
        uvs.append(SIMD2(Float(u), Float(v)))
        let t = isPale && (f.matter == .basalt || f.matter == .dressed) ? Bedrock.pale(f.tint) : f.tint
        tints.append(Float3(Float(t.x), Float(t.y), Float(t.z)))
        kinds.append(UInt16(f.matter.rawValue) | UInt16((f.over ?? f.matter).rawValue) << 4 | UInt16(clamp(sky) * 255 + 0.5) << 8)
        covers.append(Float(clamp(cover)))
    }

    /// Four corners against the clock, seen from outside, with their place on the picture in metres.
    mutating func quad(_ p: [Triple], uv: [(Double, Double)], _ f: Finish, sky: [Double] = [1, 1, 1, 1], cover: [Double] = [0, 0, 0, 0], normals n: [Triple]? = nil) {
        let i = UInt32(positions.count), flat = n == nil ? facing(p[0], p[1], p[2]) + facing(p[0], p[2], p[3]) : Triple()
        for k in 0..<4 { vertex(p[k], n?[k] ?? flat, uv[k].0, uv[k].1, f, sky: sky[k], cover: cover[k]) }
        for k in [0, 1, 2, 0, 2, 3] as [UInt32] { indices.append(i + k) }
    }
    mutating func triangle(_ a: Triple, _ b: Triple, _ c: Triple, _ f: Finish, uv: [(Double, Double)], sky: Double, normal: Triple? = nil) {
        let i = UInt32(positions.count), n = normal ?? facing(a, b, c)
        for (k, p) in [a, b, c].enumerated() { vertex(p, n, uv[k].0, uv[k].1, f, sky: sky, cover: 0) }
        indices += [i, i + 1, i + 2]
    }
    private func facing(_ a: Triple, _ b: Triple, _ c: Triple) -> Triple {
        let u = b - a, v = c - a
        return Triple(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
    }

    /// A rectangle of masonry from `a` along `u` and `v`, which is up for a wall. With `isFine` it follows the hand of who laid it.
    /// `light` and `cover` take a place in the house.
    mutating func sheet(_ a: Triple, _ u: Triple, _ v: Triple, _ f: Finish, uneven: Double = 1, cell: Double = 0.42, uv: (Triple) -> (Double, Double),
                        light: (Triple) -> Double, cover: (Triple) -> Double) {
        func length(_ t: Triple) -> Double { t.dot(t).squareRoot() }
        let w = length(u), h = length(v)
        guard w > 0.002, h > 0.002 else { return }
        let across = u / w, up = v / h, n = Triple(across.y * up.z - across.z * up.y, across.z * up.x - across.x * up.z, across.x * up.y - across.y * up.x)
        // The cuts are where the same lattice crosses, so that two sheets that share an edge share its corners.
        func cuts(_ start: Double, _ size: Double) -> [Double] {
            guard isFine || cell > 1 else { return [0, size] }
            var out = [0.0], t = ((start / cell).rounded(.down) + 1) * cell - start
            while t < size - 0.004 { if t > 0.004 { out.append(t) }; t += cell }
            return out + [size]
        }
        let from = a.dot(across), base = a.dot(up), xs = cuts(from, w), ys = cuts(base, h), first = UInt32(positions.count)
        for t in ys {
            for q in xs {
                let p = a + across * q + up * t, at = uv(p)
                var place = p, normal = n
                if isFine && uneven > 0 {
                    place = p + bulge(p) * uneven
                    let e = 0.06, side = (bulge(p + across * e) - bulge(p - across * e)).dot(n) / (2 * e), rise = (bulge(p + up * e) - bulge(p - up * e)).dot(n) / (2 * e)
                    normal = n - (across * side + up * rise) * uneven
                }
                vertex(place, normal, at.0, at.1, f, sky: light(p), cover: cover(p))
            }
        }
        let row = UInt32(xs.count)
        for j in 0..<UInt32(ys.count - 1) {
            for i in 0..<row - 1 {
                let k = first + j * row + i
                indices += [k, k + 1, k + row + 1, k, k + row + 1, k + row]
            }
        }
    }

    /// Rows of places joined by triangles, with soft light across them. A row that ends where it starts is a ring.
    mutating func weave(_ rows: [[Triple]], _ f: Finish, uv: (Triple) -> (Double, Double), light: (Triple) -> Double) {
        weave(rows, f, uv: { uv(rows[$0][$1]) }, look: { (f.tint, light(rows[$0][$1])) })
    }
    /// The same with the place on the picture, the tint and the sky of each row and column.
    mutating func weave(_ rows: [[Triple]], _ f: Finish, uv: (Int, Int) -> (Double, Double), look: (Int, Int) -> (tint: Triple, sky: Double)) {
        guard rows.count > 1, let n = rows.first?.count, n > 1 else { return }
        let first = UInt32(positions.count), ring = rows[0][0] == rows[0][n - 1]
        var own = f
        for (j, row) in rows.enumerated() {
            for (i, p) in row.enumerated() {
                let left = i > 0 ? row[i - 1] : ring ? row[n - 2] : p, right = i < n - 1 ? row[i + 1] : ring ? row[1] : p
                let low = rows[max(0, j - 1)][i], high = rows[min(rows.count - 1, j + 1)][i], at = uv(j, i), l = look(j, i)
                own.tint = l.tint
                vertex(p, facing(Triple(), right - left, high - low), at.0, at.1, own, sky: l.sky, cover: 0)
            }
        }
        let long = UInt32(n)
        for j in 0..<UInt32(rows.count - 1) {
            for i in 0..<long - 1 {
                let k = first + j * long + i
                indices += [k, k + 1, k + long + 1, k, k + long + 1, k + long]
            }
        }
    }

    /// A squared timber that follows a line. `side` points across it, `wide` that way and `thick` the other; `size` changes both along the way.
    /// The grain runs along it, up the picture for hewn wood and across it for planks.
    mutating func beam(_ path: [Triple], side: Triple, wide: Double, thick: Double, _ f: Finish, sky: (Double, Double) = (1, 1), size: (Double) -> (Double, Double) = { _ in (1, 1) }) {
        guard path.count > 1 else { return }
        func unit(_ t: Triple) -> Triple { t / max(1e-9, t.dot(t).squareRoot()) }
        var length = [0.0], corners: [[Triple]] = []
        for i in 1..<path.count { let d = path[i] - path[i - 1]; length.append(length[i - 1] + d.dot(d).squareRoot()) }
        for (i, p) in path.enumerated() {
            let way = unit(path[min(path.count - 1, i + 1)] - path[max(0, i - 1)]), across = unit(side - way * side.dot(way)), up = cross(across, way), k = size(length[i] / length.last!)
            let a = across * (wide / 2 * k.0), b = up * (thick / 2 * k.1)
            corners.append([p - a - b, p + a - b, p + a + b, p - a + b])
        }
        for k in 0..<4 {
            // From one corner to the next, along the whole timber.
            let q = (k + 1) % 4, broad = k % 2 == 0 ? wide : thick, start = Double(k) * 0.37, base = UInt32(positions.count)
            for (i, c) in corners.enumerated() {
                let before = corners[max(0, i - 1)], after = corners[min(corners.count - 1, i + 1)], n = facing(Triple(), after[k] - before[k], c[q] - c[k])
                let t = length[i] / length.last!, light = sky.0 + (sky.1 - sky.0) * t
                for (corner, w) in [(k, start), (q, start + broad)] {
                    vertex(c[corner], n, f.matter == .hull ? length[i] : w, f.matter == .hull ? w : length[i], f, sky: light, cover: 0)
                }
            }
            for i in 0..<UInt32(corners.count - 1) {
                let r = base + i * 2
                indices += [r, r + 2, r + 3, r, r + 3, r + 1]
            }
        }
        for (c, turned, light) in [(corners[0], true, sky.0), (corners.last!, false, sky.1)] {
            let p = turned ? [c[0], c[3], c[2], c[1]] : c
            quad(p, uv: turned ? [(0, 0), (0, thick), (wide, thick), (wide, 0)] : [(0, 0), (wide, 0), (wide, thick), (0, thick)], f, sky: [light, light, light, light])
        }
    }

    /// A single stone or a piece of timber, a little askew when it is near. `round` cuts its edges.
    mutating func stone(_ b: Block, _ f: Finish, sky: (Double, Double) = (1, 1), askew: Double = 0, round: Double = 0, cover: Double = 0) {
        let x = b.x - b.w / 2, X = x + b.w, y = b.bottom, Y = b.top, z = b.z - b.d / 2, Z = z + b.d, mid = Triple((x + X) / 2, (y + Y) / 2, (z + Z) / 2)
        let turn = isFine ? askew * swell(mid * 3.1, 1) : 0, (co, si) = (cos(turn), sin(turn))
        func at(_ p: Triple) -> Triple {
            let dx = p.x - mid.x, dz = p.z - mid.z
            var q = Triple(mid.x + dx * co - dz * si, p.y, mid.z + dx * si + dz * co)
            if isFine && askew > 0 { q += bulge(q) * 0.55 }
            return q
        }
        let r = isFine ? min(round, b.w * 0.3, b.d * 0.3, (Y - y) * 0.3) : 0
        func face(_ p: [Triple], _ uv: [(Double, Double)], _ light: [Double], _ n: Triple) {
            quad(p.map(at), uv: uv, f, sky: light, cover: [cover, cover, cover, cover], normals: r > 0 ? nil : [n, n, n, n])
        }
        let (lo, hi) = sky, s4 = [lo, lo, hi, hi]
        face([Triple(x + r, y, Z), Triple(X - r, y, Z), Triple(X - r, Y - r, Z), Triple(x + r, Y - r, Z)], [(x, y), (X, y), (X, Y), (x, Y)], s4, Triple(0, 0, 1))
        face([Triple(X - r, y, z), Triple(x + r, y, z), Triple(x + r, Y - r, z), Triple(X - r, Y - r, z)], [(-X, y), (-x, y), (-x, Y), (-X, Y)], s4, Triple(0, 0, -1))
        face([Triple(X, y, Z - r), Triple(X, y, z + r), Triple(X, Y - r, z + r), Triple(X, Y - r, Z - r)], [(-Z, y), (-z, y), (-z, Y), (-Z, Y)], s4, Triple(1, 0, 0))
        face([Triple(x, y, z + r), Triple(x, y, Z - r), Triple(x, Y - r, Z - r), Triple(x, Y - r, z + r)], [(z, y), (Z, y), (Z, Y), (z, Y)], s4, Triple(-1, 0, 0))
        face([Triple(x + r, Y, Z - r), Triple(X - r, Y, Z - r), Triple(X - r, Y, z + r), Triple(x + r, Y, z + r)], [(x, -Z), (X, -Z), (X, -z), (x, -z)], [hi, hi, hi, hi], Triple(0, 1, 0))
        if y > 0.02 { face([Triple(x + r, y, z), Triple(X - r, y, z), Triple(X - r, y, Z), Triple(x + r, y, Z)], [(x, z), (X, z), (X, Z), (x, Z)], [lo * 0.5, lo * 0.5, lo * 0.5, lo * 0.5], Triple(0, -1, 0)) }
        guard r > 0 else { return }
        // Worn edges: the four on top and the four that stand.
        for (p, uv) in [([Triple(x + r, Y - r, Z), Triple(X - r, Y - r, Z), Triple(X - r, Y, Z - r), Triple(x + r, Y, Z - r)], x),
                        ([Triple(X - r, Y - r, z), Triple(x + r, Y - r, z), Triple(x + r, Y, z + r), Triple(X - r, Y, z + r)], -X)] {
            quad(p.map(at), uv: [(uv, Y - r), (uv + b.w, Y - r), (uv + b.w, Y), (uv, Y)], f, sky: [hi, hi, hi, hi], cover: [cover, cover, cover, cover])
        }
        for (p, uv) in [([Triple(X, Y - r, Z - r), Triple(X, Y - r, z + r), Triple(X - r, Y, z + r), Triple(X - r, Y, Z - r)], -Z),
                        ([Triple(x, Y - r, z + r), Triple(x, Y - r, Z - r), Triple(x + r, Y, Z - r), Triple(x + r, Y, z + r)], z)] {
            quad(p.map(at), uv: [(uv, Y - r), (uv + b.d, Y - r), (uv + b.d, Y), (uv, Y)], f, sky: [hi, hi, hi, hi], cover: [cover, cover, cover, cover])
        }
        for (a, b2) in [((X - r, Z), (X, Z - r)), ((X, z + r), (X - r, z)), ((x + r, z), (x, z + r)), ((x, Z - r), (x + r, Z))] {
            quad([Triple(a.0, y, a.1), Triple(b2.0, y, b2.1), Triple(b2.0, Y - r, b2.1), Triple(a.0, Y - r, a.1)].map(at),
                 uv: [(a.0, y), (a.0 + r, y), (a.0 + r, Y), (a.0, Y)], f, sky: s4, cover: [cover, cover, cover, cover])
        }
        for (a, b2, t) in [((X - r, Z), (X, Z - r), (X - r, Z - r)), ((X, z + r), (X - r, z), (X - r, z + r)), ((x + r, z), (x, z + r), (x + r, z + r)), ((x, Z - r), (x + r, Z), (x + r, Z - r))] {
            triangle(at(Triple(a.0, Y - r, a.1)), at(Triple(b2.0, Y - r, b2.1)), at(Triple(t.0, Y, t.1)), f, uv: [(a.0, Y - r), (a.0 + r, Y - r), (a.0, Y)], sky: hi)
        }
    }

    /// A trunk between two points, barked by hand: not quite round, not quite straight, with its cut ends.
    mutating func trunk(_ a: Triple, _ b: Triple, _ radius: Double, _ f: Finish, sides: Int, taper: Double = 0.9, sky: (Double, Double) = (1, 1)) {
        let way = b - a, length = way.dot(way).squareRoot(), y = way / length
        var x = cross(y, abs(y.z) < 0.92 ? Triple(0, 0, 1) : Triple(1, 0, 0))
        x /= x.dot(x).squareRoot()
        let z = cross(x, y), rings = isFine ? max(1, min(4, Int(length / 1.1))) : 1, step = 2 * Double.pi / Double(sides), first = UInt32(positions.count)
        let about = Triple(a.x * 5.7, a.y * 5.7, a.z * 5.7)
        for j in 0...rings {
            let t = Double(j) / Double(rings), r = radius * (1 + (taper - 1) * t)
            let bow = isFine ? (x * swell(about + Triple(t * 2, 0, 0), 1) + z * swell(about + Triple(0, t * 2, 9), 1)) * (0.018 * sin(.pi * t)) : Triple()
            for i in 0...sides {
                let q = Double(i) * step, out = x * cos(q) + z * sin(q), k = isFine ? 1 + 0.09 * swell(about + out * 1.3 + Triple(0, t, 0), 1) : 1
                // Bark runs along the trunk, as the planks of the photograph run up.
                vertex(a + way * t + bow + out * (r * k), out, Double(i) * step * radius, length * t, f, sky: sky.0 + (sky.1 - sky.0) * t, cover: 0)
            }
        }
        let row = UInt32(sides + 1)
        for j in 0..<UInt32(rings) {
            for i in 0..<UInt32(sides) {
                let k = first + j * row + i
                indices += [k + 1, k, k + row, k + 1, k + row, k + row + 1]
            }
        }
        // The cuts are paler than the bark.
        var cut = f
        cut.tint = f.tint * 1.35
        for (end, n, r) in [(a, Triple() - y, radius), (b, y, radius * taper)] {
            let k = UInt32(positions.count)
            for i in 0..<sides {
                let q = Double(i) * step, out = x * cos(q) + z * sin(q)
                vertex(end + out * r, n, r * cos(q), r * sin(q), cut, sky: (sky.0 + sky.1) / 2, cover: 0)
            }
            for i in 1..<UInt32(sides - 1) { indices += n.dot(y) > 0 ? [k, k + i + 1, k + i] : [k, k + i, k + i + 1] }
        }
    }

    func packed() -> HouseMesh {
        let p = packVertices(positions, normals, tints, uvs), half = p.size / 2
        var bytes = p.bytes
        bytes.withUnsafeMutableBytes { raw in
            for i in positions.indices {
                let at = i * SceneryFile.vertexStride
                raw.storeBytes(of: kinds[i].littleEndian, toByteOffset: at + 6, as: UInt16.self)
                raw[at + 15] = UInt8(covers[i] * 255 + 0.5)
            }
        }
        var sorted = indices
        let parts = MeshParts(cutting: &sorted, side: isFine ? 2.4 : 4.8) { positions[$0] }
        return HouseMesh(vertices: bytes, indices: sorted, low: p.low, size: p.size, brightness: p.brightness, center: p.low + half, radius: dot(half, half).squareRoot(), parts: parts)
    }
}

/// The records of 24 bytes that Scenery.swift describes, for shapes that the app builds by itself.
func packVertices(_ positions: [Float3], _ normals: [Float3], _ colors: [Float3], _ uvs: [SIMD2<Float>]) -> (bytes: [UInt8], low: Float3, size: Float3, brightness: Float) {
    var low = positions.first ?? Float3(0, 0, 0), high = low, bright: Float = 1e-6
    for p in positions {
        low = Float3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
        high = Float3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
    }
    for c in colors { bright = max(bright, c.x, c.y, c.z) }
    let size = Float3(max(1e-6, high.x - low.x), max(1e-6, high.y - low.y), max(1e-6, high.z - low.z))
    var out = [UInt8](repeating: 0, count: positions.count * SceneryFile.vertexStride)
    out.withUnsafeMutableBytes { raw in
        for i in positions.indices {
            let at = i * SceneryFile.vertexStride, p = (positions[i] - low) / size, c = colors[i]
            func put<T: FixedWidthInteger>(_ v: T, _ offset: Int) { raw.storeBytes(of: v.littleEndian, toByteOffset: at + offset, as: T.self) }
            func root(_ v: Float) -> UInt8 { UInt8((max(0, v) / bright).squareRoot() * 255 + 0.5) }
            put(UInt16(p.x * 65535 + 0.5), 0); put(UInt16(p.y * 65535 + 0.5), 2); put(UInt16(p.z * 65535 + 0.5), 4)
            var n = normals[i]
            let l = abs(n.x) + abs(n.y) + abs(n.z)
            n = l > 0 ? n / l : Float3(0, 1, 0)
            var (u, v) = (n.x, n.y)
            if n.z < 0 { (u, v) = ((1 - abs(n.y)) * (n.x < 0 ? -1 : 1), (1 - abs(n.x)) * (n.y < 0 ? -1 : 1)) }
            put(Int16((u * 32767).rounded()), 8); put(Int16((v * 32767).rounded()), 10)
            put(root(c.x), 12); put(root(c.y), 13); put(root(c.z), 14)
            put(uvs[i].x.bitPattern, 16); put(uvs[i].y.bitPattern, 20)
        }
    }
    return (out, low, size, bright)
}
