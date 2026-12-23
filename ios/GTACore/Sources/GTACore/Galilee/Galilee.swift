// The open region put together: roads, five towns, their houses and stalls. The order is that of src/village-houses.ts and
// src/main.ts; where the houses stand comes from ios/Dados/galileia.json, recorded from src/galilee-towns.ts.
import Foundation

public struct GalileeTown: Sendable {
    public let site: GalileeSite
    public let homes: [Dwelling]
    /// Lanes worn into the ground between the front doors.
    public let streets: [(width: Double, points: [Vec2])]
    public var center: Vec2 { site.square }
}

public final class Galilee {
    /// The ground of the village, now with the region around it.
    public let terrain: Terrain
    /// The roads between the towns: first those of the lake, then those that lead into the wider land.
    public let roads: [GalileeRoad]
    let roadsOfTheLake: Int
    /// The roads and the trails from the market, for walkers and the map.
    public let network: RoadNetwork
    public let towns: [GalileeTown]
    /// The stalls, wells and benches of the towns. Their ids continue those of the village.
    public let stations: [Station]
    public var homes: [Dwelling] { towns.flatMap(\.homes) }
    /// Metres above the lake beyond the surveyed square, for `GalileeLand`: 8 rings of 4 sides. Not used with the wider land.
    let hills: [[Int16]]
    /// Mountains, valleys and rivers of the wider land that have a name on the map.
    public let landNames: [MapName]

