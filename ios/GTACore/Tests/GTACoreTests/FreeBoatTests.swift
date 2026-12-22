// The other boats of the lake against the original (gerar-referencias-barcos-livres.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct Fleetwork: Decodable {
    struct Fall: Decodable { let n, to: [Double] }
    struct Step: Decodable {
        let s: Double, x, y: Double?, run: Int?, use: String?, side: Double?, helm: Int?, at: [Double]?, busy: Busy?, loaded: Int?
        let ask, back, deaf: Int?, basket: String?
    }
    /// A place, or 0 when nobody stands there any more.
    enum Busy: Decodable {
        case at(Vec2), nobody
        init(from decoder: Decoder) throws {
            if let p = try? decoder.singleValueContainer().decode([Double].self) { self = .at(Vec2(p[0], p[1])) } else { self = .nobody }
        }
    }
    struct Event: Decodable { let frame: Int, says: String?, offers: [[String]]?, ok: Int? }
    struct View: Decodable, Equatable {
        let title: Int, activity: String?, distance: Double?
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            title = try c.decode(Int.self)
            activity = c.isAtEnd ? nil : try c.decodeIfPresent(String.self)
            distance = c.isAtEnd ? nil : try c.decodeIfPresent(Double.self)
        }
    }
    struct Row: Decodable { let n: [Int], stage: String, pose, hero, deck, skiff: [Double], fleet: [[Double]], way: [Double], view: View, marks: Int, tasks: [String] }
    let solids: [[Double]], names: [String], wind, touches, sweeps: [[Double]], falls: [Fall], titles: [[String]], steps: [Step], events: [Event], rows: [Row]
    static let shared = try! JSONDecoder().decode(Fleetwork.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/free-boats.json"))
    var obstacles: [Obstacle] { solids.map { Obstacle(x: $0[0], z: $0[1], hx: $0[2], hz: $0[3], rot: $0[4], bottom: $0[5], top: $0[6]) } }
}

final class FreeBoatTests: XCTestCase {
    private static let world = try! Shared.world()
    private let kinds: [HullContact.Kind] = [.fleet, .pier, .rock, .bed, .edge]
    private func check(_ h: HullContact?, _ e: ArraySlice<Double>, _ what: String, line: UInt = #line) {
        let e = Array(e)
        guard let h else { return XCTAssertTrue(e.isEmpty, what, line: line) }
        guard e.count == 5 else { return XCTFail("\(what): \(h)", line: line) }
        XCTAssertEqual(Double(kinds.firstIndex(of: h.kind)!), e[0], what, line: line)
        for (a, b) in zip([h.nx, h.nz, h.depth], e[1...3]) { near(a, b, 3e-5, what) }
        XCTAssertEqual(h.kind == .fleet ? Double(h.boat ?? -9) : -9, e[4], what, line: line)
    }

    func testHullsMeetTheSameThings() {
        let reference = Fleetwork.shared, sites = BoatTests.piers.map { BoatRide.Site(x: $0.x, z: $0.z, length: $0.length, half: $0.half, top: $0.top) }
        let water = FreeBoatWater(Self.world.terrain, BoatPool(), piers: sites, solids: reference.obstacles, story: BoatPose(x: -40, y: 0, z: 372, yaw: 0.4, pitch: 0, roll: 0))
        water.begin(31) { _ in nil }
        XCTAssertEqual(Fleet.plans.indices.map(Fleet.name), reference.names)
        for w in reference.wind { let v = LakeWind.at(w[0]); near(v.direction, w[1], 1e-7); near(v.gust, w[2], 1e-7) }
        for e in reference.touches { check(water.inspect(Int(e[0]), HullPlace(x: e[1], z: e[2], heading: e[3])), e[4...], "\(e)") }
        for e in reference.sweeps {
            let r = water.sweep(Int(e[0]), HullPlace(x: e[1], z: e[2], heading: e[3]), HullPlace(x: e[4], z: e[5], heading: e[6]))
            for (a, b) in zip([r.place.x, r.place.z, r.place.heading], e[7...9]) { near(a, b, 3e-5, "\(e)") }
            check(r.hit, e[10...], "\(e)")
        }
        let modes: [SideLanding.Mode] = [.swim, .wade, .ground]
        for f in reference.falls {
            let n = f.n, r = water.release(Int(n[0]), HullPlace(x: n[1], z: n[2], heading: n[3]), seat: Point3(x: n[1], y: n[4], z: n[2]), side: n[7], way: Vec2(n[5], n[6]))
            let to: [Double] = r.map { [$0.at.x, $0.at.z, $0.heading, $0.side, $0.depth, Double(modes.firstIndex(of: $0.mode)!)] } ?? []
            XCTAssertEqual(to.count, f.to.count, "\(n)")
            for (a, b) in zip(to, f.to) { near(a, b, 3e-5, "\(n)") }
        }
    }

