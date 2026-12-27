// The four that he calls. The bodies are private: without the files of ios/PrivateAssets those tests are skipped.
import XCTest
@testable import GTACore

final class DiscipleTests: XCTestCase {
    static let clips = ["simao": "simao-walk-r11", "andre": "walk", "tiago": "walk", "joao": "walk"]

    static func model(_ name: String) throws -> SkinnedModel {
        guard let data = try? Repo.data("ios/PrivateAssets/\(name)-medio.glb") else { throw XCTSkip("sem o corpo privado de \(name)") }
        return try SkinnedModel(glb: data, walk: clips[name]!)
    }

    /// Every layer of the hero's body also fits them, and nobody floats or sinks in any of these moments.
    func testBodiesStandWalkRunAndInvite() throws {
        for name in ["simao", "andre", "tiago", "joao"] {
            let model = try Self.model(name), body = try XCTUnwrap(HeroBody(model) { _, _ in 0 }, name)
            near(model.clip.duration, 7.0 / 3, 1e-6, name)
            XCTAssertGreaterThan(model.standingHeight, 1.6, name)
            XCTAssertLessThan(model.standingHeight, 1.9, name)
            XCTAssertLessThan(body.points.wrists[0].x, body.points.wrists[1].x, "\(name): a esquerda à esquerda de quem olha para o norte")
            var s = HeroPoseState(), at = 0.0
            for (speed, seconds) in [(0.0, 1.0), (1.2, 3.0), (4.4, 3.0), (0.0, 1.5)] {
                for i in 0..<Int(seconds * 30) {
                    at -= speed / 30
                    s.position = Point3(x: 0, y: 0, z: at)
                    s.motion.speed = speed
                    let joints = body.pose(1.0 / 30, s)
                    guard i > 20, i % 7 == 0 else { continue }
                    var low = Float.infinity
                    for v in model.vertices { low = min(low, SkinnedModel.skin(v, joints).y) }
                    XCTAssertLessThan(abs(low), speed > 2 ? 0.13 : 0.05, "\(name) \(speed) \(i)")
                }
            }
            s.gesture = HandGesture(reach: 0.8, lift: 0.5)
            for _ in 0..<20 { _ = body.pose(1.0 / 30, s) }
            let grip = try XCTUnwrap(body.points.grip)
            XCTAssertLessThan(grip.z - at, -0.3, name)
        }
    }

    /// The game with the four and `mission` missions behind him.
    static func game(mission: Int, at p: Vec2, looking h: Double, walks: WalkLibrary? = nil) throws -> GameSimulation {
        let g = try GameVillageTests.game(region: false, begins: true)
        g.gather(try Dictionary(uniqueKeysWithValues: Disciple.Name.allCases.map { ($0, try model($0.rawValue)) }), walks: walks)
        g.missions = MissionState(restoring: g.world.episode, goals: g.world.goals, missionsDone: mission)
        g.hero.pos = p
        g.hero.heading = h
        g.yaw = h
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        _ = g.update(1.0 / 60, GameInput(), now: 1)
        return g
    }
    @discardableResult
    private func run(_ g: GameSimulation, _ seconds: Double, _ input: GameInput = GameInput(), each: () -> Void = {}) -> [MissionEvent] {
        var events: [MissionEvent] = []
        for _ in 0..<Int(seconds * 60) { events += g.update(1.0 / 60, input, now: 1); each() }
        return events
    }

    /// The net opens over the water, comes down, is hauled in and thrown again, always between the hands and the bed of the lake.
    func testNetIsThrownAndHauledIn() throws {
        let p = Vec2(-204.5, 433.8), g = try Self.game(mission: 1, at: p, looking: 1.67), calling = try XCTUnwrap(g.calling)
        let simao = try XCTUnwrap(calling[.simao]), depth = -g.world.terrain.heightAt(simao.pos)
        XCTAssertGreaterThan(depth, 0.12)
        XCTAssertLessThan(depth, 0.3)
        var widest = 0.0, highest = -1.0, most = 0, foam = 0
        run(g, CastRound.whole + 1) {
            let now = calling.picture(eye: p, fine: true)
            let xs = now.nets.map { Double($0.bx) }, ys = now.nets.map { Double($0.by) }
            widest = max(widest, (xs.max() ?? 0) - (xs.min() ?? 0))
            highest = max(highest, ys.max() ?? -1)
            most = max(most, now.nets.count)
            foam = max(foam, now.foam.count)
            XCTAssertGreaterThan(ys.min() ?? 0, -0.6)
        }
        XCTAssertGreaterThan(widest, 3.8)
        XCTAssertGreaterThan(highest, 1.6)
        XCTAssertGreaterThan(foam, 800)
        XCTAssertGreaterThan(calling.splash.age, 1)
    }

