// The whole village in one simulation, as the app builds it: baked solids, piers, loose things and people.
import Foundation
import XCTest
@testable import GTACore

final class GameVillageTests: XCTestCase {
    private func game() throws -> GameSimulation { try Self.game() }
    /// `region` opens the towns around the lake. `begins` starts the first mission.
    static func game(village: KeyValueStore? = nil, region: Bool = false, wide: Bool = false, begins: Bool = true, missions: [Episode] = [], save: Save = Save(now: 0, id: "teste")) throws -> GameSimulation {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let world = try Cafarnaum(meta: Repo.data("public/world/cafarnaum.json"), heights: Repo.data("public/world/cafarnaum-heights.json"),
                                  episode: Repo.data("src/data/mc-pescadores.json"), scenery: file.get(), region: wide ? Lake.wideFiles : region ? Lake.files : nil)
        var plan = try StreetPlan(json: Repo.data("ios/Dados/ruas.json"), terrain: world.terrain, homes: world.homes, routes: world.routes)
        if let galilee = world.galilee { plan = StreetPlan(plan, in: galilee) }
        plan = StreetPlan(plan, in: world)
        let people = Townspeople(plan, catalog: People.catalog, physics: world.physics)
        people.portraits = Set(PersonCatalog.cast)
        let objects = ObjectPhysics(land: world.physics, layout: try ObjectLayout.everywhere(world))
        let decoder = JSONDecoder()
        let g = GameSimulation(world, save: save, objects: objects, people: people, village: village,
                               bible: try decoder.decode(BibleData.self, from: Repo.data("src/data/biblia-cronologica.json")),
                               lesson: try decoder.decode(TeachingData.self, from: Repo.data("src/data/mc-ensino.json")), place: plan.teaching, missions: missions)
        if begins { g.begin() }
        return g
    }

    /// The lists of shapes are read once, for the scenery. What the game goes on asking for stays.
    func testTheGameKeepsNoListsOfShapes() throws {
        guard let file = try SceneryTests.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let world = try Self.game(region: true).world, built = world.built
        let before = world.dressing, after = built.dressing
        XCTAssertGreaterThan(before.chunks(file, first: 0).instances.count, 100_000)
        XCTAssertGreaterThan(before.plants.values.reduce(0) { $0 + $1.count }, 10_000)
        XCTAssertTrue(after.lists.isEmpty && after.plants.isEmpty)
        XCTAssertEqual(after.solids.count, before.solids.count)
        XCTAssertEqual(after.floors.count, before.floors.count)
        XCTAssertEqual(after.footing.count, before.footing.count)
        XCTAssertEqual(after.labours.count, before.labours.count)
        XCTAssertEqual(after.monuments.count, before.monuments.count)
        XCTAssertEqual(built.stalls.count, world.stalls.count)
        print("listas do cenário:", before.lists.values.reduce(0) { $0 + $1.count }, "peças,", before.plants.values.reduce(0) { $0 + $1.count }, "plantas")
    }

    private func put(_ g: GameSimulation, _ p: Vec2, _ heading: Double) {
        g.hero.pos = p
        g.hero.heading = heading
        g.yaw = heading
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        g.update(1.0 / 60, GameInput(), now: 1)
    }

    private func run(_ g: GameSimulation, _ seconds: Double, forward: Double = 0, action: Bool = false, climb: Bool = false, until: () -> Bool = { false }) {
        for i in 0..<Int(seconds * 60) where !until() {
            var input = GameInput()
            input.moveY = forward
            input.action = action && i == 0
            input.jump = climb && g.motion.button == .climb
            g.update(1.0 / 60, input, now: 1)
        }
    }

