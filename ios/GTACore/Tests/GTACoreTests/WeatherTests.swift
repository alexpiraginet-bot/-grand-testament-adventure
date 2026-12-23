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
