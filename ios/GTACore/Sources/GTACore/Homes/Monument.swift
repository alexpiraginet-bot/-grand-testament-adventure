// What each town of the lake has that the others do not: the gate with two round towers of Tiberias, the hall where Magdala meets and
// its vats for salting fish, the threshing floor of Chorazin, the racks where Bethsaida dries its nets and the watchtowers in the
// orchards of Gennesaret. The quay, the tower, the works and the plots are in Works.swift. Built of the same materials as the houses. Sources and doubts are in ios/REFERENCIAS.md.
import Foundation

public struct Monument: Sendable {
    public enum Kind: Int, CaseIterable, Sendable { case gate, hall, vats, threshing, racks, watchtower, quay, tower, works, garden, vineyard, home, tomb }

    public let kind: Kind
    /// Its middle, with the lowest ground in `y` and what the ground rises from there in `foundation`. The front looks to +z.
    public let frame: Building
    /// The ground under what follows it.
    var tilt = Tilt()

    /// Half of its ground, and how much that may fall from one end to the other.
    static func room(_ k: Kind) -> (hx: Double, hz: Double, fall: Double) {
        switch k {
        case .gate: return (9.1, 5.0, 1.5)
        case .hall: return (6.6, 7.4, 1.3)
        case .vats: return (4.0, 2.7, 0.5)
        case .threshing: return (5.4, 5.4, 0.7)
        case .racks: return (3.2, 3.0, 0.5)
        case .watchtower: return (2.2, 2.4, 1.0)
        case .quay: return (13, 2.95, 9)
        case .tower: return (2.5, 3.3, 1.2)
        case .works: return (5.0, 2.95, 0.5)
        case .garden: return (5.3, 3.4, 0.9)
        case .vineyard: return (5.1, 3.1, 1.2)
        case .home: return (4.2, 3.1, 0)
        case .tomb: return (3.1, 3.2, 1.6)
        }
    }

    /// From the porch down to the lowest ground before it, no step higher than feet can climb.
    static func stairs(_ rise: Double) -> [(z: Double, deep: Double, top: Double)] {
        let floor = 0.62 + rise, n = Int((floor / 0.21).rounded(.up))
        return (1..<n).map { (6.6 + 0.3 * (Double($0) - 0.5), 0.3, floor * (1 - Double($0) / Double(n))) }
    }

    /// What stops feet; the opening of the gate stays free.
    var solids: [Obstacle] {
        let y = frame.y
        func solid(_ u: Double, _ v: Double, _ hx: Double, _ hz: Double, _ top: Double, from bottom: Double = -0.6) -> Obstacle {
            let p = buildingPoint(frame, u, v)
            return Obstacle(x: p.x, z: p.z, hx: hx, hz: hz, rot: frame.rot, bottom: y + bottom, top: y + top)
        }
        switch kind {
        case .gate:
            let high = 6 + frame.foundation
            return [-1.0, 1].flatMap { s in [solid(s * 5.5, 0, 3.4, 2.3, high), solid(s * 5.5, 0, 2.3, 3.4, high), solid(s * 2.72, 4.3, 0.52, 0.52, 5)] }
        case .hall: return [solid(0, -1.1, 5.8, 5.2, 7), solid(0, 5.3, 5.8, 1.3, 0.62 + frame.foundation)] + [-4.2, -1.55, 1.55, 4.2].map { solid($0, 6.0, 0.36, 0.36, 5) }
            + Self.stairs(frame.foundation).map { solid(0, $0.z, 5.8, $0.deep / 2, $0.top) }
        case .vats: return [solid(0, 0, 3.7, 2.4, 0.86 + frame.foundation)]
        case .threshing: return [solid(-1.2, -1.4, 1.2, 1.2, 0.9 + frame.foundation)]
        case .racks: return [-1.7, 0.2, 2.1].map { solid(0, $0, 2.5, 0.16, 1.5) }
        case .watchtower: return [solid(0, 0, 1.9, 1.3, 3.6 + frame.foundation), solid(0, 0, 1.3, 1.9, 3.6 + frame.foundation)]
        case .quay, .tower, .works: return Self.waterfrontSolids(kind, frame) { solid($0, $1, $2, $3, $4, from: $5) }
        case .garden, .home: return []
        case .vineyard: return Self.rows(.vineyard).map { solid(0, $0, 4.95, 0.1, 1.2) }
        case .tomb: return Self.tombSolids(frame.foundation) { solid($0, $1, $2, $3, $4) }
        }
    }

