// The wooden things of his house, made by hand: the bed with its straw and its rolled mantle, the low table, the chest, the pegs with
// what hangs from them, the stand of the basin and the bench of a craftsman with his tools. Laid by `Mason` like the houses.
import Foundation

extension Mason {
    private static let timber = Triple(1.02, 0.92, 0.8), fresh = Triple(1.72, 1.42, 1.02), old = Triple(0.7, 0.6, 0.5), iron = Triple(0.3, 0.3, 0.32)
    private static let linen = Triple(1.5, 1.36, 1.1), straw = Triple(1.42, 1.18, 0.8), mantle = Triple(0.8, 0.5, 0.34), cord = Triple(0.85, 0.68, 0.45)

    /// How much of the day reaches a place in the room, whose light comes through the passage and one window.
    private static func dim(_ x: Double, _ z: Double) -> Double { z > -0.2 ? 0.86 : 0.34 + 0.3 * exp(-(x * x + (z + 0.3) * (z + 0.3)) / 2.4) }
    private func wood(_ tint: Triple = Mason.timber) -> Finish { Finish(.wood, tint) }

    mutating func home() {
        bed()
        lowTable()
        chest()
        pegs()
        basin()
        workbench()
        tools()
    }

    /// Four posts and rails that carry ropes, a sack of straw, and his mantle rolled up for a pillow.
    private mutating func bed() {
        typealias B = HomeHouse.Bed
        let low = B.top - 0.15, light = Self.dim(2.2, -2), back = B.z - B.half, front = B.z + B.half, long = B.head - B.foot, mid = (B.head + B.foot) / 2
        for x in [B.foot + 0.05, B.head - 0.05] {
            for z in [back + 0.05, front - 0.05] {
                stone(Block(x: x, z: z, w: 0.085, d: 0.085, bottom: 0, top: x > mid ? 0.62 : 0.47), wood(), sky: (light * 0.6, light), askew: 0.05, round: 0.014)
            }
            beam([Triple(x, low - 0.03, back + 0.08), Triple(x, low - 0.03, front - 0.08)], side: Triple(1, 0, 0), wide: 0.05, thick: 0.1, wood(), sky: (light * 0.8, light))
        }
        beam([Triple(B.head - 0.05, 0.55, back + 0.08), Triple(B.head - 0.05, 0.555, front - 0.08)], side: Triple(1, 0, 0), wide: 0.03, thick: 0.13, wood(), sky: (light, light))
        for z in [back + 0.05, front - 0.05] {
            beam([Triple(B.foot + 0.06, low - 0.03, z), Triple(mid, low - 0.035, z), Triple(B.head - 0.06, low - 0.03, z)], side: Triple(0, 0, 1), wide: 0.055, thick: 0.11, wood(), sky: (light * 0.8, light * 0.8))
        }
        // The straw: full in the middle, tucked at the edges, and pressed a little where he lies.
        let n = isFine ? 22 : 6, m = isFine ? 11 : 4
        let rows = (0...n).map { i -> [Triple] in
            let u = Double(i) / Double(n), x = B.foot + 0.09 + (long - 0.18) * u, end = 1 - pow(abs(2 * u - 1), 9)
            return (0...m).map { j -> Triple in
                let v = Double(j) / Double(m) * 2 - 1, side = 1 - pow(abs(v), 5), dent = 0.018 * exp(-v * v * 7)
                let wave = isFine ? 0.009 * swell(Triple(x * 5, 2, v * 2), 1) : 0
                let y = low + 0.02 + (B.top - low - 0.02) * (end * side).squareRoot() - dent * end + wave * end * side
                return Triple(x + 0.012 * swell(Triple(1, v * 3, x), 1), y, B.z + v * (B.half - 0.045))
            }
        }
        weave(rows, Finish(.wool, Self.linen), uv: { ($0.x * 1.4, $0.z * 1.4) }, light: { light * (0.55 + 0.45 * clamp(($0.y - low) / 0.12)) })
        roll(Triple(B.head - 0.2, B.top + 0.055, B.z), 0.072, 0.56, Finish(.wool, Self.mantle), light)
    }

