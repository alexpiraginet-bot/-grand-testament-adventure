// The quay and the tower of Magdala, the unfinished wall of Tiberias, and the plots and vines of the plain of Gennesaret. As in
// Monument.swift, `Mason` lays them with the materials of the houses.
import Foundation

/// The ground under a plot: how high its middle lies over the lowest corner, and what it rises for each metre to +x and +z.
public struct Tilt: Sendable, Equatable {
    var middle = 0.0, x = 0.0, z = 0.0
    func at(_ u: Double, _ v: Double) -> Double { middle + x * u + z * v }
}

extension Monument {
    /// Over the lake, and how far it reaches down into it.
    static let quayTop = 0.62, quayDeep = 2.0
    /// Half of the depth of the quay, and the two steps behind it.
    static let quaySteps: [(z: Double, top: Double)] = [(-2.4, 0.42), (-2.72, 0.22)]
    /// Where the rows of a plot and of a vineyard run, along x.
    static func rows(_ k: Kind) -> [Double] {
        let (first, step, count): (Double, Double, Int) = k == .garden ? (-2.96, 0.74, 9) : (-2.7, 1.8, 4)
        return (0..<count).map { (i: Int) -> Double in first + step * Double(i) }
    }
    /// The courses of the wall that grows, from the bottom, and where each of them ends on the side of the crane.
    static let courses: [Double] = [1.3, 1.12, 0.58, -0.32, -1.58, -3.2]

    static func waterfrontSolids(_ kind: Kind, _ frame: Building, _ solid: (Double, Double, Double, Double, Double, Double) -> Obstacle) -> [Obstacle] {
        switch kind {
        case .quay:
            var all = [solid(0, 0.1, frame.w / 2, 2.35, quayTop, -quayDeep - 0.6)]
            for s in quaySteps { all.append(solid(0, s.z, frame.w / 2 - 0.6, 0.18, s.top, -0.8)) }
            return all
        case .tower: return [solid(0, 0, 2.35, 2.35, 8.6 + frame.foundation, -0.8)]
        case .works:
            return [solid(-1.7, -0.6, 3.0, 0.5, 3.0 + frame.foundation, -0.6), solid(3.6, -0.6, 0.5, 1.2, 2.2, -0.6), solid(3.7, 1.7, 0.75, 0.6, 1.0, -0.6), solid(-3.4, 2.5, 0.9, 0.5, 0.55, -0.6)]
        default: return []
        }
    }
}

extension Mason {
    private static let basalt = Triple(1.2, 1.17, 1.12), worn = Triple(1.9, 1.76, 1.52), timber = Triple(1.02, 0.92, 0.8)