    public func build(isFine: Bool) -> HouseMesh {
        var m = Mason(fine: isFine)
        m.setFrame(frame, kind.rawValue * 131 + 900)
        let rise = frame.foundation
        switch kind {
        case .gate: m.gate(rise)
        case .hall: m.hall(rise)
        case .vats: m.vats(rise)
        case .threshing: m.threshing(rise)
        case .racks: m.racks()
        case .watchtower: m.watchtower(rise)
        case .quay: m.quay(frame.w)
        case .tower: m.tower(rise)
        case .works: m.works(rise)
        case .garden: m.garden(tilt)
        case .vineyard: m.vineyard(tilt)
        case .home: m.home()
        case .tomb: m.tomb(rise)
        }
        return m.packed()
    }
}

extension Mason {
    private static let ashlar = Triple(1.25, 1.2, 1.12), pale = Triple(2.5, 2.2, 1.78), field = Triple(1.25, 1.22, 1.18), mud = Triple(0.95, 0.9, 0.82), beam = Triple(0.95, 0.88, 0.8)

    /// How much light reaches the foot of a wall.
    private func low(_ y: Double) -> Double { 0.55 + 0.45 * clamp(y / 1.8) }

    /// Walls on a rectangle, without top or bottom.
    mutating func mass(_ x: (Double, Double), _ z: (Double, Double), _ y: (Double, Double), _ f: Finish, cover: Double = 0, uneven: Double = 1, sky: Double = 1) {
        let w = x.1 - x.0, d = z.1 - z.0, up = Triple(0, y.1 - y.0, 0)
        let amount = cover
        func face(_ a: Triple, _ u: Triple, _ shift: Double) {
            let isAlongX = u.x != 0, sign = u.x + u.z > 0 ? 1.0 : -1
            sheet(a, u, up, f, uneven: uneven, uv: { (((isAlongX ? $0.x : $0.z) * sign) + shift, $0.y) }, light: { sky * (0.55 + 0.45 * clamp($0.y / 1.8)) }, cover: { _ in amount })
        }
        face(Triple(x.0, y.0, z.1), Triple(w, 0, 0), 0)
        face(Triple(x.1, y.0, z.0), Triple(-w, 0, 0), 3.1)
        face(Triple(x.1, y.0, z.1), Triple(0, 0, -d), 5.7)
        face(Triple(x.0, y.0, z.0), Triple(0, 0, d), 8.3)
    }
    mutating func lid(_ x: (Double, Double), _ z: (Double, Double), _ y: Double, _ f: Finish, sky: Double = 1) {
        sheet(Triple(x.0, y, z.1), Triple(x.1 - x.0, 0, 0), Triple(0, 0, z.0 - z.1), f, uneven: 0.6, uv: { ($0.x, -$0.z) }, light: { _ in sky }, cover: { _ in 0 })
    }

