// Footpaths, benches and skipped stones against the original (gerar-referencias-beira.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct ShoreReference: Decodable {
    struct Path: Decodable { let from, to: [Double], budget, visits, gate, close, rear: Int, points: [Double] }
    struct Trip: Decodable { let start, goal: [Double], house: Int, log: [[Double]] }
    struct Bench: Decodable { let id: Int, start: [Double], how: String, when, taken: Int, rows: [[Double]] }
    struct Stone: Decodable { let from: [Double], time: Double, started, walk, stray: Int, rows, drops: [[Double]], note: String, record: Int }
    struct Frame: Decodable { let s: [Double], count, drops: Int?, first: [[Double]]?, seen: [Int]?, foam: [[Double]]? }
    let frames: [Frame], texels: [Int]
    let opened: [Int], paths: [Path], trips: [Trip], benches: [Bench], hull: [Double], chances: [[Double]], stones: [Stone], kept: String
    static let shared = try! JSONDecoder().decode(ShoreReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/shore.json"))
}

final class ShoreTests: XCTestCase {
    private let reference = ShoreReference.shared
    private var stations: [Station] { Street.complete.market }

    /// The village with its stalls, every third door open as in the recording.
    private func village(open: Bool = true) -> VillagePhysics {
        let physics = VillagePhysics(Street.village.terrain, homes: Street.village.homes, extras: stations.flatMap(\.colliders))
        if open { reference.opened.forEach { swing($0, physics) } }
        return physics
    }
    private func swing(_ id: Int, _ physics: VillagePhysics) {
        let d = physics.homes[id].plan, away = Vec2(d.x + 90, d.z)
        _ = physics.toggle(id, from: away)
        for _ in 0..<90 { physics.step(1.0 / 60, player: away) }
    }
    private func mesh(_ physics: VillagePhysics) -> WalkMesh {
        WalkMesh(blocked: { physics.blocked($0, $1) }, height: { physics.heightAt($0, $1) }, homes: physics.homes,
                 clearLine: { physics.clearLine($0, $1) }, gateOpen: { physics.openDoors.contains($0) })
    }

    func testEveryFootpathIsTheOneOfTheOriginal() {
        let mesh = mesh(village())
        for (i, e) in reference.paths.enumerated() {
            let r = FootpathSearch(mesh, from: Vec2(e.from[0], e.from[1]), to: Vec2(e.to[0], e.to[1]), budget: e.budget).finish()
            XCTAssertEqual([r.visits, r.gate ?? -1, r.close ? 1 : 0, r.rear ? 1 : 0], [e.visits, e.gate, e.close, e.rear], "path \(i)")
            XCTAssertEqual(r.points.count * 2, e.points.count, "path \(i)")
            for (a, b) in zip(r.points.flatMap { [$0.x, $0.z] }, e.points) { near(a, b, 2e-5, "path \(i)") }
        }
    }

    func testTheGuideOpensDoorsAndArrives() {
        let physics = village(), guide = WalkingGuide(mesh(physics))
        for (n, trip) in reference.trips.enumerated() {
            var p = Vec2(trip.start[0], trip.start[1])
            let goal = Vec2(trip.goal[0], trip.goal[1])
            for (k, e) in trip.log.enumerated() {
                near(p, Vec2(e[0], e[1]), 2e-4, "trip \(n).\(k)")
                p = Vec2(e[0], e[1])
                guide.sync(p, goal, now: Double(n) + Double(k) * 0.2)
                while guide.isPending { guide.advance(seconds: 1) }
                let hint = guide.hint == "Abra a porta" ? 1 : guide.hint == "Feche a porta" ? 2 : 0
                XCTAssertEqual([guide.points.count, guide.gate ?? -1, hint], e[2...].map { Int($0) }, "trip \(n).\(k)")
                if hint > 0 { swing(guide.gate!, physics) } else if guide.points.count > 1 {
                    let next = guide.points[1], d = distance(next, p), s = min(d, 2.1)
                    p = Vec2(p.x + (next.x - p.x) * s / d, p.z + (next.z - p.z) * s / d)
                }
            }
        }
    }