    /// Blocks of basalt with their feet in the lake, a kerb of long stones and a floor of slabs. The water lies towards +z.
    mutating func quay(_ long: Double) {
        let top = Monument.quayTop, half = long / 2, front = 2.45, back = -2.25, slabs = Finish(.paving, Self.worn * 0.62), block = Finish(.dressed, Self.basalt * 0.86)
        mass((-half, half), (back, front - 0.1), (-Monument.quayDeep - 0.6, top - 0.02), Finish(.basalt, Self.basalt), uneven: 0.6)
        sheet(Triple(-half, top, front - 0.4), Triple(long, 0, 0), Triple(0, 0, back - front + 0.4), slabs, uneven: 0.75, uv: { ($0.x * 1.7, -$0.z * 1.7) }, light: { _ in 1 }, cover: { _ in 0 })
        // The kerb, and the courses below it that the water has worn.
        var x = -half, i = 0
        while x < half - 0.05 {
            let w = min(half - x, 1.05 + 0.34 * swell(Triple(Double(i) * 1.9, 0, 0), 1)), tone = 1 + 0.16 * swell(Triple(Double(i) * 2.7, 3, 0), 1)
            stone(Block(x: x + w / 2, z: front - 0.24, w: w - 0.02, d: 0.56, bottom: top - 0.36, top: top + 0.05 + 0.018 * swell(Triple(Double(i) * 3.1, 7, 0), 1)), Finish(.dressed, Self.basalt * tone), sky: (0.7, 1), askew: 0.012, round: 0.045)
            x += w
            i += 1
        }
        for j in 0..<(isFine ? 4 : 0) {
            var x = -half + (j % 2 == 0 ? -0.45 : 0), i = 0
            let low = top - 0.36 - 0.42 * Double(j + 1)
            while x < half {
                let w = 0.92 + 0.3 * swell(Triple(Double(i) * 2.3, Double(j) * 1.7, 5), 1), from = max(x, -half), to = min(x + w, half)
                if to - from > 0.12 {
                    stone(Block(x: (from + to) / 2, z: front - 0.26 - 0.02 * Double(j), w: to - from - 0.025, d: 0.44, bottom: low, top: low + 0.405),
                          Finish(.dressed, Self.basalt * (0.82 - 0.08 * Double(j) + 0.14 * swell(Triple(Double(i) * 1.3, Double(j) * 2.9, 1), 1))), sky: (0.5, 0.7), askew: 0.014, round: 0.05)
                }
                x += w
                i += 1
            }
        }
        for s in Monument.quaySteps {
            stone(Block(x: 0, z: s.z, w: long - 1.2, d: 0.36, bottom: -0.7, top: s.top), block, sky: (0.6, 1), round: 0.03)
        }
        // Stones with a hole, where the boats tie: two posts and a lintel read as one.
        for k in 0..<max(2, Int(long / 6.5)) {
            let u = -half + long * (Double(k) + 0.5) / Double(max(2, Int(long / 6.5)))
            for s in [-1.0, 1] { stone(Block(x: u + s * 0.155, z: front - 0.24, w: 0.15, d: 0.24, bottom: top, top: top + 0.34), block, sky: (0.8, 1), round: 0.03) }
            stone(Block(x: u, z: front - 0.24, w: 0.46, d: 0.25, bottom: top + 0.33, top: top + 0.56), block, sky: (0.9, 1), round: 0.07)
            stone(Block(x: u, z: front - 0.24, w: 0.2, d: 0.23, bottom: top, top: top + 0.1), block, sky: (0.7, 0.8))
        }
    }