    /// A round wall around (x, z), from ring to ring: radius and height.
    mutating func round(_ x: Double, _ z: Double, _ rings: [(r: Double, y: Double)], _ f: Finish, sides: Int, uneven: Double = 0.03, sky: Double = 1) {
        let step = 2 * Double.pi / Double(sides)
        var rows: [[Triple]] = [], heights: [Double] = [0]
        for (j, ring) in rings.enumerated() {
            if j > 0 { heights.append(heights[j - 1] + hypot(ring.r - rings[j - 1].r, ring.y - rings[j - 1].y)) }
            rows.append((0...sides).map { i -> Triple in
                let a = -Double(i % sides) * step, p = Triple(x + cos(a) * ring.r, ring.y, z + sin(a) * ring.r)
                let k = isFine ? 1 + uneven * swell(p * 1.7, 1) / max(0.4, ring.r) * 3 : 1
                return Triple(x + cos(a) * ring.r * k, ring.y, z + sin(a) * ring.r * k)
            })
        }
        let base = rings[0].y, broad = rings.map(\.r).max()!
        weave(rows, f, uv: { j, i in (Double(i) * step * broad, base + heights[j]) }, look: { j, i in (f.tint, sky * (0.55 + 0.45 * clamp(rows[j][i].y / 1.8))) })
    }
    private func levels(_ r: Double, _ a: Double, _ b: Double, lean: Double = 0) -> [(r: Double, y: Double)] {
        let n = isFine ? max(1, Int((b - a) / 0.5)) : 1
        return (0...n).map { let t = Double($0) / Double(n); return (r - lean * t, a + (b - a) * t) }
    }

    mutating func column(_ x: Double, _ z: Double, _ y: Double, _ height: Double, _ radius: Double, _ f: Finish) {
        let n = isFine ? 14 : 7, foot = 0.3
        stone(Block(x: x, z: z, w: radius * 2.9, d: radius * 2.9, bottom: y - 0.4, top: y + foot), f, sky: (0.6, 0.9), round: 0.03)
        round(x, z, [(radius * 1.3, y + foot), (radius * 1.3, y + foot + 0.1), (radius, y + foot + 0.2)] + levels(radius, y + foot + 0.2, y + height - 0.36, lean: radius * 0.12).dropFirst()
              + [(radius * 1.02, y + height - 0.3), (radius * 1.38, y + height - 0.16)], f, sides: n, uneven: 0.004)
        stone(Block(x: x, z: z, w: radius * 3, d: radius * 3, bottom: y + height - 0.16, top: y + height), f, sky: (0.7, 1), round: 0.02)
    }

    /// Squared stones around (x, z) in courses, each with its own tone and a worn edge, a little out of the wall behind them.
    mutating func courses(_ x: Double, _ z: Double, _ r: (Double, Double), _ y: (Double, Double), sides: Int, _ f: Finish) {
        let n = max(1, Int(((y.1 - y.0) / 0.52).rounded())), tall = (y.1 - y.0) / Double(n), step = 2 * Double.pi / Double(sides)
        for j in 0..<n {
            let low = y.0 + Double(j) * tall + 0.012, high = low + tall - 0.024, radius = r.0 + (r.1 - r.0) * (Double(j) + 0.5) / Double(n)
            for i in 0..<sides {
                let spot = Triple(Double(i) * 2.31, Double(j) * 1.73, x), wide = 0.5 + 0.12 * swell(spot, 1)
                let a = -(Double(i) + (j % 2 == 0 ? 0 : 0.5)) * step, out = radius + 0.028 + 0.02 * swell(spot + Triple(5, 0, 0), 1), edge = 0.022
                func at(_ turn: Double, _ h: Double, _ q: Double) -> Triple { Triple(x + cos(turn) * q, h, z + sin(turn) * q) }
                let left = a + step * wide - 0.004, right = a - step * (1 - wide) + 0.004, bevel = edge / radius
                let face = [at(left - bevel, low + edge, out), at(right + bevel, low + edge, out), at(right + bevel, high - edge, out), at(left - bevel, high - edge, out)]
                let rim = [at(left, low, out - 0.05), at(right, low, out - 0.05), at(right, high, out - 0.05), at(left, high, out - 0.05)]
                var own = f
                own.tint = f.tint * (1 + 0.26 * swell(spot + Triple(0, 7, 3), 1))
                let u = Double(i) * step * radius + Double(j) * 0.37, uv = [(u, low), (u + step * radius, low), (u + step * radius, high), (u, high)], sky = [low, low, high, high].map { 0.55 + 0.45 * clamp($0 / 1.8) }
                quad(face, uv: uv, own, sky: sky)
                for k in 0..<4 {
                    let q = (k + 1) % 4
                    quad([rim[k], rim[q], face[q], face[k]], uv: [uv[k], uv[q], uv[q], uv[k]], own, sky: [sky[k] * 0.7, sky[q] * 0.7, sky[q], sky[k]])
                }
            }
        }
    }

