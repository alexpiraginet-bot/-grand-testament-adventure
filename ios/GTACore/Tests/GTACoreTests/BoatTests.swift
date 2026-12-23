// The skiff against the original (gerar-referencias-barco.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct BoatReference: Decodable {
    struct Response: Decodable { let scale: Double, sail: String, crew: Int, cargo: Double, values: [Double] }
    struct Course: Decodable { let from: [Double], trail, legs: [[Double]] }
    struct Step: Decodable { let s: Double, x, y: Double?, run: Int?, use: String?, side: Double?, helm: Int? }
    struct Event: Decodable { let frame: Int, says: String?, offers: [[String]]?, jumped, taken: Int? }
    struct Row: Decodable { let n: [Int], boat, hero, deck, oars: [Double], foam: Double, title, message: String?, dist: Double? }
    let boats: [[Double]], responses: [Response], floatation: [Double], shape, moored, margins, ways: [[Double]], courses: [Course]
    let steps: [Step], events: [Event], phases: [String], rows: [Row]
    static let shared = try! JSONDecoder().decode(BoatReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/boat.json"))
}

final class BoatTests: XCTestCase {
    private static let world = try! Shared.world()
    static let piers: [(x: Double, z: Double, length: Double, half: Double, top: Double)] =
        [(-3.65, 330.5, 30, 1.49, 0.61), (24.52, 331.2, 28, 1.57, 0.57), (61.52, 333.6, 21.5, 1.28, 0.5)]
    private var story: Vec2 { WorldMeta.point(Self.world.terrain.meta.points.barco) }
    private func chart() -> LakeChart {
        LakeChart(Self.world.terrain, gate: SkiffPilot.gate, piers: Self.piers.map { ($0.x, $0.z, $0.length, $0.half) }, story: story)
    }

    func testTheFleetIsTheOneOfTheOriginal() {
        let reference = BoatReference.shared, sails: [BoatPlan.Sail] = [.full, .reefed, .bare]
        XCTAssertEqual(Fleet.plans.count, reference.boats.count)
        for (p, e) in zip(Fleet.plans, reference.boats) {
            XCTAssertEqual([p.x, p.z, p.rot, p.scale, Double(sails.firstIndex(of: p.sail)!), p.drift], e)
        }
        for r in reference.responses {
            let h = HullResponse(scale: r.scale, sail: BoatPlan.Sail(rawValue: r.sail)!, crew: r.crew, cargo: r.cargo)
            for (a, b) in zip([Double(h.crew), h.massKg, h.sink, h.inertia, h.drag, h.row, h.turn, h.damping, h.wave], r.values) { near(a, b, 1e-7, r.sail) }
        }
        for e in reference.shape {
            let p = Fleet.hull(e[0], e[1], e[2])
            for (a, b) in zip([p.x, p.y, p.z], e[3...]) { near(a, b, 1e-5) }
        }
    }

    func testTheHullFloatsWithTheSameWater() {
        let f = Floatation.skiff, reference = BoatReference.shared
        let all = [f.volume, f.area, f.centre, f.pitchMoment, f.rollMoment, f.sink, f.trim, f.heaveRate, f.pitchRate, f.rollRate]
        for (a, b) in zip(all, reference.floatation) { near(a, b, 1e-7) }
        for e in reference.moored {
            let id = Int(e[0]), p = BoatPose.moored(Fleet.plans[id], id, time: e[1]) { lakeElevation($0, $1, time: e[1], depth: 100) }
            for (a, b) in zip([p.x, p.y, p.z, p.yaw, p.pitch, p.roll], e[2...]) { near(a, b, 2e-5, "boat \(id)") }
        }
    }

    func testFreeWaterAndTheWayHomeAgree() {
        let chart = chart(), reference = BoatReference.shared
        for e in reference.margins {
            var contacts: [LakeChart.Contact] = []
            let m = chart.margin(e[0], e[1], &contacts)
            for (a, b) in zip([m.margin, m.nx, m.nz], e[2...]) { near(a, b, 2e-5, "\(e)") }
            XCTAssertEqual([m.traffic ? 1 : 0, Double(contacts.count)], [e[5], e[6]], "\(e)")
        }
        for e in reference.ways { XCTAssertEqual(chart.clear(Vec2(e[0], e[1]), Vec2(e[2], e[3])), e[4] == 1, "\(e)") }
        for c in reference.courses {
            let legs = chart.course(from: WorldMeta.point(c.from), trail: c.trail.map(WorldMeta.point))
            XCTAssertEqual(legs.count, c.legs.count, "\(c.from)")
            for (l, e) in zip(legs, c.legs) {
                let arc = l.arc.map { [$0.start, $0.end, $0.length] } ?? []
                XCTAssertEqual(e.count, 3 + arc.count)
                for (a, b) in zip([l.at.x, l.at.z, l.through ? 1 : 0] + arc, e) { near(a, b, 2e-5, "\(c.from)") }
            }
        }
    }

