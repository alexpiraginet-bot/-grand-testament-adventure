// The working boat of the lake, built on the shape of Hull.swift after the boat of Ginosar: planks joined edge to edge and patched
// with whatever wood there was, pitch up to the water, oak frames, a straight stem with its cutwater and a stern that curves in.
// Mast, yard and sail come from the scenery. Units are those of a hull of scale 1, with +x at the bow.
import Foundation

public enum Shipwright {
    public enum Kind: Int, CaseIterable, Sendable { case working, skiff }

    /// `isFine` for a boat that can be boarded, without for those out on the lake.
    public static func build(_ kind: Kind, isFine: Bool) -> HouseMesh {
        var m = Mason(fine: isFine)
        m.planks()
        m.stems()
        m.inside(kind)
        if isFine {
            m.frames()
            m.gear(kind)
        }
        return m.packed()
    }
    /// One hull on the lake or on the sand, in the light of its own wood.
    public struct Placed: Sendable {
        public let kind: Kind, isFine: Bool, instance: SceneryInstance, center: Float3
        public static let radius: Float = 4.9
    }
    /// Multiplied by the colours of the wood: no two boats have weathered alike.
    private static let woods: [UInt32] = [0xffffff, 0xf2e6d8, 0xe2dcd4, 0xffe9cf, 0xd9cdbf, 0xf7dcc4, 0xe9e4da]

    /// A boat that was pulled up on the sand and stays there.
    public struct Beached: Sendable { let kind: Kind, instance: SceneryInstance }

    /// Every hull in sight. `landed` are the boats of the four, which are not of the fleet, and `cargo` has the ones of the other landings.
    public static func inSight(_ b: BoatPicture, landed: [BoatPose], cargo: [(boat: CargoBoat, pose: BoatPose)], beached: [Beached], hero: Vec2, detail: Double) -> [Placed] {
        func placed(_ p: BoatPose, _ scale: Double, _ kind: Kind, _ wood: Int, within: Double, fine: Double) -> Placed? {
            let away = hypot(p.x - hero.x, p.z - hero.z), s = Float(scale)
            if away > within { return nil }
            return Placed(kind: kind, isFine: away < fine, instance: SceneryInstance(at: p.at, p.rotation, scale: Float3(s, s, s), tone: woods[wood % woods.count]), center: Float3(Float(p.x), Float(p.y) + 0.7, Float(p.z)))
        }
        let own = b.poses.enumerated().compactMap { i, p in placed(p, Fleet.plans[i].scale, i == Fleet.skiff ? .skiff : .working, i, within: 286 * max(1, detail), fine: 40 * detail) }
        let family = landed.enumerated().compactMap { i, p in placed(p, ZebedeeBoat.scale, .working, 3 + i, within: 286 * max(1, detail), fine: 40 * detail) }
        let dry = beached.compactMap { b -> Placed? in
            let away = hypot(Double(b.instance.x) - hero.x, Double(b.instance.z) - hero.z)
            if away > 300 * detail { return nil }
            return Placed(kind: b.kind, isFine: away < 40 * detail, instance: b.instance, center: Float3(b.instance.x, b.instance.y + 0.7, b.instance.z))
        }
        return own + dry + family + cargo.compactMap { placed($0.pose, $0.boat.plan.scale, .working, $0.boat.id, within: 318 * detail, fine: 40 * detail) }
    }

    static func breadth(_ x: Double) -> Double { Fleet.beam * 0.5 * pow(max(0, 1 - pow(x / (Fleet.length / 2), 2)), 0.66) }
    static func at(_ t: Double, _ u: Double, _ side: Double, inset: Double = 0) -> Triple {
        let p = Fleet.hull(t, u, side)
        return Triple(p.x - inset * t * t * t, p.y, side * max(0, abs(p.z) - inset))
    }
}

private extension Mason {
    static let old = Triple(1.12, 1.17, 1.2), pale = Triple(1.42, 1.44, 1.42), oak = Triple(0.95, 0.95, 0.93)