    /// Two round towers of dressed basalt that stood free, without a wall beside them, and the vaulted way between them.
    mutating func gate(_ rise: Double) {
        let stoneWork = Finish(.dressed, Self.ashlar), trim = Finish(.dressed, Self.pale), top = 5.7 + rise, n = isFine ? 34 : 16
        for s in [-1.0, 1] {
            round(s * 5.5, 0, [(3.72, -0.8), (3.72, 0.3 + rise), (3.5, 0.46 + rise)], trim, sides: n, uneven: 0.008)
            round(s * 5.5, 0, levels(3.4, 0.4 + rise, top, lean: 0.12), isFine ? Finish(.dressed, Self.ashlar * 0.45) : stoneWork, sides: n, uneven: 0)
            if isFine { courses(s * 5.5, 0, (3.4, 3.29), (0.47 + rise, top - 0.33), sides: 25, stoneWork) }
            round(s * 5.5, 0, [(3.3, top - 0.32), (3.52, top - 0.24), (3.52, top), (2.9, top), (2.9, top - 0.5), (0.02, top - 0.5)], trim, sides: n, uneven: 0.008)
            // The straight walls of the way.
            let inner = s * 2.1, outer = s * 3.6
            mass((min(inner, outer), max(inner, outer)), (-2.9, 2.9), (-0.8, 3.3 + rise), stoneWork, uneven: 0.25)
            column(s * 2.72, 4.3, rise * 0.5, 4.2, 0.3, trim)
        }
        // The vault, stone by stone, and the wall that it carries.
        let spring = 3.3 + rise, r = 2.1, thick = 0.56, parts = isFine ? 13 : 7, crown = spring + r + thick + 0.55
        func arc(_ i: Int, _ radius: Double, _ z: Double) -> Triple { let a = Double.pi * Double(i) / Double(parts); return Triple(-cos(a) * radius, spring + sin(a) * radius, z) }
        for (z, isFront) in [(2.92, true), (-2.92, false)] {
            for i in 0..<parts {
                let tone = 1 + 0.12 * swell(Triple(Double(i) * 3.3, z, 0), 1), f = Finish(.dressed, Self.pale * tone)
                let p = [arc(i, r, z), arc(i + 1, r, z), arc(i + 1, r + thick, z), arc(i, r + thick, z)]
                quad(isFront ? p : [p[1], p[0], p[3], p[2]], uv: [(0, 0), (0.4, 0), (0.4, 0.5), (0, 0.5)], f, sky: [0.8, 0.8, 0.95, 0.95])
                let a = arc(i, r + thick, z * 0.995), b = arc(i + 1, r + thick, z * 0.995), over = [a, b, Triple(b.x, crown, b.z), Triple(a.x, crown, a.z)]
                let uv = over.map { ($0.x * (isFront ? 1 : -1), $0.y) }
                quad(isFront ? over : [over[1], over[0], over[3], over[2]], uv: isFront ? uv : [uv[1], uv[0], uv[3], uv[2]], stoneWork)
            }
        }
        for i in 0..<parts {
            let a = arc(i, r, 2.92), b = arc(i + 1, r, 2.92), c = arc(i + 1, r, -2.92), d = arc(i, r, -2.92), u = Double(i) * 0.5
            quad([a, d, c, b], uv: [(0, u), (5.8, u), (5.8, u + 0.5), (0, u + 0.5)], stoneWork, sky: [0.55, 0.55, 0.45, 0.45])
        }
        lid((-3.4, 3.4), (-2.92, 2.92), crown, trim)
        for z in [2.98, -2.98] { stone(Block(x: 0, z: z, w: 6.2, d: 0.34, bottom: crown - 0.3, top: crown + 0.06), trim, sky: (0.9, 1), round: 0.02) }
    }

