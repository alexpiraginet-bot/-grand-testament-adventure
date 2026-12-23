// The shingle of the beach: a square of rounded stones that repeats without a seam, laid stone by stone. The material of the
// ground uses the heights to bury them in the sand, to hide one behind the other and to let the low sun throw their shadows.
import Foundation

public enum PebbleTile {
    /// Metres on each side, and the height that 255 stands for.
    public static let side = 2.6, top = 0.1

    private struct Stone { let x, z, a, b, angle, height, tiltX, tiltZ, p2, p3: Double; let color: Float3; let tone: Double }
    private static let palette: [UInt32] = [0x8d8a85, 0x77756f, 0xa29b90, 0x5f5e5c, 0xb0a28e, 0xbeb4a4, 0x86735f, 0x6f5e50, 0x757c80, 0xc9c3b7, 0x93735f, 0x9a948b, 0x6a6c6c]

    private static func stones() -> [Stone] {
        var random = SeededRandom(20261222), out: [Stone] = []
        let cell = 0.13, n = Int((side / cell).rounded(.down))
        var bins = [[Int]](repeating: [], count: n * n), reach: [Double] = []
        func index(_ v: Double) -> Int { ((Int(floor(v / side * Double(n))) % n) + n) % n }
        for (count, small, large, gap) in [(900, 0.062, 0.118, 0.84), (5200, 0.03, 0.06, 0.82), (26000, 0.012, 0.028, 0.8)] {
            for _ in 0..<count {
                let x = random.next() * side, z = random.next() * side, k = random.next(), r = small + (large - small) * k * k
                let i = index(x), j = index(z)
                var isFree = true
                search: for dj in -2...2 {
                    for di in -2...2 {
                        for s in bins[(j + dj + n) % n * n + (i + di + n) % n] {
                            var dx = abs(out[s].x - x), dz = abs(out[s].z - z)
                            dx = min(dx, side - dx)
                            dz = min(dz, side - dz)
                            let least = (reach[s] + r) * gap
                            if dx * dx + dz * dz < least * least { isFree = false; break search }
                        }
                    }
                }
                guard isFree else { continue }
                let long = 1 + 0.32 * random.next(), flat = 0.4 + 0.36 * random.next(), shade = 0.42 + 0.42 * random.next()
                let hue = linearColor(palette[min(palette.count - 1, Int(random.next() * Double(palette.count)))]) * Float(shade)
                bins[j * n + i].append(out.count)
                reach.append(r)
                out.append(Stone(x: x, z: z, a: r * long, b: r / long.squareRoot(), angle: random.next() * .pi, height: r * flat,
                                 tiltX: (random.next() - 0.5) * 0.3, tiltZ: (random.next() - 0.5) * 0.3, p2: random.next() * 6.3, p3: random.next() * 6.3,
                                 color: hue, tone: random.next()))
            }
        }
        return out
    }

