// The places beyond the first region: they are furnished, people live there and somebody is on every road.
import Foundation
import XCTest
@testable import GTACore

final class WiderTownsTests: XCTestCase {
    private static var shared: GameSimulation?
    private func visit() throws -> GameSimulation {
        if let g = Self.shared { return g }
        let g = try GameVillageTests.game(region: true, wide: true, begins: false)
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        g.visit(resume: false, now: 1)
        Self.shared = g
        return g
    }
    private func new(_ g: GameSimulation) throws -> [GalileeTown] { try XCTUnwrap(g.world.galilee).towns.filter { $0.site.isBeyond } }
    /// The roads into the wider land.
    private func trails(_ g: GameSimulation) throws -> ArraySlice<GalileeRoad> { let l = try XCTUnwrap(g.world.galilee); return l.roads.dropFirst(l.roadsOfTheLake) }

    func testEachNewTownHasItsMarketItsWorkAndItsPeople() throws {
        let g = try visit(), people = try XCTUnwrap(g.people).crowd.people, towns = try new(g)
        XCTAssertEqual(Set(towns.map(\.site.id)), ["nazareth", "cana", "nain", "daberath", "gadara", "gergesa"])
        for t in towns {
            let c = t.center, id = t.site.id
            func count<T>(_ all: [T], _ reach: Double, _ at: (T) -> Vec2) -> Int { all.filter { distance(at($0), c) < reach }.count }
            XCTAssertGreaterThan(count(g.world.stalls, 300) { Vec2($0.x, $0.z) }, 25, id)
            XCTAssertGreaterThan(count(g.world.dressing.monuments, 400) { Vec2($0.frame.x, $0.frame.z) }, 5, id)
            XCTAssertGreaterThan(count(people, 300) { $0.pos }, 300, id)
            XCTAssertGreaterThan(count(people.filter { $0.purpose == .labour }, 400) { $0.pos }, 8, "\(id): nobody works in its fields")
            XCTAssertEqual(g.world.stalls.filter { $0.kind == .well && distance(Vec2($0.x, $0.z), c) < 60 }.count, 1, "\(id) has one well in its square")
        }
        // Fish and nets are only for the town at the lake.
        XCTAssertTrue(try XCTUnwrap(towns.first { $0.site.id == "gergesa" }).site.isAtTheLake)
    }

    /// Nazareth, Cana, Daberath and Nain are built of pale limestone; around the lake and on its plateaus everything stays basalt.
    func testTheHillTownsAreBuiltOfPaleStone() throws {
        let g = try visit(), towns = try XCTUnwrap(g.world.galilee).towns, hills: Set = ["nazareth", "cana", "daberath", "nain"]
        for t in towns {
            let homes = t.homes, pale = homes.filter { Bedrock.isPale($0.plan.x, $0.plan.z) }.count
            XCTAssertEqual(pale, hills.contains(t.site.id) ? homes.count : 0, t.site.id)
            let one = try XCTUnwrap(homes.first), mesh = HouseBuilder.build([one], .plain)
            if hills.contains(t.site.id) { XCTAssertGreaterThan(mesh.brightness, 3, t.site.id) } else { XCTAssertLessThan(mesh.brightness, 2.2, t.site.id) }
        }
        XCTAssertFalse(g.world.homes.contains { Bedrock.isPale($0.plan.x, $0.plan.z) && abs($0.plan.x) < WiderField.inner })
        let walls = g.world.dressing.lists.filter { Bedrock.isStone($0.key.name) }
        XCTAssertTrue(walls.contains { $0.key.light > 1 } && walls.contains { $0.key.light == 1 })
    }

    func testTheIdleTextNamesTheTownWhereHeStands() throws {
        for t in try new(visit()) { XCTAssertEqual(countryTale(t.site.square), "As bancas de \(t.site.name) recebem quem vem pela estrada.") }
        XCTAssertEqual(countryTale(Vec2(20, 100)), "As bancas de Cafarnaum recebem viajantes de toda a região.")
        XCTAssertEqual(countryTale(Vec2(21_500, -13_800)), "A estrada segue entre campos, poços e aldeias.")
    }

    /// Ovens, mills and jars are solid: what holds him in a room has to be there to see.
    func testNothingSolidInTheNewHousesIsInvisible() throws {
        let g = try visit()
        var drawn: Set<SIMD3<Int>> = []
        func key(_ p: Vec2, _ kind: Int) -> SIMD3<Int> { SIMD3(Int((p.x * 4).rounded()), Int((p.z * 4).rounded()), kind) }
        let kinds = ["water", "grain", "oven", "mill", "lamp", "mat"]
        for (shape, list) in g.world.dressing.lists { if let k = kinds.firstIndex(where: { shape.name == "Casa / " + $0 }) { for i in list { drawn.insert(key(Vec2(Double(i.x), Double(i.z)), k)) } } }
        var seen = 0
        for h in try new(g).flatMap(\.homes) {
            for f in h.fixtures {
                guard let k = kinds.firstIndex(of: f.kind.rawValue) else { XCTFail(f.kind.rawValue); continue }
                let p = buildingPoint(h.plan, f.x, f.z), near = [-0.1, 0, 0.1].flatMap { x in [-0.1, 0, 0.1].map { Vec2(p.x + x, p.z + $0) } }
                XCTAssertTrue(near.contains { drawn.contains(key($0, k)) }, "\(f.kind) at \(p)")
                seen += 1
            }
        }
        XCTAssertGreaterThan(seen, 3000)
    }