    /// Four walls of field stone between dressed corners, a door above the ground and slits for light. It gave the town its name.
    mutating func tower(_ rise: Double) {
        let top = 8.2 + rise, half = 2.3, wall = Finish(.basalt, over: .plaster, Self.basalt), trim = Finish(.dressed, Self.basalt * 1.05), dark = Finish(.wood, Triple(0.06, 0.055, 0.05))
        mass((-half, half), (-half, half), (-0.8, top), wall, cover: 0.12)
        let tall = 0.5, n = Int((top - 0.1) / tall)
        for sx in [-1.0, 1] { for sz in [-1.0, 1] { for j in 0..<(isFine ? n : 0) {
            // Long and short work: each corner stone lies across the one below it.
            let isLong = j % 2 == 0, w = isLong ? 0.84 : 0.46, d = isLong ? 0.46 : 0.84, tone = 1 + 0.2 * swell(Triple(Double(j) * 2.1, sx * 3, sz * 5), 1)
            stone(Block(x: sx * (half + 0.035 - w / 2), z: sz * (half + 0.035 - d / 2), w: w, d: d, bottom: Double(j) * tall - 0.1, top: Double(j) * tall + tall - 0.12), Finish(.dressed, Self.basalt * tone), sky: (0.65, 0.9), round: 0.03)
        } } }
        // A string course, the platform and the low wall around it.
        for (y, out, deep) in [(5.1 + rise, 0.07, 0.2), (top - 0.02, 0.12, 0.24)] {
            for s in [-1.0, 1] {
                stone(Block(x: 0, z: s * (half + out - 0.2), w: 2 * (half + out), d: 0.4, bottom: y, top: y + deep), trim, sky: (0.9, 1), round: 0.03)
                stone(Block(x: s * (half + out - 0.2), z: 0, w: 0.4, d: 2 * (half + out) - 0.8, bottom: y, top: y + deep), trim, sky: (0.9, 1), round: 0.03)
            }
        }
        lid((-half, half), (-half, half), top + 0.02, Finish(.roof, Triple(0.95, 0.9, 0.82)))
        for s in [-1.0, 1] {
            mass((-half, half), s > 0 ? (half - 0.34, half) : (-half, -half + 0.34), (top + 0.2, top + 0.92), wall)
            mass(s > 0 ? (half - 0.34, half) : (-half, -half + 0.34), (-half + 0.34, half - 0.34), (top + 0.2, top + 0.92), wall)
        }
        for s in [-1.0, 1] {
            stone(Block(x: 0, z: s * (half - 0.17), w: 2 * half + 0.06, d: 0.42, bottom: top + 0.9, top: top + 1.03), trim, sky: (1, 1), round: 0.03)
            stone(Block(x: s * (half - 0.17), z: 0, w: 0.42, d: 2 * half - 0.76, bottom: top + 0.9, top: top + 1.03), trim, sky: (1, 1), round: 0.03)
        }
        // The door is reached by a ladder that can be drawn up.
        stone(Block(x: 0, z: half, w: 0.86, d: 0.1, bottom: 2.3 + rise, top: 4.0 + rise), dark, sky: (0.3, 0.3))
        stone(Block(x: 0, z: half + 0.02, w: 1.5, d: 0.3, bottom: 4.0 + rise, top: 4.32 + rise), trim, sky: (0.8, 1), round: 0.03)
        stone(Block(x: 0, z: half + 0.08, w: 1.3, d: 0.36, bottom: 2.1 + rise, top: 2.3 + rise), trim, sky: (0.8, 1), round: 0.03)
        for s in [-1.0, 1] { trunk(Triple(s * 0.27, 0.02 + rise * 0.5, half + 0.86), Triple(s * 0.24, 2.9 + rise, half + 0.3), 0.036, Finish(.wood, Self.timber), sides: isFine ? 7 : 4) }
        for j in 0..<(isFine ? 8 : 0) {
            let t = (Double(j) + 0.6) / 8.6, y = mix(0.02 + rise * 0.5, 2.9 + rise, t), z = mix(half + 0.86, half + 0.3, t)
            trunk(Triple(-0.3, y, z), Triple(0.3, y, z), 0.021, Finish(.wood, Self.timber), sides: 5)
        }
        for (x, z, w, d) in [(half, 0.4, 0.1, 0.16), (-half, -0.5, 0.1, 0.16), (0.3, -half, 0.16, 0.1)] {
            stone(Block(x: x, z: z, w: w, d: d, bottom: 5.9 + rise, top: 6.7 + rise), dark, sky: (0.3, 0.3))
        }
    }