    /// A hall larger than any house: three steps, a porch on columns, a middle that rises above its sides to take in the light.
    mutating func hall(_ rise: Double) {
        let wall = Finish(.basalt, over: .plaster, Self.field), trim = Finish(.dressed, Self.pale), floor = 0.62 + rise, top = 4.5 + floor, high = 6.2 + floor
        let mudRoof = Finish(.roof, Self.mud), wood = Finish(.wood, Self.beam)
        // The floor of the porch and the steps before it, each of several long stones.
        stone(Block(x: 0, z: 5.35, w: 11.6, d: 2.5, bottom: -0.6, top: floor), Finish(.dressed, Self.pale), sky: (0.7, 1), round: 0.03)
        for (k, s) in Monument.stairs(rise).enumerated() {
            // No joint above another.
            let shift = k % 2 == 0 ? 0 : 1.2, edges = isFine ? [-5.8, -3.3 + shift, -1.1 + shift * 0.8, 1.4 + shift * 0.7, 3.7 + shift * 0.6, 5.8] : [-5.8, 5.8]
            for (i, (from, to)) in zip(edges, edges.dropFirst()).enumerated() {
                let w = to - from, x = (from + to) / 2, tone = 0.92 + 0.12 * swell(Triple(Double(i) * 2.7, Double(k) * 1.9, 0), 1)
                stone(Block(x: x, z: s.z - 0.06, w: w - 0.012, d: s.deep + 0.12, bottom: s.top - 0.5, top: s.top), Finish(.dressed, Self.pale * tone), sky: (0.7, 1), round: 0.03)
            }
        }
        mass((-5.8, 5.8), (-6.3, 4.1), (-0.8, top), wall, cover: 0.62)
        mass((-2.7, 2.7), (-6.0, 3.8), (top - 0.1, high), wall, cover: 0.75)
        for s in [-1.0, 1] {
            lid(s < 0 ? (-5.7, -2.7) : (2.7, 5.7), (-6.2, 4.0), top - 0.12, mudRoof)
            for z in [-6.3, 4.1] { for y in stride(from: 0.0, to: isFine ? top - 0.3 : 0, by: 0.52) {
                let isLong = Int(y / 0.52) % 2 == 0
                stone(Block(x: s * (5.86 - (isLong ? 0.36 : 0.22)), z: z + (z < 0 ? 1 : -1) * (isLong ? 0.2 : 0.34), w: isLong ? 0.76 : 0.48, d: isLong ? 0.46 : 0.74, bottom: y, top: y + 0.49), trim, sky: (0.7, 0.9), round: 0.025)
            } }
        }
        lid((-2.6, 2.6), (-5.9, 3.7), high - 0.12, mudRoof)
        // Copings.
        for (x, z, w, d, y) in [(0.0, 4.0, 11.8, 0.42, top), (0, -6.2, 11.8, 0.42, top), (-5.7, -1.1, 0.42, 10.4, top), (5.7, -1.1, 0.42, 10.4, top), (0, 3.7, 5.6, 0.4, high), (0, -5.9, 5.6, 0.4, high), (-2.6, -1.1, 0.4, 9.8, high), (2.6, -1.1, 0.4, 9.8, high)] {
            stone(Block(x: x, z: z, w: w, d: d, bottom: y - 0.14, top: y + 0.14), Finish(.dressed, Self.pale * 0.95), sky: (0.9, 1), round: 0.03)
        }
        // Small high windows, dark inside.
        let dark = Finish(.wood, Triple(0.06, 0.055, 0.05))
        for s in [-1.0, 1] { for z in stride(from: -4.6, through: 2.6, by: 1.8) {
            stone(Block(x: s * 2.7, z: z, w: 0.12, d: 0.62, bottom: top + 0.5, top: top + 1.2), dark, sky: (0.3, 0.3))
            stone(Block(x: s * 2.72, z: z, w: 0.2, d: 0.86, bottom: top + 1.2, top: top + 1.38), trim, sky: (0.9, 1), round: 0.02)
        } }
        // The door between dressed jambs.
        stone(Block(x: 0, z: 4.1, w: 1.7, d: 0.14, bottom: floor, top: floor + 2.7), dark, sky: (0.3, 0.3))
        for s in [-1.0, 1] {
            stone(Block(x: s * 1.0, z: 4.14, w: 0.36, d: 0.3, bottom: floor, top: floor + 2.7), trim, sky: (0.6, 0.9), round: 0.02)
            // Two leaves that stand open.
            beam([Triple(s * 0.84, floor + 0.04, 4.55), Triple(s * 0.84, floor + 2.6, 4.55)], side: Triple(0, 0, 1), wide: 0.8, thick: 0.07, wood, sky: (0.6, 0.8))
        }
        stone(Block(x: 0, z: 4.16, w: 2.7, d: 0.36, bottom: floor + 2.7, top: floor + 3.1), trim, sky: (0.8, 0.95), round: 0.03)
        // The porch.
        for x in [-4.2, -1.55, 1.55, 4.2] { column(x, 6.0, floor - 0.02, 3.3, 0.27, Finish(.plaster, Triple(1.12, 1.06, 0.94))) }
        beam([Triple(-5.0, floor + 3.42, 6.0), Triple(5.0, floor + 3.42, 6.0)], side: Triple(0, 0, 1), wide: 0.3, thick: 0.26, wood, sky: (0.7, 0.7))
        for x in stride(from: -4.8, through: 4.8, by: isFine ? 0.8 : 2.4) {
            trunk(Triple(x, floor + 3.62, 4.0), Triple(x, floor + 3.6, 6.6), 0.07, wood, sides: isFine ? 7 : 4, sky: (0.5, 0.7))
        }
        mass((-5.1, 5.1), (4.1, 6.7), (floor + 3.68, floor + 3.92), Finish(.roof, Self.mud), uneven: 0.6)
        lid((-5.1, 5.1), (4.1, 6.7), floor + 3.92, mudRoof)
        sheet(Triple(-5.1, floor + 3.68, 4.1), Triple(10.2, 0, 0), Triple(0, 0, 2.6), Finish(.reed, Triple(0.8, 0.72, 0.6)), uneven: 0.4, uv: { ($0.x, $0.z) }, light: { _ in 0.4 }, cover: { _ in 0 })
    }