    mutating func planks() {
        let columns = isFine ? 44 : 14, turns = isFine ? 11 : 4
        func ways(_ side: Double, inset: Double, from: Double) -> (rows: [[Triple]], girth: [[Double]]) {
            let rows = (0...turns).map { j -> [Triple] in
                let u = from + (1 - from) * Double(j) / Double(turns)
                return (0...columns).map { Shipwright.at(Double($0) / Double(columns) * 2 - 1, u, side, inset: inset) }
            }
            var girth = [[Double](repeating: 0, count: columns + 1)]
            for j in 1...turns { girth.append((0...columns).map { i in let d = rows[j][i] - rows[j - 1][i]; return girth[j - 1][i] + d.dot(d).squareRoot() }) }
            return (rows, girth)
        }
        for side in [-1.0, 1] {
            let out = ways(side, inset: 0, from: 0), lining = ways(side, inset: 0.045, from: 0.4)
            func laid(_ w: (rows: [[Triple]], girth: [[Double]]), turned: Bool, _ look: @escaping (Triple) -> (tint: Triple, sky: Double)) {
                let rows = turned ? w.rows.map { Array($0.reversed()) } : w.rows
                weave(rows, Finish(.hull), uv: { j, i in (rows[j][i].x + side * 0.7, w.girth[j][turned ? columns - i : i] + (turned == (side > 0) ? 0.9 : 0)) }, look: { j, i in look(rows[j][i]) })
            }
            laid(out, turned: side < 0) { [self] p in
                // Pitch under the water and in long runs above it, a sun-bleached strake along the rail.
                let line = 0.36 + 0.11 * swell(Triple(p.x * 1.3, side * 4, 0), 1), dark = 1 - smoothstep(p.y, line - 0.04, line + 0.07)
                let tone = Self.old * (0.92 + 0.16 * swell(Triple(p.x * 2.2, p.y * 7, side), 1)) + Triple(0.2, 0.16, 0.1) * smoothstep(p.y, 0.55, 0.8)
                return (tone + (Triple(0.3, 0.3, 0.31) - tone) * dark, 0.62 + 0.38 * smoothstep(p.y, -0.1, 0.5))
            }
            laid(lining, turned: side > 0) { p in (Self.old * 0.86, 0.34 + 0.6 * smoothstep(p.y, 0.15, 0.85)) }
            // Rail and rubbing strake.
            let line = (0...(isFine ? 30 : 10)).map { Double($0) / (isFine ? 15 : 5) - 1 }, across = Triple(0, 0, 1)
            beam(line.map { Shipwright.at($0 * 0.995, 1, side, inset: 0.018) + Triple(0, 0.018, 0) }, side: across, wide: 0.1, thick: 0.05, Finish(.hull, Self.pale))
            beam(line.map { Shipwright.at($0 * 0.985, 0.83, side, inset: -0.014) }, side: across, wide: 0.045, thick: 0.06, Finish(.hull, Self.oak))
        }
        let keel = (0...(isFine ? 16 : 6)).map { i -> Triple in Shipwright.at((Double(i) / (isFine ? 8 : 3) - 1) * 0.94, 0, 1) }
        beam(keel.map { Triple($0.x, $0.y - 0.02, 0) }, side: Triple(0, 0, 1), wide: 0.62, thick: 0.05, Finish(.hull, Self.oak * 0.35), size: { t in (max(0.12, 1 - pow(abs(t * 2 - 1), 3)), 1) })
    }

    mutating func stems() {
        /// Through every point, bent softly.
        func curve(_ p: [(Double, Double)]) -> [Triple] {
            let points = p.map { Triple($0.0, $0.1, 0) }
            guard isFine else { return points }
            var way = [points[0]]
            for i in 0..<points.count - 1 {
                let a = points[max(0, i - 1)], b = points[i], c = points[i + 1], d = points[min(points.count - 1, i + 2)]
                let first = c - a, second = a * 2 - b * 5 + c * 4 - d, third = b * 3 - a - c * 3 + d
                for k in 1...4 {
                    let t = Double(k) / 4
                    way.append(b + (first * t + second * (t * t) + third * (t * t * t)) * 0.5)
                }
            }
            return way
        }
        let z = Triple(0, 0, 1), post = Finish(.wood, Self.oak * 1.05)
        beam(curve([(2.9, -0.21), (3.36, -0.11), (3.71, 0.04), (3.92, 0.34), (4.08, 0.7), (4.19, 1.1), (4.27, 1.36)]), side: z, wide: 0.12, thick: 0.19, post, sky: (0.5, 1))
        // The cutwater stands before the stem at the waterline.
        beam(curve([(3.3, -0.17), (3.72, -0.06), (3.96, 0.14), (4.08, 0.5)]), side: z, wide: 0.075, thick: 0.22, Finish(.wood, Self.oak * 0.5), size: { t in (1, 0.5 + 0.7 * sin(.pi * min(1, t * 1.1))) })
        beam(curve([(-2.9, -0.3), (-3.36, -0.24), (-3.71, -0.1), (-3.95, 0.26), (-4.16, 0.86), (-4.34, 1.45), (-4.37, 1.92), (-4.24, 2.26), (-4.08, 2.4)]), side: z, wide: 0.13, thick: 0.2, post, sky: (0.5, 1),
             size: { t in (1 - 0.45 * t, 1 - 0.42 * t * t) })
        // The last strakes climb along the stern post, and short ones close the bow.
        for side in [-1.0, 1] {
            let strakes: [Double] = isFine ? [1.0, 0.93, 0.86] : [0.95]
            for k in strakes.indices {
                let u = strakes[k]
                let a = Shipwright.at(-0.8, u, side), b = Shipwright.at(-0.93, u, side), rise = 1.5 - Double(k) * 0.14, wide = isFine ? 0.13 : 0.3
                beam([a, b + Triple(0, 0.06, 0), Triple(-4.16 - 0.02 * Double(2 - k), (b.y + rise) / 2 + 0.02, side * 0.12), Triple(-4.27, rise, side * 0.05)], side: Triple(0, 1, 0), wide: wide, thick: 0.035,
                     Finish(.hull, Self.old * (1.12 - 0.1 * Double(k))))
            }
        }
    }

