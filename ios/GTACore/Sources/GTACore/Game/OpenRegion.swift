// The region around the lake while it is played: the yards at the four piers, the woods along the roads, the boats that lie there
// and the errands between the towns.
import Foundation

/// The files of the region, as the app bundles them.
public struct RegionFiles: Sendable {
    public let field, roads, places: Data
    /// The land around the region: mundo.bin and mundo.json. Without both the world ends where the survey does.
    public let relief, beyond: Data?
    /// `field` is galilee-r17.bin, `roads` galilee-roads-r17.json and `places` galileia.json.
    public init(field: Data, roads: Data, places: Data, relief: Data? = nil, beyond: Data? = nil) {
        (self.field, self.roads, self.places, self.relief, self.beyond) = (field, roads, places, relief, beyond)
    }
}

public final class OpenRegion {
    public let galilee: Galilee
    /// Nil without the people of the streets.
    public let yards: LakeQuays?
    public let cargo: [CargoBoat]
    public let grove: GalileeGrove
    public let journey: GalileeJourney?
    /// Full distances for trees and people, for the fastest phones.
    public let isDetailed: Bool
    /// The counter where the errand has asked for him last.
    var lastStop: MapPin?

    init(_ world: Cafarnaum, _ galilee: Galilee, market: MarketPlay?, catalog: PersonCatalog?, isDetailed: Bool) {
        let physics = world.physics, roots = world.solids?.roots ?? []
        self.galilee = galilee
        self.isDetailed = isDetailed
        yards = catalog.map { LakeQuays(galilee, world.ports, catalog: $0) { physics.blocked($0, $1) } }
        cargo = world.ports.map(CargoBoat.init)
        let walls = galilee.footprints + galilee.stations.flatMap(\.colliders)
        let village = (world.solids?.village ?? []).map(Obstacle.init(baked:)) + world.homes.map { h -> Obstacle in
            let b = h.plan
            return Obstacle(x: b.x, z: b.z, hx: b.w / 2 + 0.04, hz: b.d / 2 + 0.04, rot: b.rot, bottom: b.y - b.foundation, top: b.y + b.h + 0.45)
        }
        grove = GalileeGrove(galilee, obstacles: walls + village, mobile: !isDetailed, fields: isDetailed) { x, z, r in
            roots.contains { squared(Vec2($0[0], $0[1]), Vec2(x, z)) < ($0[2] + r) * ($0[2] + r) }
        }
        journey = market.map(GalileeJourney.init)
    }

    /// What holds him in the region, besides the solids of the physics: the ropes of the piers are bodies (PierDock.swift), here are their raised plank and what lies below.
    func holds(_ x: Double, _ z: Double, from p: Vec2, feet y: Double, _ ports: [RegionalPort], _ ride: BoatRide?) -> Bool {
        if let port = ports.first(where: { $0.isNear(x, z) }), port.shelters(x, z, from: p, feet: y) || ride?.landed != port && port.plankHolds(x, z, from: p, feet: y) { return true }
        return yards?.blocked(x, z) == true || grove.field.blocked(x, z, 0.26)
    }
    /// The same for everybody else: ropes of a pier, goods and people of its yard, and trunks along the roads.
    func blocked(_ x: Double, _ z: Double, _ ride: BoatRide?) -> Bool {
        ride?.blocked(x, z) == true || yards?.blocked(x, z) == true || grove.field.blocked(x, z, 0.26)
    }
}

extension GameSimulation {
    /// The errand that he is on, only while he explores freely.
    public var errand: JourneyView? {
        guard isVisiting, let view = region?.journey?.view, view.isActive else { return nil }
        return view
    }
    /// What the page of the journey offers, also before it begins.
    public var errands: JourneyView? { isVisiting ? region?.journey?.view : nil }

    /// Begins or goes on with the round of errands and marks its next counter.
    @discardableResult
    public func startErrands() -> Bool {
        guard isVisiting, let journey = region?.journey, let stop = journey.start() else { return false }
        region?.lastStop = stop
        pin = stop
        keepPlace()
        return true
    }

    @discardableResult
    public func pauseErrands() -> Bool {
        guard let view = errand, region?.journey?.pause() == true else { return false }
        if view.pin == pin { pin = nil }
        region?.lastStop = nil
        life.say("Rota em pausa. Retome em Jornada quando quiser.")
        keepPlace()
        return true
    }

    /// A normal purchase can change which counter is needed. A place that he chose himself stays.
    func followErrand() {
        guard let view = errand, view.pin != region?.lastStop else { return }
        if let last = region?.lastStop, last == pin { pin = view.pin }
        region?.lastStop = view.pin
    }

    /// The harbour life of the four piers, on the clock of the lake.
    func workYards() {
        region?.yards?.update(hero.pos, time: time, mobile: region?.isDetailed != true, portraits: people?.portraits ?? [])
        if let eye = shown?.eye { region?.grove.update(Vec2(eye.x, eye.z)) }
    }

    /// The boats that lie at the piers of the region, with their place on the waves.
    public var cargoBoats: [(boat: CargoBoat, pose: BoatPose)] {
        (region?.cargo ?? []).filter { distance($0.port.site.at, hero.pos) < 400 }.map { b in
            (b, b.pose(time: time) { [unowned self] in self.waterHeight($0, $1) })
        }
    }

    /// The windlass of a yard: nobody turns it from the deck of the skiff.
    var hoists: [LakeQuays.Target] {
        guard let ride, ride.leavesHands(at: hero.pos) else { return [] }
        return region?.yards?.targets(hero.pos) ?? []
    }

    /// Everything of the region that can be marked on the map.
    public var regionMarks: [LakeMark] {
        guard let region else { return [] }
        let towns = [LakeMark(kind: .town, pin: MapPin(at: marketSquare, label: "Praça de Cafarnaum"), note: "Siga a pé pelas ruas da vila.")]
            + region.galilee.towns.map { LakeMark(kind: .town, pin: MapPin(at: $0.site.square, label: "Praça de " + $0.site.name), note: "Siga a pé pela estrada.") }
        return towns + (ride?.ports ?? []).map { LakeMark(kind: .port, pin: MapPin(at: $0.site.at, label: $0.site.label), note: "A pé pela estrada ou de barco pelo lago.") }
    }
}