    /// Thirteen minutes on the lake: sails, oars, contacts, a loan, the plank and the marked water.
    func testALongVisitEndsAsInTheOriginal() throws {
        let reference = Fleetwork.shared
        let ride = try XCTUnwrap(BoatRide(Self.world.terrain, piers: BoatTests.piers, story: nil, solids: reference.obstacles)), others = ride.others
        let hero = Walker(pos: Vec2(24.9, 356.6), heading: 2.1), dt = 1.0 / 60
        var yaw = 2.1, time = 0.0, frame = 0, knocks = 0, crowd: Vec2?, rows = reference.rows[...]
        ride.busy = { x, z in crowd.map { hypot(x - $0.x, z - $0.z) < 0.3 } ?? false }
        others.water.contacts.notify = { _ in knocks += 1 }
        for (s, e) in zip(reference.steps, reference.events) {
            XCTAssertEqual(frame, e.frame)
            if let at = s.at { (hero.pos, hero.heading) = (Vec2(at[0], at[1]), at[2]) }
            switch s.busy {
            case .at(let p): crowd = p
            case .nobody: crowd = nil
            case nil: break
            }
            if let use = s.use {
                XCTAssertEqual(ride.targets(hero.pos).map { [$0.action.name, $0.label] }, e.offers, "frame \(frame)")
                XCTAssertEqual(ride.use(try XCTUnwrap(BoatRide.Action(use)), hero, loaded: s.loaded == 1), e.says, "frame \(frame)")
            }
            if let side = s.side { XCTAssertEqual(ride.dropAnchor(side), e.ok == 1, "frame \(frame)") }
            if let helm = s.helm { XCTAssertEqual(ride.takeHelm(helm), e.ok == 1, "frame \(frame)") }
            if let ask = s.ask {
                let owner = FishingCrew.Person(boat: ask, at: hero.pos, height: 0.2)
                let offer = others.loan.offer(hero.pos, owner: owner, basket: s.basket == "completed" ? .completed : nil)
                let said = offer.flatMap { o in o.isReturn == (s.back == 1) ? others.handOver(o) { _ in s.deaf != 1 } : nil }
                XCTAssertEqual(said, e.says, "frame \(frame)")
            }
            for _ in 0..<Int((s.s * 60).rounded()) {
                time += dt
                let t = time, wave: BoatPose.Wave = { lakeElevation($0, $1, time: t, depth: 100) }
                ride.rest(dt, time: t, wave)
                if ride.isActive { _ = ride.tick(hero, &yaw, Helm(x: s.x ?? 0, y: s.y ?? 0, run: s.run == 1), idle: 9, dt, time: t, wave) }
                if frame % 90 == 0, let r = rows.popFirst() {
                    XCTAssertEqual(r.n[0], frame)
                    try compare(ride, hero, yaw, knocks, r, reference.titles)
                    if testRun?.failureCount ?? 0 > 12 { return XCTFail("frame \(frame): stopped") }
                }
                frame += 1
            }
        }
        XCTAssertTrue(rows.isEmpty)
    }

    private func compare(_ ride: BoatRide, _ hero: Walker, _ yaw: Double, _ knocks: Int, _ r: Fleetwork.Row, _ titles: [[String]]) throws {
        // A contact is found by halving a step of 9 cm five times: 3 mm. The boat that scrapes along posts and shallows adds them up.
        func room(_ boat: Int?) -> Double { boat == 13 ? 0.05 : 0.01 }
        let close = room(ride.vessel ?? ride.others.latest)
        let others = ride.others, p = others.active, way = others.channel
        let stage = ride.helm.isBoarding ? "gangway" : way.map { others.state($0.id).rawValue } ?? (p == nil ? ride.pilot.phase.rawValue : "free"), at = "frame \(r.n[0]) \(stage)"
        XCTAssertEqual(stage, r.stage, at)
        XCTAssertEqual([ride.vessel ?? -1, ride.isActive ? 1 : 0, ride.isCrossing ? 1 : 0, ride.canHop ? 1 : 0, ride.canSwim ? 1 : 0, knocks, others.latest], Array(r.n[1...]), at)
        let q = ride.helmPose, speeds: [Double] = p.map { [$0.speed, $0.sway, $0.turn, $0.trim] } ?? [ride.pilot.speed, ride.pilot.sway, ride.pilot.turn, 0]
        for (i, (a, e)) in zip([q.x, q.y, q.z, q.yaw, q.pitch, q.roll] + speeds, r.pose).enumerated() { near(a, e, close, "\(at) pose \(i)") }
        let person = [hero.pos.x, hero.pos.z, hero.heading, yaw, ride.seat.x, ride.seat.y, ride.seat.z, ride.floor(hero.pos.x, hero.pos.z) ?? -99]
        for (i, (a, e)) in zip(person, r.hero).enumerated() { near(a, e, close, "\(at) hero \(i)") }
        for (a, e) in zip([ride.deck.x, ride.deck.z, ride.deck.roll, ride.deck.pitch], r.deck) { near(a, e, close, "\(at) deck") }
        let away = ride.pilot.isActive || ride.isAnchored
        for (a, e) in zip(away ? [ride.pose.x, ride.pose.z] : [-99, -99], r.skiff) { near(a, e, close, "\(at) skiff") }
        XCTAssertEqual(others.pool.all.map { Double($0.id) }, r.fleet.map { $0[0] }, at)
        for (b, e) in zip(others.pool.all, r.fleet) {
            for (i, (a, e)) in zip([b.x, b.z, b.heading, b.speed, b.travelled, b.anchored ? 1 : 0], e[1...]).enumerated() { near(a, e, room(b.id), "\(at) boat \(b.id) \(i)") }
        }
        let passage: [Double] = way.map { [$0.fraction, $0.stowed, $0.tackle.hold, $0.tackle.oars, $0.stroke] } ?? []
        for (a, e) in zip(passage, r.way) { near(a, e, close, "\(at) way") }
        XCTAssertEqual(way == nil, r.way.isEmpty, at)
        let hint = ride.hint
        XCTAssertEqual(hint.map { [$0.title, $0.message] }, r.view.title < 0 ? nil : titles[r.view.title], at)
        XCTAssertEqual(hint?.activity, r.view.activity, at)
        if let d = r.view.distance { near(hint?.distance ?? .nan, d, close, at) } else { XCTAssertNil(hint?.distance, at) }
        XCTAssertEqual(ride.marks.count, r.marks, at)
        XCTAssertEqual(ride.tasks.map(\.label), r.tasks, at)
    }
}
