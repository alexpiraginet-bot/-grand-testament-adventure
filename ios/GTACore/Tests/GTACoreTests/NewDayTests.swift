// What an hour and a night do to the village, played through the game: the streets, the stalls, the things that fell, the weather, the
// housework and the record.
import Foundation
import XCTest
@testable import GTACore

final class NewDayTests: XCTestCase {
    private func run(_ g: GameSimulation, _ seconds: Double, step: Double = 1.0 / 60, _ stick: Vec2 = Vec2(0, 0), action: Bool = false, until: () -> Bool = { false }) {
        for i in 0..<max(1, Int(seconds / step)) where !until() {
            var input = GameInput()
            (input.moveX, input.moveY, input.action) = (stick.x, stick.z, action && i == 0)
            g.update(step, input, now: 1)
            _ = g.camera(portrait: false)
        }
    }

    private func put(_ g: GameSimulation, _ p: Vec2, facing q: Vec2) {
        (g.hero.pos, g.hero.heading) = (p, heading(from: p, to: q))
        g.yaw = g.hero.heading
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        run(g, 0.1)
    }

    private func press(_ g: GameSimulation, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<16 where g.target?.label != label { g.switchTarget(); run(g, 1.0 / 60) }
        XCTAssertEqual(g.target?.label, label, file: file, line: line)
        run(g, 1.0 / 60, action: true)
    }

    /// Beside something of his house, in the metres of its plan.
    private func stand(_ g: GameSimulation, _ x: Double, _ z: Double, facing fx: Double, _ fz: Double) throws {
        let plan = try XCTUnwrap(g.world.home).plan
        put(g, buildingPoint(plan, x, z), facing: buildingPoint(plan, fx, fz))
    }

    private func sleep(_ g: GameSimulation) throws {
        let bed = try XCTUnwrap(g.bed)
        try stand(g, 1.7, -1.1, facing: HomeHouse.Bed.feet.x, HomeHouse.Bed.z)
        press(g, "Deitar-se")
        run(g, 40, until: { !bed.isActive })
        XCTAssertFalse(bed.isActive)
    }

    private func isOut(_ g: GameSimulation) -> Int { let c = g.people!.crowd; return c.people.prefix(c.villagers).filter { !c.isHome($0.id) }.count }

    // MARK: The streets

    func testAWholeDayGoesByInTheMarket() throws {
        let g = try GameVillageTests.game(begins: false)
        g.visit(resume: false, now: 1)
        let crowd = try XCTUnwrap(g.people).crowd, stalls = try XCTUnwrap(g.market).stations.filter { $0.merchant != nil }
        var counts: [Int: Int] = [:], open: [Int: Int] = [:], drawn: [Int: Int] = [:], names: [String] = [], last = g.light
        XCTAssertEqual(g.home.clock.day, 1)
        // One tenth of a second for each picture, from half past seven to nine on the next morning.
        run(g, 3000, step: 0.1, until: {
            let hour = Int(g.home.clock.hour)
            counts[hour] = isOut(g)
            open[hour] = stalls.filter { !crowd.isClosed($0) }.count
            drawn[hour] = g.people!.drawn.count
            if g.hourLabel != names.last { names.append(g.hourLabel) }
            XCTAssertGreaterThan(dot(last.direction, g.light.direction) + (min(last.power, g.light.power) < 0.1 ? 2 : 0), 0.999)
            last = g.light
            return g.home.clock.day == 2 && g.home.clock.hour > 9
        })
        XCTAssertEqual(g.home.clock.day, 2)
        XCTAssertEqual(names, ["Manhã", "Meio-dia", "Tarde", "Entardecer", "Noite", "Madrugada", "Amanhecer", "Manhã"])
        let all = crowd.villagers, noon = try XCTUnwrap(counts[12]), late = try XCTUnwrap(counts[23])
        XCTAssertGreaterThan(all, 30)
        XCTAssertGreaterThan(Double(noon), Double(all) * 0.97)
        XCTAssertLessThan(Double(late), Double(all) * 0.2)
        XCTAssertGreaterThan(late, 0, "somebody still goes by")
        XCTAssertGreaterThan(Double(try XCTUnwrap(counts[8])), Double(all) * 0.95, "and in the morning they are back")
        XCTAssertEqual(open[12], stalls.count)
        XCTAssertEqual(open[23], 0)
        XCTAssertEqual(open[8], stalls.count)
        XCTAssertLessThan(try XCTUnwrap(drawn[23]) * 3, try XCTUnwrap(drawn[12]))
        XCTAssertTrue(g.canStand(g.hero.pos))
        // Who went home stands in nobody's way.
        g.home.set(23)
        g.people?.isSettled = false
        run(g, 0.2)
        let r = try XCTUnwrap(crowd.people.prefix(crowd.villagers).first { crowd.isHome($0.id) })
        XCTAssertFalse(crowd.near.contains { $0 === r })
    }

