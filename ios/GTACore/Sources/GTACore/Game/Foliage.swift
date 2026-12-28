// The crowns of the trees. Nobody runs into leaves, so no grid of solids knows them, and the camera behind him went through them: for a moment there was
// nothing but leaves in the picture. Its arm stops before them now, and it looks for a place beside or below them.
import Foundation

struct Foliage {
    /// Nearer to the middle than this part of the crown the leaves are close.
    private static let dense = 0.85
    let x, y, z: Double
    /// Half of its width, height and depth.
    private let rx, ry, rz, c, s: Double
    var radius: Double { max(rx, rz) }

    init(x: Double, y: Double, z: Double, wide: Double, tall: Double, deep: Double, yaw: Double) {
        (self.x, self.y, self.z, c, s) = (x, y, z, cos(yaw), sin(yaw))
        (rx, ry, rz) = (wide / 2 * Self.dense, tall / 2 * Self.dense, deep / 2 * Self.dense)
    }

    /// The leaves of a shape of the scenery where a copy of it stands.
    init(_ shape: SceneryChunk, _ one: SceneryInstance) {
        let w = Double(halfValue(one.scale.x)), h = Double(halfValue(one.scale.y)), d = Double(halfValue(one.scale.z))
        let yaw = 2 * atan2(Double(one.rotation.y), Double(one.rotation.w)), mid = shape.low + shape.size * 0.5
        let mx = Double(mid.x) * w, mz = Double(mid.z) * d
        self.init(x: Double(one.x) + mx * cos(yaw) + mz * sin(yaw), y: Double(one.y) + Double(mid.y) * h, z: Double(one.z) - mx * sin(yaw) + mz * cos(yaw),
                  wide: Double(shape.size.x) * w, tall: Double(shape.size.y) * h, deep: Double(shape.size.z) * d, yaw: yaw)
    }

    /// Seen from its middle, with the crown as a ball of radius 1 that is `pad` larger all round.
    private func own(_ p: Point3, _ pad: Double) -> Point3 {
        let dx = p.x - x, dz = p.z - z
        return Point3(x: (dx * c - dz * s) / (rx + pad), y: (p.y - y) / (ry + pad), z: (dx * s + dz * c) / (rz + pad))
    }
    func holds(_ p: Point3, _ pad: Double = 0) -> Bool { let q = own(p, pad); return q.x * q.x + q.y * q.y + q.z * q.z < 1 }

    /// The part of the way from `a` to `b` before the leaves, 1 when there are none. Whoever has his head among them sees nothing of this one.
    func ray(_ a: Point3, _ b: Point3, _ pad: Double) -> Double {
        let p = own(a, pad), q = own(b, pad), dx = q.x - p.x, dy = q.y - p.y, dz = q.z - p.z
        let l = dx * dx + dy * dy + dz * dz, m = p.x * dx + p.y * dy + p.z * dz, n = p.x * p.x + p.y * p.y + p.z * p.z - 1
        let root = m * m - l * n
        guard n > 0, m < 0, root > 0, l > 0 else { return 1 }
        return min(1, (-m - root.squareRoot()) / l)
    }

    /// The crowns that are baked into the village and those that the app has planted.
    static func all(_ file: SceneryFile, _ dressing: Dressing) -> [Foliage] {
        var known: [String: SceneryChunk] = [:], out: [Foliage] = []
        func isCrown(_ name: String) -> Bool { name == "olive-buds-detail" || name == "Parreiras / folhas" }
        file.body.withUnsafeBytes { raw in
            for c in file.chunks where isCrown(c.name) {
                if known[c.name] == nil { known[c.name] = c }
                for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                    out.append(Foliage(c, raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)))
                }
            }
        }
        for (shape, list) in dressing.lists where isCrown(shape.name) {
            if let c = known[shape.name] { out += list.map { Foliage(c, $0) } }
        }
        return out
    }
}
