// The loose things in the real Capernaum: every placement of the original, the drawn ground, the houses and the piers.
import Foundation
import XCTest
@testable import GTACore

final class ObjectVillageTests: XCTestCase {
    private static let layout = try! ObjectLayout.cafarnaum()

    private func village() throws -> (physics: VillagePhysics, sim: ObjectPhysics) {
        let physics = VillagePhysics(Shared.terrain, homes: Shared.houses)
        return (physics, ObjectPhysics(land: physics, layout: try ObjectLayout.cafarnaum()))
    }

    func testTheLayoutIsTheOneOfTheOriginal() {
        let l = Self.layout
        XCTAssertEqual(l.placements.count, 1138)
        XCTAssertEqual(Set(l.placements.map(\.id)).count, l.placements.count)
        let counts = Dictionary(grouping: l.placements, by: \.kind).mapValues(\.count)
        XCTAssertEqual(counts, [.jar: 473, .basket: 5, .coil: 4, .amphora: 217, .stall: 75, .bread: 42, .pitcher: 60, .fish: 57,
                                .grain: 21, .bench: 79, .fruit: 45, .stone: 60])
        XCTAssertEqual(l.placements.filter { $0.box != nil }.count, 632)
        XCTAssertEqual(l.piers.count, 3)
        XCTAssert(l.placements.allSatisfy { $0.half.x > 0 && $0.half.y > 0 && $0.half.z > 0 })
        XCTAssertNil(l.piers[0].deck(0, 340))
        near(l.piers[0].deck(-3.65, 340)!, 0.61, 1e-9)
        XCTAssertThrowsError(try ObjectLayout(json: Data("{}".utf8)))
    }

    func testNothingMovesUntilSomebodyTouchesIt() throws {
        let (_, sim) = try village()
        var seen = 0
        for p in stride(from: 0, to: Self.layout.placements.count, by: 97).map({ Self.layout.placements[$0] }) {
            for _ in 0..<30 { sim.advance(1.0 / 60, hero: Vec2(p.center.x + 1, p.center.z)) }
            seen += sim.diagnostics().present
            XCTAssertEqual(sim.diagnostics().awake, 0, p.id)
        }
        XCTAssertGreaterThan(seen, 50)
        XCTAssertEqual(sim.takeChanges(), [])
    }

    /// Real things take their weight where they stand, one in five. Ground, stalls, floors and piers must hold them. A few
    /// jars stand on a slope and roll; over all 846 that is 15 here and 19 in the original.
    func testReleasedThingsComeToRestWhereTheyStand() throws {
        let (_, sim) = try village()
        var tried = 0, fell: [String] = []
        for i in 0..<sim.count where !sim.items[i].anchored && (i % 5 == 0 || sim.items[i].id.hasPrefix("pier")) {
            sim.reset()
            let o = sim.items[i], c = o.placement.center, at = Vec2(c.x + 1, c.z)
            tried += 1
            sim.advance(1.0 / 60, hero: at)
            sim.activate(o)
            for _ in 0..<480 { sim.advance(1.0 / 60, hero: at) }
            XCTAssert(o.settled, "\(o.id) still moves")
            XCTAssertEqual(sim.diagnostics().awake, 0, o.id)
            XCTAssertFalse(sim.diagnostics().overflowed)
            if abs(c.y - o.position.y) > 0.1 { fell.append(o.id) }
            if o.id.hasPrefix("pier") { near(o.position.y, c.y, 0.02, o.id) }
        }
        XCTAssertGreaterThan(tried, 150)
        XCTAssertLessThan(Double(fell.count) / Double(tried), 0.05, "\(fell)")
    }

    func testTilesFollowTheDrawnGround() throws {
        let (physics, _) = try village()
        let sim = ObjectPhysics(land: physics, layout: ObjectLayout(placements: []))
        var random = SeededRandom(77)
        var tried = 0
        while tried < 12 {
            let x = random.next() * 300 - 150, z = random.next() * 300 - 150
            let p = Vec2(x, z)
            if !physics.surfaces(near: p, within: 3).isEmpty { continue }
            tried += 1
            let ground = physics.ground(x, z)
            let o = sim.add(ObjectPlacement(id: "probe\(tried)", kind: .grain, center: Point3(x: x, y: ground + 0.4, z: z), half: Point3(x: 0.2, y: 0.15, z: 0.2)))
            sim.advance(1.0 / 60, hero: p)
            sim.activate(o)
            for _ in 0..<300 { sim.advance(1.0 / 60, hero: p) }
            let under = physics.ground(o.position.x, o.position.z)
            XCTAssert(o.position.y - under > 0.12 && o.position.y - under < 0.24, "\(x) \(z): \(o.position.y - under)")
        }
    }