    /// Seven minutes on the lake: every order, contact, wave and drop of the original.
    func testAWholeOutingEndsAsInTheOriginal() throws {
        let reference = BoatReference.shared
        let ride = try XCTUnwrap(BoatRide(Self.world.terrain, piers: Self.piers, story: story))
        let hero = Walker(pos: Vec2(24.9, 356.6), heading: 2.1), dt = 1.0 / 60
        var yaw = 2.1, time = 0.0, frame = 0, splashes = 0, rows = reference.rows[...]
        for (s, e) in zip(reference.steps, reference.events) {
            XCTAssertEqual(frame, e.frame)
            if let use = s.use {
                XCTAssertEqual(ride.targets(hero.pos).map { ["ride:" + $0.action.name, $0.label] }, e.offers)
                XCTAssertEqual(ride.use(BoatRide.Action(String(use.dropFirst(5)))!, hero, loaded: false), e.says)
            }
            if let side = s.side { XCTAssertEqual(ride.dropAnchor(side), e.jumped == 1) }
            if s.helm != nil { XCTAssertEqual(ride.takeHelm(), e.taken == 1) }
            for _ in 0..<Int((s.s * 60).rounded()) {
                time += dt
                let t = time, wave: BoatPose.Wave = { lakeElevation($0, $1, time: t, depth: 100) }
                if ride.isActive {
                    if ride.tick(hero, &yaw, Helm(x: s.x ?? 0, y: s.y ?? 0, run: s.run == 1), idle: 9, dt, time: t, wave) { splashes += 1 }
                } else {
                    ride.rest(dt, time: t, wave)
                }
                if frame % 40 == 0, let r = rows.popFirst() {
                    XCTAssertEqual(r.n[0], frame)
                    let p = ride.pilot, at = "frame \(frame) \(p.phase)", alert = p.alert.map { $0 == .fleet ? 1 : 2 } ?? 0
                    XCTAssertEqual(p.phase.rawValue, reference.phases[r.n[1]], at)
                    XCTAssertEqual([alert, p.trips, p.waypoints.count, splashes], Array(r.n[2...]), at)
                    let b = ride.pose, boat = [b.x, b.y, b.z, b.yaw, b.pitch, b.roll, p.speed, p.turn, p.effort, p.travelled, p.rampFold]
                    for (i, (a, e)) in zip(boat, r.boat).enumerated() { near(a, e, 1e-3, "\(at) boat \(i)") }
                    let person = [hero.pos.x, hero.pos.z, hero.heading, yaw, ride.seat.x, ride.seat.y, ride.seat.z]
                    for (i, (a, e)) in zip(person, r.hero).enumerated() { near(a, e, 1e-3, "\(at) hero \(i)") }
                    for (a, e) in zip([ride.deck.x, ride.deck.z, ride.deck.roll, ride.deck.pitch], r.deck) { near(a, e, 1e-3, "\(at) deck") }
                    let oars = ride.oars.pair.flatMap { o -> [Double] in
                        guard o.isShown else { return [0, o.isWet ? 1 : 0, 0, 0, 0] }
                        let v = o.turn.turning(Point3(x: 0, y: 0, z: Oars.shaft))
                        return [1, o.isWet ? 1 : 0, o.palm.x + v.x, o.palm.y + v.y, o.palm.z + v.z]
                    }
                    if !r.oars.isEmpty { for (i, (a, e)) in zip(oars, r.oars).enumerated() { near(a, e, 2e-3, "\(at) oar \(i)") } }
                    XCTAssertEqual(ride.hint?.title, r.title, at)
                    XCTAssertEqual(ride.hint?.message, r.message, at)
                    if let d = r.dist { near(ride.hint?.distance ?? .nan, d, 1e-3, at) } else { XCTAssertNil(ride.hint?.distance, at) }
                    let strip = ride.wake.triangles(wave), foam = strip.isEmpty ? 0 : stripStrength(strip)
                    near(foam, r.foam, 0.02 + r.foam * 2e-3, "\(at) foam")
                }
                frame += 1
            }
        }
        XCTAssertTrue(rows.isEmpty)
    }

    // MARK: In the game

