// Wind, clouds and rain, and what they do to the loose things.
import Foundation
import XCTest
@testable import GTACore

private final class OpenLand: ObjectLand {
    var walls: [Obstacle] = []
    var boxes: [Obstacle] = []
    let groundLattice = 1.0
    func ground(_ x: Double, _ z: Double) -> Double { 0 }
    func surfaces(near p: Vec2, within r: Double) -> [Obstacle] { (walls + boxes).filter { hypot($0.x - p.x, $0.z - p.z) < r + $0.hx + $0.hz } }
    func addObstacle(_ o: Obstacle) { boxes.append(o) }
    func replaceObstacle(_ o: Obstacle, with n: Obstacle) { (o.x, o.z, o.hx, o.hz, o.rot, o.bottom, o.top) = (n.x, n.z, n.hx, n.hz, n.rot, n.bottom, n.top) }
    func supportAt(_ x: Double, _ z: Double, feetY: Double, grounded: Bool) -> Double { 0 }
    func clearLine(_ a: Vec2, _ b: Vec2) -> Bool { true }
}

final class WeatherTests: XCTestCase {
    private func placed(_ kind: ObjectKind, half: Point3, at y: Double = 0) -> ObjectPlacement {
        ObjectPlacement(id: kind.rawValue, kind: kind, center: Point3(x: 0, y: y + half.y, z: 0), half: half)
    }
    private func field(_ list: [ObjectPlacement], _ land: OpenLand = OpenLand()) -> (ObjectPhysics, OpenLand) {
        (ObjectPhysics(land: land, layout: ObjectLayout(placements: list)), land)
    }
    private let jar = Point3(x: 0.29, y: 0.41, z: 0.29), basket = Point3(x: 0.27, y: 0.2, z: 0.27), amphora = Point3(x: 0.27, y: 0.38, z: 0.27)

    func testTheBreezeChangesNothing() {
        var c = Climate()
        for _ in 0..<600 { c.update(1.0 / 60) }
        XCTAssertEqual(c.weather, .fair)
        XCTAssertEqual(c.air.sway, 1)
        XCTAssertEqual(c.air.chop, 1)
        XCTAssertEqual(c.air.cloud, 0)
        XCTAssertEqual(c.air.wet, 0)
        near(c.air.clock, 10, 1e-9)
        let day = DayLight(.morning), same = day.under(c.air)
        XCTAssertEqual(day.power, same.power)
        XCTAssertEqual(day.haze, same.haze)
    }

    func testEveryWeatherComesAndTheSkyClosesBeforeTheRain() {
        var c = Climate(first: 30), seen = Set<Weather>(), clock = 0.0, last = c.air, worst = 1.0, jumps = 0.0
        for _ in 0..<(3 * 3600 * 10) {
            c.update(0.1)
            seen.insert(c.weather)
            if c.air.rain > 0.02 { worst = min(worst, c.air.cloud) }
            jumps = max(jumps, abs(c.air.wind - last.wind), 7 * abs(c.air.cloud - last.cloud))
            if c.air.clock <= clock { XCTFail("the wind stood still"); break }
            clock = c.air.clock
            last = c.air
        }
        XCTAssertEqual(seen, Set(Weather.allCases))
        XCTAssertGreaterThan(worst, 0.45, "it rains from an open sky")
        XCTAssertLessThan(jumps, 0.15)
    }

    /// The shafts of light: the low sun shows the dust, the high one hardly, and neither the moon nor a wet day does.
    func testTheDustShowsInTheLowSunAndNeverInTheRain() {
        let fair = Air()
        func shown(_ hour: Double, _ air: Air = Air()) -> Float { DayCourse.light(at: hour).under(air).dust(air) }
        let noon = shown(12)
        XCTAssertGreaterThan(noon, 0)
        for hour in [6.5, 7.5, 17, 17.95] { XCTAssertGreaterThan(shown(hour), noon * 4, "\(hour) h") }
        XCTAssertGreaterThan(shown(9), noon * 1.5)
        XCTAssertLessThan(shown(18.5), shown(17.3) * 0.4)
        for hour in [0.0, 3, 21, 23] { XCTAssertEqual(shown(hour), 0, accuracy: 0.001, "\(hour) h") }
        var rain = fair, covered = fair, wet = fair
        rain.rain = 0.25
        covered.cloud = 1
        wet.wet = 1
        XCTAssertEqual(shown(17, rain), 0)
        XCTAssertEqual(shown(17, covered), 0)
        XCTAssertLessThan(shown(17, wet), shown(17) * 0.3)
        // What is seen of it never jumps while the day passes, nor when the moon takes the place of the sun.
        func seen(_ hour: Double) -> Float { shown(hour) * DayCourse.light(at: hour).power }
        var before = seen(0)
        for minute in stride(from: 0.0, through: 24, by: 1.0 / 60) {
            let now = seen(minute)
            XCTAssertLessThan(abs(now - before), 0.1, "\(minute) h")
            before = now
        }
    }

