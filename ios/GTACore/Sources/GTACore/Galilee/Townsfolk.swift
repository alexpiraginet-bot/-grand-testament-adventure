// The people of the towns around the lake: the regional part of src/street-routines.ts. With the region open the merchants of
// all towns come first, so a number does not mean the same person as in the village alone.
import Foundation

public struct StreetRegion: Sendable {
    public struct Town: Sendable {
        public let center: Vec2
        public let streets: [[Vec2]]
    }
    /// Roads with travellers, without the market trails.
    public let roads: [GalileeRoad]
    public let towns: [Town]
}

extension RoutinePlanner {
    /// The markets of the village fill up too when the roads are open.
    func townsfolk(_ region: StreetRegion) {
        if let bakery = plan.market.first, bakery.kind == .bakery {
            visit(bakery)
            gathering(buildingPoint(bakery, 0, 4.12), groups: 4, arrivals: 11)
            for yard in yards { gathering(Vec2(yard.x, yard.z), groups: 2, arrivals: 6) }
        }
        for town in region.towns {
            for s in plan.market where s.kind != .seat && squared(s.at, town.center) < 11 * 11 { visit(s) }
            gathering(town.center, groups: 6, arrivals: 22)
            for street in town.streets { passersby(street) }
        }
    }

    /// Beside the counter. The merchant, the place of the buyer, the doors and the camera keep their room.
    private func visit(_ s: Station) {
        for side in [-1.0, 1] {
            for _ in 0..<7 {
                let across = side * (1.82 + r() * 0.76)
                let p = buildingPoint(s, across, 0.91 + r() * 1.47)
                if !free(p, 1.27) { continue }
                var end: Vec2?
                for _ in 0..<8 {
                    let aside = side * (1.14 + r() * 4.58)
                    let q = buildingPoint(s, aside, 4.9 + r() * 5.8)
                    if squared(p, q) > 9 && space.clear(p, q) { end = q; break }
                }
                guard let end else { continue }
                let occupation = s.kind == .bakery ? 3 : s.kind == .fruit ? 0 : Int(r() * 8)
                add(p, heading(from: p, to: s.at), Job(purpose: .shopper, watch: s.at, occupation: occupation, wait: 1.2 + r() * 6, route: [p, end]))
                break
            }
        }
    }

    private func gathering(_ center: Vec2, groups: Int, arrivals: Int) {
        let turn = r() * 2 * .pi
        for i in 0..<groups {
            let a = turn + Double(i) * 2.4
            for j in 0..<9 {
                let bearing = a + Double(j) * 0.24
                let p = step(center, 4.1 + r() * (j > 4 ? 8.1 : 5.5), bearing)
                let q = step(p, 1.29 + r() * 0.32, bearing + 1.29)
                if pair(p, q, bearing, stay: i % 3 == 1) { break }
            }
        }
        for i in 0..<arrivals {
            let angle = turn + Double(i) * 2.4
            for _ in 0..<9 {
                let a = angle + (r() - 0.5) * 1.86
                let p = step(center, 3.3 + r() * (i % 3 != 0 ? 10 : 15), a)
                if !free(p, 1.54) { continue }
                let far = 3.58 + r() * 7.6, sign = r() < 0.5 ? 1.0 : -1.0
                let q = step(p, far, a + sign * (1.13 + r() * 1.59))
                // The place of arrival stays open. People cross the edges of the square in both directions.
                if segmentDistance2(center, p, q) < 4 || !space.clear(p, q) { continue }
                let stall = plan.market.first { $0.merchant != nil && squared($0.at, p) < 16 && !space.blocked(p, $0.approach, vendor: true) }
                if let stall { add(p, heading(from: p, to: stall.at), Job(purpose: .shopper, watch: stall.at, wait: r() * 5.2, route: [p, q])) }
                else { add(p, heading(from: p, to: q), Job(purpose: .traveller, wait: 0, route: [p, q])) }
                break
            }
        }
    }

    /// Along the inhabited part of a lane. Its worn middle is left to the hero.
    private func passersby(_ points: [Vec2]) {
        for i in stride(from: r() < 0.5 ? 0 : 1, to: points.count - 1, by: 2) {
            let a = points[i], b = points[i + 1]
            if squared(a, b).squareRoot() < 6 { continue }
            let same = r() < 0.5
            let u = same ? a : b, v = same ? b : a, bearing = heading(from: u, to: v), offset = 0.92 + r() * 0.32
            let p = step(step(u, 1.5, bearing), offset, bearing + .pi / 2)
            let q = step(step(v, -1.5, bearing), offset, bearing + .pi / 2)
            if free(p, 1.72) && space.clear(p, q) {
                add(p, bearing, Job(purpose: .traveller, wait: r() < 0.2 ? r() * 3 : 0, route: [p, q]))
            }
        }
    }
}