    /// Nobody vanishes at his counter while the player looks at him.
    func testAMerchantWalksHomeAndComesBackInTheMorning() throws {
        let g = try GameVillageTests.game(begins: false)
        g.visit(resume: false, now: 1)
        let crowd = try XCTUnwrap(g.people).crowd
        run(g, 0.2)
        let stall = try XCTUnwrap(g.market?.stations.first { $0.merchant != nil && crowd.keepers[$0.id] != nil })
        let keeper = crowd.people[try XCTUnwrap(crowd.keepers[stall.id])], post = keeper.pos
        put(g, Vec2(stall.approach.x, stall.approach.z), facing: Vec2(stall.x, stall.z))
        for (hour, goesHome) in [(18.2, true), (6.0, false)] {
            g.home.set(hour)
            var last = keeper.pos, farthest = 0.0, steps = 0
            let wasHome = crowd.isHome(keeper.id)
            XCTAssertEqual(wasHome, !goesHome)
            run(g, 150, until: {
                if !crowd.isHome(keeper.id) && steps > 0 { XCTAssertLessThan(distance(last, keeper.pos), 0.06, "he does not jump") }
                steps = crowd.isHome(keeper.id) ? 0 : steps + 1
                last = keeper.pos
                farthest = max(farthest, distance(last, post))
                return crowd.isHome(keeper.id) == goesHome && !crowd.onTheWay.contains(keeper.id)
            })
            XCTAssertEqual(crowd.isHome(keeper.id), goesHome, "at \(hour)")
            XCTAssertGreaterThan(farthest, 2.5, "he went on his feet")
            XCTAssertLessThan(distance(keeper.pos, post), 1e-6)
            XCTAssertEqual(crowd.isClosed(stall), goesHome)
        }
    }

    /// The counters are cleared where nobody looks, and nothing is missing the next day.
    func testTheGoodsAreTakenInAtNight() throws {
        let g = try GameVillageTests.game(begins: false)
        g.visit(resume: false, now: 1)
        let objects = try XCTUnwrap(g.objects), house = try XCTUnwrap(g.home.house)
        put(g, buildingPoint(house.plan, 0.5, -1.4), facing: buildingPoint(house.plan, 0.5, -3))
        func missing() -> [Int] { (0..<objects.count).filter { objects[$0].isBroken } }
        g.home.set(12)
        run(g, 3)
        XCTAssertEqual(missing(), [])
        g.home.set(23)
        run(g, 6)
        let taken = missing()
        XCTAssertGreaterThan(taken.count, 60)
        XCTAssertTrue(taken.allSatisfy { objects[$0].kind != .stone })
        let before = taken.map { objects[$0].position }
        g.home.set(9)
        // One of the merchants comes out of his door in sight and has to walk first.
        run(g, 90, until: { missing().isEmpty })
        XCTAssertEqual(missing(), [])
        for (i, p) in zip(taken, before) { XCTAssertLessThan(abs(objects[i].position.y - p.y), 0.05) }
        // Before his eyes nothing moves.
        let market = try XCTUnwrap(g.market), stall = try XCTUnwrap(market.stations.first { $0.merchant != nil })
        put(g, Vec2(stall.approach.x, stall.approach.z), facing: Vec2(stall.x, stall.z))
        g.home.set(23)
        run(g, 3)
        XCTAssertFalse(missing().contains { distance(Vec2(objects[$0].position.x, objects[$0].position.z), Vec2(stall.x, stall.z)) < 1.4 })
        // Who opens the game at night finds the counter empty, also in front of him.
        let late = try GameVillageTests.game(begins: false)
        late.visit(resume: false, now: 1)
        late.home.set(23)
        put(late, Vec2(stall.approach.x, stall.approach.z), facing: Vec2(stall.x, stall.z))
        run(late, 0.3)
        let things = try XCTUnwrap(late.objects)
        XCTAssertTrue((0..<things.count).contains { things[$0].isBroken && distance(Vec2(things[$0].position.x, things[$0].position.z), Vec2(stall.x, stall.z)) < 1.4 })
    }