    /// Two rows of three plastered basins between low walls.
    mutating func vats(_ rise: Double) {
        let wall = Finish(.basalt, over: .plaster, Self.field), top = 0.84 + rise, t = 0.2
        func bar(_ x: Double, _ z: Double, _ w: Double, _ d: Double) {
            mass((x - w / 2, x + w / 2), (z - d / 2, z + d / 2), (-0.5, top), wall, cover: 0.7, uneven: 0.6)
            lid((x - w / 2, x + w / 2), (z - d / 2, z + d / 2), top, Finish(.dressed, over: .plaster, Self.pale))
        }
        for z in [-2.2, 0, 2.2] { bar(0, z, 7.4, t * 2) }
        for x in [-3.5, -1.17, 1.17, 3.5] { for z in [-1.1, 1.1] { bar(x, z, t * 2, 1.8) } }
        // Salt, brine and brine with fish in it.
        let fills = [(Triple(1.5, 1.5, 1.52), 0.12), (Triple(0.2, 0.24, 0.23), 0.22), (Triple(0.3, 0.3, 0.27), 0.18), (Triple(0.18, 0.22, 0.22), 0.26), (Triple(1.45, 1.42, 1.4), 0.2), (Triple(0.26, 0.29, 0.28), 0.16)]
        for (i, f) in fills.enumerated() {
            let x = Double(i % 3 - 1) * 2.33, z = i < 3 ? -1.1 : 1.1
            lid((x - 1, x + 1), (z - 0.92, z + 0.92), top - f.1, Finish(.plaster, f.0), sky: 0.8)
        }
    }