    private struct File: Decodable {
        struct Town: Decodable {
            struct Street: Decodable { let width: Double, points: [[Double]] }
            let id: String, lots: [[Double]], streets: [Street]
        }
        struct Stall: Decodable {
            let kind: Service, frame: Frame, y, bottom: Double, canopy: Bool, district: String
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                guard let kind = Service(rawValue: try c.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "kind") }
                self.kind = kind
                frame = Frame(x: try c.decode(Double.self), z: try c.decode(Double.self), rot: try c.decode(Double.self))
                (y, bottom, canopy) = (try c.decode(Double.self), try c.decode(Double.self), try c.decode(Int.self) == 1)
                district = try c.decode(String.self)
            }
        }
        let firstHome, firstStation: Int, towns: [Town], stations: [Stall], hills: [[Int16]]
    }
    /// ios/Dados/mundo.json, written by ios/tools/mundo/gerar-mundo.mjs.
    private struct Beyond: Decodable {
        struct Town: Decodable { let id: String, square: [Double], lots: [[Double]], streets: [File.Town.Street] }
        struct Mark: Decodable { let id, name: String, at: [Double] }
        let towns: [Town], trails: [GalileeRoad], marks: [Mark]
    }
    public enum Problem: Error { case places(String) }

    /// `field` is public/world/galilee-r17.bin, `roads` is src/data/galilee-roads-r17.json, `places` is ios/Dados/galileia.json.
    /// `terrain` is that of the village and stays extended. `relief` and `beyond` are ios/Dados/mundo.bin and mundo.json: with both the
    /// land goes on around the region, with six more towns.
    public init(_ terrain: Terrain, field: Data, roads: Data, places: Data, relief: Data? = nil, beyond: Data? = nil) throws {
        let region = try GalileeField(field, core: terrain)
        terrain.extend(region)
        var wide: Beyond?
        if let relief, let beyond {
            wide = try JSONDecoder().decode(Beyond.self, from: beyond)
            terrain.widen(try WiderField(relief, region: region))
        }
        self.terrain = terrain
        let around = try GalileeRoad.catalogue(roads)
        roadsOfTheLake = around.count
        self.roads = around + (wide?.trails ?? [])
        network = RoadNetwork(self.roads + GalileeRoad.access)
        let file = try JSONDecoder().decode(File.self, from: places)
        var id = file.firstHome
        func build(_ site: GalileeSite, _ lots: [[Double]], _ streets: [File.Town.Street]) throws -> GalileeTown {
            guard lots.allSatisfy({ $0.count == 7 }) else { throw Problem.places(site.id) }
            let homes = lots.map { v -> Dwelling in
                defer { id += 1 }
                return planDwelling(terrain, Building(x: v[0], z: v[1], w: v[2], d: v[3], h: v[4], rot: v[5], variant: Int(v[6])), id: id)
            }
            return GalileeTown(site: site, homes: homes, streets: streets.map { ($0.width, $0.points.map { Vec2($0[0], $0[1]) }) })
        }
        let near = try file.towns.map { town -> GalileeTown in
            guard let site = GalileeSite.all.first(where: { $0.id == town.id }) else { throw Problem.places(town.id) }
            return try build(site, town.lots, town.streets)
        }
        let far = try (wide?.towns ?? []).map { town -> GalileeTown in
            guard let site = GalileeSite.beyond.first(where: { $0.id == town.id }), town.square == [site.square.x, site.square.z] else { throw Problem.places(town.id) }
            return try build(site, town.lots, town.streets)
        }
        towns = near + far
        landNames = (wide?.marks ?? []).filter { $0.at.count == 2 }.map { MapName(text: $0.name, at: Vec2($0.at[0], $0.at[1]), kind: .land) }
        stations = file.stations.enumerated().map { Self.station(file.firstStation + $0, $1) }
        guard file.hills.count == 32, file.hills.allSatisfy({ $0.count == 321 }) else { throw Problem.places("hills") }
        hills = file.hills
    }

    private static func station(_ id: Int, _ s: File.Stall) -> Station {
        station(id, s.kind, s.frame, y: s.y, bottom: s.bottom, canopy: s.canopy, district: s.district)
    }
    /// The measures of `marketLayout`.
    static func station(_ id: Int, _ kind: Service, _ frame: Frame, y: Double, bottom low: Double, canopy: Bool, district: String) -> Station {
        let well = kind == .well, seat = kind == .seat
        func solid(_ x: Double, _ z: Double, _ hx: Double, _ hz: Double, _ bottom: Double, _ top: Double) -> Obstacle {
            let p = buildingPoint(frame, x, z)
            return Obstacle(x: p.x, z: p.z, hx: hx, hz: hz, rot: frame.rot, bottom: bottom, top: top)
        }
        let foot = low + 0.09
        var colliders = [solid(0, 0, well ? 0.832 : seat ? 0.858 : 1.107, well ? 0.832 : seat ? 0.24 : 0.464, low, y + (well ? 0.94 : seat ? 0.474 : 0.879))]
        if canopy { for i in [-1.236, 1.236] { for j in [-0.94, 0.94] { colliders.append(solid(i, j, 0.069, 0.069, foot, y + 2.44)) } } }
        if well { for i in [-0.823, 0.823] { colliders.append(solid(i, 0, 0.094, 0.094, foot, y + 2.29)) } }
        return Station(id: id, kind: kind, frame: frame, y: y, merchant: well || seat ? nil : buildingPoint(frame, 0, -0.951),
                       approach: buildingPoint(frame, 0, well ? 1.54 : seat ? 0.97 : 1.22), colliders: colliders, canopy: canopy, district: district)
    }

    /// Footprints of the houses of the towns, then of their steps.
    var footprints: [Obstacle] {
        homes.map { h -> Obstacle in
            let b = h.plan
            return Obstacle(x: b.x, z: b.z, hx: b.w / 2 + 0.04, hz: b.d / 2 + 0.04, rot: b.rot, bottom: b.y - b.foundation, top: b.y + b.h + 0.45)
        } + homes.map { h -> Obstacle in
            let reach = stepRun * Double(h.steps.count) + 0.62, p = buildingPoint(h.plan, h.gate.x, h.plan.d / 2 + reach / 2)
            return Obstacle(x: p.x, z: p.z, hx: stepWidth / 2, hz: reach / 2, rot: h.plan.rot)
        }
    }
}

extension StreetPlan {
    /// The same village with the towns and the travellers around it.
    public init(_ village: StreetPlan, in galilee: Galilee) {
        let stalls = galilee.stations.flatMap(\.colliders)
        terrain = galilee.terrain
        homes = village.homes + galilee.homes
        routes = village.routes
        market = village.market + galilee.stations
        firstOfFair = market.count
        obstacles = village.obstacles + galilee.footprints + stalls
        exterior = village.exterior + stalls
        (work, worktops, story, harbor, teaching) = (village.work, village.worktops, village.story, village.harbor, village.teaching)
        region = StreetRegion(roads: galilee.roads, towns: galilee.towns.map { StreetRegion.Town(center: $0.center, streets: $0.streets.map(\.points)) })
    }
}

extension StreetCrowd {
    /// The people of the village and of the towns, and the travellers on the roads between them. `plan` has a region.
    public convenience init(region plan: StreetPlan, wardrobes: [Wardrobe] = Wardrobe.all, activity: StreetActivity = .light) {
        self.init(plan, wardrobes, activity) { space, bodies, people in
            plan.region.map { GalileeCaravans($0.roads, space, bodies, wardrobes, &people) }
        }
    }
}