    /// A walk without missions has its own weather, and a new game opens under a fair sky unless he chose another.
    func testAVisitHasWeatherAndANewGameOpensFair() throws {
        let game = GameSimulation(try Shared.world(), save: Save(now: 0, id: "teste"))
        game.visit(resume: false, now: 0)
        game.climate = Climate(first: 1)
        var seen = Set<Weather>()
        for _ in 0..<(40 * 60) { game.climate.update(1, mayTurn: game.hasFreeHands); seen.insert(game.climate.weather) }
        XCTAssertGreaterThan(seen.count, 2)
        game.climate.jump(to: .squall)
        game.restart(now: 1)
        XCTAssertEqual(game.climate.weather, .fair)
        XCTAssertEqual(game.climate.air.rain, 0)
        XCTAssertNil(game.climate.held)
        game.climate.held = .rain
        game.restart(now: 2)
        XCTAssertEqual(game.climate.held, .rain)
    }

    func testNothingTurnsWhileAWordIsSpokenAndAChosenWeatherStays() {
        var c = Climate(first: 5)
        for _ in 0..<600 { c.update(0.1, mayTurn: false) }
        XCTAssertEqual(c.weather, .fair)
        c.held = .squall
        for _ in 0..<6000 { c.update(0.1) }
        XCTAssertEqual(c.weather, .squall)
        near(c.air.wind, 14, 0.01)
        near(c.air.rain, 1, 0.01)
        XCTAssertGreaterThan(c.air.wet, 0.99)
    }

    /// One light and then its thunder, far enough from the next one for eyes that suffer with them.
    func testFlashesAreFewAndSoft() {
        var c = Climate(), lights: [Double] = [], before = 0.0, thunders = 0
        c.jump(to: .squall)
        c.held = .squall
        for i in 0..<36000 {
            c.update(1.0 / 60)
            if c.air.flash > before + 0.1 { lights.append(Double(i) / 60) }
            if let t = c.thunder, t.delay < 1.0 / 60 { thunders += 1 }
            XCTAssertLessThan(c.air.flash, 0.86)
            before = c.air.flash
        }
        XCTAssertGreaterThan(lights.count, 12)
        XCTAssertGreaterThanOrEqual(thunders, lights.count - 1)
        for (a, b) in zip(lights, lights.dropFirst()) { XCTAssertGreaterThan(b - a, 12) }
    }

    func testASquallRollsAnEmptyBasketAndLeavesAFullJar() {
        func away(_ kind: ObjectKind, _ half: Point3, _ w: Weather, wall: Bool = false) -> Double {
            let land = OpenLand()
            if wall { land.walls = [Obstacle(x: -1.4, z: -0.7, hx: 0.2, hz: 3, rot: -0.46, bottom: 0, top: 2.6)] }
            let (sim, _) = field([placed(kind, half: half)], land)
            var c = Climate()
            c.jump(to: w)
            c.held = w
            sim.air = { c.air.velocity(at: $0, height: $1) }
            for _ in 0..<(40 * 60) { c.update(1.0 / 60); sim.advance(1.0 / 60, hero: Vec2(0, 1.5)) }
            let p = sim[0].position
            return hypot(p.x, p.z)
        }
        XCTAssertEqual(away(.basket, basket, .fair), 0)
        XCTAssertEqual(away(.basket, basket, .windy), 0)
        XCTAssertGreaterThan(away(.basket, basket, .squall), 1.5)
        XCTAssertLessThan(away(.basket, basket, .squall, wall: true), 0.2)
        XCTAssertLessThan(away(.jar, jar, .squall), 0.3)
        XCTAssertEqual(away(.stone, Point3(x: 0.08, y: 0.02, z: 0.06), .squall), 0)
    }

    private func drop(_ kind: ObjectKind, _ half: Point3, from height: Double) -> (sim: ObjectPhysics, broken: [ObjectBreak]) {
        let (sim, _) = field([placed(kind, half: half, at: height)])
        var broken: [ObjectBreak] = []
        sim.letBreak { broken.append($0) }
        sim.advance(1.0 / 60, hero: Vec2(1, 0))
        sim.activate(sim.items[0])
        for _ in 0..<240 { sim.advance(1.0 / 60, hero: Vec2(1, 0)) }
        return (sim, broken)
    }

