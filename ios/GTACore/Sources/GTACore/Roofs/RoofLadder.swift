// The wooden ladders to the terraces of Cafarnaum: port of src/roof-access.ts and of the core list of src/roof-sites.ts.
// Their wood, their colliders and the raised curbs of these terraces come with the baked scenery.
import Foundation

/// One ladder against the side wall of a house, measured on the real ground under it.
public struct RoofLadder: Equatable, Sendable {
    /// The place in the list of sites, and the house that it serves.
    public let id, home: Int
    /// The middle between the two wooden feet.
    public let foot: Point3
    /// Level direction of the climb, towards the wall. The right hand of who climbs is on the side of (−dz, dx).
    public let dx, dz: Double
    /// Level distance from the feet to the last rung, the height of one step, and how many there are.
    public let run, step: Double
    public let count: Int
    /// Where he stands in the street before the first step, and on the terrace after the last one.
    public let start, end: Point3

    /// Half the distance between the uprights, the radius of a rung and how far the uprights go above the last one.
    public static let halfWidth = 0.385, rungRadius = 0.033, handPost = 0.96
    /// Height of the curb of stones above the floor of the terrace.
    public static let parapet = 0.238
    static let lean = 0.28, buried = 0.09, wallGap = 0.14, startBack = 0.47, endForward = 0.83

    /// The heading of who climbs.
    public var heading: Double { atan2(dx, -dz) }

    /// `along` grows towards the wall, `right` towards the right hand of who climbs.
    func point(_ along: Double, y: Double, right: Double = 0) -> Point3 {
        Point3(x: foot.x + along * dx - right * dz, y: y, z: foot.z + along * dz + right * dx)
    }

    /// Height of the middle of a rung, from 1 to `count`. The sole rests one radius above it.
    func height(_ rung: Int) -> Double { foot.y + step * Double(rung) }

    /// The house and the side of its wall, +1 for its local +X. The order is the lasting id.
    private static let sites: [(home: Int, side: Double)] = [
        (46, 1), (7, -1), (11, 1), (136, -1), (97, 1), (236, 1), (337, 1), (338, -1), (64, -1), (33, 1), (73, -1), (396, 1), (397, -1), (40, -1), (433, -1),
    ]

    /// Whether a house of the village has one of these ladders.
    static func serves(_ h: Dwelling) -> Bool { sites.contains { $0.home == h.id } }

    /// The ground in front of the walls where a ladder may lean, for those who put things in the streets before the ladders stand.
    static func yards(_ homes: [Dwelling]) -> [Segment] {
        let byID = Dictionary(homes.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return sites.compactMap { site in
            guard let h = byID[site.home], let slab = h.roofs.first else { return nil }
            func at(_ d: Double) -> Vec2 { buildingPoint(h.plan, site.side * (h.plan.w / 2 + d), slab.z) }
            let wall = at(0.3), out = at(2.6)
            return Segment(ax: wall.x, az: wall.z, bx: out.x, bz: out.z, r: 0.6)
        }
    }

    /// All the ladders that fit this town.
    public static func all(in physics: VillagePhysics) -> [RoofLadder] {
        let homes = Dictionary(physics.homes.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        return sites.enumerated().compactMap { id, site in homes[site.home].flatMap { RoofLadder(id, $0, side: site.side, physics) } }
    }

    private init?(_ id: Int, _ h: Dwelling, side: Double, _ physics: VillagePhysics) {
        guard let slab = h.roofs.first else { return nil }
        let b = h.plan, roof = b.y + slab.top, dx = -side * cos(b.rot), dz = side * sin(b.rot)
        func at(_ d: Double) -> Vec2 { buildingPoint(b, side * (b.w / 2 + Self.wallGap - d), slab.z) }
        func ground(_ p: Vec2) -> Double { physics.ground(p.x, p.z) }
        // The ground under the feet changes with the advance: the fixed point keeps the slope and seats the wood.
        let cap = roof + Self.parapet - Self.rungRadius
        var run = 1.0
        for _ in 0..<9 { run = Self.lean * (cap - ground(at(-run))) }
        let base = at(-run), y = ground(base), start = at(-run - Self.startBack), startY = ground(start), end = at(Self.endForward)
        let count = ((cap - y) / 0.297).rounded(), step = (cap - y) / count
        guard y > 0.1, count >= 11, count <= 15, step > 0.285, step < 0.31, abs(startY - y) < 0.06 else { return nil }
        for s in [Self.halfWidth, -Self.halfWidth] where abs(ground(Vec2(base.x + s * dz, base.z - s * dx)) - y) >= Self.buried - 0.04 { return nil }
        guard physics.home(at: start) == nil, !physics.blocked(start.x, start.z, radius: 0.40), physics.home(at: end)?.id == h.id,
              abs(physics.supportAt(end.x, end.z, feetY: roof, grounded: true) - roof) <= 0.001 else { return nil }
        self.id = id; home = h.id; foot = Point3(base, y: y); self.dx = dx; self.dz = dz
        self.run = run; self.step = step; self.count = Int(count)
        self.start = Point3(start, y: startY); self.end = Point3(end, y: roof)
    }
}

extension VillagePhysics {
    /// He is so high over the street that its doors, its people and its cameras are not for him. Never over the lake.
    public func isAboveStreet(_ p: Vec2, _ feetY: Double) -> Bool {
        guard feetY > 0 else { return false }
        let street = heightAt(p.x, p.z)
        return street >= 0 && feetY > street + bodyHeight
    }
}