    /// He walks up to the well of every new square and to those on the way, and drinks from them.
    func testHeDrawsWaterFromTheNewWells() throws {
        let g = try visit(), towns = try new(g).map(\.center)
        let wells = g.world.stalls.filter { $0.kind == .well }, squares = wells.filter { w in towns.contains { distance($0, Vec2(w.x, w.z)) < 60 } }, road = wells.filter { $0.district == "Estrada" }
        XCTAssertEqual(squares.count, 6)
        XCTAssertTrue(road.contains { distance(Vec2($0.x, $0.z), Vec2(-17248, 21640)) < 90 }, "water at the top of Mount Tabor")
        XCTAssertGreaterThan(road.count, 40)
        var filled = 0
        for w in squares + road.enumerated().filter({ $0.offset % 9 == 4 }).map(\.element) {
            g.life.bag.water = 0
            let from = buildingPoint(w, 0.2, 2.6)
            g.hero.pos = g.canStand(from) ? from : w.approach
            g.hero.heading = heading(from: g.hero.pos, to: Vec2(w.x, w.z))
            g.yaw = g.hero.heading
            g.settle()
            var pressed = false
            // Somebody may stand at the rim: then he waits and tries again, as a player does.
            for i in 0..<60 * 50 where g.life.bag.water == 0 {
                var input = GameInput()
                if !g.draw.isBusy, i % 20 == 0 || !pressed {
                    if g.target?.label == "Tirar água" { input.action = true; pressed = true } else if distance(g.hero.pos, w.approach) > 0.5 { input.moveY = 0.6 } else { g.switchTarget() }
                }
                g.update(1.0 / 60, input, now: 1)
            }
            XCTAssertTrue(pressed, "no water at \(w.x), \(w.z): \(g.target?.label ?? "-")")
            XCTAssertGreaterThan(g.life.bag.water, 0, "\(w.district) \(w.x), \(w.z)")
            filled += g.life.bag.water > 0 ? 1 : 0
            g.update(1.0 / 60, GameInput(), now: 1)
        }
        print("RASTRO poços", wells.count, "na estrada", road.count, "bebeu em", filled)
    }

    private func stand(_ g: GameSimulation, _ p: Vec2, facing q: Vec2) {
        g.hero.pos = p
        g.hero.heading = heading(from: p, to: q)
        g.yaw = g.hero.heading
        g.settle()
        for _ in 0..<12 { g.update(1.0 / 60, GameInput(), now: 1) }
    }