    func testAJarSurvivesAStepAndBreaksFromACounter() {
        XCTAssertEqual(drop(.jar, jar, from: 0.2).broken.count, 0)
        XCTAssertEqual(drop(.basket, basket, from: 2).broken.count, 0)
        let (sim, broken) = drop(.jar, jar, from: 0.86)
        XCTAssertEqual(broken.map(\.kind), [.jar])
        XCTAssert(sim[0].isBroken)
        XCTAssertEqual(sim.diagnostics().present, 0)
        let parts = sim.breaks!.field.breaks[0].parts
        XCTAssertEqual(parts.count, Clay.kits[.jar]!.count)
        XCTAssert(parts.allSatisfy { $0.asleep && $0.y >= -0.001 && $0.y < 0.35 && hypot($0.x, $0.z) < 3.5 })
        // Far from him the potter puts another one there.
        for _ in 0..<(130 * 60) { sim.advance(1.0 / 60, hero: Vec2(60, 0)) }
        XCTAssertFalse(sim[0].isBroken)
        XCTAssertEqual(sim[0].position, sim.items[0].placement.center)
        XCTAssert(sim.breaks!.field.breaks.isEmpty)
    }

    /// Who walks against a full amphora rocks it. Who runs into it throws it down.
    func testOnlyARunFellsAnAmphora() {
        func meet(_ speed: Double) -> (ObjectPhysics, Int) {
            let (sim, _) = field([placed(.amphora, half: amphora)])
            var broken = 0
            sim.letBreak { _ in broken += 1 }
            var x = -1.2
            for _ in 0..<240 {
                if x < -0.62 { x += speed / 60; sim.touch(Vec2(x, 0), feet: 0, vx: speed, vz: 0) }
                sim.advance(1.0 / 60, hero: Vec2(x, 0), feet: 0)
            }
            return (sim, broken)
        }
        let (still, none) = meet(1.4)
        XCTAssertEqual(none, 0)
        let up = still[0].rotation
        XCTAssertGreaterThan(1 - 2 * (up.x * up.x + up.z * up.z), 0.99)
        XCTAssertEqual(meet(4.6).1, 1)
    }

    /// The jar of a real house and the solid of that house are one: he who walks leaves both, he who runs in leaves neither.
    func testTheJarOfAHouseTakesItsSolidWithIt() throws {
        func meet(_ speed: Double) throws -> (tried: Int, broken: Int, solids: Int, standing: Int, away: Double) {
            let land = VillagePhysics(Shared.terrain, homes: Shared.houses), sim = ObjectPhysics(land: land, layout: try ObjectLayout.cafarnaum())
            var n = (tried: 0, broken: 0, solids: 0, standing: 0, away: 0.0), broken = 0
            sim.letBreak { _ in broken += 1 }
            for o in sim.items where o.kind == .amphora && n.tried < 14 {
                let c = o.placement.center, y = c.y - o.half.y, before = broken
                // From where in the room he can come at it.
                let turn = stride(from: 0, to: 6.2, by: 0.4).first { a in
                    let from = Vec2(c.x + 1.5 * cos(a), c.z + 1.5 * sin(a)), to = land.moveBody(from, dx: -0.8 * cos(a), dz: -0.8 * sin(a), feetY: y, grounded: true)
                    return !land.blocked(from.x, from.z) && hypot(to.x - c.x, to.z - c.z) < 0.71
                }
                guard let a = turn else { continue }
                n.tried += 1
                var p = Vec2(c.x + 1.5 * cos(a), c.z + 1.5 * sin(a))
                for i in 0..<300 {
                    let v = i < Int(1.6 / speed * 60) ? speed : 0
                    if v > 0 { sim.touch(p, feet: y, vx: -v * cos(a), vz: -v * sin(a)) }
                    p = land.moveBody(p, dx: -v / 60 * cos(a), dz: -v / 60 * sin(a), feetY: y, grounded: true)
                    sim.advance(1.0 / 60, hero: p, feet: y)
                }
                n.broken += broken - before
                n.solids += land.surfaces(near: Vec2(c.x, c.z), within: 0.05).contains { $0.hx > 0.2 && $0.hx < 0.5 && hypot($0.x - c.x, $0.z - c.z) < 0.1 } ? 1 : 0
                n.standing += sim.stands(o.id) ? 1 : 0
                n.away = max(n.away, hypot(o.position.x - c.x, o.position.z - c.z))
            }
            return n
        }
        let walk = try meet(1.4), run = try meet(4.6)
        XCTAssertGreaterThan(walk.tried, 8)
        XCTAssertEqual(walk.broken, 0)
        XCTAssertEqual(walk.standing, walk.tried)
        XCTAssertEqual(walk.solids, walk.tried)
        XCTAssertLessThan(walk.away, 0.1)
        XCTAssertGreaterThan(Double(run.broken), 0.7 * Double(run.tried), "\(run)")
        XCTAssertLessThanOrEqual(run.solids, run.tried - run.broken)
        XCTAssertLessThanOrEqual(run.standing, run.tried - run.broken)
    }