    /// Mark 1:18: they leave the net and go to him, and from then on they walk with him.
    func testBrothersLeaveTheNetAndFollow() throws {
        let p = Vec2(-204.5, 433.8), g = try Self.game(mission: 1, at: p, looking: 1.67), calling = try XCTUnwrap(g.calling)
        run(g, 1)
        XCTAssertEqual(g.target?.action, .call)
        var press = GameInput()
        press.action = true
        let events = run(g, 1.0 / 60, press)
        XCTAssertTrue(events.contains(.follow(["simao", "andre"])))
        var top = 0.0, drops = 0
        run(g, 5) { top = max(top, calling[.simao]!.speed); drops = max(drops, calling.picture(eye: p, fine: false).drops.count) }
        for name in [Disciple.Name.simao, .andre] {
            let d = try XCTUnwrap(calling[name]), gap = distance(d.pos, g.hero.pos)
            XCTAssertGreaterThan(gap, 1.4)
            XCTAssertLessThan(gap, 2.9)
            XCTAssertLessThan(abs(turnBetween(d.heading, heading(from: d.pos, to: g.hero.pos))), 0.4)
        }
        XCTAssertGreaterThan(top, 2.5)
        XCTAssertGreaterThan(drops, 8)
        XCTAssertNotNil(calling.round.dropped)
        run(g, 1.5)
        // Along the beach, then a turn, then he runs.
        for (turn, seconds, running) in [(3.6, 6.0, false), (4.4, 5.0, true), (1.0, 5.0, true)] {
            g.yaw = turn
            var walk = GameInput()
            (walk.moveY, walk.run) = (1, running)
            var last = [calling[.simao]!.pos, calling[.andre]!.pos]
            run(g, seconds, walk) {
                let now = [calling[.simao]!.pos, calling[.andre]!.pos]
                for (a, b) in zip(last, now) { XCTAssertLessThan(distance(a, b), 0.12, "nobody jumps") }
                last = now
            }
            // At full speed they stay with him.
            if running { for d in last { XCTAssertLessThan(distance(d, g.hero.pos), 2.4) } }
        }
        run(g, 4)
        for name in [Disciple.Name.simao, .andre] {
            let d = calling[name]!, gap = distance(d.pos, g.hero.pos)
            XCTAssertLessThan(gap, 3, name.rawValue)
            XCTAssertGreaterThan(gap, 0.7, name.rawValue)
            XCTAssertEqual(d.speed, 0, accuracy: 0.05)
        }
    }

    /// In the owner's film they wade out before they run: water at the knee takes a third of the speed, a wet sole nothing.
    func testWaterSlowsWhoeverRunsInIt() throws {
        let g = try Self.game(mission: 2, at: Vec2(-204.5, 433.8), looking: 1.67), d = try XCTUnwrap(g.calling?[.simao])
        func speed(in water: Double) -> Double {
            (d.water, d.velocity) = (water, Vec2(0, 0))
            for _ in 0..<120 { d.steer(Vec2(4.35, 0), grip: 7, 1.0 / 60) }
            return d.speed
        }
        XCTAssertEqual(speed(in: 0), 4.35, accuracy: 0.01)
        XCTAssertGreaterThan(speed(in: 0.03), 4.3)
        XCTAssertGreaterThan(speed(in: 0.45), 2.6)
        XCTAssertLessThan(speed(in: 0.45), 3.2)
        XCTAssertLessThan(speed(in: 0.9), 2.2)
    }