    /// Whoever walks past a cleared counter by night meets nothing there, and by day everything is there once.
    func testWhatWasTakenInIsNotThereUnseen() throws {
        let g = try GameVillageTests.game(begins: false)
        g.visit(resume: false, now: 1)
        let objects = try XCTUnwrap(g.objects), house = try XCTUnwrap(g.home.house)
        let stall = try XCTUnwrap(g.market?.stations.first { $0.merchant != nil }), away = buildingPoint(house.plan, 0.5, -1.4)
        func enters() { put(g, away, facing: buildingPoint(house.plan, 0.5, -3)); run(g, 6) }
        func comes() { put(g, Vec2(stall.approach.x, stall.approach.z), facing: Vec2(stall.x, stall.z)); run(g, 1) }
        enters()
        g.home.set(23)
        run(g, 6)
        let taken = objects.items.filter(\.isBroken)
        XCTAssertGreaterThan(taken.count, 60)
        comes()
        XCTAssertEqual(taken.filter { $0.body != nil }.count, 0, "taken in, and yet solid")
        enters()
        g.home.set(9)
        run(g, 90, until: { objects.items.allSatisfy { !$0.isBroken } })
        for _ in 0..<2 {
            comes()
            XCTAssertEqual(Set(objects.current.map(\.index)).count, objects.current.count, "twice in the engine")
            enters()
        }
    }

    func testAClosedStallSaysWhenItOpens() throws {
        let g = try GameVillageTests.game(begins: false)
        g.visit(resume: false, now: 1)
        let stall = try XCTUnwrap(g.market?.stations.first { $0.kind == .grains && $0.merchant != nil })
        g.home.set(22)
        put(g, Vec2(stall.approach.x, stall.approach.z), facing: Vec2(stall.x, stall.z))
        g.people?.isSettled = false
        run(g, 0.2)
        let before = g.life.bag.grain
        press(g, "Banca fechada")
        XCTAssertEqual(g.notice, "A banca abre depois do amanhecer.")
        XCTAssertEqual(g.life.bag.grain, before)
        g.home.set(9)
        g.people?.isSettled = false
        run(g, 0.2)
        XCTAssertNotEqual(g.target?.label, "Banca fechada")
        g.market?.use(stall.id)
        XCTAssertEqual(g.life.bag.grain, before + 2)
    }

    // MARK: The night

