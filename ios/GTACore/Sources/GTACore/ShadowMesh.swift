// The shadow of a small body needs its outline and not each feather: five hens of nine thousand triangles cost more in the shadows than a street of houses.
import Foundation

public enum ShadowMesh {
    /// The same vertices with fewer triangles: whatever lies in one cell of `size`, in the units of the file, and hangs on the same bone becomes one corner.
    /// Triangles that shrink to a line go away, and so do doubles.
    public static func indices(_ v: [SkinnedVertex], _ indices: [UInt32], cell size: Float) -> [UInt32] {
        struct Cell: Hashable { let x, y, z: Int32, bone: UInt16 }
        struct Face: Hashable { let a, b, c: UInt32 }
        var first: [Cell: UInt32] = [:], corner = [UInt32](repeating: 0, count: v.count)
        for (i, p) in v.enumerated() {
            let w = [p.weights.x, p.weights.y, p.weights.z, p.weights.w], most = w.indices.max { w[$0] < w[$1] } ?? 0
            let cell = Cell(x: Int32((p.px / size).rounded(.down)), y: Int32((p.py / size).rounded(.down)), z: Int32((p.pz / size).rounded(.down)), bone: p.joints[most])
            corner[i] = first[cell] ?? UInt32(i)
            if first[cell] == nil { first[cell] = UInt32(i) }
        }
        var seen = Set<Face>(), out: [UInt32] = []
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = corner[Int(indices[t])], b = corner[Int(indices[t + 1])], c = corner[Int(indices[t + 2])]
            guard a != b, b != c, c != a else { continue }
            // Begins with the smallest corner and keeps its side.
            let face = a < b && a < c ? Face(a: a, b: b, c: c) : b < c ? Face(a: b, b: c, c: a) : Face(a: c, b: a, c: b)
            if seen.insert(face).inserted { out += [a, b, c] }
        }
        return out
    }
}