    /// A ring of stones on trodden ground, and the winnowed grain.
    mutating func threshing(_ rise: Double) {
        let n = 30
        for i in 0..<n {
            let a = 2 * Double.pi * Double(i) / Double(n)
            // Two ways in.
            if i % 15 < 2 { continue }
            let size = 0.62 + 0.3 * abs(swell(Triple(Double(i) * 2.3, 1, 0), 1)), x = cos(a) * 5, z = sin(a) * 5
            trunk(Triple(x - sin(a) * size / 2, 0.12 + rise * 0.5, z + cos(a) * size / 2), Triple(x + sin(a) * size / 2, 0.1 + rise * 0.5, z - cos(a) * size / 2), 0.26 + 0.07 * swell(Triple(Double(i) * 1.7, 5, 0), 1),
                  Finish(.basalt, Self.field), sides: isFine ? 7 : 5, taper: 0.86, sky: (0.8, 0.8))
        }
        let grain = Finish(.earth, Triple(2.3, 1.85, 1.05))
        round(-1.2, -1.4, [(1.35, -0.3), (1.3, 0.04 + rise * 0.6), (0.98, 0.3 + rise * 0.6), (0.5, 0.62 + rise * 0.6), (0.14, 0.82 + rise * 0.6), (0.01, 0.85 + rise * 0.6)], grain, sides: isFine ? 26 : 12, uneven: 0.05)
    }

    /// Rails on forked posts; the nets are laid over them by `Furnisher`.
    mutating func racks() {
        let wood = Finish(.wood, Self.beam)
        for z in [-1.7, 0.2, 2.1] {
            for x in [-2.4, 0, 2.4] {
                trunk(Triple(x, -0.4, z), Triple(x, 1.5, z), 0.055, wood, sides: isFine ? 7 : 4, sky: (0.6, 1))
                for s in [-1.0, 1] { trunk(Triple(x, 1.42, z), Triple(x, 1.66, z + s * 0.12), 0.034, wood, sides: isFine ? 6 : 4) }
            }
            trunk(Triple(-2.75, 1.52, z), Triple(2.75, 1.5, z), 0.045, wood, sides: isFine ? 7 : 4)
        }
    }

    /// Where a family sleeps while the fruit ripens: a round room of field stones with a roof of branches on top.
    mutating func watchtower(_ rise: Double) {
        let rock = Finish(.basalt, Self.field * 1.05), wood = Finish(.wood, Self.beam), top = 3.3 + rise
        round(0, 0, levels(1.98, -0.7, top, lean: 0.22), rock, sides: isFine ? 26 : 13, uneven: 0.03)
        round(0, 0, [(1.78, top - 0.02), (1.84, top + 0.18), (1.42, top + 0.2), (1.4, top - 0.05), (0.02, top - 0.05)], rock, sides: isFine ? 26 : 13, uneven: 0.03)
        stone(Block(x: 0, z: 1.86, w: 0.78, d: 0.3, bottom: rise, top: 1.6 + rise), Finish(.wood, Triple(0.06, 0.055, 0.05)), sky: (0.3, 0.3))
        stone(Block(x: 0, z: 1.92, w: 1.3, d: 0.36, bottom: 1.6 + rise, top: 1.86 + rise), Finish(.dressed, Self.pale * 0.6), sky: (0.8, 1), askew: 0.03, round: 0.04)
        for (x, z) in [(-1.05, -1.05), (1.05, -1.05), (1.05, 1.05), (-1.05, 1.05)] { trunk(Triple(x, top - 0.1, z), Triple(x * 1.04, top + 1.75, z * 1.04), 0.055, wood, sides: isFine ? 7 : 4) }
        for z in [-1.1, 1.1] { trunk(Triple(-1.5, top + 1.74, z), Triple(1.5, top + 1.78, z), 0.05, wood, sides: isFine ? 7 : 4) }
        let reed = Finish(.reed, Triple(1.1, 1, 0.82))
        mass((-1.55, 1.55), (-1.5, 1.5), (top + 1.78, top + 1.96), reed)
        lid((-1.55, 1.55), (-1.5, 1.5), top + 1.96, reed)
        sheet(Triple(-1.55, top + 1.78, -1.5), Triple(3.1, 0, 0), Triple(0, 0, 3), reed, uneven: 0.4, uv: { ($0.x, $0.z) }, light: { _ in 0.45 }, cover: { _ in 0 })
    }
}
