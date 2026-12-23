// Stairs of stone against the side wall of a house, from the alley up to its terrace, as in the insulae dug up at Capernaum.
// They take the ground that everything else has left. Each step is low enough for the ordinary walk.
import Foundation

public struct Flight: Sendable {
    /// The house it belongs to, and its steps in the measures of that house, the lowest first. The last one is the landing.
    let home: Building, steps: [Block]
    static let width = 0.94, run = 0.27, landing = 0.86, rise = 0.236

    /// `side` is the wall, +1 for the local +X; `way` the direction of the climb along the local Z. Nil where it does not fit.
    init?(_ h: Dwelling, side: Double, way: Double, ground: (Vec2) -> Double) {
        guard let slab = h.roofs.first else { return nil }
        let b = h.plan, x = side * (b.w / 2 + 0.03 + Self.width / 2), end = slab.z + slab.d / 2 - 0.42
        func floor(_ z: Double, _ aside: Double = 0) -> Double { ground(buildingPoint(b, x + aside, z)) - b.y }
        // The foot moves with the number of steps, and the ground with the foot.
        var count = 12, foot = 0.0, low = 0.0
        for _ in 0..<4 {
            foot = end - way * (Self.landing / 2 + Double(count - 2) * Self.run)
            // Where his feet are when they reach for the first step.
            low = [-0.3, 0, 0.3].map { min(floor(foot - way * 0.12, $0), floor(foot - way * 0.42, $0)) }.min()!
            count = Int(((slab.top - low) / Self.rise).rounded(.up))
        }
        guard count >= 9, count <= 17 else { return nil }
        let step = (slab.top - low) / Double(count)
        var steps: [Block] = []
        for k in 1..<count {
            let isLast = k == count - 1, deep = isLast ? Self.landing : Self.run, z = isLast ? end : foot + way * (Double(k) - 0.5) * Self.run, under = floor(z)
            // Where the ground climbs too, it may cover the first steps, never more.
            guard under < low + step * Double(k) - (k > 2 ? 0.1 : -0.12) else { return nil }
            steps.append(Block(x: x, z: z, w: Self.width, d: deep, bottom: min(under, low) - 0.2, top: low + step * Double(k)))
        }
        (home, self.steps) = (b, steps)
    }

    /// The ground it stands on, with the place in front of its first step.
    var plot: Footprint {
        let a = steps[0].z, b = steps[steps.count - 1].z, way = b > a ? 1.0 : -1, from = a - way * 0.95, to = b + way * Self.landing / 2
        let p = buildingPoint(home, steps[0].x, (from + to) / 2)
        return Footprint(x: p.x, z: p.z, hx: Self.width / 2, hz: abs(to - from) / 2, rot: home.rot)
    }
}

extension Furnisher {
    /// One house in `every` gets its stairs, if there is room at one of its sides.
    mutating func flights(_ homes: [Dwelling], every: Int) {
        for h in homes where h.id % every == 0 && !RoofLadder.serves(h) {
            let first = h.id / every % 2 == 0 ? 1.0 : -1
            search: for side in [first, -first] {
                for way in [-1.0, 1] {
                    guard let f = Flight(h, side: side, way: way, ground: { renderedGroundHeight(terrain, $0.x, $0.z) }), plot.isFree(f.plot, -0.02) else { continue }
                    plot.take(f.plot)
                    dressing.climb(f)
                    break search
                }
            }
        }
    }
}

extension Dressing {
    /// The same houses, those with stairs carrying them.
    public func dwellings(_ homes: [Dwelling]) -> [Dwelling] {
        struct Place: Hashable { let x, z: Double }
        let known = Dictionary(flights.map { (Place(x: $0.home.x, z: $0.home.z), $0.steps) }, uniquingKeysWith: { a, _ in a })
        return homes.map { h in
            var h = h
            h.stair = known[Place(x: h.plan.x, z: h.plan.z)] ?? []
            return h
        }
    }
}
