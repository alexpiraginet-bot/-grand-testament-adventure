// Port of src/handwork-clay.ts: where a thrown vessel breaks. Only what the physics of the pieces needs: the faces are
// baked with the original module by ios/tools/assar-cenario.mjs, in the same order as here.
import Foundation

public enum ClayKind: String, CaseIterable, Sendable { case jar, bowl }

/// One piece of a broken vessel: where it sat in the vessel and the corners that can touch the ground.
struct ShardShape {
    var x, y, z, yaw, tilt, radius: Double
    var supports: [Point3]
}

enum Clay {
    /// Height of the jar whose pieces these are.
    static let height = 0.394

    private static let sections: [ClayKind: [(radius: Double, height: Double)]] = [
        .jar: [(0.0004, 0), (0.091, 0), (0.096, 0.006), (0.096, 0.014), (0.089, 0.02), (0.095, 0.026), (0.116, 0.055), (0.146, 0.105), (0.158, 0.139),
               (0.162, 0.167), (0.162, 0.191), (0.157, 0.221), (0.149, 0.244), (0.143, 0.258), (0.131, 0.271), (0.105, 0.29), (0.081, 0.302), (0.062, 0.316),
               (0.058, 0.324), (0.058, 0.349), (0.062, 0.36), (0.079, 0.366), (0.081, 0.372), (0.081, 0.386), (0.077, 0.392), (0.068, 0.394), (0.054, 0.394),
               (0.05, 0.39), (0.048, 0.363), (0.047, 0.332), (0.054, 0.318), (0.081, 0.29), (0.002, 0.235)],
        .bowl: [(0.001, 0), (0.077, 0), (0.081, 0.005), (0.081, 0.016), (0.079, 0.02), (0.101, 0.03), (0.132, 0.055), (0.148, 0.077), (0.161, 0.104),
                (0.164, 0.117), (0.17, 0.123), (0.171, 0.13), (0.168, 0.134), (0.156, 0.134), (0.152, 0.128), (0.145, 0.109), (0.136, 0.086), (0.112, 0.059),
                (0.079, 0.044), (0.054, 0.041), (0.05, 0.041), (0.047, 0.041), (0.001, 0.041)],
    ]
    private static let handlePath: [(x: Double, y: Double)] = [
        (0.054, 0.34), (0.098, 0.351), (0.156, 0.352), (0.178, 0.334), (0.181, 0.31), (0.173, 0.277), (0.149, 0.238), (0.14, 0.227),
    ]
    private static let plan: [ClayKind: (columns: Int, levels: [Double])] = [.jar: (6, [0.004, 0.138, 0.266, 0.344, 0.394]), .bowl: (7, [0.004, 0.075, 0.134])]
    static let kits: [ClayKind: [ShardShape]] = [.jar: cuts(.jar), .bowl: cuts(.bowl)]

    private static func radius(_ kind: ClayKind, at h: Double) -> Double {
        let profile = sections[kind]!
        for i in 1..<profile.count {
            let (r, y) = profile[i]
            if y < h { continue }
            let (p, z) = profile[i - 1]
            return y > z ? mix(p, r, (h - z) / (y - z)) : r
        }
        return 0.05
    }

    /// The two handles come off at their joints.
    private static func handle(_ sign: Double) -> ShardShape {
        let x = 0.126 * sign, y = 0.298, count = 8
        var shape = ShardShape(x: x, y: y, z: 0, yaw: 0, tilt: -.pi / 2, radius: 0, supports: [])
        for (i, p) in handlePath.enumerated() {
            let a = handlePath[max(0, i - 1)], b = handlePath[min(handlePath.count - 1, i + 1)]
            let dx = (b.x - a.x) * sign, dy = b.y - a.y, length = hypot(dx, dy)
            for j in 0..<count {
                let angle = Double(j) * 2 * .pi / Double(count), side = 0.014 * cos(angle) / length
                let c = Point3(x: sign * p.x - x - dy * side, y: -(0.002 * sin(p.y * 42) + 0.017 * sin(angle)), z: p.y - y + dx * side)
                shape.supports.append(c)
                shape.radius = max(shape.radius, (c.x * c.x + c.y * c.y + c.z * c.z).squareRoot())
            }
        }
        return shape
    }

    /// Cut along seams that neighbours share, each piece lying in its own frame with the clay facing up.
    private static func cuts(_ kind: ClayKind) -> [ShardShape] {
        let jar = kind == .jar, (columns, levels) = plan[kind]!
        func knot(_ i: Int, _ j: Int) -> (t: Double, h: Double) {
            let a = Double(i) * 2 * .pi / Double(columns), n = Double(j)
            let s = j == 0 || j == levels.count - 1 ? 0 : 0.22 * min(levels[j + 1] - levels[j], levels[j] - levels[j - 1])
            return (a + (0.145 * cos(a * 2 + n * 5) + 0.115 * sin(a + 2.4 * n)), levels[j] + s * sin(a * 3 + 4 * n))
        }
        func sector(_ i: Int, _ j: Int, foot: Bool) -> ShardShape {
            let a = knot(i, j), b = knot(i + 1, j), c = knot(i, j + 1), d = knot(i + 1, j + 1)
            func at(_ u: Double, _ v: Double) -> (t: Double, h: Double, r: Double) {
                if foot { return (mix(a.t, b.t, u), 0.005, mix(0.0003, jar ? 0.094 : 0.079, v)) }
                let t = mix(mix(a.t, b.t, u), mix(c.t, d.t, u), v), h = mix(mix(a.h, b.h, u), mix(c.h, d.h, u), v)
                return (t, h, radius(kind, at: h) - 0.005)
            }
            let (t, h, r) = at(0.5, 0.5), start = at(0.5, 0), end = at(0.5, 1)
            let tilt = -atan2(end.h - start.h, -(end.r - start.r)), x = r * cos(t), z = r * sin(t)
            var shape = ShardShape(x: x, y: h, z: z, yaw: -.pi * 0.5 - t, tilt: tilt, radius: 0, supports: [])
            for side in [1.0, -1.0] {
                for row in 0..<3 {
                    for column in 0..<3 {
                        let p = at(Double(column) * 0.5, Double(row) * 0.5)
                        let rad = p.r + (foot ? 0 : 0.005 * side), height = p.h - (foot ? 0.005 * side : 0)
                        let dx = rad * cos(p.t) - x, dz = rad * sin(p.t) - z, dy = height - h
                        let radial = dx * cos(t) + dz * sin(t)
                        shape.radius = max(shape.radius, (dx * dx + dy * dy + dz * dz).squareRoot())
                        shape.supports.append(Point3(x: dz * cos(t) - dx * sin(t), y: dy * cos(tilt) - radial * sin(tilt), z: -dy * sin(tilt) - radial * cos(tilt)))
                    }
                }
            }
            return shape
        }
        var shapes: [ShardShape] = []
        for i in 0..<columns {
            for j in 0..<levels.count - 1 { shapes.append(sector(i, j, foot: false)) }
            shapes.append(sector(i, 0, foot: true))
        }
        return jar ? shapes + [handle(-1), handle(1)] : shapes
    }
}