    func testANightPutsTheVillageBackInOrder() throws {
        let store = MemoryStore()
        let g = try GameVillageTests.game(village: store), objects = try XCTUnwrap(g.objects), house = try XCTUnwrap(g.world.home)
        run(g, 0.2)
        // A jar falls from above his head and breaks, and a basket lies in the way.
        let far = objects.items.filter { $0.body == nil && !$0.isBroken }
        func free(_ o: LooseObject) -> Bool { !g.world.physics.blocked(o.position.x + 1.1, o.position.z) && g.canStand(Vec2(o.position.x + 1.1, o.position.z + 1.2)) }
        let jar = try XCTUnwrap(far.first { $0.kind == .jar && free($0) })
        let basket = try XCTUnwrap(far.first { $0.kind == .basket && free($0) && distance($0.ground, jar.ground) > 4 })
        let place = basket.placement.center
        g.home.set(20.5)
        for (o, up) in [(basket, 0.4), (jar, 2.4)] {
            objects.forget(o)
            o.position = Point3(x: o.position.x + 1.1, y: o.position.y + up, z: o.position.z)
            objects.store(o)
            put(g, Vec2(o.position.x, o.position.z + 1.2), facing: o.ground)
            objects.activate(o)
            run(g, 2)
        }
        XCTAssertTrue(jar.isBroken)
        XCTAssertGreaterThan(distance(Vec2(basket.position.x, basket.position.z), Vec2(place.x, place.z)), 0.5)
        g.home.oil = 0.3
        g.climate.jump(to: .squall)
        let orders = g.market?.day
        try sleep(g)
        XCTAssertEqual(g.home.clock.day, 2)
        XCTAssertFalse(jar.isBroken)
        XCTAssertEqual(jar.position, jar.placement.center)
        XCTAssertEqual(basket.position, place)
        XCTAssertNotEqual(g.climate.weather, .squall)
        XCTAssertGreaterThan(g.home.oil, 0.99)
        XCTAssertFalse(g.life.lamps.contains(house.id), "he blew it out")
        XCTAssertNotEqual(g.market?.day, orders, "the potter thinks of other customers")
        XCTAssertEqual(g.notice, "2º dia em Cafarnaum. A vila acordou.")
        // Another start of the game finds the same morning.
        let next = try GameVillageTests.game(village: store)
        XCTAssertEqual(next.home.clock.day, 2)
        near(next.home.clock.hour, g.home.clock.hour, 0.2)
        XCTAssertEqual(next.life.period, .morning)
        XCTAssertEqual(next.market?.day, 2)
    }

    func testTheWeatherOfEachDayIsItsOwnAndTheChosenOneStays() {
        var skies: Set<String> = []
        for day in 1...40 {
            var a = Climate(), b = Climate(seed: 7)
            a.redraw(day, slept: true)
            b.redraw(day, slept: true)
            XCTAssertEqual(a.weather, b.weather)
            skies.insert(a.weather.rawValue)
        }
        XCTAssertGreaterThan(skies.count, 2)
        var held = Climate()
        held.held = .rain
        held.redraw(3, slept: true)
        XCTAssertEqual(held.weather, .rain)
    }

    func testAVillageSavedBeforeThereWasAClock() throws {
        let store = MemoryStore()
        let old = try GameVillageTests.game(village: store)
        old.life.rest()
        let kept = store.items.filter { !$0.key.hasPrefix("gta.casa") }
        XCTAssertFalse(kept.isEmpty)
        store.items = kept
        let g = try GameVillageTests.game(village: store)
        XCTAssertEqual(g.life.period, .sunset)
        XCTAssertEqual(g.home.clock.day, 1)
        XCTAssertEqual(g.hourLabel, "Entardecer")
        run(g, 1)
        XCTAssertEqual(g.life.period, .sunset)
        XCTAssertTrue(Set(kept.keys).isSubset(of: store.items.keys), "nothing of the old save is lost")
    }

    func testTheOldFixedLightStillWorks() throws {
        let g = try GameVillageTests.game()
        g.home.isFixed = true
        run(g, 120, step: 0.1)
        XCTAssertEqual(g.hourLabel, SunPeriod.morning.label)
        XCTAssertEqual(g.life.period, .morning)
        g.life.rest()
        run(g, 6)
        XCTAssertEqual(g.life.period, .sunset)
        g.life.rest()
        run(g, 6)
        XCTAssertEqual(g.life.period, .night)
        try sleep(g)
        XCTAssertEqual(g.life.period, .morning)
        XCTAssertEqual(g.home.clock.day, 2)
    }

    // MARK: His house