    /// Called, they break into a run with the first step. Having stopped, they set off again as somebody who stood and then walks, not with the
    /// recording of the stop or of a run.
    func testTheySetOffAsTheyMean() throws {
        let g = try Self.game(mission: 1, at: Vec2(-204.5, 433.8), looking: 1.67, walks: try Walks.library.get()), calling = try XCTUnwrap(g.calling), two = [calling[.simao]!, calling[.andre]!]
        run(g, 1)
        var press = GameInput(), walk = GameInput()
        press.action = true
        walk.moveY = 0.8
        run(g, 1.0 / 60, press)
        var ran = [false, false]
        func each(_ look: (Int, Disciple, MotionChoice.Kind) -> Void) { for (i, d) in two.enumerated() { if let gait = d.body.gait { look(i, d, gait.walk.kind) } } }
        run(g, 5) {
            each { i, d, kind in
                if ran[i] || d.speed < 1.4 { return }
                ran[i] = true
                XCTAssertEqual(kind, .start, "\(d.name)")
            }
        }
        XCTAssertEqual(ran, [true, true])
        // They came up to him, and he waits until they stand.
        run(g, 4)
        run(g, 3, walk) { each { _, d, kind in if d.speed > 0.1 { XCTAssertTrue([.setoff, .walk, .corner].contains(kind), "\(d.name) \(d.speed) \(kind)") } } }
        XCTAssertGreaterThan(two[0].speed, 1)
        each { _, d, kind in if d.speed > 1 { XCTAssertEqual(kind, .walk, "\(d.name)") } }
    }

    /// Mark 1:20: over the rail of the boat, while their father and the hired men stay.
    func testSonsOfZebedeeLeaveTheBoat() throws {
        let p = Vec2(-366.4, 531.9), g = try Self.game(mission: 2, at: p, looking: -0.8), calling = try XCTUnwrap(g.calling)
        XCTAssertEqual(calling[.simao]!.duty, .following)
        XCTAssertLessThan(distance(calling[.simao]!.pos, p), 3)
        run(g, 1)
        XCTAssertEqual(g.target?.action, .call)
        XCTAssertGreaterThan(calling[.tiago]!.y, 0.1)
        XCTAssertEqual(calling.picture(eye: p, fine: true).people.count, 3)
        var press = GameInput()
        press.action = true
        _ = run(g, 1.0 / 60, press)
        var high = 0.0
        run(g, 6) { high = max(high, calling[.joao]!.y) }
        XCTAssertGreaterThan(high, 0.7)
        for name in [Disciple.Name.tiago, .joao] {
            let d = calling[name]!
            XCTAssertLessThan(distance(d.pos, g.hero.pos), 2.9)
        }
        XCTAssertEqual(calling.picture(eye: p, fine: true).people.count, 3)
        // Nobody walks through the hull.
        let boat = calling.boat, start = Vec2(p.x, p.z), dx = boat.pose.x - p.x, dz = boat.pose.z - p.z
        var at = start
        for _ in 0..<200 { at = g.world.physics.moveBody(at, dx: dx / 150, dz: dz / 150, feetY: g.world.floor(at.x, at.z), grounded: true) }
        XCTAssertFalse(boat.holds(at.x, at.z, pad: -0.05))
        XCTAssertLessThan(distance(at, start), hypot(dx, dz))
    }

    /// Taken up again in any room of the houses by the lake, nobody appears inside the hero, and nobody stays there.
    func testNobodyStandsInsideTheHero() throws {
        var rooms = [Vec2(-360, 520)]
        let world = try Self.game(mission: 2, at: rooms[0], looking: 0).world
        for h in world.homes where rooms.count < 14 {
            let p = Vec2(h.plan.x, h.plan.z)
            if distance(p, rooms[0]) < 260, !world.physics.blocked(p.x, p.z) { rooms.append(p) }
        }
        XCTAssertGreaterThan(rooms.count, 6)
        for (n, room) in rooms.enumerated() {
            let g = try Self.game(mission: 2, at: room, looking: Double(n)), calling = try XCTUnwrap(g.calling), two = [calling[.simao]!, calling[.andre]!]
            for d in two { XCTAssertGreaterThan(distance(d.pos, g.hero.pos), 0.6, "\(d.name) in \(room)") }
            run(g, 3)
            for d in two { XCTAssertGreaterThan(distance(d.pos, g.hero.pos), 0.5, "\(d.name) in \(room) later") }
            // Put on the same spot, they part.
            two[0].pos = g.hero.pos
            run(g, 1.5)
            XCTAssertGreaterThan(distance(two[0].pos, g.hero.pos), 0.4, "\(room) apart")
        }
    }
}
