// The passages to the other towns against the original (gerar-referencias-travessia-galileia.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct VoyageReference: Decodable {
    struct Course: Decodable { let port: String; let from: [Double]; let trail, legs: [[Double]] }
    struct Event: Decodable {
        let frame, dt, every, run, frames: Int, x, y: Double, offers: [[String]]
        let use, says, secure: String?, put, mark: [Double]?, side: Double?, helm, marked, done: Int?
    }
    struct Row: Decodable {
        let n, goal: [Int], boat, hero: [Double], title, message: Int?
        let route, hands, plank, board, spars, cloth, sheets: [Double]?, dist, yard: Double?
    }
    let ports, phases, texts: [String], margins, ways, goals: [[Double]], courses: [Course], events: [Event], rows: [Row]
    static let shared = try! JSONDecoder().decode(VoyageReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-voyage.json"))
}

final class GalileeVoyageTests: XCTestCase {
    private static let plans = RegionalPort.plans(height: { Lake.galilee.terrain.heightAt($0, $1) }, blocked: { Lake.physics.blocked($0, $1) },
                                                  seatOffset: Floatation.station * SkiffPilot.berth.scale)
    private func ride(open: Bool = true) throws -> BoatRide {
        let terrain = Lake.galilee.terrain, story = WorldMeta.point(terrain.meta.points.barco)
        let ride = try XCTUnwrap(BoatRide(terrain, piers: BoatTests.piers, story: story))
        if open { XCTAssertTrue(ride.openLake(Self.plans)) }
        return ride
    }

    func testTheChartReachesTheFourPiers() throws {
        let reference = VoyageReference.shared, chart = try ride().pilot.chart
        XCTAssertEqual(chart.ports.map(\.site.id), reference.ports)
        for e in reference.margins {
            var contacts: [LakeChart.Contact] = []
            let m = chart.margin(e[0], e[1], &contacts)
            for (a, b) in zip([m.margin, m.nx, m.nz], e[2...]) { near(a, b, 5e-5, "\(e)") }
            XCTAssertEqual([m.traffic ? 1 : 0, Double(contacts.count)], [e[5], e[6]], "\(e)")
        }
        for e in reference.ways { XCTAssertEqual(chart.clear(Vec2(e[0], e[1]), Vec2(e[2], e[3])), e[4] == 1, "\(e)") }
        for c in reference.courses {
            let legs = chart.course(from: Vec2(c.from[0], c.from[1]), to: chart.ports.first { $0.site.id == c.port }, trail: c.trail.map { Vec2($0[0], $0[1]) })
            XCTAssertEqual(legs.count, c.legs.count, "\(c.port) \(c.from)")
            for (l, e) in zip(legs, c.legs) {
                let arc = l.arc.map { [$0.start, $0.end, $0.length] } ?? []
                XCTAssertEqual(l.through, e[2] == 1)
                near(l.at.x, e[0], 1e-3, c.port)
                near(l.at.z, e[1], 1e-3, c.port)
                XCTAssertEqual(arc.count, e.count - 3)
                for (x, y) in zip(arc, e.dropFirst(3)) { near(x, y, 1e-3, c.port) }
            }
        }
    }

    func testTheVillageAloneKeepsItsLake() throws {
        let ride = try ride(open: false)
        XCTAssertTrue(ride.ports.isEmpty)
        XCTAssertNil(ride.deck(-4282, 3782))
        XCTAssertFalse(ride.setDestination(Vec2(24.36, 356.3)))
        XCTAssertFalse(ride.restore(at: "port-magdala"))
        XCTAssertFalse(ride.openLake([]))
    }

