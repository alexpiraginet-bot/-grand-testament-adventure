// The basket people carry, with bread or figs: port of src/portage-art.ts. Woven once, then shared by everybody.
import Foundation

/// Bounds are one unit on each axis, centred. `PersonActor.basket` scales it to the hands.
/// Vertex colours are linear RGB; the original material has roughness 0.91 and no picture.
public struct BasketMesh: Sendable {
    public private(set) var positions: [Float3] = []
    public private(set) var normals: [Float3] = []
    public private(set) var colors: [Float3] = []
    public private(set) var indices: [UInt32] = []

    /// 0 has the real weave, for the portrait level near the camera; 1 is for the street and 2 for the distance.
    public init(_ kind: Cargo, level: Int) {
        wicker(level)
        if kind == .bread { loaves(level) } else { harvest(level) }
        normals = [Float3](repeating: Float3(0, 0, 0), count: positions.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[i]), b = Int(indices[i + 1]), c = Int(indices[i + 2])
            let u = positions[c] - positions[b], v = positions[a] - positions[b]
            let n = Float3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
            normals[a] += n; normals[b] += n; normals[c] += n
        }
        for i in normals.indices {
            let n = normals[i], length = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
            if length > 0 { normals[i] = n / length }
        }
    }

    // MARK: Weaving, in millimetres of the reference basket

    private mutating func point(_ p: Triple, _ c: Triple, _ k: Double) {
        positions.append(Float3(Float(p.x / 165), Float(p.y / 130 - 0.5), Float(p.z / 126)))
        colors.append(Float3(Float(c.x * k), Float(c.y * k), Float(c.z * k)))
    }

    private mutating func surface(_ n: Int, _ rows: Int, _ draw: (Double, Int) -> (Triple, Triple, Double)) {
        let start = positions.count
        for j in 0...rows { for i in 0..<n {
            let (p, c, k) = draw(tau * Double(i) / Double(n), j)
            point(p, c, k)
            if j == rows { continue }
            let a = start + n * j + i, b = start + n * j + (i + 1) % n
            indices += [a, a + n, b, b, a + n, b + n].map(UInt32.init)
        } }
    }

    /// A cane with a flattened section. Vertices are shared around each loop so light follows the fibres.
    private mutating func strand(_ n: Int, _ r: Double, _ width: Double, _ c: Triple, upright: Bool = false, _ path: (Double) -> Triple) {
        let up = upright ? Triple(0, 0, 1) : Triple(0, 1, 0), start = positions.count, sides = upright ? 4 : 6
        for i in 0..<(upright ? n + 1 : n) {
            let u = Double(i) / Double(n), p = path(u)
            let t = unit(path(u + 0.0001) - path(u - 0.0001)), a = unit(cross(up, t)), b = cross(t, a)
            for j in 0..<sides {
                let d = Double(j) * tau / Double(sides), x = r * cos(d), y = width * sin(d)
                point(p + a * x + b * y, c, 0.79 + 0.13 * cos(d) + 0.08 * sin(u * tau * 6) + 0.04 * sin(u * tau * 21))
                if i == n { continue }
                let h = start + i * sides, k = start + (upright ? i + 1 : (i + 1) % n) * sides, q = (j + 1) % sides
                indices += [h + j, h + q, k + j, k + j, h + q, k + q].map(UInt32.init)
            }
        }
    }

    private mutating func wicker(_ level: Int) {
        let courses = 10, stakes = 24
        var random = SeededRandom(9713)
        var side: [(r: Double, h: Double, color: Triple, k: Double)] = [(0.001, 1, reed, 0.37), (0.67, 1, reed, 0.52), (0.71, 5, cane, 0.70)]
        func dyed(_ k: Int) -> Triple { k == 3 || k == 7 ? madder : k == 4 || k == 6 ? willow : cane }
        if level == 0 {
            side += [(0.79, 41, lining, 0.51), (0.90, 113, lining, 0.47), (0.936, 122, reed, 0.64)]
            for i in 0..<stakes {
                strand(6, 3.3, 3.3, i % 4 == 0 ? willow : reed, upright: true) { t in
                    oval(tau * Double(i) / Double(stakes) + 0.045 * t, radius(t) - 0.022, 5 + 119 * t)
                }
            }
            for i in 0..<courses {
                let t = (Double(i) + 0.5) / Double(courses), color = dyed(i) * (0.84 + random.next() * 0.24)
                strand(stakes * 3, 2.95, 6.75, color) { u in
                    let a = tau * u + 0.045 * t
                    let r = radius(t) - 0.022 + 0.026 * cos(u * .pi * Double(stakes) + Double(i) * .pi)
                    return oval(a, r, 5 + 117 * t + 0.43 * cos(a * 5))
                }
            }
            for half in [0.0, 1] {
                strand(138, 3.2, 3.2, half == 1 ? cord : willow) { u in
                    let a = tau * u, d = a * 23 + half * .pi
                    return oval(a, 0.966 + 0.017 * cos(d), 124.8 + 2.5 * sin(d))
                }
            }
        } else if level == 1 {
            for k in 0...courses {
                let t = Double(k) / Double(courses)
                side.append((radius(t), 5 + 114 * t, dyed(k), k % 2 != 0 ? 0.77 : 1.015))
            }
            side += [(0.98, 121, willow, 0.8), (1, 126, cord, 1), (0.96, 131, willow, 0.99)]
        } else {
            side += [(0.86, 42, cane, 0.81), (0.945, 72, madder, 0.86), (0.998, 102, cane, 1), (1.02, 129, willow, 1)]
        }
        side += [(0.924, 127, reed, 0.8), (0.865, 99, lining, 0.59), (0.001, 95, lining, 0.35)]
        surface(level == 2 ? 14 : level == 1 ? 20 : 32, side.count - 1) { a, j in
            let s = side[j]
            return (oval(a, s.r, s.h), s.color, s.k * (0.96 + 0.04 * sin(7 * a + Double(j))))
        }
    }

    private mutating func loaves(_ level: Int) {
        let flour = shade(0xe0b27b), toast = shade(0xbb7742), crust = shade(0x874624)
        let circles = [(-42.0, -16.0, -0.15, 0.045, 1.12), (48, -6, 0.13, 0.08, 1.07), (-27, 22, -0.047, -0.082, 1.02)]
        let rings = level == 0 ? 10 : level == 1 ? 3 : 1
        for (i, (cx, cz, tilt, slant, size)) in circles.enumerated() {
            var random = SeededRandom(UInt32(187 + i))
            let y = 113 + Double(i) * 18, n = Double(i)
            surface(level == 0 ? 42 : level == 1 ? 14 : 9, 4 + rings) { a, j in
                let top = j >= 4
                let f = top ? max(0.003, 0.94 * (1 - Double(j - 4) / Double(rings))) : j == 0 ? 0.003 : j == 1 ? 0.91 : 1
                let r = size * f * (1 + 0.034 * sin(5 * a + n) + 0.022 * sin(9 * a + 1))
                let x = 82 * r * cos(a), z = 70 * r * sin(a)
                let dent = top && j > 4 && j < rings + 3 && j % 2 == 0 && cos(a * 14) > 0.85
                let bake = 1.25 * cos(x * 0.19) * cos(z * 0.21) + 0.94 * sin(x * 0.06 + z * 0.14)
                let rise = 16 - f * f * 7 + f * bake + random.next() * 2.9 - (dent ? 3.4 : 0)
                let h = top ? rise : j <= 1 ? -10 : j == 2 ? -6 : 4
                let speck = level == 0 && top && random.next() < 0.095 ? 0.52 : 1
                let k = (dent ? 0.38 : 0.74 + 0.31 * random.next() + 0.06 * bake) * speck * (i == 0 ? 0.78 : 0.99)
                return (Triple(cx + x, y + h + tilt * x + slant * z + 1.7 * f * sin(a * 6 + n), cz + z), top && j > 4 ? flour : j > 1 ? toast : crust, k)
            }
        }
    }

    private mutating func harvest(_ level: Int) {
        let skins = [0x573b48, 0x747749, 0x433649, 0x774749, 0xa38244].map(shade), leaf = shade(0x606d35), stem = shade(0x93894c)
        var random = SeededRandom(1167)
        let profile: [(Double, Double)] = level == 0 ? [(1, -22), (17, -16), (22, -3), (21, 4), (14, 14), (6, 21), (3, 28), (0.4, 31)] :
            level == 1 ? [(1, -21), (22, -5), (15, 12), (2, 25)] : [(20, -8), (18, 7), (1, 24)]
        for (count, offset, y) in [(15, 0.70, 117.0), (8, 0.385, 130), (3, 0.148, 142)] {
            for i in 0..<count {
                let a = tau * Double(i) / Double(count) + offset * 0.52
                let at = oval(a, offset, y)
                let s = 0.84 + 0.245 * random.next(), height = y + random.next() * 12
                let lean = a + 1.84 * sin(a * 4)
                let skin = skins[Int(random.next() * Double(skins.count))]
                surface(level == 0 ? 9 : level == 1 ? 6 : 4, profile.count - 1) { u, j in
                    let (r, h) = profile[j]
                    let width = s * r * (0.97 + 0.065 * sin(u * 5)), lift = max(0, h) * 0.38
                    let k = (0.88 + 0.14 * cos(u * 4) + 0.049 * sin(9 * u + Double(j))) * (0.59 + 0.013 * (h + 22))
                    return (Triple(at.x + width * cos(u) + lift * cos(lean), height + h * s, at.z + width * sin(u) + lift * sin(lean)),
                            level == 0 && j > 5 ? stem : skin, k)
                }
            }
        }
        guard level == 0 else { return }
        for a in [0.78, 3.5, 5.49] {
            let at = oval(a, 0.34, 0)
            surface(7, 7) { u, j in
                let v = Double(j) / 7, l = sin(.pi * v), deep = 78 * v, across = 20 * l * cos(u)
                return (Triple(at.x + deep * cos(a) - across * sin(a), 161 - 23 * v + 9 * l + 3 * l * sin(u), at.z + deep * sin(a) + across * cos(a)),
                        leaf, 0.8 + 0.15 * cos(2 * u) + 0.14 * v)
            }
        }
    }
}

private let tau = 2 * Double.pi
private func shade(_ hex: Int) -> Triple {
    func linear(_ shift: Int) -> Double {
        let c = Double((hex >> shift) & 255) / 255
        return c < 0.04045 ? c * 0.0773993808 : pow(c * 0.9478672986 + 0.0521327014, 2.4)
    }
    return Triple(linear(16), linear(8), linear(0))
}
private let cane = shade(0xb38c58), willow = shade(0xc6a978), reed = shade(0x966640), cord = shade(0xb99767)
private let madder = shade(0x713e30), lining = shade(0x754631)
private func radius(_ t: Double) -> Double { 0.708 + 0.255 * t * (1.68 - 0.68 * t) }
private func oval(_ a: Double, _ r: Double, _ y: Double) -> Triple { Triple(165 * r * cos(a), y, 126 * r * sin(a)) }
private func cross(_ a: Triple, _ b: Triple) -> Triple { Triple(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
private func unit(_ v: Triple) -> Triple { v / (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
