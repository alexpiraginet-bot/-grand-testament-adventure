// The woollen blanket, its girth and the rope that the rider holds: port of src/donkey-pad.ts. It is cut on the coat of the
// private mesh when that is loaded, so nothing of it is stored.
import Foundation

/// A curve through points that never overshoots between them, as the centripetal one of three.js.
private struct Rope {
    let points: [Double3]
    private var lengths: [Double] = [0]

    init(_ points: [Double3]) {
        self.points = points
        var last = points[0]
        for i in 1...200 {
            let p = at(Double(i) / 200)
            lengths.append(lengths[i - 1] + (p - last).length)
            last = p
        }
    }

    func at(_ t: Double) -> Double3 {
        let n = points.count, p = Double(n - 1) * t, i = min(Int(p), n - 2), u = p - Double(i)
        let b = points[i], c = points[i + 1], a = i > 0 ? points[i - 1] : b * 2 - c, d = i + 2 < n ? points[i + 2] : c * 2 - b
        func knot(_ p: Double3, _ q: Double3) -> Double { (q - p).length.squareRoot() }
        var one = knot(a, b), two = knot(b, c), three = knot(c, d)
        if two < 1e-4 { two = 1 }
        if one < 1e-4 { one = two }
        if three < 1e-4 { three = two }
        let start: Double3 = ((b - a) / one - (c - a) / (one + two) + (c - b) / two) * two
        let end: Double3 = ((c - b) / two - (d - b) / (two + three) + (d - c) / three) * two
        let square: Double3 = (c - b) * 3 - start * 2 - end, cube: Double3 = (b - c) * 2 + start + end
        return b + (start + (square + cube * u) * u) * u
    }

    /// The parameter at a share of the whole length.
    private func along(_ share: Double) -> Double {
        let goal = share * lengths[200], i = min(199, max(0, (lengths.firstIndex { $0 > goal } ?? 201) - 1))
        return (Double(i) + (goal - lengths[i]) / (lengths[i + 1] - lengths[i])) / 200
    }

    /// Points at even distances, each with two directions across the rope that do not twist.
    func rings(_ n: Int) -> [(at: Double3, out: Double3, side: Double3)] {
        var out = Double3(0, 0, 1)
        return (0...n).map { i in
            let t = along(Double(i) / Double(n)), way = (at(min(1, t + 0.0001)) - at(max(0, t - 0.0001))).unit
            out = (out - way * out.dot(way)).unit
            return (at(t), out, way.cross(out))
        }
    }
}

/// Where the rider sits, holds and grips with the knees, in the frame of the donkey.
struct PadGrip {
    var seat = Double3(), leftHand = Double3(), rightHand = Double3(), leftKnee = Double3(), rightKnee = Double3()
}

public final class DonkeyPad {
    private static let cx = 0.089, cy = 0.693
    /// From the space of the skin to the idle pose of the donkey.
    private static let rest = Frame3(at: Double3(0, -0.0435, 0), turn: Rotation3(yaw: -.pi / 2), size: 1.6224251), bind = rest.inverse

    /// In the space of the donkey's skin: the same joint matrices move it.
    public let vertices: [SkinnedVertex]
    /// Grey that multiplies the image in each vertex.
    public let shades: [Float]
    /// Both sides are seen.
    public let indices: [UInt32]
    /// The vertices that change with the lift of the rope.
    public let rope: Range<Int>
    private let lifts: [[(at: Float3, normal: Float3)]]

    private typealias Fit = (p: Double3, weights: [Double])