    /// `color` is sRGB with the height in alpha. `relief` holds how the surface leans to the east and to the south, how open it is
    /// to the sky, and a number of its own for each stone.
    public static func texels(_ n: Int) -> (color: [UInt8], relief: [UInt8]) {
        var height = [Float](repeating: 0, count: n * n), tint = [Float3](repeating: Float3(0, 0, 0), count: n * n), own = [Float](repeating: 0, count: n * n)
        let scale = Double(n) / side
        // Coarse sand in the gaps.
        var random = SeededRandom(77)
        let sand = linearColor(0x7b6750)
        for i in 0..<n * n {
            let g = Float(random.next())
            height[i] = 0.0022 * g
            tint[i] = sand * (0.66 + 0.5 * g)
        }
        func wrap(_ i: Int) -> Int { ((i % n) + n) % n }
        for s in stones() {
            let r = max(s.a, s.b) * 1.16, c = cos(s.angle), q = sin(s.angle)
            let x0 = Int(floor((s.x - r) * scale)), x1 = Int(ceil((s.x + r) * scale)), z0 = Int(floor((s.z - r) * scale)), z1 = Int(ceil((s.z + r) * scale))
            for j in z0...z1 {
                for i in x0...x1 {
                    let dx = (Double(i) + 0.5) / scale - s.x, dz = (Double(j) + 0.5) / scale - s.z
                    let u = (dx * c + dz * q) / s.a, v = (dz * c - dx * q) / s.b, turn = atan2(v, u)
                    let bump = 1 + 0.07 * sin(2 * turn + s.p2) + 0.05 * sin(3 * turn + s.p3)
                    let d = (u * u + v * v).squareRoot() / bump
                    if d >= 1 { continue }
                    let dome = pow(1 - pow(d, 2.5), 0.55), h = Float(max(0, s.height * dome + (dx * s.tiltX + dz * s.tiltZ) * dome))
                    let k = wrap(j) * n + wrap(i)
                    if h <= height[k] { continue }
                    height[k] = h
                    let grain = sin(41 * u + 3 * sin(17 * v + s.p2)) * sin(37 * v + 2 * sin(23 * u + s.p3))
                    let vein = s.tone > 0.8 ? 0.22 * smoothstep(sin(5 * u + 3 * v + s.p2 + 0.8 * sin(7 * v)), 0.93, 0.99) : 0
                    tint[k] = s.color * Float(1 + 0.09 * grain + vein - 0.16 * pow(d, 6))
                    own[k] = Float(s.tone)
                }
            }
        }
        return StoneTile.pack(height, tint, own, n, scale: scale, top: top)
    }
}

enum StoneTile {
    /// The two pictures of a tile from its heights in metres, its colours and the number of the stone at each place.
    static func pack(_ height: [Float], _ tint: [Float3], _ own: [Float], _ n: Int, scale: Double, top: Double) -> (color: [UInt8], relief: [UInt8]) {
        func wrap(_ i: Int) -> Int { ((i % n) + n) % n }
        // How far the neighbourhood stands above each place.
        func blurred(_ from: [Float], _ r: Int) -> [Float] {
            var across = from, out = from
            let w = 1 / Float(2 * r + 1)
            for j in 0..<n {
                var sum: Float = 0
                for i in -r...r { sum += from[j * n + wrap(i)] }
                for i in 0..<n { across[j * n + i] = sum * w; sum += from[j * n + wrap(i + r + 1)] - from[j * n + wrap(i - r)] }
            }
            for i in 0..<n {
                var sum: Float = 0
                for j in -r...r { sum += across[wrap(j) * n + i] }
                for j in 0..<n { out[j * n + i] = sum * w; sum += across[wrap(j + r + 1) * n + i] - across[wrap(j - r) * n + i] }
            }
            return out
        }
        let close = blurred(height, max(1, Int(0.012 * scale))), wide = blurred(height, max(2, Int(0.04 * scale)))
        var color = [UInt8](repeating: 0, count: n * n * 4), relief = color
        let step = Float(2 / scale)
        func byte(_ v: Float) -> UInt8 { UInt8(max(0, min(255, (v * 255).rounded()))) }
        func curve(_ v: Float) -> Float { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        for j in 0..<n {
            for i in 0..<n {
                let k = j * n + i, h = height[k], c = tint[k]
                let east = (height[j * n + wrap(i - 1)] - height[j * n + wrap(i + 1)]) / step, south = (height[wrap(j - 1) * n + i] - height[wrap(j + 1) * n + i]) / step
                let l = (east * east + south * south + 1).squareRoot()
                let open = max(0.12, 1 - 42 * max(0, close[k] - h) - 15 * max(0, wide[k] - h))
                color[k * 4] = byte(curve(min(1, c.x)))
                color[k * 4 + 1] = byte(curve(min(1, c.y)))
                color[k * 4 + 2] = byte(curve(min(1, c.z)))
                color[k * 4 + 3] = byte(h / Float(top))
                relief[k * 4] = byte(east / l * 0.5 + 0.5)
                relief[k * 4 + 1] = byte(south / l * 0.5 + 0.5)
                relief[k * 4 + 2] = byte(open)
                relief[k * 4 + 3] = byte(own[k])
            }
        }
        return (color, relief)
    }
}