    private func onThePier() throws -> GameSimulation {
        let g = try GameVillageTests.game()
        g.begin()
        g.hero.pos = Vec2(24.3, 356.4)
        g.hero.heading = -.pi / 2
        g.motion.reset(g.hero.pos, floor: g.world.floor(24.3, 356.4))
        _ = g.update(1.0 / 60, GameInput(), now: 0)
        return g
    }
    private func run(_ g: GameSimulation, _ seconds: Double, _ input: GameInput = GameInput(), until: () -> Bool = { false }) {
        for _ in 0..<Int(seconds * 60) where !until() { _ = g.update(1.0 / 60, input, now: 0) }
    }
    private func press(_ g: GameSimulation, _ label: String) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget() }
        XCTAssertEqual(g.target?.label, label)
        var i = GameInput()
        i.action = true
        _ = g.update(1.0 / 60, i, now: 0)
    }

    func testHeRowsOutSwimsAndComesBackToThePier() throws {
        let g = try onThePier(), ride = try XCTUnwrap(g.ride), before = g.save.current
        press(g, "Embarcar")
        XCTAssertTrue(ride.isActive)
        run(g, 20) { ride.pilot.phase == .free }
        XCTAssertEqual(ride.pilot.phase, .free)
        XCTAssertGreaterThan(g.afloat, 0.98)
        var row = GameInput()
        row.moveY = 1
        run(g, 8, row)
        XCTAssertGreaterThan(g.hero.pos.z, 376)
        XCTAssertEqual(g.motion.y, ride.seat.y, accuracy: 0.05)
        XCTAssertEqual(g.checkpoint(now: 1).current, before, "nothing is saved in the middle of the lake")
        // Where he is, the drawn boat is, and nothing else holds that water.
        XCTAssertEqual(g.boats.poses[Fleet.skiff], ride.pose)
        XCTAssertFalse(g.boats.wake.isEmpty)
        run(g, 4)

        // Over the side, a little away, and back on board by the rail.
        var dive = GameInput()
        dive.moveX = 1
        _ = g.update(1.0 / 60, dive, now: 0)
        XCTAssertEqual(g.jumpLabel, "Nadar")
        dive.jump = true
        _ = g.update(1.0 / 60, dive, now: 0)
        XCTAssertTrue(ride.isAnchored)
        XCTAssertTrue(g.motion.airborne)
        run(g, 3) { g.motion.swimming }
        XCTAssertTrue(g.motion.swimming)
        run(g, 2)
        var back = GameInput()
        for _ in 0..<600 where g.jumpLabel != "Subir" {
            g.yaw = heading(from: g.hero.pos, to: Vec2(ride.seat.x, ride.seat.z))
            back.moveY = 1
            _ = g.update(1.0 / 60, back, now: 0)
        }
        XCTAssertEqual(g.jumpLabel, "Subir")
        back.jump = true
        _ = g.update(1.0 / 60, back, now: 0)
        run(g, 4) { ride.isActive }
        XCTAssertTrue(ride.isActive)
        XCTAssertEqual(g.notice, "Você está a bordo.")

        press(g, "Voltar ao cais")
        run(g, 120) { ride.pilot.phase == .moored }
        press(g, "Desembarcar")
        run(g, 6) { !ride.isActive }
        run(g, 0.5)
        XCTAssertFalse(ride.isActive)
        XCTAssertTrue(g.motion.standing)
        XCTAssertNotNil(g.world.quay?.deck(g.hero.pos.x, g.hero.pos.z))
        XCTAssertLessThan(g.afloat, 0.1)
    }

    func testTheBakedShapesDrawEveryBoat() throws {
        let g = try onThePier(), shapes = try BoatShapes(XCTUnwrap(SceneryTests.file).get()), hero = g.hero.pos
        let drawn = shapes.drawn(g.boats, hero: hero, detail: 1, limit: 1024)
        // Masts and sails within 286 m, their foam within 152 m, and the plank at the skiff. `HullView` draws the hulls.
        let seen = g.fleet.enumerated().filter { hypot($0.element.x - hero.x, $0.element.z - hero.z) < 286 }
        let parts = seen.reduce(0) { $0 + (Fleet.plans[$1.offset].sail == .bare ? 0 : 2) }
        let foam = seen.filter { hypot($0.element.x - hero.x, $0.element.z - hero.z) < 152 }.count
        XCTAssertEqual(drawn.instances.count, parts + foam + 1)
        // Eight ropes of the boats, and the three between posts that come down to let him board.
        XCTAssertEqual(g.boats.ropes.count, 8 * 9 + 3 * 16)
        for m in Mooring.lines(g.world.quay!.piers) { XCTAssertLessThan(distance(Vec2(m.post.x, m.post.z), Vec2(g.fleet[m.boat].x, g.fleet[m.boat].z)), 4.6) }
    }

    /// The strength of every point once: the strips come as separate triangles.
    private func stripStrength(_ v: [BoatWake.Vertex]) -> Double {
        // Twelve corners a row; 0, 2, 6 and 8 are its own and 1, 5, 7 and 11 those of the next row.
        var total = 0.0
        for i in stride(from: 0, to: v.count, by: 12) { total += [0, 2, 6, 8].reduce(0) { $0 + Double(v[i + $1].place.w) } }
        return total + [1, 5, 7, 11].reduce(0) { $0 + Double(v[v.count - 12 + $1].place.w) }
    }
}