    /// Herod Antipas founded the town about the year 20: a wall that still grows, course by course, its scaffold and its crane.
    mutating func works(_ rise: Double) {
        let wood = Finish(.wood, Self.timber), sides = isFine ? 7 : 4, base = rise * 0.6
        for (j, end) in Monument.courses.enumerated() {
            let low = base + 0.5 * Double(j), from = -4.6
            guard isFine else {
                stone(Block(x: (from + end) / 2, z: -0.6, w: end - from, d: 0.9, bottom: j == 0 ? -0.6 : low, top: low + 0.5), Finish(.dressed, Self.basalt), sky: (0.6, 0.9))
                continue
            }
            var x = from - (j % 2 == 0 ? 0 : 0.42), i = 0
            while x < end - 0.2 {
                let w = 0.86 + 0.1 * swell(Triple(Double(i) * 2.3, Double(j) * 1.9, 0), 1), a = max(x, from), b = min(x + w, end)
                // Every third block is of the pale stone that was carried here.
                let tone = (i * 7 + j * 5) % 9 == 0 ? Self.worn : Self.basalt * (1 + 0.24 * swell(Triple(Double(i) * 1.7, Double(j) * 2.7, 4), 1))
                if b - a > 0.15 { stone(Block(x: (a + b) / 2, z: -0.6, w: b - a - 0.016, d: 0.9, bottom: j == 0 ? -0.6 : low, top: low + 0.488), Finish(.dressed, tone), sky: (0.6, 0.95), askew: 0.006, round: 0.025) }
                x += w
                i += 1
            }
        }
        // Poles lashed with rope, two floors of planks, a brace and a ladder.
        for z in [0.35, 1.45] {
            for x in [-4.4, -2.7, -1.0, 0.7] { trunk(Triple(x, -0.35, z), Triple(x + 0.05, 4.5 + 0.3 * swell(Triple(x, z, 0), 1), z), 0.052, wood, sides: sides, sky: (0.6, 1)) }
            for y in [1.55, 3.05] { trunk(Triple(-4.75, y + rise, z), Triple(1.05, y + rise + 0.03, z), 0.044, wood, sides: sides) }
        }
        for y in [1.62, 3.12] {
            for x in stride(from: -4.4, through: 0.7, by: 1.7) { trunk(Triple(x + 0.06, y + rise, 0.1), Triple(x + 0.06, y + rise, 1.7), 0.036, wood, sides: isFine ? 6 : 3) }
            for k in 0..<4 {
                let z = 0.5 + 0.27 * Double(k), shift = 0.2 * swell(Triple(Double(k) * 3.1, y, 0), 1)
                beam([Triple(-4.6 + shift, y + rise + 0.06, z), Triple(0.9 + shift, y + rise + 0.06, z)], side: Triple(0, 0, 1), wide: 0.24, thick: 0.045, wood, sky: (0.9, 0.9))
            }
        }
        trunk(Triple(-4.4, 0.1, 1.52), Triple(-1.0, 3.0 + rise, 1.52), 0.036, wood, sides: isFine ? 6 : 3)
        for s in [-1.0, 1] { trunk(Triple(0.1 + s * 0.24, -0.05, 2.5), Triple(0.1 + s * 0.22, 3.6 + rise, 1.62), 0.034, wood, sides: isFine ? 6 : 3) }
        for j in 0..<(isFine ? 10 : 0) {
            let t = (Double(j) + 0.7) / 10.8
            trunk(Triple(-0.17, mix(-0.05, 3.6 + rise, t), mix(2.5, 1.62, t)), Triple(0.37, mix(-0.05, 3.6 + rise, t), mix(2.5, 1.62, t)), 0.02, wood, sides: 5)
        }
        // Two legs that lean over the work, the drum between them with its spokes, and a block in the air.
        let apex = Triple(2.05, 5.3 + rise, -0.6), feet = Triple(3.75, -0.2, 1.0)
        for s in [-1.0, 1] { trunk(Triple(feet.x, feet.y, -0.6 + s * feet.z), Triple(apex.x, apex.y, apex.z + s * 0.12), 0.085, wood, sides: sides, taper: 0.8, sky: (0.7, 1)) }
        let drum = Triple(3.36, 1.05, -0.6)
        trunk(drum - Triple(0, 0, 0.92), drum + Triple(0, 0, 0.92), 0.1, wood, sides: isFine ? 9 : 5)
        for k in 0..<4 { let a = Double(k) * .pi / 4 + 0.2, q = Triple(cos(a) * 0.62, sin(a) * 0.62, 0); trunk(drum + Triple(0, 0, 0.62) - q, drum + Triple(0, 0, 0.62) + q, 0.027, wood, sides: isFine ? 6 : 3) }
        let cord = Finish(.wool, Triple(0.85, 0.68, 0.45)), load = Triple(1.95, 3.5 + rise, -0.6)
        trunk(apex, load + Triple(0, 0.62, 0), 0.016, cord, sides: isFine ? 6 : 3, taper: 1)
        trunk(apex, drum + Triple(-0.09, 0.05, 0), 0.016, cord, sides: isFine ? 6 : 3, taper: 1)
        // Back to a stake, so that the load does not pull it over.
        trunk(apex, Triple(4.75, 0.05, -0.6), 0.016, cord, sides: isFine ? 6 : 3, taper: 1)
        trunk(Triple(4.72, -0.3, -0.6), Triple(4.86, 0.42, -0.6), 0.05, wood, sides: sides)
        stone(Block(x: load.x, z: load.z, w: 0.8, d: 0.5, bottom: load.y - 0.2, top: load.y + 0.25), Finish(.dressed, Self.worn), sky: (0.8, 1), round: 0.03)
        for s in [-1.0, 1] { trunk(load + Triple(s * 0.3, 0.24, 0), load + Triple(0, 0.63, 0), 0.013, cord, sides: isFine ? 5 : 3, taper: 1) }
        // Cut stones that wait, and the chips of the masons.
        for (x, z, y, turn) in [(3.4, 1.7, 0.0, 0), (4.05, 1.72, 0.0, 1), (3.7, 1.68, 0.46, 2), (-3.9, 2.5, 0.0, 3), (-3.0, 2.55, 0.0, 4)] as [(Double, Double, Double, Int)] {
            stone(Block(x: x, z: z, w: turn < 3 ? 0.6 : 0.82, d: turn < 3 ? 0.86 : 0.52, bottom: y == 0 ? -0.4 : y + base, top: y + 0.45 + base), Finish(.dressed, turn % 2 == 0 ? Self.worn : Self.basalt), sky: (0.6, 1), askew: 0.12, round: 0.025)
        }
        for k in 0..<(isFine ? 26 : 0) {
            let u = -4.6 + 9 * abs(swell(Triple(Double(k) * 3.7, 1, 0), 1)) + 0.4 * swell(Triple(Double(k) * 1.1, 0, 7), 1), v = 1.9 + 0.9 * swell(Triple(Double(k) * 5.3, 2, 0), 1), s = 0.05 + 0.05 * abs(swell(Triple(Double(k) * 2.9, 0, 3), 1))
            stone(Block(x: u, z: v, w: s * 2, d: s * 1.5, bottom: base * 0.8 - 0.05, top: base * 0.8 + s), Finish(.dressed, Self.worn), sky: (0.8, 1), askew: 0.8, round: 0.015)
        }
    }