    /// The pieces lie on the table or on the ground, never in the air beside it, and the boards of a pier hold them.
    func testPiecesNeedSomethingUnderThem() throws {
        let land = OpenLand()
        land.walls = [Obstacle(x: 0, z: 0, hx: 0.45, hz: 0.3, rot: 0, bottom: 0, top: 0.8)]
        let (sim, _) = field([placed(.jar, half: jar, at: 2.2)], land)
        sim.letBreak { _ in }
        sim.advance(1.0 / 60, hero: Vec2(1, 0))
        sim.activate(sim.items[0])
        for _ in 0..<360 { sim.advance(1.0 / 60, hero: Vec2(1.6, 0)) }
        let parts = try XCTUnwrap(sim.breaks?.field.breaks.first).parts
        XCTAssert(parts.allSatisfy(\.asleep))
        for p in parts {
            XCTAssertEqual(p.floor, abs(p.x) < 0.46 && abs(p.z) < 0.31 ? 0.8 : 0, "\(p.x) \(p.z)")
        }
        XCTAssert(parts.contains { $0.floor == 0 })

        let village = VillagePhysics(Shared.terrain, homes: Shared.houses)
        let above = ObjectPlacement(id: "jar", kind: .jar, center: Point3(x: -3.65, y: 0.61 + 2.4, z: 346), half: jar)
        let pier = ObjectPhysics(land: village, layout: ObjectLayout(placements: [above], piers: try ObjectLayout.cafarnaum().piers))
        pier.letBreak { _ in }
        pier.advance(1.0 / 60, hero: Vec2(-3.65, 344.6))
        pier.activate(pier.items[0])
        for _ in 0..<360 { pier.advance(1.0 / 60, hero: Vec2(-3.65, 344.6)) }
        let boards = try XCTUnwrap(pier.breaks?.field.breaks.first).parts.filter { abs($0.x + 3.65) < 1.3 }
        XCTAssertGreaterThan(boards.count, 3)
        for p in boards { near(p.floor, 0.61, 1e-9) }
    }
}

extension WeatherTests {
    /// The same sail on the same bearing: a gale drives it harder and heels it more, and the breeze is the one of the original.
    func testAGaleFillsTheSails() {
        let fair = LakeWind.drive(12, 0.6, 0.8), same = LakeWind.drive(12, 0.6, 0.8, Air().onSails)
        XCTAssertEqual(fair.speed, same.speed)
        XCTAssertEqual(fair.heel, same.heel)
        var air = Air()
        air.wind = 14
        let hard = LakeWind.drive(12, 0.6, 0.8, air.onSails)
        XCTAssertEqual(hard.speed / fair.speed, 1.4, accuracy: 1e-9)
        XCTAssertGreaterThan(abs(hard.heel), abs(fair.heel))
        XCTAssertLessThan(abs(hard.heel), 0.09)
    }
}

extension WeatherTests {
    /// The same people for the same half minute: in the rain they walk farther, and nobody runs.
    func testRainHurriesThePeopleOfTheStreets() throws {
        func walked(_ w: Weather) throws -> (far: Double, fastest: Double) {
            let game = try GameVillageTests.game(), crowd = try XCTUnwrap(game.people).crowd
            game.climate.held = w
            game.climate.jump(to: w)
            var far = 0.0, fastest = 0.0
            for _ in 0..<900 {
                _ = game.update(1.0 / 30, GameInput(), now: 0)
                for r in crowd.near where r.station == nil { far += r.speed / 30; fastest = max(fastest, r.speed) }
            }
            return (far, fastest)
        }
        let dry = try walked(.fair), wet = try walked(.squall)
        XCTAssertGreaterThan(wet.far, dry.far * 1.15)
        XCTAssertLessThan(wet.fastest, 1.75)
    }
}