    init?(_ model: AnimalModel) {
        guard model.kind == .donkey, model.vertices.count == 11073, model.indices.count == 53064 else { return nil }
        let fit = Self.tailor(model)
        var points: [Double3] = [], images: [(Float, Float)] = [], skin: [(SIMD4<UInt16>, Float4Packed)] = [], shade: [Float] = [], index: [UInt32] = []
        func vertex(_ f: Fit, _ u: Double, _ v: Double, _ light: Double = 1) -> Int {
            // The four strongest influences, as on the coat.
            let used = f.weights.indices.filter { f.weights[$0] > 1e-7 }.sorted { f.weights[$0] > f.weights[$1] }.prefix(4)
            let total = used.reduce(0) { $0 + f.weights[$1] }
            var ids = SIMD4<UInt16>(), share = SIMD4<Float>()
            for (k, i) in used.enumerated() { ids[k] = UInt16(i); share[k] = Float(f.weights[i] / total) }
            points.append(f.p)
            images.append((Float(u), Float(v)))
            skin.append((ids, Float4Packed(x: share[0], y: share[1], z: share[2], w: share[3])))
            shade.append(Float(light))
            return points.count - 1
        }
        func quad(_ a: Int, _ b: Int, _ c: Int, _ d: Int) { for i in [a, b, c, c, b, d] { index.append(UInt32(i)) } }

        let U = 44, V = 26
        func edge(_ t: Double) -> Double { 1.58 + 0.116 * sin(t * .pi) - 0.106 * pow(1 - t, 3) }
        func blanket(_ i: Int, _ j: Int, inset: Double = 0) -> Int {
            let u = Double(i * 2) / Double(U) - 1, t = Double(j) / Double(V), k = abs(u), hem = min(i, U - i, j, V - j) == 0
            let z = -0.16 + 0.52 * t + 0.033 * smoothstep(k, 0.78, 1) * pow(1 - 2 * t, 5)
            let loft = 0.021 + 0.010 * (1 - smoothstep(k, 0.04, 0.72)) - (hem ? 0.004 : 0), x = Double(i), y = Double(j)
            let fold: Double = k * k * (0.0022 * sin(y * 1.72 + x * 0.17) + 0.0018 * cos(y * 2.63 - x * 0.23))
            return vertex(fit(u * edge(t), z, mix(loft + fold, 0.007, inset)), (x / Double(U) * 509 + 1.5) / 512, (t * 205 + 1.5) / 256, (1 - inset * 0.63) * (1 - 0.065 * k))
        }
        for j in 0...V {
            for i in 0...U {
                let a = blanket(i, j)
                if i > 0 && j > 0 { quad(a - U - 2, a - 1, a - U - 1, a) }
            }
        }
        // All four edges roll into the darker underside.
        let rim = (0..<U).map { $0 } + (0..<V).map { $0 * (U + 1) + U } + (1...U).reversed().map { V * (U + 1) + $0 } + (1...V).reversed().map { $0 * (U + 1) }
        let under = rim.map { blanket($0 % (U + 1), $0 / (U + 1), inset: 1) }
        for i in rim.indices { let j = (i + 1) % rim.count; quad(rim[i], rim[j], under[i], under[j]) }

        // The girth lies behind the elbows and comes over the blanket on both flanks.
        let end = 0.92
        func anchor(_ side: Double) -> Fit { fit(side * end, -0.083, 0.049) }
        for j in 0...64 {
            for i in 0...4 {
                let around = mix(end, 2 * .pi - end, Double(j) / 64), depth = min(around, 2 * .pi - around), across = Double(i - 2)
                let z = -0.083 + 0.142 * smoothstep(depth, end, 2.23) + across * 0.014
                let d = 0.033 - 0.020 * smoothstep(depth, 1.68, 1.91) + 0.009 * (1 - smoothstep(depth, end, end + 0.17))
                let a = vertex(fit(around, z, d - 0.003 * abs(across)), 0.05 + 0.9 * Double(j) / 64, (208.5 + 23 * Double(i) / 4) / 256)
                if i > 0 && j > 0 { quad(a - 6, a - 5, a - 1, a) }
            }
        }

        // Twine closes the leather, and short bundles of warp finish the lower edge.
        for side in [-1.0, 1.0] {
            let a = anchor(side), radial = Double3(side * sin(end), cos(end), 0), across = Double3(side * cos(end), -sin(end), 0)
            for k in 0...10 {
                for j in 0...10 {
                    let turn = Double(j) * .pi / 5, tip = .pi * (Double(k) / 10 - 0.5), r = (0.0225 + 0.0025 * cos(Double(k) * 3.14)) * cos(tip)
                    var q = a.p + radial * (0.004 + r * cos(turn)) + across * (0.022 * sin(tip))
                    q.z += r * sin(turn)
                    let i = vertex((q, a.weights), 0.34 + 0.17 * Double(j) / 10, (232.5 + 23 * Double(k) / 10) / 256, 0.79)
                    if j > 0 && k > 0 { quad(i - 12, i - 11, i - 1, i) }
                }
            }
            for k in 1..<V {
                let t = Double(k) / Double(V), z = -0.16 + 0.52 * t + 0.033 * pow(1 - 2 * t, 5)
                if z > -0.067 && z < 0.028 { continue }
                let at = fit(side * edge(t), z, 0.013), drop = [0, 0.007, 0.012, 0.024 + 0.006 * sin(13.2 * Double(k))], widths = [0.0034, 0.005, 0.003, 0.0054]
                for j in 0..<4 {
                    for h in 0...5 {
                        let turn = Double(h) * 2 * .pi / 5, r = widths[j], n = Double(j)
                        let q = at.p + Double3(side * (r * cos(turn) + n * 0.0013), 0.004 - drop[j], r * sin(turn) + 0.001 * n * cos(Double(k)))
                        let i = vertex((q, at.weights), 0.1 + Double(k) * 0.021 + Double(h) * 0.001, (233 + n * 7) / 256, j == 1 ? 0.4 : 0.78)
                        if j > 0 && h > 0 { quad(i - 7, i - 6, i - 1, i) }
                    }
                }
            }
        }

        // The grip is across. Released, its middle rests on the withers and the spare length hangs beside the neck.
        // These drops keep the loop within a few millimetres of one length while he gathers the slack.
        let start = points.count, N = 80, S = 10, drops = [0.012, 0.0215, 0.03, 0.037, 0.042, 0.045, 0.0475, 0.043, 0]
        let curves = drops.enumerated().map { i, drop -> [(at: Double3, out: Double3, side: Double3)] in
            let t = Double(i) / Double(drops.count - 1), h = mix(1.026, 1.187, t)
            func half(_ s: Double) -> [Double3] {
                func p(_ x: Double, _ y: Double, _ z: Double) -> Double3 { Double3(Self.cx + s * x, y, z) }
                let low = [p(0.211, 0.801, -0.139), p(0.219, 0.816, -0.221), p(0.157, 0.915, -0.23), p(0.127, 0.994, -0.213)]
                let high = [p(0.213, 0.903, -0.102), p(0.198, 1.029, -0.16), p(0.174, 1.14, -0.197), p(0.148, 1.181, -0.207)]
                var line = zip(low, high).map { $0.mixed($1, t) }
                line[0] += Double3(s * 0.13, -0.86, 0) * drop
                line[1] += Double3(s * 0.14, -1, -0.28) * drop
                return [anchor(s).p] + line + [p(0.105, h, -0.207), p(0.05, h, -0.207)]
            }
            return Rope(half(-1) + [Double3(Self.cx, mix(1.021, 1.184, t), -0.207)] + half(1).reversed()).rings(N)
        }
        var shapes = drops.map { _ in [(at: Double3, normal: Double3)]() }
        for i in 0...N {
            let k = min(i, N - i), held = smoothstep(Double(k), 0, 11)
            let weights = anchor(i < N / 2 ? -1 : 1).weights.enumerated().map { mix($0.element, $0.offset == 0 ? 1 : 0, held) }
            for j in 0...S {
                let turn = 2 * .pi * Double(j) / Double(S), r = (k < 4 ? 0.018 : k == 4 ? 0.016 : 0.014) + 0.0008 * cos(3 * turn - 3 * Double(i))
                for (n, curve) in curves.enumerated() {
                    let normal = curve[i].out * cos(turn) + curve[i].side * sin(turn)
                    shapes[n].append((curve[i].at + normal * r, normal))
                }
                let a = vertex((shapes[0].last!.at, weights), 0.01 + 0.98 * Double(i) / Double(N), (232.5 + 23 * Double(j) / Double(S)) / 256, k < 5 ? 0.59 : 1)
                if i > 0 && j > 0 { quad(a - S - 2, a - S - 1, a - 1, a) }
            }
        }
        rope = start..<points.count
        lifts = shapes.map { $0.map { (Self.bind.point($0.at).float3, Self.bind.turn.turning($0.normal).float3) } }

        var normals = [Double3](repeating: Double3(), count: points.count)
        for i in stride(from: 0, to: index.count, by: 3) {
            let a = Int(index[i]), b = Int(index[i + 1]), c = Int(index[i + 2]), n = (points[c] - points[b]).cross(points[a] - points[b])
            normals[a] += n; normals[b] += n; normals[c] += n
        }
        vertices = points.indices.map { i in
            let p = Self.bind.point(points[i]).float3, n = Self.bind.turn.turning(normals[i].unit).float3
            return SkinnedVertex(px: p.x, py: p.y, pz: p.z, nx: n.x, ny: n.y, nz: n.z, u: images[i].0, v: images[i].1, joints: skin[i].0, weights: skin[i].1)
        }
        (shades, indices) = (shade, index)
    }

