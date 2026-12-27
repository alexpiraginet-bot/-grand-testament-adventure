// Some triangles of the figures come from the workshop without a direction. Light cannot be worked out on them: such a pixel holds no number.
import Foundation

public enum SurfaceNormals {
    /// How many corners have no direction.
    static func lost(_ v: [SkinnedVertex]) -> [Int] { v.indices.filter { v[$0].nx * v[$0].nx + v[$0].ny * v[$0].ny + v[$0].nz * v[$0].nz < 1e-6 } }

    /// Gives each corner without a direction that of the triangles around it. Where these have no area either, it looks up.
    public static func mended(_ v: [SkinnedVertex], _ indices: [UInt32]) -> [SkinnedVertex] {
        let lost = Set(lost(v))
        guard !lost.isEmpty else { return v }
        var out = v, sums: [Int: Double3] = [:]
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            let c = (0..<3).map { Int(indices[t + $0]) }
            guard c.contains(where: lost.contains) else { continue }
            let at = c.map { Double3(Double(v[$0].px), Double(v[$0].py), Double(v[$0].pz)) }, a = at[1] - at[0], b = at[2] - at[0]
            let face = Double3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
            for i in c where lost.contains(i) { sums[i] = (sums[i] ?? Double3(0, 0, 0)) + face }
        }
        for i in lost {
            let s = sums[i] ?? Double3(0, 0, 0), size = (s.x * s.x + s.y * s.y + s.z * s.z).squareRoot(), way = size > 1e-12 ? s / size : Double3(0, 1, 0)
            (out[i].nx, out[i].ny, out[i].nz) = (Float(way.x), Float(way.y), Float(way.z))
        }
        return out
    }
}
