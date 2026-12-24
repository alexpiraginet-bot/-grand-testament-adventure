// The robe of the rider: port of riderCloth in src/rider-pose.ts. It is one closed cloth, and between his legs it would stretch
// through the back of the donkey. It is lifted onto a round seat and hangs freely on both sides. Whoever moves his bones can use it.
import Foundation

public struct HeroTunic {
    /// The new place of a vertex before its joints move it, so that the shader stays the same. All others keep theirs.
    public struct Fold: Equatable, Sendable { public let vertex: Int, position: Float3 }
    private let vertices: [SkinnedVertex], panel: [Int]

    public init(_ model: SkinnedModel) { self.init(model.vertices, names: model.jointNames) }

    init(_ all: [SkinnedVertex], names: [String]) {
        let cloth = ["cloth_tunic", "cloth_mantle"], body = ["Hips", "UpLeg", "Leg"]
        let isLower = names.map { name in cloth.contains { name.hasPrefix($0) } || body.contains { name.hasSuffix($0) } }
        vertices = all
        panel = all.indices.filter { isLower[Int(all[$0].joints[0])] }
    }

    /// `joints` move his vertices and `place` brings them into the world, as the shader gets them.
    public func drape(_ joints: [Mat4], _ place: Mat4, over rider: RiderState) -> [Fold] {
        let mount = rider.mount
        guard mount > 0.15 else { return [] }
        // The hem gathers on the saddle while the leg swings over the croup.
        let gather = Float(smoothstep(mount, 0.46, 0.67) * (1 - smoothstep(mount, 0.82, 0.97)))
        let radius: Float = 0.252 + 0.015 * gather, height: Float = 0.296
        let donkey = Frame3(at: Double3(rider.position), turn: rider.turn, size: rider.scale)
        let saddle = donkey * Frame3(at: Double3(rider.seat), turn: SaddleFrame.saddle(rider)), inside = saddle.inverse.matrix * place
        let maps = joints.map { inside * $0.withoutCloth }
        func step(_ x: Float, _ a: Float, _ b: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        var out: [Fold] = []
        for i in panel {
            let v = vertices[i], w = v.weights, p = Float3(v.px, v.py, v.pz), weights = Float4(w.x, w.y, w.z, w.w)
            var q = Float3(repeating: 0)
            for k in 0..<4 where weights[k] > 0 { q += maps[Int(v.joints[k])].point(p) * weights[k] }
            let x = q.x, y = q.y, z = q.z + 0.08
            guard abs(x) <= 0.36, y <= 0.18, z <= 0.90, z >= -0.55 else { continue }
            let u = abs(x) / radius
            // The middle of the hem stays behind the withers.
            let dz: Float = 0.68 * max(0, -0.105 - z) * (1 - step(u, 0.50, 1.04)) * (1 - step(y, 0.012, 0.10))
            let top: Float = 0.002 + 0.029 * gather + 0.047 * step(z + dz, 0.126, 0.41) + 0.034 * step(-z - dz, 0.008, 0.19)
            let h = 1 + (y - top) / height, high = max(0, h), d = u * u + high * high
            if d >= 1.8 && dz == 0 { continue }
            // Rays like a fan: up in the middle, sideways at the flanks.
            let dx = u < 1 ? u * (1 - 0.78 * gather * (1 - u)) : 1, dy = 1 - dx, area = dx * dx + dy * dy
            var t: Float
            if d < 1 {
                let b = u * dx + h * dy
                t = (max(0, b * b + area * (1 - u * u - h * h)).squareRoot() - b) / area
                if h + t * dy < 0 { t = (1 - u) / dx }
            } else {
                t = (d.squareRoot() - d) / max(0.2, u * dx + high * dy)
            }
            t = 0.5 * (t + (t * t + 0.046 / area).squareRoot()) * step(t, -0.34, -0.08)
            var move = Float3((x < 0 ? -radius : x > 0 ? radius : 0) * dx * t, height * dy * t, dz)
            if z > 0.72 || z < -0.40 { move *= step(z, -0.55, -0.40) * (1 - step(z, 0.72, 0.90)) }
            // Back through the skin, so that the shader needs to know nothing of it.
            var skin = (Float4(repeating: 0), Float4(repeating: 0), Float4(repeating: 0))
            for k in 0..<4 where weights[k] > 0 {
                let m = maps[Int(v.joints[k])]
                skin.0 += m.c0 * weights[k]
                skin.1 += m.c1 * weights[k]
                skin.2 += m.c2 * weights[k]
            }
            let (a, b, c) = (Float3(skin.0.x, skin.0.y, skin.0.z), Float3(skin.1.x, skin.1.y, skin.1.z), Float3(skin.2.x, skin.2.y, skin.2.z)), bc = cross(b, c), size = dot(a, bc)
            guard abs(size) >= 0.01 else { continue }
            out.append(Fold(vertex: i, position: p + Float3(dot(bc, move), dot(cross(c, a), move), dot(cross(a, b), move)) / size))
        }
        return out
    }
}