    func testHeSitsAndGetsUpLikeTheOriginal() {
        let physics = village()
        for (n, e) in reference.benches.enumerated() {
            let s = stations[e.id], rest = BenchRest(physics), motion = Traversal(), hero = Walker(pos: Vec2(e.start[0], e.start[1]), heading: e.start[2])
            var guest = Vec2(1e6, 0), rows = e.rows[...]
            rest.busy = { hypot($0 - guest.x, $1 - guest.z) < 0.5 }
            motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4) }
            XCTAssertEqual(rest.begin(s, hero, motion), e.taken == 1, "bench \(n)")
            for i in 0..<360 where e.taken == 1 {
                var drive = Drive()
                if i >= e.when && e.how == "push" { drive.x = 0.8 }
                if i == e.when {
                    switch e.how {
                    case "jump": drive.jump = true
                    case "button": rest.leave()
                    case "guest": guest = buildingPoint(s, 0, 0.3)
                    default: break
                    }
                }
                motion.update(1.0 / 60, hero, rest.guide(hero, motion, drive, 1.0 / 60), space)
                guard let r = rows.first, Int(r[0]) == i else { continue }
                rows = rows.dropFirst()
                let stage = rest.stage.map { [BenchRest.Stage.walk, .turn, .lower, .sit, .rise].firstIndex(of: $0)! } ?? -1, pose = rest.pose
                XCTAssertEqual(Double(stage), r[5], "bench \(n) \(e.how) \(i)")
                let now = [hero.pos.x, hero.pos.z, hero.heading, motion.y] + [pose?.weight ?? 0, pose?.surface ?? 0, pose?.inset ?? 0, rest.cameraDrop, rest.cameraTilt]
                for (a, b) in zip(now, r[1...4] + r[6...]) { near(a, b, 3e-5, "bench \(n) \(e.how) \(i)") }
            }
        }
    }

    func testStonesSkipLikeTheOriginal() throws {
        let physics = village(open: false), terrain = Street.village.terrain, store = MemoryStore(), h = reference.hull
        let skipping = StoneSkipping(terrain)
        skipping.bind(store)
        var time = 0.0, drops: [[Double]] = [], notes: [String] = []
        skipping.clear = { !physics.blocked($0, $1, radius: 0.32) && hypot($0 - h[0], $1 - h[1]) > h[2] }
        skipping.wave = { lakeElevation($0, $1, time: time, depth: -terrain.heightAt($0, $1)) }
        skipping.onSkip = { drops.append([$0, $1, $2, $3]) }
        skipping.say = { notes.append($0) }
        for e in reference.chances { XCTAssertEqual(skipping.canStart(Vec2(e[0], e[1]), feet: e[2], yaw: e[3]), e[4] == 1, "\(e)") }
        for (n, e) in reference.stones.enumerated() {
            var p = Vec2(e.from[0], e.from[1]), rows = e.rows[...], k = 0
            (time, drops, notes) = (e.time, [], [])
            XCTAssertEqual(skipping.start(p, feet: e.from[2], yaw: e.from[3], pitch: e.from[4]), e.started == 1)
            while skipping.isBusy && k < 400 {
                let dt = n % 4 == 3 ? 0.07 : 1.0 / 60
                time += dt
                if e.walk == 1 && k > (n % 12 == 5 ? 10 : 45) { p.x += 0.05 }
                skipping.update(dt, p, yaw: e.from[3], interrupted: e.stray == 1 && k == 34)
                if k % 6 == 0, let s = skipping.stone, let r = rows.first {
                    rows = rows.dropFirst()
                    for (a, b) in zip([Double(k), s.x, s.y, s.z], r) { near(a, b, 2e-5, "stone \(n).\(k)") }
                }
                k += 1
            }
            XCTAssert(rows.isEmpty, "stone \(n)")
            XCTAssertEqual(drops.count, e.drops.count, "stone \(n)")
            for (a, b) in zip(drops.joined(), e.drops.joined()) { near(a, b, 2e-5, "stone \(n)") }
            XCTAssertEqual(notes.first ?? "", e.note)
            XCTAssertEqual(skipping.record, e.record)
        }
        XCTAssertEqual(store.items[StoneSkipping.recordKey], reference.kept)
        let again = StoneSkipping(terrain)
        again.bind(store)
        XCTAssertEqual(again.record, skipping.record)
    }
}

