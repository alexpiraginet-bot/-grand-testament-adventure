// What the inhabitants are planned around. Assembled as in src/village-houses.ts and src/main.ts.
import Foundation

/// The same input gives the same inhabitants, in the same order.
public struct StreetPlan {
    public struct Pier: Decodable, Sendable {
        public let x, z, length, half, base, top: Double
        /// The deck climbs from the bank over the first 4.5 m.
        func height(_ d: Double) -> Double { base + min(1, max(0, d / 4.5)) * (top - base) }
    }
    public struct Harbor {
        public let piers: [Pier]
        public let barriers: [Obstacle]
        public let lamps: [Vec2]
        public func deckHeight(_ x: Double, _ z: Double) -> Double? {
            for p in piers where z >= p.z && z <= p.z + p.length && abs(x - p.x) <= p.half + 1e-7 { return p.height(z - p.z) }
            return nil
        }
    }

    public let terrain: Terrain
    public let homes: [Dwelling]
    public let routes: [Segment]
    public let market: [Station]
    /// Footprints of everything that stands in the street.
    public let obstacles: [Obstacle]
    /// Walls and jars of the courtyards plus the tables and posts of the stalls. The hero collides with them too: pass
    /// them as `extras` to `VillagePhysics` once they are drawn.
    public let exterior: [Obstacle]
    /// Standing points of the workshop tables, and the ways kept clear for the story.
    public let work: [Vec2]
    public let worktops: [Worktop]
    public let story: [Segment]
    public let harbor: Harbor?
    /// Where Mark 1:21 is staged and the way to it.
    public let teaching: TeachingPlace?
    /// The roads and the towns around the lake. Nil in the village alone.
    public let region: StreetRegion?
    /// Streets full of people, and where their stalls begin in `market`. Not in the web version.
    var fairs: [Fairway] = []
    var firstOfFair: Int
    /// Work away from the counters, and what people walk on besides the ground.
    var labours: [Labour] = [], floors: [Obstacle] = []

    /// Houses and stalls only.
    public init(terrain: Terrain, homes: [Dwelling], routes: [Segment]) {
        self.init(terrain: terrain, homes: homes, routes: routes, street: nil)
    }

    /// The complete street of the web version. `json` is ios/Dados/ruas.json, recorded from the original modules.
    public init(json: Data, terrain: Terrain, homes: [Dwelling], routes: [Segment]) throws {
        self.init(terrain: terrain, homes: homes, routes: routes, street: try JSONDecoder().decode(Recorded.self, from: json))
    }

    private init(terrain: Terrain, homes: [Dwelling], routes: [Segment], street: Recorded?) {
        let houses = homes.map { h -> Obstacle in
            let b = h.plan
            return Obstacle(x: b.x, z: b.z, hx: b.w / 2 + 0.04, hz: b.d / 2 + 0.04, rot: b.rot, bottom: b.y - b.foundation, top: b.y + b.h + 0.45)
        }
        let thresholds = homes.map { h -> Obstacle in
            let b = h.plan, d = stepRun * Double(h.steps.count) + 0.52
            let p = buildingPoint(b, h.gate.x, b.d / 2 + d / 2)
            return Obstacle(x: p.x, z: p.z, hx: stepWidth / 2, hz: d / 2, rot: b.rot)
        }
        let details = street?.details.map(\.solid) ?? []
        let market = marketLayout(terrain, homes: homes, routes: routes, solids: houses + thresholds + details)
        self.terrain = terrain
        self.homes = homes
        self.routes = routes
        self.market = market
        firstOfFair = market.count
        exterior = details + market.flatMap(\.colliders)
        var all = houses + thresholds + exterior
        if let street {
            all += street.work.map(\.box.solid)
            all += (street.ladders + street.trunks + street.harbor.obstacles).map(\.solid)
        }
        obstacles = all
        work = street?.work.map { Vec2($0.approach[0], $0.approach[1]) } ?? []
        worktops = street?.work.enumerated().map { Worktop(id: $0.offset, box: $0.element.box.solid, approach: Vec2($0.element.approach[0], $0.element.approach[1])) } ?? []
        story = street?.story.map { Segment(ax: $0[0], az: $0[1], bx: $0[2], bz: $0[3], r: $0[4]) } ?? []
        teaching = street?.teaching.flatMap { $0.isWhole ? $0 : nil }
        region = nil
        harbor = street.map { s in
            // The decks come first; what is left stands on them or beside them.
            Harbor(piers: s.harbor.piers, barriers: s.harbor.obstacles.dropFirst(s.harbor.piers.count).map(\.solid),
                   lamps: s.harbor.lamps.map { Vec2($0[0], $0[1]) })
        }
    }

    private struct Recorded: Decodable {
        struct Box: Decodable {
            let solid: Obstacle
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                func n() throws -> Double { try c.decode(Double.self) }
                solid = Obstacle(x: try n(), z: try n(), hx: try n(), hz: try n(), rot: try n(), bottom: try n(), top: try n())
            }
        }
        struct Table: Decodable { let box: Box; let approach: [Double] }
        struct Port: Decodable { let piers: [Pier]; let obstacles: [Box]; let lamps: [[Double]] }
        let details, ladders, trunks: [Box]
        let work: [Table]
        let story: [[Double]]
        let harbor: Port
        let teaching: TeachingPlace?
    }
}