    mutating func inside(_ kind: Shipwright.Kind) {
        // The boards of the floor, over the highest swell.
        let cuts = isFine ? 26 : 8
        let rows = [-1.0, -0.33, 0.33, 1].map { k in (0...cuts).map { i -> Triple in
            let t = (Double(i) / Double(cuts) * 2 - 1) * 0.97, p = Shipwright.at(t, 0.46, 1)
            return Triple(p.x, p.y, -k * p.z * 1.01)
        } }
        weave(rows, Finish(.hull), uv: { j, i in (rows[j][i].x, rows[j][i].z + 3.3) }, look: { j, i in (Self.old * 0.8, 0.36 + 0.2 * (1 - abs(rows[j][i].x) / 4.15)) })
        for side in [-1.0, 1] { for j in 0..<2 {
            let z = side * (Double(j) + 0.5) * 0.29
            beam([Triple(-2.73, 0.148, z), Triple(-0.9 - 0.4 * Double(j), 0.148, z), Triple(2.49, 0.148, z)], side: Triple(0, 0, 1), wide: 0.281, thick: 0.058, Finish(.hull, Self.pale * (0.84 + 0.05 * Double(j))), sky: (0.7, 0.8))
        } }
        // Decks at both ends, of boards from side to side.
        for side in [-1.0, 1] {
            let n = isFine ? 7 : 2, spots = (0...n).map { side * (2.62 + Double($0) / Double(n) * 1.3) }
            let deck = (side > 0 ? spots : spots.reversed()).map { x -> [Triple] in
                let w = Shipwright.breadth(x) * 0.96, y = 0.64 + 0.05 * (abs(x) - 2.62)
                return [Triple(x, y, -w), Triple(x, y + 0.012, 0), Triple(x, y, w)]
            }
            weave(deck, Finish(.hull), uv: { j, i in (deck[j][i].z + 1.4, deck[j][i].x) }, look: { _, _ in (Self.pale * 0.9, 0.95) })
            let w = Shipwright.breadth(2.62) * 0.97
            beam([Triple(side * 2.6, 0.6, -w), Triple(side * 2.6, 0.6, w)], side: Triple(1, 0, 0), wide: 0.09, thick: 0.13, Finish(.wood, Self.oak), sky: (0.8, 0.8))
        }
        for x in kind == .skiff ? [-2.1, -1.1, 1.92] : [-2.1, -1.1, 0.38, 1.92] {
            let w = Shipwright.breadth(x) * 0.965
            beam([Triple(x, 0.432, -w), Triple(x, 0.432, w)], side: Triple(1, 0, 0), wide: 0.27, thick: 0.08, Finish(.wood, Self.pale * 0.92), sky: (0.85, 0.85))
        }
    }