    func testAThrownJarDoesNotEnterAHouse() throws {
        let (physics, sim) = try village()
        var tried = 0
        for home in Shared.houses.prefix(60) {
            let b = home.plan
            for side in 0..<4 {
                let a = b.rot + Double(side) * .pi / 2, reach = (side % 2 == 0 ? b.d : b.w) / 2
                let u = Vec2(sin(a), cos(a)), start = Vec2(b.x + u.x * (reach + 1.6), b.z + u.z * (reach + 1.6))
                // Only a free place in front of a plain wall.
                if physics.surfaces(near: start, within: 1).contains(where: { contact(start.x, start.z, $0, 0.4) != nil }) { continue }
                let middle = Vec2(b.x, b.z)
                if physics.clearLine(start, middle) { continue }
                let y = physics.ground(start.x, start.z) + 1.1
                let o = sim.add(ObjectPlacement(id: "jar\(home.id):\(side)", kind: .jar, center: Point3(start, y: y), half: Point3(x: 0.15, y: 0.21, z: 0.15)))
                sim.advance(1.0 / 60, hero: start)
                sim.activate(o)
                sim.world.setVelocity(o.body!, Point3(x: -u.x * 9, y: 1, z: -u.z * 9), Point3(x: 0, y: 0, z: 0))
                for _ in 0..<90 { sim.advance(1.0 / 60, hero: start) }
                let along = (o.position.x - b.x) * u.x + (o.position.z - b.z) * u.z
                XCTAssertGreaterThan(along, reach - 0.35, "home \(home.id) side \(side)")
                tried += 1
            }
            if tried >= 40 { break }
        }
        XCTAssertGreaterThan(tried, 12)
    }

    func testTheBoxFollowsTheThing() throws {
        let physics = VillagePhysics(Shared.terrain, homes: Shared.houses)
        var spot = Vec2(0, 0), random = SeededRandom(5)
        repeat { spot = Vec2(random.next() * 200 - 100, random.next() * 200 - 100) } while !physics.surfaces(near: spot, within: 14).isEmpty
        let y = physics.ground(spot.x, spot.z), box = Obstacle(x: spot.x, z: spot.z, hx: 0.3, hz: 0.3, rot: 0, bottom: y, top: y + 0.5)
        physics.addObstacle(box)
        XCTAssert(physics.surfaces(near: spot, within: 1).contains { $0 === box })
        let far = Vec2(spot.x + 11, spot.z - 9)
        physics.replaceObstacle(box, with: Obstacle(x: far.x, z: far.z, hx: 0.5, hz: 0.2, rot: 0.4, bottom: y, top: y + 0.5))
        XCTAssertFalse(physics.surfaces(near: spot, within: 1).contains { $0 === box })
        XCTAssertEqual(physics.surfaces(near: far, within: 1).filter { $0 === box }.count, 1)
        physics.replaceObstacle(box, with: Obstacle(x: far.x, z: far.z, hx: 0, hz: 0, rot: 0, bottom: -100, top: -100))
        physics.replaceObstacle(box, with: Obstacle(x: spot.x, z: spot.z, hx: 0.3, hz: 0.3, rot: 0, bottom: y, top: y + 0.5))
        XCTAssert(physics.surfaces(near: spot, within: 1).contains { $0 === box }, "it comes back after being carried")
    }

