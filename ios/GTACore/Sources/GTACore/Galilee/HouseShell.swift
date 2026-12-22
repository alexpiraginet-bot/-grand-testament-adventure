// Walls, roofs and courts of the houses, built from their plans while the player walks: port of src/quarter-house.ts, of the
// silhouettes in src/quarter-lod.ts and of `Faces` in src/village-geometry.ts. The village has its houses in cenario.bin; those of
// the five towns would weigh more than twice as much, so the app builds the few around him, as the web version does.
import Foundation

public enum HouseSurface: String, CaseIterable, Sendable { case stone, earth, wood, reed, paving }

/// A piece ready for the pipeline of the scenery: vertices of 24 bytes inside a box (`SceneryVertex` in Shaders.metal), one white instance.
public struct HouseMesh: Sendable {
    public let surface: HouseSurface
    /// `packed_ushort4` place and wind, `packed_short2` octahedral normal, `packed_uchar4` root of the colour, `packed_float2` uv.
    public let vertices: [UInt8]
    public let indices: [UInt32]
    public let low, size: Float3
    public let brightness: Float
    public let center: Float3
    public let radius: Float
    /// The paving only receives shadows.
    public var castsShadow: Bool { surface != .paving }
}

/// Quads and logs in the frame of one house, with measures in metres on the picture and a soft shade baked at the joints.
struct HouseFaces {
    let tile: Double
    private(set) var positions: [Float3] = [], normals: [Float3] = [], colors: [Float3] = [], uvs: [SIMD2<Float>] = [], indices: [UInt32] = []
    private var x = 0.0, y = 0.0, z = 0.0, c = 1.0, s = 0.0, phase = 0.0

    init(_ tile: Double) { self.tile = tile }

    mutating func setFrame(_ b: Building, _ phase: Double) {
        (x, y, z, c, s, self.phase) = (b.x, b.y, b.z, cos(b.rot), sin(b.rot), phase)
    }

    private mutating func vertex(_ p: Triple, _ n: Triple, _ u: Double, _ v: Double, _ color: Triple, _ f: Double) {
        let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot(), k = l > 0 ? 1 / l : 1
        positions.append(Float3(Float(x + p.x * c + p.z * s), Float(y + p.y), Float(z - p.x * s + p.z * c)))
        normals.append(Float3(Float((n.x * c + n.z * s) * k), Float(n.y * k), Float((n.z * c - n.x * s) * k)))
        uvs.append(SIMD2(Float(u / tile + phase), Float(v / tile + phase * 0.31)))
        colors.append(Float3(Float(color.x * f), Float(color.y * f), Float(color.z * f)))
    }