    /// A cloth rolled up, across the bed.
    private mutating func roll(_ c: Triple, _ r: Double, _ long: Double, _ f: Finish, _ light: Double) {
        let sides = isFine ? 16 : 7, rings = isFine ? 9 : 2
        let rows = (0...rings).map { i -> [Triple] in
            let t = Double(i) / Double(rings) * 2 - 1, sag = 1 - 0.14 * exp(-t * t * 6)
            return (0...sides).map { k -> Triple in
                let a = Double(k % sides) / Double(sides) * 2 * .pi, w = 1 + (isFine ? 0.09 * swell(Triple(t * 3, cos(a) * 1.6, sin(a) * 1.6), 1) : 0)
                return Triple(c.x + cos(a) * r * 1.3 * w, c.y + sin(a) * r * 0.86 * w * sag, c.z + t * long / 2)
            }
        }
        weave(rows, f, uv: { (atan2($0.y - c.y, $0.x - c.x) * r * 1.4, $0.z * 1.4) }, light: { light * (0.6 + 0.4 * clamp(($0.y - c.y + r) / (2 * r))) })
        for s in [-1.0, 1] {
            // The turns of the cloth, seen from its end.
            let ring = rows[s < 0 ? 0 : rings], hub = Triple(c.x, c.y, c.z + s * (long / 2 + 0.012))
            for k in 0..<sides {
                let (a, b) = s > 0 ? (ring[k], ring[k + 1]) : (ring[k + 1], ring[k])
                triangle(hub, a, b, f, uv: [(0, 0), (0.05, 0), (0.05, 0.05)], sky: light * 0.7, normal: Triple(0, 0, s))
            }
        }
    }

    private mutating func lowTable() {
        let t = HomeHouse.table, light = Self.dim(t.x, t.z)
        for sx in [-1.0, 1] { for sz in [-1.0, 1] {
            trunk(Triple(t.x + sx * 0.4, 0, t.z + sz * 0.23), Triple(t.x + sx * 0.36, 0.33, t.z + sz * 0.2), 0.03, wood(), sides: isFine ? 7 : 4, taper: 1.15, sky: (light * 0.6, light * 0.8))
        } }
        for k in 0..<4 {
            let z = t.z - 0.217 + 0.145 * Double(k), lap = 0.012 * swell(Triple(Double(k) * 2.3, 0, 0), 1)
            stone(Block(x: t.x + lap, z: z, w: 0.94, d: 0.139, bottom: 0.33, top: 0.366), wood(Self.timber * (1 + 0.12 * swell(Triple(Double(k) * 3.1, 1, 0), 1))), sky: (light * 0.7, light), askew: 0.008, round: 0.01)
        }
    }

    /// Planks and a lid that turns on pegs.
    private mutating func chest() {
        let c = HomeHouse.chest, light = Self.dim(c.x, c.z)
        for z in [-0.31, 0.31] { for x in [-0.15, 0.15] { stone(Block(x: c.x + x, z: c.z + z, w: 0.07, d: 0.07, bottom: 0, top: 0.42), wood(Self.old), sky: (light * 0.5, light), round: 0.01) } }
        for k in 0..<3 {
            stone(Block(x: c.x, z: c.z, w: 0.34 - 0.004 * Double(k), d: 0.66, bottom: 0.07 + 0.115 * Double(k), top: 0.07 + 0.115 * Double(k) + 0.11), wood(Self.timber * (0.86 + 0.08 * Double(k))), sky: (light * 0.6, light), round: 0.006)
        }
        stone(Block(x: c.x - 0.005, z: c.z, w: 0.4, d: 0.74, bottom: 0.425, top: 0.465), wood(), sky: (light, light), round: 0.014)
        for z in [-0.24, 0.24] { stone(Block(x: c.x - 0.01, z: c.z + z, w: 0.36, d: 0.05, bottom: 0.465, top: 0.482), wood(Self.old), sky: (light, light), round: 0.005) }
        trunk(Triple(c.x - 0.21, 0.36, c.z), Triple(c.x - 0.17, 0.4, c.z), 0.018, Finish(.wool, Self.cord), sides: 6)
    }