    /// Ribs that stand in the hull every forty centimetres, and the pegs of the ropes.
    mutating func frames() {
        for i in 0..<17 {
            let t = Double(i - 8) * 0.106
            for side in [-1.0, 1] {
                beam([0.44, 0.58, 0.76, 0.985].map { Shipwright.at(t, $0, side, inset: 0.07) }, side: Triple(1, 0, 0), wide: 0.085, thick: 0.06, Finish(.wood, Self.oak * (0.95 + 0.1 * swell(Triple(t * 40, side, 0), 1))), sky: (0.4, 0.95))
            }
        }
        for side in [-1.0, 1] { for t in [-0.366, 0, 0.366] {
            let a = Shipwright.at(t, 1, side)
            trunk(a - Triple(0, 0.05, 0), a + Triple(0, 0.17, 0), 0.032, Finish(.wood, Self.pale), sides: 6)
        } }
    }

    mutating func oar(_ a: Triple, _ b: Triple, _ radius: Double, blade: Double, side: Triple, _ f: Finish) {
        let way = b - a, long = way.dot(way).squareRoot(), leaf = way * (blade / long)
        trunk(a, b - leaf * 0.8, radius, f, sides: 7, taper: 0.8)
        beam([b - leaf, b - leaf * 0.7, b - leaf * 0.3, b], side: side, wide: radius * 5, thick: radius * 0.75, f, size: { t in (0.36 + 0.64 * sin(.pi * (0.1 + 0.72 * t)), 1 - 0.4 * t) })
    }

    mutating func coil(_ center: Triple, _ radius: Double, turns: Int) {
        for k in 0..<turns {
            let r = radius * (1 - 0.13 * Double(k % 3)), y = center.y + 0.02 + 0.028 * Double(k / 3) + 0.012 * Double(k % 3), n = 12
            let ring = (0...n).map { i -> Triple in let q = Double(i) / Double(n) * 2 * .pi; return Triple(center.x + r * cos(q), y, center.z - r * sin(q)) }
            beam(ring, side: Triple(0, 1, 0), wide: 0.03, thick: 0.03, Finish(.wool, Triple(0.72, 0.6, 0.42)), sky: (0.8, 0.8))
        }
    }

    mutating func gear(_ kind: Shipwright.Kind) {
        coil(Triple(-3.29, 0.67, 0.1), 0.15, turns: 6)
        coil(Triple(3.02, 0.665, 0.17), 0.12, turns: 5)
        if kind == .working {
            for side in [-1.0, 1] { for j in 0..<2 {
                let k = Double(j)
                oar(Triple(-2.5 + k * 0.22, 0.52, side * (0.42 + k * 0.1)), Triple(1.72 + k * 0.22, 0.545, side * (0.43 + k * 0.12)), 0.03, blade: 0.8, side: Triple(0, 0.25, 1), Finish(.wood, Self.pale))
            } }
            // The quarter rudder, lashed over the rail.
            oar(Triple(-1.68, 1.12, 0.66), Triple(-4.36, -0.26, 1.06), 0.05, blade: 1.05, side: Triple(0.35, 1, 0), Finish(.wood, Self.pale * 0.9))
            return
        }
        // The raised grating of the rower, and the forks where the oars turn.
        for side in [-1.0, 1] {
            for j in 0..<4 {
                let z = (Double(j) + 0.5) * 0.192 * side
                beam([Triple(-0.116, 0.403, z), Triple(1.064, 0.403, z)], side: Triple(0, 0, 1), wide: 0.182, thick: 0.07, Finish(.hull, Self.pale * (0.86 + 0.06 * Double(j % 2))), sky: (0.9, 0.9))
            }
            beam([Triple(-0.04, 0.272, 0.552 * side), Triple(0.99, 0.272, 0.552 * side)], side: Triple(0, 0, 1), wide: 0.102, thick: 0.2, Finish(.wood, Self.oak), sky: (0.5, 0.5))
            for x in [0.023, 0.925] { beam([Triple(x, 0.334, 0), Triple(x, 0.334, 0.88 * side)], side: Triple(1, 0, 0), wide: 0.118, thick: 0.075, Finish(.wood, Self.oak), sky: (0.5, 0.6)) }
            let post = Finish(.wood, Self.pale * 0.95), z = 0.97 * side
            trunk(Triple(0.97, 0.33, 0.937 * side), Triple(0.97, 1.26, z), 0.062, post, sides: 8)
            for end in [-1.0, 1] {
                trunk(Triple(0.97 + 0.371 * end, 0.706, 1.049 * side), Triple(0.97, 0.974, z), 0.042, post, sides: 6)
                trunk(Triple(0.97, 1.216, z), Triple(0.97 + end * 0.111, 1.445, z), 0.043, post, sides: 6)
            }
            coil(Triple(0.97, 1.2, z), 0.075, turns: 6)
        }
    }
}