    func testAWholePassageEndsAsInTheOriginal() throws {
        let reference = VoyageReference.shared, ride = try ride(), hero = Walker(pos: Vec2(24.9, 356.6), heading: 2.1)
        var yaw = 2.1, time = 0.0, frame = 0, rows = reference.rows[...], cloths = 0
        for e in reference.events {
            XCTAssertEqual(frame, e.frame)
            if let id = e.secure { ride.secure(at: id) }
            if let p = e.put { (hero.pos, hero.heading) = (Vec2(p[0], p[1]), p[2]) }
            if let m = e.mark { XCTAssertEqual(ride.setDestination(m.isEmpty ? nil : Vec2(m[0], m[1])), e.marked == 1, "\(m)") }
            let offers = ride.targets(hero.pos).filter { !$0.action.name.hasPrefix("pier-") }
            XCTAssertEqual(offers.map { ["ride:" + $0.action.name, $0.label] }, e.offers, "frame \(frame)")
            for o in offers { XCTAssertEqual(BoatRide.Action(o.action.name), o.action) }
            if let use = e.use { XCTAssertEqual(ride.use(BoatRide.Action(String(use.dropFirst(5)))!, hero, loaded: false), e.says) }
            if let side = e.side { XCTAssertEqual(ride.dropAnchor(side), e.done == 1) }
            if e.helm != nil { XCTAssertEqual(ride.takeHelm(), e.done == 1) }
            let dt = 1 / Double(e.dt)
            for i in 0..<e.frames {
                time += dt
                let t = time, wave: BoatPose.Wave = { lakeElevation($0, $1, time: t, depth: 100) }
                if ride.isActive { _ = ride.tick(hero, &yaw, Helm(x: e.x, y: e.y, run: e.run == 1), idle: 9, dt, time: t, wave) } else { ride.rest(dt, time: t, wave) }
                if i % e.every == 0, let r = rows.popFirst() {
                    compare(ride, hero, yaw, time, frame, r)
                    if r.cloth != nil { cloths += 1 }
                }
                frame += 1
            }
        }
        XCTAssertTrue(rows.isEmpty)
        XCTAssertGreaterThan(cloths, 20)
    }

    private func compare(_ ride: BoatRide, _ hero: Walker, _ yaw: Double, _ time: Double, _ frame: Int, _ r: VoyageReference.Row) {
        let reference = VoyageReference.shared, p = ride.pilot, b = ride.pose, at = "frame \(frame) \(p.phase)"
        func same(_ a: [Double], _ e: [Double], _ eps: Double, _ what: String) {
            XCTAssertEqual(a.count, e.count, "\(at) \(what)")
            for (i, (x, y)) in zip(a, e).enumerated() { near(x, y, eps, "\(at) \(what) \(i)") }
        }
        XCTAssertEqual([frame, p.alert.map { $0 == .fleet ? 1 : 2 } ?? 0, p.trips, p.landings, p.waypoints.count], [r.n[0]] + r.n[2...], at)
        XCTAssertEqual(p.phase.rawValue, reference.phases[r.n[1]], at)
        same([b.x, b.y, b.z, b.yaw, b.pitch, b.roll, p.speed, p.turn, p.effort, p.travelled, p.rampFold, p.hoist, p.pace], r.boat, 2e-3, "boat")
        same([hero.pos.x, hero.pos.z, hero.heading, yaw, ride.seat.x, ride.seat.y, ride.seat.z, ride.floor(hero.pos.x, hero.pos.z) ?? -99], r.hero, 2e-3, "hero")
        let (home, landing) = (ride.bound, ride.landing)
        same([home.at.x, home.at.z, landing.x, landing.z], reference.goals[r.goal[0]] + reference.goals[r.goal[1]], 1e-3, "goal")
        XCTAssertEqual(home.label, reference.texts[r.goal[2]], at)
        XCTAssertEqual(ride.hint?.title, r.title.map { reference.texts[$0] }, at)
        XCTAssertEqual(ride.hint?.message, r.message.map { reference.texts[$0] }, at)
        if let d = r.dist { near(ride.hint?.distance ?? .nan, d, 5e-3, at + " distance") } else { XCTAssertNil(ride.hint?.distance, at) }
        if let e = r.route {
            let line = ride.route
            same([Double(max(0, line.count - 1)), zip(line, line.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }], e, 5e-3, "route")
        }
        if let e = r.hands { same((ride.wrists ?? []).flatMap { [$0.x, $0.y, $0.z] }, e, 2e-3, "hands") }
        if let e = r.plank, let port = p.port { same([-1.6 + 1.437 * ride.plank(of: port), p.isOnPier ? 1 : 0], e, 1e-3, "plank") }
        /// Two places of the shape, one metre apart on two axes, as the renderer puts them on the lake.
        func spots(_ i: SceneryInstance, _ s: Double) -> [Double] {
            let r = i.rotation, turn = Rotation3(x: Double(r.x) / 32767, y: Double(r.y) / 32767, z: Double(r.z) / 32767, w: Double(r.w) / 32767)
            return [Point3(x: s, y: 0, z: 0), Point3(x: 0, y: s, z: s)].flatMap { p -> [Double] in
                let q = turn.turning(p)
                return [Double(i.x) + q.x, Double(i.y) + q.y, Double(i.z) + q.z]
            }
        }
        if let e = r.board, let port = p.port { same(spots(ride.gangplank(of: port), 1), e, 2e-3, "board") }
        let sail = ride.sail(hero, time: time, mobile: true)
        XCTAssertEqual(sail != nil, r.yard != nil, at)
        guard let sail, let yard = r.yard else { return }
        near(p.hoist * (0.092 + 9.5 * p.windHeel), yard, 1e-3, at + " yard")
        guard let e = r.cloth, let ends = r.sheets, let spars = r.spars else { return }
        same(spots(sail.frame, SkiffPilot.berth.scale) + spots(sail.yard, SkiffPilot.berth.scale), spars, 4e-3, "spars")
        let places = sail.corners().places, turn = b.rotation * Rotation3(yaw: yard), s = SkiffPilot.berth.scale
        let top = b.rotation.turning(Point3(x: (VoyageSail.mast + 0.137) * s, y: VoyageSail.height * s, z: 0))
        same([0, 19, 58, 71, 104, 116].flatMap { i -> [Double] in
            let q = turn.turning(Point3(x: Double(places[i].x) * s, y: Double(places[i].y) * s, z: Double(places[i].z) * s))
            return [b.x + top.x + q.x, b.y + top.y + q.y, b.z + top.z + q.z]
        }, e, 4e-3, "cloth")
        same(sail.sheets.flatMap { [$0.ax, $0.ay, $0.az, $0.bx, $0.by, $0.bz].map(Double.init) }, ends, 6e-3, "sheets")
    }