    /// Between the room and the yard: a board with pegs, a cloth for the hands and his staff.
    private mutating func pegs() {
        let z = -0.372, light = 0.46
        beam([Triple(1.75, 1.72, z), Triple(3.05, 1.72, z)], side: Triple(0, 0, 1), wide: 0.025, thick: 0.09, wood(), sky: (light, light))
        if isFine { for k in 0..<4 { trunk(Triple(1.88 + 0.35 * Double(k), 1.72, z), Triple(1.88 + 0.35 * Double(k), 1.75, z - 0.09), 0.011, wood(), sides: 5, sky: (light, light)) } }
        hanging(Triple(2.23, 1.74, z - 0.055), wide: 0.4, tall: 1.12, Finish(.wool, Triple(1.02, 0.42, 0.3)), light, out: -1)
        hanging(Triple(2.93, 1.74, z - 0.055), wide: 0.26, tall: 0.62, Finish(.wool, Self.linen), light, out: -1)
        trunk(Triple(3.32, 0, -0.44), Triple(3.4, 1.68, -0.375), 0.017, wood(Self.old), sides: isFine ? 7 : 4, taper: 1.12, sky: (light, light))
    }

    /// A cloth that hangs from one peg: narrow at the top, in folds that open downwards.
    private mutating func hanging(_ top: Triple, wide: Double, tall: Double, _ f: Finish, _ light: Double, out: Double) {
        let n = isFine ? 14 : 4, m = isFine ? 22 : 6
        let rows = (0...n).map { j -> [Triple] in
            let t = Double(j) / Double(n), open = 0.2 + 0.8 * pow(t, 0.55), deep = 0.034 * (0.35 + 0.65 * t)
            return (0...m).map { i -> Triple in
                let u = Double(i) / Double(m) * 2 - 1, fold = cos(u * 9.4 + 1.3 * swell(Triple(u * 2, t, top.x), 1)), sway = 0.02 * swell(Triple(t * 2, top.x, 3), 1)
                let hem = j == n ? 0.03 * swell(Triple(u * 2, 9, top.x), 1) : 0
                return Triple(top.x + u * wide / 2 * open + sway, top.y - tall * t + hem - 0.05 * abs(u) * (1 - t), top.z + out * (0.012 + deep * (1 + fold)))
            }
        }
        // The front of the cloth looks to `out`.
        let facing = rows.map { out < 0 ? $0 : Array($0.reversed()) }
        weave(facing, f, uv: { ($0.x * 1.6, $0.y * 1.6) }, light: { p in light * (0.62 + 0.38 * clamp((abs(p.z - top.z) - 0.012) / 0.07)) })
    }

    private mutating func basin() {
        let b = HomeHouse.basin
        stone(Block(x: b.x, z: b.z, w: 0.4, d: 0.36, bottom: 0, top: 0.4), Finish(.dressed, Triple(1.2, 1.17, 1.12)), sky: (0.5, 0.86), askew: 0.05, round: 0.03)
        stone(Block(x: b.x, z: b.z, w: 0.46, d: 0.42, bottom: 0.385, top: 0.445), Finish(.dressed, Triple(1.35, 1.3, 1.22)), sky: (0.8, 0.9), askew: 0.03, round: 0.02)
        trunk(Triple(b.x + 0.42, 1.36, 0.0), Triple(b.x + 0.42, 1.38, 0.1), 0.012, wood(), sides: 5)
        hanging(Triple(b.x + 0.42, 1.37, 0.03), wide: 0.3, tall: 0.6, Finish(.wool, Self.linen), 0.8, out: 1)
    }