    /// Mounds of dark earth between furrows. What grows on them is a `PlantBed`.
    mutating func garden(_ tilt: Tilt) {
        let earth = Finish(.earth, Triple(0.62, 0.54, 0.46)), long = 5.1, cuts = isFine ? 12 : 2
        for (k, z) in Monument.rows(.garden).enumerated() {
            let profile: [(z: Double, y: Double)] = isFine ? [(0.36, -0.1), (0.22, 0.03), (0.09, 0.095), (-0.09, 0.095), (-0.22, 0.03), (-0.36, -0.1)] : [(0.34, -0.1), (0, 0.09), (-0.34, -0.1)]
            weave(profile.map { p in
                (0...cuts).map { i -> Triple in
                    let u = -long + 2 * long * Double(i) / Double(cuts), end = i == 0 || i == cuts ? -0.1 : 0, spot = Triple(u, 0, z + p.z)
                    let wave = isFine ? 0.022 * swell(spot * 2.1 + Triple(Double(k), 0, 0), 1) : 0
                    return Triple(u + wave, tilt.at(u, z) + p.y + end + wave, z + p.z + wave)
                }
            }, earth, uv: { ($0.x, -$0.z) }, light: { 0.72 + 2.4 * clamp($0.y - tilt.at($0.x, $0.z), 0, 0.1) })
        }
    }

    /// Stakes tied with a rail, on which the vines rest.
    mutating func vineyard(_ tilt: Tilt) {
        let wood = Finish(.wood, Self.timber), n = 6
        for z in Monument.rows(.vineyard) {
            var tops: [Triple] = []
            for i in 0..<n {
                let u = -4.9 + 9.8 * Double(i) / Double(n - 1), y = tilt.at(u, z), lean = 0.07 * swell(Triple(u * 1.7, z, 0), 1)
                trunk(Triple(u, y - 0.35, z), Triple(u + lean, y + 1.16, z + lean * 0.6), 0.034, wood, sides: isFine ? 6 : 3, sky: (0.6, 1))
                tops.append(Triple(u + lean, y + 1.06, z + lean * 0.6))
            }
            for (a, b) in zip(tops, tops.dropFirst()) { trunk(a, b, 0.021, wood, sides: isFine ? 5 : 3, taper: 1) }
        }
    }
}
