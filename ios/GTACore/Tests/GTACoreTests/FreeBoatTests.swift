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
    struct Row: Decodable { let n: [Int], stage: String, pose, hero, deck, skiff: [Double], fleet: [[Double]], way: [Double], gear: [Double], view: View, marks: Int, tasks: [String] }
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
        let first = BoatTests.piers[0], terrain = Self.world.terrain
        var rig = HelmRig(.init(x: first.x, z: first.z, length: first.length, half: first.half, top: first.top))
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
                _ = rig.update(ride, hero, time: t, wave, bed: { renderedGroundHeight(terrain, $0, $1) })
                if frame % 90 == 0, let r = rows.popFirst() {
                    XCTAssertEqual(r.n[0], frame)
                    compare(rig, r, ride.helmPose, room: others.latest == 13 ? 0.05 : 0.01)
                    try compare(ride, hero, yaw, knocks, r, reference.titles)
                    if testRun?.failureCount ?? 0 > 12 { return XCTFail("frame \(frame): stopped") }
                }
                frame += 1
            }
        }
        XCTAssertTrue(rows.isEmpty)
    }

    /// Hands, blades, tiller, sheet and pole, in metres of the lake.
    private func compare(_ rig: HelmRig, _ r: Fleetwork.Row, _ hull: BoatPose, room: Double) {
        guard rig.wrists != nil, let boat = r.n[1] < 0 ? nil : Fleet.plans[r.n[1]] else { return XCTAssertTrue(r.gear.isEmpty, "frame \(r.n[0])") }
        let f = HullFrame(hull, boat.scale)
        func list(_ p: Point3) -> [Double] { [p.x, p.y, p.z] }
        var mine = [Double(rig.splashes)]
        if rig.isRowing {
            for g in rig.grips { mine += list(f.world(g.palm)) + list(f.world(g.socket)) + list(g.tip) + [g.isWet ? 1 : 0] }
        } else {
            let hand = f.world(rig.grips[1].palm), head = rig.pieces.first { $0.shape == .tiller }!.at, cleat = rig.sheet.last!, block = rig.sheet[0]
            mine += list(hand) + list(head) + [rig.rudder] + list(f.world(rig.grips[0].palm))
            mine += [block.ax, block.ay, block.az, cleat.bx, cleat.by, cleat.bz].map(Double.init)
        }
        if let pole = rig.tools.pole {
            let foot = f.world(pole.at), top = foot + f.turn.turning(pole.turn.turning(Point3(x: 0, y: 0, z: PierTools.length)))
            mine += [rig.tools.stowed, rig.tools.open, rig.tools.side, rig.tools.isWet ? 1 : 0] + list(foot) + list(top)
        }
        XCTAssertEqual(mine.count, r.gear.count, "frame \(r.n[0])")
        for (i, (a, e)) in zip(mine, r.gear).enumerated() { near(a, e, room, "frame \(r.n[0]) \(r.stage) gear \(i)") }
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

/// The other boats played with the stick and the buttons, in the whole village.
final class FreeBoatPlayTests: XCTestCase {
    private func run(_ g: GameSimulation, _ seconds: Double, _ input: GameInput = GameInput(), until: () -> Bool = { false }) {
        for _ in 0..<Int(seconds * 60) where !until() { _ = g.update(1.0 / 60, input, now: 0) }
    }
    private func put(_ g: GameSimulation, _ p: Vec2) {
        g.hero.pos = p
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        run(g, 0.6)
    }
    private func press(_ g: GameSimulation, _ label: String, line: UInt = #line) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget() }
        XCTAssertEqual(g.target?.label, label, line: line)
        var i = GameInput()
        i.action = true
        _ = g.update(1.0 / 60, i, now: 0)
    }
    private func stick(_ x: Double, _ y: Double, run: Bool = false) -> GameInput {
        var i = GameInput()
        (i.moveX, i.moveY, i.run) = (x, y, run)
        return i
    }

    func testHeTakesABoatFromThePierAndTiesItAgain() throws {
        let g = try GameVillageTests.game(), ride = try XCTUnwrap(g.ride), shapes = try BoatShapes(XCTUnwrap(SceneryTests.file).get())
        func drawn(_ p: HelmRig.Shape) -> Int { g.boats.gear.filter { $0.shape == p }.count }
        g.begin()
        let spot = ride.helm.gangway.spot(1)
        put(g, Vec2(spot.x, spot.z))
        let tied = g.fleet[1]
        XCTAssertEqual(g.boats.gear.count, 0)
        XCTAssertTrue(g.lakeMarks.contains { $0.kind == .board && $0.pin.label == "Embarque · Enseada" })
        press(g, "Embarcar · Enseada")
        XCTAssertTrue(ride.isActive)
        run(g, 1.6)
        // The boards come out and the rope between the posts comes down.
        XCTAssertFalse(g.boats.boards.isEmpty)
        XCTAssertGreaterThan(try XCTUnwrap(ride.bridge).open, 0.9)
        run(g, 14) { ride.others.state(1) == .channel }
        XCTAssertEqual(ride.others.state(1), .channel)
        run(g, 0.2)
        XCTAssertEqual(ride.hint?.title, "Saindo do cais")
        XCTAssertEqual([drawn(.oar), drawn(.forks), drawn(.pole), drawn(.oarRests)], [2, 1, 1, 1])
        XCTAssertFalse(shapes.drawn(g.boats, hero: g.hero.pos, detail: 1, limit: 2048).instances.isEmpty)
        press(g, "Concluir saída")
        run(g, 60) { ride.others.channel == nil }
        XCTAssertNil(ride.others.channel)
        XCTAssertGreaterThan(distance(Vec2(g.fleet[1].x, g.fleet[1].z), Vec2(tied.x, tied.z)), 14)
        XCTAssertEqual(g.fleet[1], ride.helmPose)
        run(g, 3)

        // The bow points at the shore: out on the lake backwards with both oars. They splash, and the hull leaves its wake.
        var splashes = 0
        for _ in 0..<600 {
            _ = g.update(1.0 / 60, stick(0, -1), now: 0)
            splashes += g.deeds.filter { $0.id == "ride:splash" }.count
        }
        XCTAssertGreaterThan(splashes, 3)
        XCTAssertGreaterThan(hypot(ride.velocity.x, ride.velocity.z), 0.6)
        XCTAssertFalse(g.boats.wake.isEmpty)
        XCTAssertEqual(g.motion.y, ride.seat.y, accuracy: 0.05)
        // Both hands stay on the oars, in reach of his body.
        for w in try XCTUnwrap(g.rig?.wrists) { XCTAssertLessThan(hypot(w.x, w.z), 0.62); XCTAssertEqual(w.y, 1.15, accuracy: 0.2) }
        run(g, 60, stick(0, 1)) { distance(Vec2(ride.helmPose.x, ride.helmPose.z), FirstPier.gate(1).at) < 1.6 }
        run(g, 12) { g.target?.label == "Atracar no cais" }
        press(g, "Atracar no cais")
        press(g, "Concluir atracação")
        run(g, 90) { !ride.isActive }
        XCTAssertFalse(ride.isActive)
        XCTAssertEqual(ride.others.state(1), .tied)
        run(g, 0.5)
        XCTAssertTrue(g.motion.standing)
        XCTAssertNotNil(g.world.quay?.deck(g.hero.pos.x, g.hero.pos.z))
        XCTAssertEqual(g.boats.gear.count, 0)
    }

    func testAFishermanLendsHisBoatAndGetsItBack() throws {
        let g = try GameVillageTests.game(), ride = try XCTUnwrap(g.ride), crew = try XCTUnwrap(g.neighbours).crew
        g.begin()
        run(g, 0.1)
        let mark = try XCTUnwrap(g.lakeMarks.first { $0.pin.label == "Pescador · Cedro" })
        g.pin = mark.pin
        // Beside the stern, in deep water.
        func beside() throws {
            let man = try XCTUnwrap(crew.place(8)), hull = g.fleet[8], out = Vec2(sin(hull.yaw), cos(hull.yaw))
            put(g, Vec2(man.x + 2.4 * out.x, man.z + 2.4 * out.z))
            run(g, 1)
        }
        try beside()
        XCTAssertTrue(g.motion.swimming)
        XCTAssertNil(g.pin)
        XCTAssertEqual(g.lakeHint?.title, "Pescadores a bordo")
        press(g, "Pedir o leme")
        XCTAssertEqual(g.spoken?.text, "Pode subir pela lateral. Eu fico na popa.")
        XCTAssertEqual(ride.others.loan.id, 8)
        run(g, 20) { ride.others.isSwimmable(8) }

        // Along the hull to the middle, up its side.
        for _ in 0..<1200 where g.jumpLabel != "Subir" {
            let seat = ride.others.point(8)
            g.yaw = heading(from: g.hero.pos, to: Vec2(seat.x, seat.z))
            _ = g.update(1.0 / 60, stick(0, 1), now: 0)
        }
        XCTAssertEqual(g.jumpLabel, "Subir")
        XCTAssertEqual(g.lakeHint?.title, "Suba a bordo")
        var up = stick(0, 1)
        up.jump = true
        _ = g.update(1.0 / 60, up, now: 0)
        run(g, 4) { ride.isActive }
        XCTAssertEqual(ride.vessel, 8)
        XCTAssertEqual(g.notice, "Você assumiu o leme. Use o movimento para pilotar.")
        let start = ride.helmPose
        run(g, 12, stick(0.2, 1, run: true))
        XCTAssertGreaterThan(distance(Vec2(start.x, start.z), Vec2(ride.helmPose.x, ride.helmPose.z)), 8)
        // The owner stays at the stern of the boat that moves.
        XCTAssertLessThan(distance(try XCTUnwrap(crew.place(8)), Vec2(ride.helmPose.x, ride.helmPose.z)), 2.6)
        XCTAssertFalse(g.boats.gear.isEmpty)

        press(g, "Saltar na água")
        XCTAssertTrue(g.motion.airborne)
        run(g, 3) { g.motion.swimming }
        run(g, 6)
        XCTAssertFalse(ride.isActive)
        XCTAssertEqual(ride.others.state(8), .anchored)
        try beside()
        press(g, "Devolver o leme")
        XCTAssertNil(ride.others.loan.id)
        XCTAssertEqual(g.spoken?.text, "Obrigado! Vou pescar por aqui.")
    }
}