    /// Under the porch: a thick plank on splayed legs, a peg to hold the work, and what he works on. An old writer says that he made
    /// ploughs and yokes; here a yoke waits to be finished.
    private mutating func workbench() {
        let x = -3.5, z0 = 0.12, z1 = 1.52, top = 0.74, sides = isFine ? 8 : 4
        beam([Triple(x, top - 0.045, z0), Triple(x, top - 0.047, (z0 + z1) / 2), Triple(x, top - 0.045, z1)], side: Triple(1, 0, 0), wide: 0.4, thick: 0.09, wood(), sky: (0.55, 0.75))
        for z in [z0 + 0.2, z1 - 0.2] { for s in [-1.0, 1] {
            trunk(Triple(x + s * 0.2, 0, z + (z < 0.8 ? -0.1 : 0.1)), Triple(x + s * 0.12, top - 0.08, z), 0.036, wood(Self.old), sides: sides, sky: (0.4, 0.5))
        } }
        trunk(Triple(x + 0.06, top, z0 + 0.24), Triple(x + 0.06, top + 0.07, z0 + 0.24), 0.014, wood(Self.fresh), sides: 6)
        // The yoke: a pale beam with two necks and the holes for its pins.
        let count = isFine ? 26 : 8, from = Triple(x - 0.02, top + 0.055, z0 + 0.12), long = 1.12
        let path = (0...count).map { i -> Triple in
            let t = Double(i) / Double(count), arch = pow(sin(2 * .pi * t), 2)
            return Triple(from.x, from.y + 0.052 * arch, from.z + long * t)
        }
        beam(path, side: Triple(1, 0, 0), wide: 0.1, thick: 0.105, Finish(.wood, Self.fresh), sky: (0.65, 0.75), size: { t in
            let neck = pow(sin(2 * .pi * t), 2)
            return (1 - 0.12 * neck, 1 - 0.24 * neck - 0.3 * pow(abs(2 * t - 1), 8))
        })
        for t in [0.12, 0.38, 0.62, 0.88] { trunk(Triple(from.x, from.y - 0.02, from.z + long * t), Triple(from.x, from.y + 0.16, from.z + long * t), 0.012, wood(), sides: 5) }
        // Planks that lean in the corner, and the wood under the bench.
        for (k, lean) in [0.16, 0.2, 0.25].enumerated() {
            let a = 0.15 + 0.17 * Double(k)
            beam([Triple(-3.84 + 0.14 + lean, 0, 1.66 + a * 0.3), Triple(-3.83 + 0.02 * Double(k), 1.62 + 0.13 * Double(k), 1.62 + a * 0.3)], side: Triple(0, 0, 1), wide: 0.17, thick: 0.03,
                 wood(k == 1 ? Self.fresh : Self.timber), sky: (0.45, 0.7))
        }
        for k in 0..<5 {
            let y = k < 3 ? 0.05 : 0.14, side = -0.13 + 0.13 * Double(k % 3) + (k < 3 ? 0 : 0.06)
            trunk(Triple(x + side, y, z0 + 0.12 + 0.03 * Double(k)), Triple(x + side + 0.01, y, z1 - 0.18 + 0.04 * Double(k % 2)), 0.045, wood(k % 2 == 0 ? Self.fresh : Self.old), sides: sides, sky: (0.35, 0.45))
        }
        shavings(x, (z0 + z1) / 2)
    }

    /// Curls and chips of fresh wood around the bench.
    private mutating func shavings(_ x: Double, _ z: Double) {
        guard isFine else { return }
        for k in 0..<46 {
            let q = Double(k), u = x + 0.34 + 0.42 * swell(Triple(q * 1.7, 1, 0), 1), v = z + 0.95 * swell(Triple(q * 2.9, 4, 0), 1), turn = q * 2.4, r = 0.011 + 0.009 * abs(swell(Triple(q, 7, 0), 1))
            let ahead = Triple(cos(turn), 0, sin(turn)), across = Triple(-sin(turn), 0, cos(turn)) * 0.012
            if k % 3 == 0 {
                stone(Block(x: u, z: v, w: 0.05, d: 0.024, bottom: 0.002, top: 0.014), Finish(.wood, Self.fresh * 1.1), sky: (0.7, 0.8), askew: 3)
                continue
            }
            let curl = (0...7).map { i -> Triple in
                let a = Double(i) * 0.85
                return Triple(u, 0.004 + r, v) + ahead * (sin(a) * r + Double(i) * 0.0055) + Triple(0, -cos(a) * r, 0)
            }
            let sheet = [curl.map { $0 - across }, curl.map { $0 + across }]
            weave(sheet, Finish(.wood, Self.fresh * 1.15), uv: { ($0.x, $0.z) }, light: { _ in 0.8 })
            weave([sheet[1], sheet[0]], Finish(.wood, Self.fresh * 0.95), uv: { ($0.x, $0.z) }, light: { _ in 0.7 })
        }
    }