    /// Hens and donkeys live in every town, and he rides away from a well of the road over the old edge of the world.
    func testAnimalsLiveInTheTownsAndADonkeyCarriesHimOn() throws {
        let g = try visit()
        guard let animals = g.animals else { throw XCTSkip("the private animals were not imported") }
        for t in try XCTUnwrap(g.world.galilee).towns {
            var kinds: Set<AnimalKind> = []
            for h in t.homes.prefix(60) where kinds.count < 2 {
                let p = buildingPoint(h.plan, 0, h.plan.d / 2 + 5)
                if g.canStand(p) { stand(g, p, facing: t.center); kinds.formUnion(animals.visible.map(\.kind)) }
            }
            XCTAssertEqual(kinds.count, 2, "\(t.site.id) has only \(kinds)")
        }
        let wells = g.world.stalls.filter { $0.district == "Estrada" }
        // From the well where the old world ended, along its road and across that line.
        let nearest = wells.sorted { abs(max(abs($0.x), abs($0.z)) - 15360) < abs(max(abs($1.x), abs($1.z)) - 15360) }
        var found: [Animal?] = []
        for w in nearest.prefix(24) {
            stand(g, w.approach, facing: Vec2(w.x, w.z))
            found.append(animals.visible.first { $0.kind == .donkey })
        }
        print("RASTRO jumentos em", found.compactMap { $0 }.count, "de", found.count, "poços")
        XCTAssertGreaterThan(found.compactMap { $0 }.count, 14)
        let first = try XCTUnwrap(found.firstIndex { $0 != nil }), start = nearest[first]
        stand(g, start.approach, facing: Vec2(start.x, start.z))
        let donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey }), way = Vec2(cos(donkey.heading), sin(donkey.heading))
        let beside = [1.0, -1.0].map { Vec2(donkey.pos.x + way.x * 1.15 * $0, donkey.pos.z + way.z * 1.15 * $0) }.first { g.canStand($0) }
        stand(g, try XCTUnwrap(beside), facing: donkey.pos)
        for _ in 0..<12 where g.target?.label != "Montar jumento" { g.switchTarget(); g.update(1.0 / 60, GameInput(), now: 1) }
        XCTAssertEqual(g.target?.label, "Montar jumento")
        var input = GameInput()
        input.action = true
        g.update(1.0 / 60, input, now: 1)
        var said = ""
        for _ in 0..<600 where !animals.trip.isSeated { g.update(1.0 / 60, GameInput(), now: 1); if !g.notice.isEmpty { said = g.notice } }
        XCTAssertTrue(animals.trip.isSeated, "\(said) \(g.target?.label ?? "-") at \(g.hero.pos), slope \(g.world.terrain.slopeAt(g.hero.pos.x, g.hero.pos.z))")
        let from = g.hero.pos, road = try XCTUnwrap(try trails(g).min { a, b in a.points.map { squared($0, from) }.min()! < b.points.map { squared($0, from) }.min()! }).points
        let near = try XCTUnwrap(road.indices.min { squared(road[$0], from) < squared(road[$1], from) }), inward = max(abs(road[0].x), abs(road[0].z)) < max(abs(road.last!.x), abs(road.last!.z)) ? 1 : -1
        // To the side of the line where he does not begin.
        let isOutside = max(abs(from.x), abs(from.z)) > 15360, step = isOutside ? -inward : inward
        var k = near, stops = 0, aside = 0.0, crossed = false
        for _ in 0..<900 where !crossed {
            while road.indices.contains(k + step), distance(road[k], g.hero.pos) < 4 { k += step }
            g.yaw = heading(from: g.hero.pos, to: road[k]) + aside
            var stick = GameInput()
            (stick.moveY, stick.run) = (1, true)
            if animals.trip.isBlocked { stops += 1; aside = [0.6, -0.6, 1.1, -1.1][stops % 4]; stick.moveY = -1 } else { aside *= 0.4 }
            for _ in 0..<(stick.moveY < 0 ? 50 : 30) { g.update(1.0 / 60, stick, now: 1) }
            crossed = (max(abs(g.hero.pos.x), abs(g.hero.pos.z)) > 15360) != isOutside
        }
        print("RASTRO montado de", from, "a", g.hero.pos, "paradas", stops)
        XCTAssertTrue(crossed, "he stopped at \(g.hero.pos)")
        XCTAssertTrue(animals.trip.isActive)
        animals.reset()
    }

    /// No long stretch of the new roads is empty, by day.
    func testSomebodyIsAlwaysAheadOnTheNewRoads() throws {
        let g = try visit(), people = try XCTUnwrap(g.people).crowd.people
        var cells: [SIMD2<Int>: Int] = [:]
        func cell(_ p: Vec2) -> SIMD2<Int> { SIMD2(Int((p.x / 60).rounded(.down)), Int((p.z / 60).rounded(.down))) }
        for r in people { cells[cell(r.pos), default: 0] += 1 }
        for r in try trails(g) {
            var gap = 0.0, worst = 0.0, at = Vec2(0, 0), length = 0.0
            for (a, b) in zip(r.points, r.points.dropFirst()) {
                let c = cell(b), d = distance(a, b)
                length += d
                gap += d
                if (-1...1).contains(where: { i in (-1...1).contains { cells[SIMD2(c.x + i, c.y + $0)] != nil } }) { gap = 0 }
                if gap > worst { (worst, at) = (gap, b) }
            }
            print("RASTRO", r.from, r.to, Int(length), "maior vazio", Int(worst), at)
            // The path up Mount Tabor climbs a quarter of its length: people wait at its foot and at the top.
            XCTAssertLessThan(worst, r.width < 2.9 ? 2000 : 400, "\(r.from) – \(r.to) near \(at)")
        }
    }

    /// Opening the wider land leaves the towns of the lake as full as they were. A new road may move a stall that stood in its way.
    func testTheTownsOfTheLakeStayAsTheyWere() throws {
        let wide = try visit().world, old = try GameVillageTests.game(region: true, begins: false).world
        for t in try XCTUnwrap(old.galilee).towns {
            func stalls(_ w: Cafarnaum) -> Int { w.stalls.filter { distance(Vec2($0.x, $0.z), t.center) < 300 }.count }
            func works(_ w: Cafarnaum) -> [String] { w.dressing.monuments.filter { distance(Vec2($0.frame.x, $0.frame.z), t.center) < 300 }.map { "\($0.kind)" }.sorted() }
            XCTAssertLessThan(abs(stalls(wide) - stalls(old)), 9, t.site.id)
            XCTAssertEqual(works(wide), works(old), t.site.id)
        }
        XCTAssertLessThan(wide.dressing.loose.count, 60_000, "links are 16 bits")
    }
}