final class SwimWakeTests: XCTestCase {
    /// The original samples its waves on the triangles of its lake, so only heights and edges of the shore may differ a little.
    func testTheFoamIsTheOneOfTheOriginal() {
        let terrain = Street.village.terrain, reference = ShoreReference.shared
        var wake = SwimWake(terrain) { lakeElevation($0, $1, time: $2, depth: -terrain.heightAt($0, $1)) }, time = 0.0, compared = 0, thrown = 0
        for (i, f) in reference.frames.enumerated() {
            let s = f.s
            if i % 211 == 210 { XCTAssertTrue(wake.skip(s[1] + 3, s[2] + 2, strength: 0.7, heading: 1.2)) }
            time += s[0]
            wake.update(s[0], .init(at: Vec2(s[1], s[2]), heading: s[3], speed: s[4], depth: s[5], wet: s[5] > 0, swim: s[6], stroke: s[7], splash: s[8], kick: s[9] == 1, walkTime: s[10]), time: time)
            guard let foam = f.foam else { continue }
            XCTAssertEqual([wake.steps, wake.strokes, wake.kicks, wake.splashes, wake.skips], f.seen!, "frame \(i)")
            XCTAssertEqual(wake.foam.count, f.count, "frame \(i)")
            XCTAssertLessThanOrEqual(abs(wake.droplets.count - f.drops!), 3, "frame \(i)")
            for (d, e) in zip(wake.droplets, f.first!) where wake.droplets.count == f.drops { near(Double(d.x), e[0], 0.02, "drop \(i)"); near(Double(d.z), e[2], 0.02); near(Double(d.y), e[1], 0.03); thrown += 1 }
            for (n, e) in foam.enumerated() {
                let t = wake.foam[(n * 51)..<(n * 51 + 3)]
                func mean(_ v: (BoatWake.Vertex) -> Float) -> Double { Double(t.map(v).reduce(0, +)) / 3 }
                near(mean { $0.place.x }, e[0], 1e-3, "frame \(i).\(n) x")
                near(mean { $0.place.y }, e[1], 0.02, "frame \(i).\(n) y")
                near(mean { $0.place.z }, e[2], 1e-3, "frame \(i).\(n) z")
                near(mean { $0.place.w }, e[3], 0.12, "frame \(i).\(n) strength")
                near(mean { $0.uv.x }, e[4], 1e-3)
                near(mean { $0.uv.y }, e[5], 2e-3)
                near(1 - mean { $0.uv.z }, e[6], 4e-3)
                compared += 1
            }
        }
        XCTAssertGreaterThan(compared, 300)
        XCTAssertGreaterThan(thrown, 3)
        XCTAssertLessThanOrEqual(wake.foam.count, SwimWake.mostVertices)
    }

    func testTheRidgeIsTheOneOfTheOriginal() {
        let texels = SwimWake.texels()
        for k in 0..<4 { XCTAssertEqual(stride(from: k, to: texels.count, by: 4).reduce(0) { $0 + Int(texels[$1]) }, ShoreReference.shared.texels[k]) }
    }
}

/// The same, played with the button in the whole village.
final class ShorePlayTests: XCTestCase {
    private func press(_ g: GameSimulation, _ label: String) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget() }
        XCTAssertEqual(g.target?.label, label)
        var i = GameInput()
        i.action = true
        _ = g.update(1.0 / 60, i, now: 0)
    }

    func testHeRestsOnABenchAndSkipsAStone() throws {
        let game = try GameVillageTests.game()
        let seat = try XCTUnwrap(game.market?.stations.first { s in
            s.kind == .seat && game.canStand(s.approach) && game.people?.crowd.occupied(s.approach.x, s.approach.z, radius: 0.9) != true
        })
        game.hero.pos = seat.approach
        game.hero.heading = heading(from: seat.approach, to: seat.at)
        game.motion.reset(seat.approach, floor: game.world.floor(seat.approach.x, seat.approach.z))
        game.update(1.0 / 60, GameInput(), now: 0)
        press(game, "Descansar")
        XCTAssertTrue(game.rest.isActive)
        for _ in 0..<200 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertEqual(game.rest.stage, .sit)
        // Fully seated: the camera goes down by 0.78 m less the height of this seat.
        XCTAssertEqual(game.rest.cameraTilt, 0.39, accuracy: 1e-9)
        XCTAssertTrue((0.1...0.45).contains(game.rest.cameraDrop), "\(game.rest.cameraDrop)")
        XCTAssertEqual(game.target?.label, "Levantar")
        press(game, "Levantar")
        for _ in 0..<60 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertFalse(game.rest.isActive)

        // The dry beach between the piers, looking at the lake.
        let spot = try XCTUnwrap(stride(from: 325.0, to: 335, by: 0.5).lazy.flatMap { z in [6.0, 9, 12, 40, 44].map { Vec2($0, z) } }.first {
            game.canStand($0) && game.skipping.canStart($0, feet: game.world.floor($0.x, $0.z), yaw: .pi)
        })
        game.hero.pos = spot
        game.hero.heading = 1
        (game.yaw, game.pitch) = (.pi, 0.14)
        game.motion.reset(spot, floor: game.world.floor(spot.x, spot.z))
        for _ in 0..<5 { game.update(1.0 / 60, GameInput(), now: 0) }
        press(game, "Quicar pedrinha")
        XCTAssertTrue(game.skipping.isBusy)
        var bounces = 0, seen = false
        for _ in 0..<400 where game.skipping.isBusy {
            game.update(1.0 / 60, GameInput(), now: 0)
            bounces += game.deeds.filter { $0.id == "stone:skip" }.count
            seen = seen || game.shore.stone != nil && !game.shore.foam.isEmpty
        }
        XCTAssertGreaterThan(bounces, 1)
        XCTAssertTrue(seen)
        XCTAssertEqual(game.skipping.record, game.skipping.last)
        XCTAssertTrue(game.notice.contains("quique"), game.notice)
    }
}