    /// The whole chain: joystick, `GameSimulation`, impulse, body, box.
    func testWalkingIntoAThingInTheGamePushesIt() throws {
        let world = try Shared.world(), objects = ObjectPhysics(land: world.physics, layout: ObjectLayout(placements: []))
        let game = GameSimulation(world, save: Save(now: 0, id: "teste"), objects: objects)
        game.begin()
        let start = game.hero.pos
        for _ in 0..<30 { game.update(1.0 / 60, GameInput(), now: 1) }
        var hits: [ObjectHit] = []
        objects.onHit = { hits.append($0) }
        // Straight ahead of him.
        let ahead = Vec2(sin(game.hero.heading), -cos(game.hero.heading)), p = Vec2(start.x + ahead.x * 1.2, start.z + ahead.z * 1.2)
        let half = Point3(x: 0.25, y: 0.2, z: 0.25), y = game.world.physics.ground(p.x, p.z) + 0.2
        let box = Obstacle(x: p.x, z: p.z, hx: 0.25, hz: 0.25, rot: 0, bottom: y - 0.2, top: y + 0.2)
        objects.add(ObjectPlacement(id: "basket", kind: .basket, center: Point3(p, y: y), half: half, box: box))
        for _ in 0..<120 {
            let d = Vec2(objects[0].position.x - game.hero.pos.x, objects[0].position.z - game.hero.pos.z)
            game.yaw = atan2(d.x, -d.z)
            var input = GameInput()
            input.moveY = 1
            game.update(1.0 / 60, input, now: 1)
        }
        XCTAssertGreaterThan(hits.count, 0)
        let moved = hypot(objects[0].position.x - p.x, objects[0].position.z - p.z)
        XCTAssertGreaterThan(moved, 0.3)
        near(box.x, objects[0].position.x, 1e-9)
        near(box.z, objects[0].position.z, 1e-9)
    }

    /// Taken and thrown with the button of the game, and the jump is lower in between.
    func testALoadLowersTheJump() throws {
        let world = try Shared.world(), objects = ObjectPhysics(land: world.physics, layout: ObjectLayout(placements: []))
        let game = GameSimulation(world, save: Save(now: 0, id: "teste"), objects: objects)
        game.begin()
        func wait(_ frames: Int, held: Bool = false) {
            for _ in 0..<frames {
                var input = GameInput()
                input.actionHeld = held
                game.update(1.0 / 60, input, now: 1)
            }
        }
        func press(held: Bool = false) {
            var input = GameInput()
            (input.action, input.actionHeld) = (true, held)
            game.update(1.0 / 60, input, now: 1)
        }
        func height() -> Double {
            let floor = game.motion.y
            var top = floor, input = GameInput()
            input.jump = true
            game.update(1.0 / 60, input, now: 1)
            for _ in 0..<90 { wait(1); top = max(top, game.motion.y) }
            return top - floor
        }
        wait(10)
        let free = height(), h = game.hero.heading, p = Vec2(game.hero.pos.x + sin(h) * 0.7, game.hero.pos.z - cos(h) * 0.7)
        let half = Point3(x: 0.2, y: 0.15, z: 0.2), y = world.physics.ground(p.x, p.z) + 0.15
        let o = objects.add(ObjectPlacement(id: "basket", kind: .basket, center: Point3(p, y: y), half: half,
                                            box: Obstacle(x: p.x, z: p.z, hx: 0.2, hz: 0.2, rot: 0, bottom: y - 0.15, top: y + 0.15)))
        wait(2)
        XCTAssertEqual(game.action, .object(.take(o.index)))
        press()
        XCTAssertEqual(game.notice, ObjectHands.hint)
        wait(90)
        XCTAssertTrue(objects.hands.carrying)
        let carrying = height()
        XCTAssertGreaterThan(free, 0.3)
        XCTAssertLessThan(carrying, free - 0.02)
        press()
        wait(120)
        XCTAssertFalse(objects.hands.carrying)
    }