    func testAnotherVisitBeginsAtThePierWhereItEnded() throws {
        let ride = try ride()
        XCTAssertFalse(ride.restore(at: "port-nowhere"))
        XCTAssertTrue(ride.restore(at: "port-tiberias"))
        let port = try XCTUnwrap(ride.landed)
        XCTAssertEqual(port.site.id, "port-tiberias")
        XCTAssertFalse(ride.isActive)
        XCTAssertEqual(ride.targets(port.site.at).map(\.label), ["Embarcar"])
        XCTAssertNotNil(ride.deck(port.gate.x, port.gate.z))
        // The skiff lies in its berth beside the pier.
        near(ride.pose.x, port.berth.x, 0.7, "x")
        near(ride.pose.z, port.berth.z, 0.7, "z")
        // With a load on his shoulder he stays on land.
        XCTAssertEqual(ride.use(.reboard, Walker(pos: port.site.at, heading: 0), loaded: true), "Deixe a carga em terra antes de embarcar.")
        XCTAssertFalse(ride.isActive)
    }

    func testTheClothFitsTheRecordsOfTheRenderer() throws {
        let ride = try ride(), hero = Walker(pos: Vec2(24.9, 356.6), heading: 0)
        ride.rest(1.0 / 60, time: 1) { _, _ in 0 }
        for mobile in [true, false] {
            let cloth = try XCTUnwrap(ride.sail(hero, time: 1, mobile: mobile)).cloth(), indices = VoyageSail.indices(mobile: mobile)
            let count = mobile ? 13 * 9 : 25 * 16
            XCTAssertEqual(cloth.vertices.count, count * SceneryFile.vertexStride)
            XCTAssertEqual(indices.count, (mobile ? 12 * 8 : 24 * 15) * 6)
            XCTAssertEqual(Int(indices.max()!), count - 1)
            XCTAssertGreaterThan(cloth.size.z, 3.5)
        }
        hero.pos = Vec2(24.9, 100)
        XCTAssertNil(ride.sail(hero, time: 1, mobile: true))
    }
}