    func testTheMapFindsWhatEachCraftNeeds() throws {
        let g = try game()
        for d in [VillageTasks.Destination.grains, .well, .mill, .oven, .potter, .fruit, .bakery, .worktable, .pier, .mat, .lamp] {
            let pin = try XCTUnwrap(VillageMap.pin(d, g), d.rawValue)
            XCTAssertLessThan(distance(pin.at, g.hero.pos), 420, d.rawValue)
            XCTAssertTrue(pin.at.x.isFinite && !pin.label.isEmpty)
        }
        XCTAssertNil(VillageMap.pin(.delivery, g))
        let house = g.world.homes[7]
        XCTAssertEqual(VillageMap.pick(Vec2(house.plan.x, house.plan.z), g, pointsPerMetre: 4)?.label, "Casa 8")
        XCTAssertEqual(VillageMap.pick(Vec2(house.plan.x, house.plan.z), g, pointsPerMetre: 0.2)?.label, "Meu destino", "from afar a tap does not choose one house")
        XCTAssertNil(VillageMap.pick(Vec2(5000, 0), g, pointsPerMetre: 4))
        XCTAssertEqual(VillageMap.pick(g.hero.pos, g, pointsPerMetre: 4)?.label, "Meu destino")
    }

    /// Presses the button until it offers this, as the player does with the choice next to it.
    private func choose(_ g: GameSimulation, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget(); run(g, 1.0 / 60) }
        XCTAssertEqual(g.target?.label, label, file: file, line: line)
    }

    func testAFishIsCaughtWithTheNetAtTheEndOfThePier() throws {
        let g = try game(), spot = try XCTUnwrap(g.fishing).spot, coins = g.life.trade.coins
        put(g, Vec2(spot.x, spot.z + 0.4), .pi)
        choose(g, "Lançar a rede")
        run(g, 1.0 / 60, action: true)
        XCTAssertEqual(g.deeds.map(\.id), ["harbor:net"])
        XCTAssertEqual(g.fishing?.phase, .casting)
        run(g, 6) { g.fishing?.phase == .full }
        XCTAssertEqual(g.target?.label, "Puxar agora!")
        run(g, 1.0 / 60, action: true)
        XCTAssertEqual(g.life.trade.coins, coins + 2)
        XCTAssertEqual(g.notice, "Três peixes na rede! Você recebeu duas moedas. Ofício concluído · Pesca no cais")
        run(g, 2)
        XCTAssertEqual(g.fishing?.phase, .idle)
    }

    func testAJarIsCarriedFromTheTableToTheGroundAndStaysThere() throws {
        let store = MemoryStore(), g = try Self.game(village: store), work = try XCTUnwrap(g.handwork), table = work.bench.tables[0]
        put(g, table.approach, heading(from: table.approach, to: Vec2(table.x, table.z)))
        let jar = try XCTUnwrap(work.bench.items.first { $0.kind == .jar && $0.table == 0 })
        g.hero.heading = heading(from: g.hero.pos, to: jar.place)
        run(g, 1.0 / 60)
        choose(g, "Pegar jarro")
        run(g, 1.0 / 60, action: true)
        XCTAssertTrue(g.carrying)
        run(g, 0.5)
        let shown = try XCTUnwrap(work.drawn(around: g.hero.pos, within: 5).first { $0.kind == .jar && !$0.resting })
        near(shown.at.y, g.motion.y + 1.045 - WorkKind.jar.shape.grip, 1e-6)
        // A second load, the net and the errand of the potter wait for free hands.
        XCTAssertFalse(work.canTrade(.potter))
        XCTAssertTrue(work.canTrade(.fruit))
        XCTAssertTrue(g.objects!.hands.prompts(g.hero, feet: g.motion.y).isEmpty || g.target?.label != "Pegar")
        g.hero.heading += .pi
        run(g, 1.0 / 60)
        choose(g, "Pôr no chão")
        run(g, 1.0 / 60, action: true)
        run(g, 0.5)
        XCTAssertFalse(g.carrying)
        XCTAssertLessThan(distance(jar.place, g.hero.pos), 0.8)
        // The next visit finds it there.
        let again = try Self.game(village: store)
        near(again.handwork!.bench.items[jar.id].place, jar.place, 1e-9)
        XCTAssertEqual(again.handwork!.bench.items[jar.id].mode, .rest)
    }

    func testHeWalksToTheEndOfThePierAndClimbsBackFromTheWater() throws {
        let g = try game(), pier = try XCTUnwrap(g.world.quay).deck(-3.65, 345)
        XCTAssertEqual(try XCTUnwrap(pier), 0.61, accuracy: 0.02)
        put(g, Vec2(-3.65, 326), .pi)
        run(g, 40, forward: 1) { g.hero.pos.z > 352 }
        XCTAssertGreaterThan(g.hero.pos.z, 352, "stopped at \(g.hero.pos)")
        near(g.motion.y, 0.61, 0.02)
        XCTAssertTrue(g.motion.standing)
        // Off the end, a few strokes, and back.
        run(g, 20, forward: 1) { g.motion.swimming }
        XCTAssertTrue(g.motion.swimming, "at \(g.hero.pos), y \(g.motion.y)")
        run(g, 1, forward: 1)
        g.yaw = heading(from: g.hero.pos, to: Vec2(-3.65, 350))
        run(g, 20, forward: 1, climb: true) { g.motion.climbing }
        XCTAssertTrue(g.motion.climbing, "at \(g.hero.pos)")
        run(g, 5)
        XCTAssertTrue(g.motion.standing)
        XCTAssertNotNil(g.world.quay?.deck(g.hero.pos.x, g.hero.pos.z))
        near(g.motion.y, 0.61, 0.02)
    }

    func testHeClimbsADryStoneWall() throws {
        let g = try game()
        XCTAssertGreaterThan(g.world.walls.walls.count, 20)
        var climbed = 0
        for w in g.world.walls.walls {
            for side in [1.0, -1.0] {
                let p = Vec2(w.x + sin(w.rot) * (w.hz + 1.1) * side, w.z + cos(w.rot) * (w.hz + 1.1) * side)
                guard (0.7...1.5).contains(w.top - g.world.physics.heightAt(p.x, p.z)), g.canStand(p) else { continue }
                put(g, p, heading(from: p, to: Vec2(w.x, w.z)))
                run(g, 4, forward: 0.5, climb: true) { g.motion.climbing }
                if !g.motion.climbing { continue }
                run(g, 3) { g.motion.standing }
                near(g.motion.y, w.top, 0.03, "wall at \(w.x), \(w.z)")
                climbed += 1
            }
        }
        XCTAssertGreaterThan(climbed, 10)
        print("climbed \(climbed) sides of \(g.world.walls.walls.count) walls")
    }

    func testHeTakesAJarOfTheStreetAndThrowsIt() throws {
        let g = try game(), objects = try XCTUnwrap(g.objects)
        var tried = 0
        for p in ObjectLayoutProbe.places(.jar).prefix(60) {
            let from = Vec2(p.x, p.z + 0.8)
            guard g.canStand(from) else { continue }
            put(g, from, 0)
            run(g, 0.2)
            guard case .object(.take(let i))? = g.action else { continue }
            tried += 1
            let before = objects[i].position
            run(g, 1.5, action: true)
            XCTAssertTrue(objects.hands.carrying)
            guard case .object? = g.action else { XCTFail("nothing to do with a jar in his arms"); continue }
            XCTAssertGreaterThan(objects[i].position.y, before.y + 0.2)
            run(g, 3, action: true)
            XCTAssertFalse(objects.hands.carrying)
            if tried == 3 { return }
        }
        XCTFail("only \(tried) jars could be taken")
    }

    func testThePiecesOfAThingFollowItsBody() throws {
        let g = try game(), objects = try XCTUnwrap(g.objects), file = try XCTUnwrap(SceneryTests.file).get()
        XCTAssertEqual(MemoryLayout<SceneryInstance>.stride, SceneryFile.instanceStride)
        let pieces = try LoosePieces(file, g.world.dressing, objects)
        XCTAssert((0..<objects.count).allSatisfy { pieces.pieceCount($0) > 0 && pieces.nearest($0) == 0 })
        XCTAssertTrue(pieces.follow(objects.takeChanges(), objects).isEmpty)
        // Carried to another place, every piece keeps its place in the object.
        var offered: Int?
        for p in ObjectLayoutProbe.places(.jar) where offered == nil && g.canStand(Vec2(p.x, p.z + 0.8)) {
            put(g, Vec2(p.x, p.z + 0.8), 0)
            run(g, 0.2)
            if case .object(.take(let i))? = g.action { offered = i }
        }
        let i = try XCTUnwrap(offered)
        _ = pieces.follow(objects.takeChanges(), objects)
        let before = objects[i]
        run(g, 2, forward: 0.4, action: true)
        let changes = objects.takeChanges(), hidden = pieces.follow(changes, objects)
        XCTAssertTrue(changes.contains(i))
        XCTAssertEqual(hidden.count, changes.reduce(0) { $0 + pieces.pieceCount($1) })
        XCTAssert(hidden.allSatisfy { $0.instance.scale.x == 0 && $0.instance.scale.w > 0 })
        XCTAssertTrue(pieces.follow([i], objects).isEmpty, "hidden once")
        let shown = pieces.drawn(objects, hero: g.hero.pos, detail: 1, limit: 512), now = objects[i]
        XCTAssertGreaterThan(shown.instances.count, 0)
        XCTAssertEqual(shown.runs.last?.instances.upperBound, shown.instances.count)
        let turn = now.transform, back = Mat4(translation: Float3(0, 0, 0), rotation: Float4(-Float(before.rotation.x), -Float(before.rotation.y), -Float(before.rotation.z), Float(before.rotation.w)), scale: Float3(1, 1, 1))
        let raw = file.body.subdata(in: file.instances)
        for h in hidden where h.instance.scale.w == UInt16(i + 1) {
            let own = raw.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: h.index * 32, as: SceneryInstance.self) }
            let at = turn.point(back.point(Float3(own.x - Float(before.position.x), own.y - Float(before.position.y), own.z - Float(before.position.z))))
            let twin = shown.instances.first { abs($0.x - at.x) < 1e-3 && abs($0.y - at.y) < 1e-3 && abs($0.z - at.z) < 1e-3 && $0.color == own.color }
            if file.chunks.first(where: { $0.isMovable && ($0.instanceStart..<$0.instanceStart + $0.instanceCount).contains(h.index) })!.near == 0 { XCTAssertNotNil(twin) }
        }
        // A new journey puts it back.
        objects.reset()
        let again = pieces.follow(objects.takeChanges(), objects)
        XCTAssertEqual(again.count, hidden.count)
        XCTAssert(again.allSatisfy { $0.instance.scale.x != 0 })
        XCTAssertTrue(pieces.drawn(objects, hero: g.hero.pos, detail: 1, limit: 512).instances.isEmpty)
    }

    func testHeGrindsBakesSellsAndRests() throws {
        let g = try game(), market = try XCTUnwrap(g.market)
        /// Stands where the thing is offered and presses.
        func use(_ action: GameSimulation.Action, near p: Vec2) {
            for k in 0..<48 {
                let a = Double(k) * .pi / 8, r = 0.7 + Double(k / 16) * 0.3, spot = Vec2(p.x + sin(a) * r, p.z - cos(a) * r)
                guard g.canStand(spot) else { continue }
                put(g, spot, heading(from: spot, to: p))
                for _ in 0..<6 where g.hasChoice && g.action != action { g.switchTarget() }
                if g.action == action { return run(g, 0.05, action: true) }
            }
            XCTFail("\(action) was never offered")
        }
        func fixture(_ kind: Fixture.Kind) {
            let home = g.world.homes.first { h in h.fixtures.contains { $0.kind == kind } }!, f = home.fixtures.first { $0.kind == kind }!
            use(.fixture(kind, home.id), near: buildingPoint(home.plan, f.x, f.z))
        }
        fixture(.mill)
        XCTAssertEqual(g.life.job?.kind, .mill)
        run(g, 2.2)
        XCTAssertEqual(g.life.bag.flour, 1)
        fixture(.oven)
        run(g, 4.2)
        XCTAssertEqual(g.life.bag.bread, 1, g.notice)
        let bakery = try XCTUnwrap(market.stations.first { $0.kind == .bakery }), coins = g.life.trade.coins
        use(.station(bakery.id), near: bakery.at)
        XCTAssertEqual(g.life.trade.coins, coins + 1)
        XCTAssertEqual(g.life.bag.bread, 0)
        fixture(.mat)
        XCTAssertEqual(g.life.period, .sunset)
    }

    func testFireAndTheMillFollowTheWorkOfTheHouse() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let g = try game(), scenery = try file.get(), hearths = try Hearths(scenery, homes: g.world.homes), life = g.life
        let home = g.world.homes.first { h in h.fixtures.contains { $0.kind == .lamp } }!, lamp = home.fixtures.first { $0.kind == .lamp }!
        let at = buildingPoint(home.plan, lamp.x, lamp.z)
        func names(_ hero: Vec2) -> [String: Int] {
            let d = hearths.drawn(life, hero: hero, time: 3, range: 39, limit: 768)
            XCTAssertEqual(d.runs.last?.instances.upperBound ?? 0, d.instances.count)
            return Dictionary(uniqueKeysWithValues: d.runs.map { (scenery.chunks[$0.chunk].name, $0.instances.count) })
        }
        // Most houses begin with a lamp burning.
        if life.lamps.contains(home.id) { life.use(.lamp, home.id) }
        let others = names(at)["Casa / flame"] ?? 0
        XCTAssertNil(hearths.light(life, hero: at, time: 3))
        life.use(.lamp, home.id)
        XCTAssertEqual(names(at)["Casa / flame"], others + 1)
        let light = try XCTUnwrap(hearths.light(life, hero: at, time: 3))
        near(Double(light.at.y), home.plan.y + 1.017, 1e-4)
        XCTAssertNil(hearths.light(life, hero: Vec2(at.x + 60, at.z), time: 3), "through the walls")
        // A lamp of a scene in the street: its stand, its flame and its light, but none of it in the house beside it.
        let street = Vec2(-9, 189), one = StageLamp(at: Point3(Vec2(street.x + 1.5, street.z), y: 3), heading: 0)
        let shown = hearths.drawn(life, hero: street, time: 3, range: 39, limit: 768, stands: [one])
        XCTAssertEqual(shown.instances.count, hearths.drawn(life, hero: street, time: 3, range: 39, limit: 768).instances.count + 2)
        XCTAssertEqual(shown.runs.first.map { scenery.chunks[$0.chunk].name }, "Casa / lamp")
        XCTAssertNotNil(hearths.light(life, hero: street, time: 3, stands: [one]))
        XCTAssertNil(hearths.light(life, hero: street, time: 3))
        life.use(.lamp, home.id)
        XCTAssertNil(hearths.light(life, hero: at, time: 3, stands: [one]))
        life.use(.lamp, home.id)

        let miller = g.world.homes.first { h in h.fixtures.contains { $0.kind == .mill } }!, mill = miller.fixtures.first { $0.kind == .mill }!
        let stone = buildingPoint(miller.plan, mill.x, mill.z)
        XCTAssertNil(names(stone)["Casa / kernels"])
        XCTAssertEqual(names(stone)["Casa / rotor"], names(stone)["Casa / lever"])
        life.use(.mill, miller.id)
        XCTAssertEqual(names(stone)["Casa / kernels"], 1)
        near(Hearths.millAngle(1, 0.5), 1 + .pi)
        near(Hearths.millAngle(1, 1), 1 + 2 * .pi)
        // Lamps outside burn at dusk and at night, never in the morning.
        XCTAssertEqual(Hearths.glow(DayLight(), time: 3), Float3(0, 0, 0))
        let night = Hearths.glow(DayLight(.night), time: 3)
        XCTAssertGreaterThan(night.x, 1.2)
        XCTAssertGreaterThan(night.z, 0.4)
        XCTAssertGreaterThan(hearths.pierHalos(night.z, hero: Vec2(-3.65, 338)).count, 3)
        XCTAssertEqual(Set(scenery.chunks.map(\.glow)), [0, 1, 2, 3])
        for v in [1, 0.56, 0.38, 1.0837] as [Float] { XCTAssertEqual(halfFloat(v), Float16(v).bitPattern, accuracy: 1) }
    }

    func testPeopleAnswerAndMakeWay() throws {
        let g = try game(), people = try XCTUnwrap(g.people), stall = Street.complete.market[2].approach
        put(g, stall, 0)
        run(g, 0.5)
        let r = try XCTUnwrap(people.crowd.near.first { $0.partner == nil && $0.station == nil && $0.walks })
        put(g, Vec2(r.pos.x, r.pos.z + 1.3), 0)
        for _ in 0..<120 {
            g.hero.heading = heading(from: g.hero.pos, to: r.pos)
            run(g, 1.0 / 60)
            // A stall within reach comes first. The player can choose the person.
            for _ in 0..<4 { if case .talk? = g.action { break } else { g.switchTarget() } }
            if case .talk? = g.action { break }
        }
        guard case .talk(let id)? = g.action else { return XCTFail("offered \(String(describing: g.target?.label))") }
        XCTAssertEqual(g.target?.label.hasPrefix("Falar · "), true)
        run(g, 0.1, action: true)
        let first = try XCTUnwrap(g.talk.current)
        XCTAssertTrue(first.text.hasPrefix("A paz esteja com você."), first.text)
        XCTAssertEqual(people.crowd.people[id].gesture, .greet)
        run(g, 6)
        XCTAssertNil(g.talk.current)
        // Walking into somebody: he apologises and is answered.
        var lines: [SpokenLine] = []
        for _ in 0..<(60 * 60) {
            guard let near = people.crowd.near.first else { break }
            g.yaw = heading(from: g.hero.pos, to: near.pos)
            run(g, 1.0 / 60, forward: 1)
            if let l = g.talk.current, lines.last != l { lines.append(l) }
            if lines.count == 2 { break }
        }
        XCTAssertEqual(lines.first?.speaker, "Você")
        XCTAssertEqual(lines.count, 2)
        XCTAssertNotEqual(lines.last?.speaker, "Você")
    }

    func testTheFirstMissionWithEverythingInPlace() throws {
        let g = try game(), goal = g.world.goals[0].at, route = Journey.route(g.world.routes, player: g.hero.pos, goal: goal)
        var next = 1, done: [MissionEvent] = [], frames = 0
        let start = Date()
        while frames < 200 * 60 && done.isEmpty {
            if distance(g.hero.pos, route[next]) < 1.5 && next < route.count - 1 { next += 1 }
            g.yaw = heading(from: g.hero.pos, to: route[next])
            var input = GameInput()
            input.moveY = 1
            input.run = true
            done = g.update(1.0 / 60, input, now: 5000)
            _ = g.camera(portrait: true)
            frames += 1
        }
        XCTAssertEqual(done, [.missionDone(0), .missionStart(1)], "stopped at \(g.hero.pos)")
        print("\(frames) frames, \(1000 * Date().timeIntervalSince(start) / Double(frames)) ms each in a debug build")
    }
}

enum ObjectLayoutProbe {
    static func places(_ kind: ObjectKind) -> [Vec2] {
        try! ObjectLayout.cafarnaum().placements.filter { $0.kind == kind }.map { Vec2($0.center.x, $0.center.z) }
    }
}