    func testHeSetsThingsDownOnThePier() throws {
        let (_, sim) = try village()
        let hero = Walker(pos: Vec2(-3.65, 345), heading: .pi), top = 0.61
        let o = sim.add(ObjectPlacement(id: "catch", kind: .fish, center: Point3(x: -3.65, y: top + 0.1, z: 345.8), half: Point3(x: 0.25, y: 0.1, z: 0.25)))
        let lake = ObjectWater.Lake(wave: { _, _ in 0 }, bed: { [land = sim.land] x, z in land.ground(x, z) })
        sim.water.lake = lake
        sim.advance(1.0 / 60, hero: hero.pos, feet: top)
        XCTAssertEqual(sim.hands.prompts(hero, feet: top).first, ObjectPrompt(action: .take(o.index), label: "Pegar bandeja de peixe", anchor: o.ground))
        sim.hands.use(.take(o.index), hero, feet: top)
        func wait() { for _ in 0..<240 { sim.advance(1.0 / 60, hero: hero.pos, feet: top); sim.hands.follow(1.0 / 60, hero, feet: top) } }
        wait()
        sim.hands.use(.place, hero, feet: top)
        wait()
        near(o.position.y, top + 0.1, 0.02)
        XCTAssertEqual(sim.water.entries, 0)
        // Over the edge it falls in the lake and stays afloat.
        let edge = Walker(pos: Vec2(-3.65 + 1.3, 350), heading: .pi / 2)
        hero.pos = Vec2(o.position.x, o.position.z - 0.7)
        sim.hands.use(.take(o.index), hero, feet: top)
        for _ in 0..<60 { sim.advance(1.0 / 60, hero: edge.pos, feet: top); sim.hands.follow(1.0 / 60, edge, feet: top) }
        XCTAssert(sim.hands.use(.toss, edge, feet: top))
        for _ in 0..<600 { sim.advance(1.0 / 60, hero: edge.pos, feet: top) }
        XCTAssertGreaterThan(o.position.x, -3.65 + 1.49)
        XCTAssertGreaterThan(sim.water.entries, 0)
        // It may float on its edge, like in the original.
        let box = footprint(o)
        near(-box.bottom / (box.top - box.bottom), 0.88, 0.05)
        XCTAssertEqual(sim.diagnostics().afloat, 1)
    }

    /// Close before a wall there is no room between it and him. He sets the sack down at his side, and where people stand on both sides
    /// too he still walks away from it.
    func testWhatHeSetsDownNeverHoldsHim() throws {
        for isCrowded in [false, true] {
            let world = try Shared.world(), objects = ObjectPhysics(land: world.physics, layout: ObjectLayout(placements: []))
            let game = GameSimulation(world, save: Save(now: 0, id: "teste"), objects: objects)
            game.begin()
            func wait(_ seconds: Double, walks: Bool = false) {
                for _ in 0..<Int(seconds * 60) {
                    var input = GameInput()
                    input.moveY = walks ? 1 : 0
                    game.update(1.0 / 60, input, now: 1)
                }
            }
            let house = try XCTUnwrap(Shared.houses.map(\.plan).first { b in
                [-1.6, -0.8, 0, 0.8, 1.6].allSatisfy { game.canStand(buildingPoint(b, $0, -b.d / 2 - 0.4)) && game.canStand(buildingPoint(b, $0, -b.d / 2 - 1)) }
            })
            func before(_ x: Double, _ gap: Double) -> Vec2 { buildingPoint(house, x, -house.d / 2 - gap) }
            let at = before(0, 0.4), beside = before(0.6, 0.6), half = Point3(x: 0.26, y: 0.28, z: 0.26), y = world.physics.ground(beside.x, beside.z) + 0.29
            let sack = objects.add(ObjectPlacement(id: "sack", kind: .sack, center: Point3(beside, y: y), half: half,
                                                   box: Obstacle(x: beside.x, z: beside.z, hx: 0.26, hz: 0.26, rot: 0, bottom: y - 0.28, top: y + 0.28)))
            game.put(at: at, heading: heading(from: at, to: beside))
            wait(0.2)
            XCTAssertTrue(objects.hands.use(.take(sack.index), game.hero, feet: game.motion.y))
            wait(1)
            game.hero.heading = heading(from: game.hero.pos, to: before(0, -1))
            // Nowhere a free place: it slides down between the wall and his chest.
            if isCrowded { objects.hands.isTaken = { _, _ in true } }
            XCTAssertTrue(objects.hands.use(.place, game.hero, feet: game.motion.y))
            wait(2)
            XCTAssertFalse(objects.hands.carrying)
            let from = game.hero.pos
            if !isCrowded { XCTAssertTrue(game.canStand(from), "it stands against him") }
            // Again and again, also from inside it once it is solid for him: one of the ways along the wall is always open.
            for _ in 0..<2 {
                let ways = [-1.0, 1].map { side -> Double in
                    game.put(at: from, heading: 0)
                    game.yaw = heading(from: from, to: before(side, 0.4))
                    wait(1.5, walks: true)
                    return distance(from, game.hero.pos)
                }
                XCTAssertGreaterThan(ways.max()!, 1, "\(isCrowded) \(ways) \(objects[sack.index].position) \(from)")
            }
        }
    }
}