    /// On the wall over the bench and beside the yoke: a frame saw, an adze, a square, a plumb line; a mallet and chisels.
    private mutating func tools() {
        // Nobody sees them over the wall of the yard from afar.
        guard isFine else { return }
        let wall = -3.835, iron = Finish(.dressed, Self.iron), sides = isFine ? 7 : 4
        beam([Triple(wall + 0.015, 1.74, 0.14), Triple(wall + 0.015, 1.74, 1.5)], side: Triple(1, 0, 0), wide: 0.03, thick: 0.08, wood(), sky: (0.55, 0.55))
        for z in [0.28, 0.62, 0.95, 1.2, 1.4] { trunk(Triple(wall + 0.02, 1.74, z), Triple(wall + 0.1, 1.765, z), 0.01, wood(), sides: 5, sky: (0.55, 0.55)) }
        // The saw: two arms, a stretcher, a twisted cord and the blade.
        let s = wall + 0.075
        for z in [0.2, 0.7] { beam([Triple(s, 1.76, z), Triple(s, 1.56, z + (z < 0.4 ? 0.02 : -0.02)), Triple(s, 1.36, z)], side: Triple(0, 0, 1), wide: 0.034, thick: 0.022, wood(Self.timber), sky: (0.6, 0.6)) }
        trunk(Triple(s, 1.56, 0.22), Triple(s, 1.56, 0.68), 0.011, wood(), sides: sides, taper: 1, sky: (0.6, 0.6))
        trunk(Triple(s, 1.745, 0.2), Triple(s, 1.745, 0.7), 0.006, Finish(.wool, Self.cord), sides: 5, taper: 1, sky: (0.6, 0.6))
        beam([Triple(s, 1.375, 0.2), Triple(s, 1.375, 0.7)], side: Triple(1, 0, 0), wide: 0.004, thick: 0.036, iron, sky: (0.8, 0.8))
        // The adze.
        trunk(Triple(s, 1.3, 0.95), Triple(s, 1.77, 0.95), 0.014, wood(Self.timber), sides: sides, taper: 1.1, sky: (0.6, 0.6))
        beam([Triple(s, 1.77, 0.93), Triple(s, 1.765, 1.02), Triple(s, 1.72, 1.09)], side: Triple(1, 0, 0), wide: 0.05, thick: 0.022, iron, sky: (0.8, 0.8), size: { t in (0.8 + 0.5 * t, 1 - 0.7 * t) })
        // The square and the plumb line.
        beam([Triple(s, 1.76, 1.2), Triple(s, 1.48, 1.2)], side: Triple(0, 0, 1), wide: 0.03, thick: 0.012, wood(Self.fresh), sky: (0.6, 0.6))
        beam([Triple(s, 1.495, 1.2), Triple(s, 1.495, 1.38)], side: Triple(0, 1, 0), wide: 0.03, thick: 0.012, wood(Self.fresh), sky: (0.6, 0.6))
        trunk(Triple(s, 1.75, 1.43), Triple(s, 1.3, 1.43), 0.003, Finish(.wool, Self.cord), sides: 4, taper: 1, sky: (0.6, 0.6))
        trunk(Triple(s, 1.31, 1.43), Triple(s, 1.25, 1.43), 0.016, iron, sides: sides, taper: 0.3, sky: (0.8, 0.8))
        // On the bench: a mallet and three chisels.
        trunk(Triple(-3.36, 0.79, 1.3), Triple(-3.36, 0.79, 1.44), 0.048, wood(Self.timber), sides: isFine ? 10 : 5, taper: 1, sky: (0.7, 0.7))
        trunk(Triple(-3.38, 0.79, 1.37), Triple(-3.62, 0.765, 1.32), 0.014, wood(Self.old), sides: sides, sky: (0.7, 0.7))
        for k in 0..<3 {
            let z = 0.2 + 0.05 * Double(k), y = 0.755
            trunk(Triple(-3.33, y, z), Triple(-3.42, y, z + 0.01), 0.013, wood(k == 1 ? Self.old : Self.timber), sides: sides, sky: (0.7, 0.7))
            beam([Triple(-3.42, y, z + 0.01), Triple(-3.56, y - 0.006, z + 0.026)], side: Triple(0, 0, 1), wide: 0.012 + 0.006 * Double(k), thick: 0.006, iron, sky: (0.9, 0.9))
        }
    }
}