    func testTheHouseworkOfTheDayIsDoneAtHome() throws {
        let g = try GameVillageTests.game(), h = try XCTUnwrap(g.world.home)
        XCTAssertEqual(h.name, "Casa de Jesus")
        XCTAssertFalse(g.world.homes.contains { $0.id != h.id && $0.isHis })
        XCTAssertEqual(g.homeMarks.map(\.pin.label), ["Casa de Jesus"])
        XCTAssertTrue(g.canStand(try XCTUnwrap(g.homeMarks.first).pin.at))
        func use(_ kind: Fixture.Kind, _ label: String, line: UInt = #line) throws {
            let f = try XCTUnwrap(h.fixtures.first { $0.kind == kind }, "\(kind)"), at = buildingPoint(h.plan, f.x, f.z)
            // From wherever he can stand beside it.
            var spots: [Vec2] = []
            for i in 0..<32 {
                let turn = Double(i) * Double.pi / 16
                for r in [0.55, 0.8, 1.05, 1.3] {
                    let reach = r + f.radius, q = Vec2(at.x + reach * sin(turn), at.z + reach * cos(turn))
                    if g.canStand(q), g.world.physics.home(at: q)?.id == h.id { spots.append(q) }
                }
            }
            let p = try XCTUnwrap(spots.first { g.world.physics.clearLine($0, at) } ?? spots.first)
            put(g, p, facing: at)
            press(g, label, line: line)
        }
        XCTAssertNil(g.homeTale)
        let grain = g.life.bag.grain
        try use(.grain, "Pegar grãos")
        XCTAssertEqual(g.life.bag.grain, grain + 3)
        XCTAssertNotNil(g.homeTale, "the first time inside")
        try use(.mill, "Moer grãos")
        run(g, 30, until: { g.life.job == nil })
        XCTAssertEqual(g.life.bag.flour, 1)
        try use(.water, "Encher cantil")
        try use(.oven, "Assar pão")
        run(g, 30, until: { g.life.job == nil })
        XCTAssertEqual(g.life.bag.bread, 1)
        run(g, 13)
        XCTAssertNil(g.homeTale)
        try use(.mat, "Partir o pão")
        XCTAssertEqual(g.life.bag.bread, 0)
        XCTAssertEqual(g.life.period, .morning, "a meal does not end the day")
        try use(.lamp, g.life.lamps.contains(h.id) ? "Apagar luz" : "Acender luz")
        XCTAssertTrue(GameSimulation.tale.contains("ninguém sabe"))
    }

    /// Every place of the house where he can stand leads to the street, with the door as it is or after its button.
    func testHeCanAlwaysLeaveTheHouse() throws {
        let g = try GameVillageTests.game(), h = try XCTUnwrap(g.world.home), physics = g.world.physics
        if physics.doors[h.id]?.open == false {
            // Beside the leaf, which swings inwards.
            try stand(g, h.gate.x + 0.84, h.gate.z - 1.28, facing: 0, h.plan.d / 2)
            press(g, "Abrir porta")
            run(g, 2)
        }
        let step = 0.12, n = 60
        func at(_ i: Int, _ j: Int) -> Vec2 { buildingPoint(h.plan, Double(i - n / 2) * step, Double(j - n / 2) * step) }
        func isFree(_ i: Int, _ j: Int) -> Bool { (0...n).contains(i) && (0...n).contains(j) && g.canStand(at(i, j)) }
        // From the street inwards.
        let door = (Int((h.gate.x / step).rounded()) + n / 2, Int(((h.plan.d / 2 + 0.6) / step).rounded(.down)) + n / 2)
        XCTAssertTrue(isFree(door.0, door.1))
        var seen: Set<Int> = [door.0 * 1000 + door.1], open = [door]
        while let (i, j) = open.popLast() {
            for (a, b) in [(i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)] where !seen.contains(a * 1000 + b) && isFree(a, b) && physics.clearLine(at(i, j), at(a, b)) {
                seen.insert(a * 1000 + b)
                open.append((a, b))
            }
        }
        var inside = 0
        for i in 0...n {
            for j in 0...n {
                let l = localPoint(h.plan, at(i, j).x, at(i, j).z)
                guard abs(l.x) < h.plan.w / 2 - 0.4, abs(l.z) < h.plan.d / 2 - 0.4, isFree(i, j) else { continue }
                inside += 1
                XCTAssertTrue(seen.contains(i * 1000 + j), "he is shut in at \(l)")
            }
        }
        XCTAssertGreaterThan(inside, 500)
    }
}