    /// Finds the coat from the axis of the trunk, with the skin of the triangle that it meets.
    private static func tailor(_ model: AnimalModel) -> (_ angle: Double, _ z: Double, _ offset: Double) -> Fit {
        let points = model.vertices.map { rest.point(Double3(Double($0.px), Double($0.py), Double($0.pz))) }, index = model.indices.map(Int.init)
        let around = 64, along = 44, angles = points.map { atan2($0.x - cx, $0.y - cy) * Double(around) / (2 * .pi) }
        func ring(_ z: Double) -> Int { Int(((z + 0.20) * Double(along) / 0.60).rounded(.down)) }
        func column(_ k: Int) -> Int { (k % around + around) % around }
        var bins = [[Int]](repeating: [], count: around * along)
        for i in stride(from: 0, to: index.count, by: 3) {
            let face = [index[i], index[i + 1], index[i + 2]], depth = face.map { points[$0].z }
            let from = max(0, ring(depth.min()!)), to = min(along - 1, ring(depth.max()!))
            if to < from { continue }
            let a = angles[face[0]], turned = face.map { angles[$0] + Double(around) * ((a - angles[$0]) / Double(around)).rounded() }
            for j in from...to { for k in Int(turned.min()!.rounded(.down))...Int(turned.max()!.rounded(.down)) { bins[j * around + column(k)].append(i) } }
        }
        return { angle, z, offset in
            let origin = Double3(cx, cy, z), way = Double3(sin(angle), cos(angle), 0)
            var nearest = Double.infinity, hit: (face: Int, b: Double, c: Double)?
            for i in bins[ring(z) * around + column(Int((angle * Double(around) / (2 * .pi)).rounded(.down)))] {
                let a = points[index[i]], e = points[index[i + 1]] - a, f = points[index[i + 2]] - a, d = way.dot(e.cross(f))
                if d == 0 { continue }
                let q = origin - a, u = way.dot(q.cross(f)) / d, v = way.dot(e.cross(q)) / d, r = -q.dot(e.cross(f)) / d
                if u >= 0 && v >= 0 && u + v <= 1 && r >= 0 && r < nearest { (nearest, hit) = (r, (i, u, v)) }
            }
            var weights = [Double](repeating: 0, count: model.jointCount)
            guard let hit else { return (origin, weights) }
            for (k, share) in [1 - hit.b - hit.c, hit.b, hit.c].enumerated() {
                let v = model.vertices[index[hit.face + k]], w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]
                for j in 0..<4 { weights[Int(v.joints[j])] += Double(w[j]) * share }
            }
            return (origin + way * (nearest + offset), weights)
        }
    }

    /// The vertices of `rope`: 0 lies on the neck, 1 is held.
    public func ropeVertices(lift: Double) -> [SkinnedVertex] {
        let phase = clamp(lift) * Double(lifts.count - 1), k = min(lifts.count - 2, Int(phase)), t = Float(phase - Double(k))
        return rope.map { i in
            let a = lifts[k][i - rope.lowerBound], b = lifts[k + 1][i - rope.lowerBound], p = a.at + (b.at - a.at) * t, n = a.normal + (b.normal - a.normal) * t
            var v = vertices[i]
            (v.px, v.py, v.pz, v.nx, v.ny, v.nz) = (p.x, p.y, p.z, n.x, n.y, n.z)
            return v
        }
    }

    /// `body` moves the blanket, as `DonkeyStride.body`.
    static func grip(_ body: Frame3, lift: Double) -> PadGrip {
        func at(_ x: Double, _ y: Double, _ z: Double) -> Double3 { body.point(Double3(cx + x, y, z)) }
        let h = mix(1.026, 1.187, clamp(lift))
        return PadGrip(seat: at(0, 1.002, 0.08), leftHand: at(-0.105, h, -0.207), rightHand: at(0.105, h, -0.207), leftKnee: at(-0.308, 0.8, -0.156), rightKnee: at(0.308, 0.8, -0.156))
    }

    /// The weave: undyed wool between madder and indigo borders, a leather band and strands of flax. RGBA, sRGB.
    public static let imageSize = (width: 512, height: 256)
    public static func image() -> [UInt8] {
        let (w, h) = imageSize, wool = 0xb08961, indigo = 0x33414a, madder = 0x86392d, flax = 0xe1bc85, earth = 0x5f3728
        let warp = (0..<w).map { 0.018 * sin(Double($0) * 0.7) }, fleck = (0..<(w + 2 * h)).map { 0.044 * sin(Double($0) * 0.036) }
        var pixels = [UInt8](repeating: 255, count: w * h * 4), seed: UInt32 = 1531
        for y in 0..<h {
            let weft = 0.96 + 0.023 * sin(Double(y) * 3.2)
            for x in 0..<w {
                seed = seed &* 1664525 &+ 1013904223
                var c = wool, light: Double = weft + Double(seed >> 24) * 0.00042 + (x % 2 == y % 2 ? 0.063 : -0.063) + warp[x]
                if y < 208 {
                    let u = min(x, 511 - x), t = min(y, 207 - y), border = min(u, t)
                    if border < 3 { c = earth } else if border < 5 { c = flax } else if border < 9 { c = madder } else if border < 11 { c = indigo } else if border < 13 { c = flax }
                    else if u < 32 {
                        let diamond = abs((y + 3) % 20 - 10) + abs(u - 22)
                        c = diamond < 3 ? madder : diamond < 5 ? flax : diamond < 8 ? indigo : diamond < 10 ? flax : indigo
                    } else if u < 34 { c = flax } else if u < 38 || t < 21 { c = madder } else if u < 40 || t < 23 { c = flax }
                    else if u < 43 || t < 25 || t == 29 { c = indigo } else if u == 47 || u == 52 || t == 32 { c = madder }
                    else if u > 91 && u < 99 { c = u == 93 || u == 96 ? flax : madder } else { light += fleck[x + y * 2] }
                } else if y < 232 {
                    let k = abs(Double(y) - 219.5)
                    c = k > 9 ? 0x44281f : k > 6 && k < 8 && x % 8 < 6 ? flax : 0x885237
                } else {
                    let twist = sin((Double(x) / 12 - Double(y - 232) / 8) * .pi * 2)
                    c = flax
                    light *= 0.84 + 0.17 * twist - 0.23 * pow(max(0, -twist), 5)
                }
                for (k, shift) in [16, 8, 0].enumerated() {
                    pixels[4 * (y * w + x) + k] = UInt8(clamp((Double(c >> shift & 255) * light).rounded(.toNearestOrEven), 0, 255))
                }
            }
        }
        return pixels
    }
}