    private static func normal(_ a: Triple, _ b: Triple, _ c: Triple) -> Triple {
        let u = c - b, v = a - b
        return Triple(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
    }

    typealias Shade = (Double, Double, Double, Double)
    mutating func quad(_ a: Triple, _ b: Triple, _ c: Triple, _ d: Triple, _ color: Triple, _ width: Double, _ height: Double,
                       _ u: Double = 0, _ v: Double = 0, _ light: Shade = (1, 1, 1, 1)) {
        let i = UInt32(positions.count), first = Self.normal(a, b, c), second = Self.normal(a, c, d), both = first + second
        vertex(a, both, u, v, color, light.0)
        vertex(b, first, u + width, v, color, light.1)
        vertex(c, both, u + width, v + height, color, light.2)
        vertex(d, second, u, v + height, color, light.3)
        for k in [0, 1, 2, 0, 2, 3] as [UInt32] { indices.append(i + k) }
    }

    mutating func box(_ p: Block, _ color: Triple, _ base: Double = 1, _ top: Double = 1, course: Bool = false) {
        let x = p.x - p.w / 2, X = x + p.w, y = p.bottom, Y = p.top, z = p.z - p.d / 2, Z = z + p.d
        func at(_ lo: Double, _ hi: Double, _ l: Double, _ h: Double) {
            let t: Shade = (l, l, h, h)
            quad(Triple(x, lo, Z), Triple(X, lo, Z), Triple(X, hi, Z), Triple(x, hi, Z), color, p.w, hi - lo, x, lo, t)
            quad(Triple(X, lo, z), Triple(x, lo, z), Triple(x, hi, z), Triple(X, hi, z), color, p.w, hi - lo, -X, lo, t)
            quad(Triple(X, lo, Z), Triple(X, lo, z), Triple(X, hi, z), Triple(X, hi, Z), color, p.d, hi - lo, -Z, lo, t)
            quad(Triple(x, lo, z), Triple(x, lo, Z), Triple(x, hi, Z), Triple(x, hi, z), color, p.d, hi - lo, z, lo, t)
        }
        if course && Y - y > 0.75 {
            at(y, y + 0.42, base, 1)
            at(y + 0.42, Y - 0.24, 1, 1)
            at(Y - 0.24, Y, 1, top)
        } else { at(y, Y, base, top) }
        quad(Triple(x, Y, Z), Triple(X, Y, Z), Triple(X, Y, z), Triple(x, Y, z), color, p.w, p.d, x, -Z)
        quad(Triple(x, y, z), Triple(X, y, z), Triple(X, y, Z), Triple(x, y, Z), color, p.w, p.d, x, z, (0.49, 0.49, 0.49, 0.49))
    }

    /// A log between two points, thinner at the end, with its cut faces.
    mutating func pole(_ a: Triple, _ b: Triple, _ radius: Double, _ color: Triple, _ n: Int = 7, _ taper: Double = 0.91) {
        func cross(_ a: Triple, _ b: Triple) -> Triple { Triple(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
        func size(_ v: Triple) -> Double { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
        let length = size(b - a), y = (b - a) / length
        var x = cross(y, abs(y.z) < 0.92 ? Triple(0, 0, 1) : Triple(1, 0, 0))
        x /= size(x)
        let z = cross(x, y), step = radius * Double.pi * 2 / Double(n)
        func ring(_ center: Triple, _ r: Double, _ i: Int) -> Triple {
            let q = Double(i) / Double(n) * Double.pi * 2
            return center + x * (r * cos(q)) + z * (r * sin(q))
        }
        let foot = (0...n).map { ring(a, radius, $0) }, head = (0...n).map { ring(b, radius * taper, $0) }
        for i in 1...n { quad(foot[i], foot[i - 1], head[i - 1], head[i], color, step, length, -Double(i) * step, 0, (0.75, 0.75, 1, 1)) }
        for i in 1..<(n - 1) {
            for t in [(head[0], head[i + 1], head[i]), (foot[0], foot[i], foot[i + 1])] {
                let k = UInt32(positions.count), up = Self.normal(t.0, t.1, t.2)
                for p in [t.0, t.1, t.2] { vertex(p, up, p.x + p.y, p.z + p.y, color, 0.82) }
                indices += [k, k + 1, k + 2]
            }
        }
    }

    func packed(_ surface: HouseSurface) -> HouseMesh {
        let p = packVertices(positions, normals, colors, uvs), half = p.size / 2
        return HouseMesh(surface: surface, vertices: p.bytes, indices: indices, low: p.low, size: p.size, brightness: p.brightness, center: p.low + half,
                         radius: dot(half, half).squareRoot())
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

private func tint(_ hex: UInt32, _ f: Double = 1) -> Triple {
    let c = linearColor(hex)
    return Triple(Double(c.x) * f, Double(c.y) * f, Double(c.z) * f)
}

private struct Palette {
    var random: SeededRandom
    let hue: UInt32, rock, plaster: Triple, uniform: Double
    init(_ h: Dwelling) {
        var r = SeededRandom(UInt32(h.id * 24571 + 477))
        hue = [0x89929d, 0x949696, 0x7c8894, 0x838c95, 0xa5a6a4][h.id % 5]
        rock = tint(hue, 1.03 + r.next() * 0.27)
        plaster = tint(h.id % 2 == 1 ? 0xdfeaf3 : 0xf8faf5, 1.39 + r.next() * 0.46)
        uniform = 0.71 + r.next() * 0.52
        random = r
    }
}

private func block(_ x: Double, _ y: Double, _ z: Double, _ w: Double, _ h: Double, _ d: Double) -> Block {
    Block(x: x, z: z, w: w, d: d, bottom: y - h / 2, top: y + h / 2)
}

/// What is left of the plaster, with a ragged edge above the lower courses of stone.
private func plaster(_ faces: inout HouseFaces, _ p: Block, _ side: Double, _ color: Triple, _ seed: Int) {
    let top = p.top - 0.015, low = p.bottom + 0.006, s = Double(seed)
    if top - low < 0.32 { return }
    let n = max(2, Int((p.w / (low > 1 ? 0.33 : 0.103)).rounded(.up))), step = p.w / Double(n)
    func border(_ x: Double) -> Double {
        let wear = 0.096 * sin(x * 3.61 + s) + 0.061 * cos(x * 1.92 + s * 0.85) + 0.038 * sin(x * 10.8)
        let ripple = 0.041 * sin(x * 20.5 + s * 3.721) + 0.014 * sin(x * 67.23 + s)
        let peel = 0.274 * pow(max(0, sin(x * 1.13 + s)), 5) + 0.104 * pow(max(0, cos(26.12 * x + s)), 6)
        let height = 0.29 + Double(seed % 4) * 0.118 + wear + ripple + peel
        return max(low, min(top - 0.055, 1.047, height))
    }
    let z = p.z + side * (p.d / 2 + 0.009), band = low > 1 ? low : min(top - 0.023, 1.104)
    if top - band > 0.018 {
        let edge = p.x - side * p.w / 2, far = p.x + side * p.w / 2
        faces.quad(Triple(edge, band, z), Triple(far, band, z), Triple(far, top, z), Triple(edge, top, z), color, p.w, top - band, edge * side, band, (0.93, 0.93, 0.88, 0.88))
    }
    if band == low { return }
    for i in 0..<n {
        let x = p.x - side * (p.w / 2 - Double(i) * step), X = x + side * step, a = border(x), b = border(X), y = min(band - 0.003, max(a, b) + 0.035)
        if y < band {
            faces.quad(Triple(x, y, z), Triple(X, y, z), Triple(X, band, z), Triple(x, band, z), color, step, band - y, x * side, y, (0.85, 0.85, 0.93, 0.93))
        }
        faces.quad(Triple(x, a, z), Triple(X, b, z), Triple(X, y, z), Triple(x, y, z), color, step, y - (a + b) * 0.5, x * side, (a + b) * 0.5, (0.65, 0.77, 0.85, 0.85))
    }
}

struct HouseShell {
    var stone = HouseFaces(2.16), earth = HouseFaces(2.05), wood = HouseFaces(0.96), reed = HouseFaces(1.6), paving = HouseFaces(2.42)
    var parts: [(HouseSurface, HouseFaces)] { [(.stone, stone), (.earth, earth), (.wood, wood), (.reed, reed), (.paving, paving)] }

    /// The whole house, as seen from the street and from inside.
    mutating func add(_ h: Dwelling) {
        let b = h.plan, w = b.w / 2, d = b.d / 2, palette = Palette(h), rock = palette.rock
        var r = palette.random
        let beam = tint([0xbf9871, 0xc39a72, 0x957456, 0xad8867][h.id % 4])
        stone.setFrame(b, r.next())
        wood.setFrame(b, r.next())
        earth.setFrame(b, r.next())
        reed.setFrame(b, r.next())
        paving.setFrame(b, r.next())
        stone.box(Block(x: 0, z: 0, w: b.w + 0.042, d: b.d + 0.042, bottom: -b.foundation, top: -0.058), tint(palette.hue, 0.72), 0.29, 0.83)
        paving.box(Block(x: 0, z: 0, w: b.w, d: b.d, bottom: -0.06, top: 0), tint(0xf3dfc3, 1.28))
        for part in h.steps { stone.box(part, tint(0xacb1af, 1.17), 0.4, 0.77) }
        for wall in h.walls {
            let rear = wall.z < h.partition + 0.02
            stone.box(wall, rock * (rear ? 0.86 : 1), wall.bottom > 0 ? 0.52 : 0.35, rear ? 0.56 : 0.91, course: true)
            if wall.d != wallThickness { continue }
            if wall.z == h.partition || abs(wall.z + d - wallThickness / 2) < 0.01 { plaster(&earth, wall, 1, palette.plaster * 0.76, h.id + 1) }
            if h.id % 5 == 0 || h.id % 5 == 3 || (h.id % 5 == 1 && wall.z > 0) { plaster(&earth, wall, wall.z < 0 ? -1 : 1, palette.plaster, h.id) }
        }
        for o in h.openings { opening(o, h, beam, rock, &r) }
        for post in h.posts {
            wood.pole(Triple(post.x, 0, post.z), Triple(post.x, post.top, post.z), 0.088, beam)
            stone.box(block(post.x, 0.1, post.z, 0.22, 0.2, 0.22), rock)
        }
        for (i, roof) in h.roofs.enumerated() {
            var band = roof, clay = roof
            band.top = roof.bottom + 0.092
            (clay.w, clay.d, clay.bottom) = (roof.w - 0.06, roof.d - 0.08, band.top)
            reed.box(band, tint(0xe3b470, 2.8), 0.64, 0.9)
            earth.box(clay, tint(0xe0c098, palette.uniform))
            let total = max(3, Int((roof.w / 0.67 + 0.5).rounded(.down))), spacing = roof.w / Double(total), y = roof.bottom - 0.037
            for j in 0..<total {
                let x = roof.x - roof.w / 2 + spacing * (Double(j) + 0.5), start = Triple(x, y, roof.z - roof.d / 2 - 0.065)
                let end = Triple(x + 0.043 * r.next(), y - 0.008, roof.z + roof.d / 2 + 0.07 + r.next() * 0.155)
                let radius = 0.071 + r.next() * 0.024
                wood.pole(start, end, radius, beam, i > 0 ? 5 : 7, 0.88 + r.next() * 0.12)
            }
            if i > 0 { continue }
            for side in [-1.0, 1] { stone.box(block(side * (w - 0.115), roof.top + 0.118, roof.z, 0.24, 0.24, roof.d - 0.13), rock, 0.73, 0.87) }
            stone.box(block(0, roof.top + 0.118, -d + 0.132, b.w - 0.46, 0.24, 0.24), rock, 0.75, 0.84)
        }
        // Loose stones of different lengths on the front wall.
        let front = h.walls.first { $0.z == h.gate.z }!.top
        var left = -w - 0.035
        while left < w {
            let length = min(w + 0.035 - left, 0.44 + r.next() * 0.61), height = 0.084 + r.next() * 0.042
            stone.box(block(left + length / 2, front + height / 2, d - wallThickness / 2, length - 0.004, height, wallThickness + 0.075), tint(palette.hue, 0.96 + r.next() * 0.38), 0.68, 1)
            left += length
        }
    }

    private mutating func opening(_ o: Opening, _ h: Dwelling, _ beam: Triple, _ rock: Triple, _ r: inout SeededRandom) {
        let sill = o.kind == .window, t = wallThickness
        let lintel = block(o.x, o.top + 0.073, o.z, o.width + (o.kind == .gate ? 0.49 : 0.35), 0.154, t + 0.105)
        if sill {
            stone.box(lintel, tint(0x93958d), 0.69, 0.94)
            stone.box(block(o.x, o.bottom - 0.056, o.z, o.width + 0.25, 0.114, t + 0.14), tint(0xb3b4a8))
            // The shutter stands back and leaves the middle open to the day.
            if h.id % 3 == 1 { return }
            for i in 0..<3 {
                let x = o.x - o.width / 2 + 0.082 + Double(i) * 0.104
                wood.box(block(x, (o.bottom + o.top) / 2, o.z - 0.081, 0.097, o.top - o.bottom, 0.036), tint(0xb78b67, 0.71 + r.next() * 0.3))
            }
            wood.box(block(o.x - o.width / 2 + 0.175, 1.52, o.z - 0.053, 0.35, 0.06, 0.037), beam)
            return
        }
        wood.box(lintel, beam, 0.69, 0.94)
        for side in [-1.0, 1] {
            let x = o.x + side * (o.width / 2 + 0.066)
            wood.box(block(x, o.top / 2, o.z, 0.134, o.top, t + 0.049), beam, 0.46, 0.77, course: true)
            stone.box(block(x, 0.106, o.z, 0.191, 0.212, t + 0.086), rock, 0.6, 0.86)
        }
    }

    /// Only the planes that show from afar, with the court still open. Uses the stone and the earth.
    mutating func addSilhouette(_ h: Dwelling) {
        let b = h.plan, d = b.d / 2, w = b.w / 2, t = wallThickness, side = w - t, palette = Palette(h), rock = palette.rock
        var r = palette.random
        let front = h.walls.first { $0.z == h.gate.z }!.top + 0.099, roof = h.roofs[0], edge = roof.z + roof.d / 2, top = roof.top, lip = top + 0.235
        stone.setFrame(b, r.next())
        _ = r.next()
        earth.setFrame(b, r.next())
        let clay = tint(0xe0c098, palette.uniform), base = -b.foundation
        func sign(_ v: Double) -> Double { v > 0 ? 1 : v < 0 ? -1 : 0 }
        func wall(_ x: Double, _ z: Double, _ X: Double, _ Z: Double, _ lo: Double, _ hi: Double, _ inside: Bool = false) {
            let dx = X - x, length = abs(dx) + abs(Z - z), u = dx != 0 ? x * sign(dx) : z * sign(Z - z)
            stone.quad(Triple(x, lo, z), Triple(X, lo, Z), Triple(X, hi, Z), Triple(x, hi, z), rock, length, hi - lo, u, lo, inside ? (0.34, 0.34, 0.74, 0.74) : (0.42, 0.42, 1, 1))
        }
        func slab(_ f: inout HouseFaces, _ x: Double, _ X: Double, _ z: Double, _ Z: Double, _ y: Double, _ color: Triple, _ light: HouseFaces.Shade = (1, 1, 1, 1)) {
            f.quad(Triple(x, y, Z), Triple(X, y, Z), Triple(X, y, z), Triple(x, y, z), color, X - x, Z - z, x, -Z, light)
        }
        func outside(_ s: Double, _ hi: Double, _ stop: Double, _ rendered: Bool) {
            let a = -w * s, b = w * s, z = d * s
            if !rendered { return wall(a, z, b, z, base, hi) }
            let low = 0.376 + 0.101 * Double(h.id % 4)
            wall(a, z, b, z, base, low)
            wall(a, z, b, z, stop, hi)
            earth.quad(Triple(a, low, z), Triple(b, low, z), Triple(b, stop, z), Triple(a, stop, z), palette.plaster, 2 * w, stop - low, -w, low, (0.8, 0.8, 0.93, 0.93))
        }
        let dressed = h.id % 5 == 0 || h.id % 5 == 3
        outside(1, front, front - 0.099, dressed || h.id % 5 == 1)
        wall(side, d - t, -side, d - t, 0, front, true)
        slab(&stone, -w, w, d - t, d, front, rock)
        outside(-1, lip, b.h, dressed)
        wall(-side, edge, side, edge, 0, top, true)
        wall(-w + 0.236, -d + 0.236, w - 0.236, -d + 0.236, top, lip, true)
        slab(&stone, -w, w, -d, -d + 0.236, lip, rock)
        for s in [-1.0, 1] {
            let outer = w * s, inner = side * s, cap = (w - 0.236) * s
            func vertical(_ x: Double, _ z: Double, _ Z: Double, _ y: Double, _ Y: Double, _ inside: Bool = false) {
                let turned = (s == 1) != inside
                wall(x, turned ? Z : z, x, turned ? z : Z, y, Y, inside)
            }
            vertical(outer, -d, edge, base, lip)
            vertical(outer, edge, d, base, front)
            vertical(cap, -d + 0.236, edge, top, lip, true)
            vertical(inner, edge, d - t, 0, front, true)
            wall(s < 0 ? outer : inner, edge, s < 0 ? inner : outer, edge, front, top)
            wall(s < 0 ? outer : cap, edge, s < 0 ? cap : outer, edge, top, lip)
            slab(&stone, min(cap, outer), max(cap, outer), -d + 0.236, edge, lip, rock)
            slab(&stone, min(inner, outer), max(inner, outer), edge, d - t, front, rock)
        }
        slab(&earth, -w + 0.236, w - 0.236, -d + 0.236, edge, top, clay, (0.95, 0.95, 0.72, 0.72))
        slab(&earth, -side, side, edge, d - t, 0, tint(0xb89b7b), (0.78, 0.78, 0.51, 0.51))
        if h.roofs.count > 1 {
            let porch = h.roofs[1], x = porch.x - porch.w / 2, X = porch.x + porch.w / 2, Z = porch.z + porch.d / 2, left = porch.x < 0, p = h.posts[0]
            slab(&earth, x, X, edge, Z, porch.top, clay, (1, 1, 0.73, 0.73))
            wall(left ? X : x, left ? Z : edge, left ? X : x, left ? edge : Z, porch.bottom, porch.top, true)
            wall(x, Z, X, Z, porch.bottom, porch.top)
            wall(p.x - 0.071, p.z, p.x + 0.071, p.z, 0, p.top, true)
            wall(p.x, p.z - 0.071, p.x, p.z + 0.071, 0, p.top, true)
        }
        for o in h.openings where o.kind != .passage {
            let s = sign(o.z), a = o.x - s * o.width / 2, c = o.x + s * o.width / 2, z = s * (d + 0.043)
            stone.quad(Triple(a, o.bottom, z), Triple(c, o.bottom, z), Triple(c, o.top, z), Triple(a, o.top, z), tint(o.kind == .gate ? 0x543d2c : 0x342a22), o.width, o.top - o.bottom, a * s, o.bottom)
            if s < 0 { continue }
            stone.quad(Triple(a - 0.12, o.top, z), Triple(c + 0.12, o.top, z), Triple(c + 0.12, o.top + 0.139, z), Triple(a - 0.12, o.top + 0.139, z), tint(0x392e27), o.width + 0.24, 0.139, a - 0.12, o.top)
        }
        guard let step = h.steps.first else { return }
        // One slope instead of the treads.
        let length = Double(h.steps.count) * step.d, x = h.gate.x - step.w / 2, X = x + step.w, Z = d + length, toe = h.steps.last!.top, floor = step.bottom
        stone.quad(Triple(x, toe, Z), Triple(X, toe, Z), Triple(X, 0, d), Triple(x, 0, d), rock, step.w, length)
        wall(x, Z, X, Z, floor, toe)
        stone.quad(Triple(x, floor, d), Triple(x, floor, Z), Triple(x, toe, Z), Triple(x, 0, d), rock, length, -floor)
        stone.quad(Triple(X, floor, Z), Triple(X, floor, d), Triple(X, 0, d), Triple(X, toe, Z), rock, length, -floor)
    }
}

/// Blocks of up to five houses, and which of them are seen whole. Port of `streetSectors`.
public final class HouseSectors {
    public struct Block: Sendable {
        public let homes: [Dwelling]
        /// Rectangle of the centres of its houses, from which the distance is measured.
        public let area: (minX: Double, minZ: Double, maxX: Double, maxZ: Double)
        public fileprivate(set) var distance = Double.infinity
        /// Whole, with its doors. It enters at 23 m (36 on computers) and leaves four metres later.
        public fileprivate(set) var isNear = false
        /// Its silhouette is drawn, up to 320 m (670).
        public fileprivate(set) var isFar = false

        /// Every wall, beam and stone. Takes a few milliseconds: build it outside the frame.
        public func whole() -> [HouseMesh] { Self.pieces(homes) { $0.add($1) } }
        /// The planes seen from afar, only stone and earth. They cast no shadow.
        public func silhouette() -> [HouseMesh] { Self.pieces(homes) { $0.addSilhouette($1) } }
        private static func pieces(_ homes: [Dwelling], _ add: (inout HouseShell, Dwelling) -> Void) -> [HouseMesh] {
            var shell = HouseShell()
            for h in homes { add(&shell, h) }
            return shell.parts.filter { !$0.1.indices.isEmpty }.map { $0.1.packed($0.0) }
        }
    }

    public private(set) var blocks: [Block] = []
    /// How many whole blocks to keep in memory.
    public let limit: Int
    private let enter, exit, prefetch, reach: Double
    private var last = Vec2(.infinity, .infinity)

    public init(_ homes: [Dwelling], mobile: Bool) {
        (enter, reach, limit) = mobile ? (23, 320, 20) : (36, 670, 32)
        exit = enter + 4
        prefetch = exit + 14
        var order: [Int] = [], bins: [Int: [Dwelling]] = [:]
        for h in homes {
            let id = Int((h.plan.x / 29).rounded(.down)) * 65536 + Int((h.plan.z / 29).rounded(.down))
            if bins[id] == nil { order.append(id) }
            bins[id, default: []].append(h)
        }
        func split(_ list: [Dwelling]) {
            let xs = list.map(\.plan.x), zs = list.map(\.plan.z), area = (minX: xs.min()!, minZ: zs.min()!, maxX: xs.max()!, maxZ: zs.max()!)
            if list.count <= 5 { return blocks.append(Block(homes: list, area: area)) }
            let axis: KeyPath<Dwelling, Double> = area.maxX - area.minX > area.maxZ - area.minZ ? \.plan.x : \.plan.z
            let sorted = list.sorted { ($0[keyPath: axis], $0.id) < ($1[keyPath: axis], $1.id) }, half = (list.count + 1) / 2
            split(Array(sorted[..<half]))
            split(Array(sorted[half...]))
        }
        for id in order { split(bins[id]!) }
    }

    /// Call it every frame. `needed` are the blocks to have whole, the nearest first: those that are near now, then those he may
    /// reach soon. Forget the others when there are more than `limit`. Nil while he has not moved two metres.
    public func update(_ p: Vec2) -> (near: [Int], needed: [Int])? {
        if (last.x - p.x) * (last.x - p.x) + (last.z - p.z) * (last.z - p.z) <= 2.1 * 2.1 { return nil }
        last = p
        var near: [Int] = [], soon: [Int] = []
        for i in blocks.indices {
            let a = blocks[i].area, dx = max(a.minX - p.x, 0, p.x - a.maxX), dz = max(a.minZ - p.z, 0, p.z - a.maxZ), d = (dx * dx + dz * dz).squareRoot()
            blocks[i].distance = d
            blocks[i].isNear = d < (blocks[i].isNear ? exit : enter)
            blocks[i].isFar = !blocks[i].isNear && d < reach
            if blocks[i].isNear { near.append(i) } else if d < prefetch { soon.append(i) }
        }
        func close(_ list: [Int]) -> [Int] { list.sorted { (blocks[$0].distance, $0) < (blocks[$1].distance, $1) } }
        return (near, close(near) + close(soon).prefix(max(0, limit - near.count)))
    }
}
