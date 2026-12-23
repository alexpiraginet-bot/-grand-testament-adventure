// A man with a mass: how he starts, stops, turns and climbs, and what his body does with it.
import XCTest
@testable import GTACore

final class WeightTests: XCTestCase {
    private final class Man {
        let body = Walker(), m = Traversal()
        var space: TravelSpace
        init(_ support: @escaping (Double, Double) -> Double = { _, _ in 2 }) {
            space = TravelSpace { x, z, _, _ in support(x, z) }
            m.reset(body.pos, floor: support(0, 0))
        }
        var speed: Double { hypot(m.vx, m.vz) }
        func step(_ x: Double, _ z: Double, run: Bool = false, jump: Bool = false, _ dt: Double = 1.0 / 60) {
            var d = Drive(x: x, z: z, run: run, jump: jump)
            d.hasWeight = true
            m.update(dt, body, d, space)
        }
    }

    func testNothingPushesHarderThanTheGroundCanHold() {
        let man = Man()
        man.body.heading = .pi / 2
        var top = 0.0, last = Vec2(0, 0), when = 0.0, goals: [(Double, Double, Bool)] = []
        for (n, g) in [(90, (1.0, 0.0, false)), (120, (1, 0, true)), (60, (0, 1, true)), (90, (-1, 0, true)), (60, (0, 0, false)), (60, (0.7, -0.7, false)), (60, (0, 0, false))] {
            goals += Array(repeating: g, count: n)
        }
        for (i, g) in goals.enumerated() {
            man.step(g.0, g.1, run: g.2)
            top = max(top, hypot(man.m.vx - last.x, man.m.vz - last.z) * 60)
            last = Vec2(man.m.vx, man.m.vz)
            if when == 0, man.speed > 1.8 { when = Double(i + 1) / 60 }
        }
        XCTAssertLessThan(top, 6.4, "more than 0.65 g")
        XCTAssertGreaterThan(when, 0.45)
        XCTAssertLessThan(when, 1.4)
        XCTAssertEqual(man.speed, 0, accuracy: 1e-9)
    }

    /// How high a man leaps and how long he stays up, on the spot and from a run.
    func testALeapRisesAndFallsUnderTheGravityOfTheEarth() {
        for (run, least, most) in [(false, 0.46, 0.52), (true, 0.54, 0.61)] {
            let man = Man()
            man.body.heading = .pi / 2
            for _ in 0..<240 { man.step(run ? 1 : 0, 0, run: run) }
            let from = man.body.pos.x
            var top = 0.0, frames = 0, speeds: [Double] = []
            man.step(run ? 1 : 0, 0, run: run, jump: true)
            while man.m.airborne, frames < 200 {
                top = max(top, man.m.y - 2)
                speeds.append(man.m.vy)
                frames += 1
                man.step(run ? 1 : 0, 0, run: run)
            }
            XCTAssertGreaterThan(top, least)
            XCTAssertLessThan(top, most)
            for (a, b) in zip(speeds, speeds.dropFirst()) { XCTAssertEqual((a - b) * 60, 9.81, accuracy: 1e-6) }
            XCTAssertEqual(Double(frames + 1) / 60, 2 * (2 * top / 9.81).squareRoot(), accuracy: 0.035)
            XCTAssertLessThan(man.body.pos.x - from, 4)
        }
    }

    /// Between what he steps over, leaps onto and climbs, no stone of the streets is left out.
    func testNoStoneIsTooHighToLeapAndTooLowToClimb() {
        let terrain = Street.village.terrain, x = 60.0, z = 140.0
        let bare = VillagePhysics(terrain, homes: [])
        for h in stride(from: 0.2, through: 1.5, by: 0.05) {
            let hero = Walker(pos: Vec2(x, z + 1.12)), base = bare.heightAt(hero.pos.x, hero.pos.z), motion = Traversal()
            let wall = Obstacle(x: x, z: z, hx: 1.4, hz: 0.62, rot: 0, bottom: base - 2, top: base + h)
            let physics = VillagePhysics(terrain, homes: [], extras: [wall]), stones = StoneWalls([wall], in: physics)
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
            space.move = { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: $4, other: { _, _ in false }) }
            space.ledge = { stones.ledge(physics, $0, $1, $2, $3, $4, busy: { _, _ in false }) }
            motion.reset(hero.pos, floor: base)
            var top = base
            for frame in 0..<150 {
                var d = Drive(x: 0, z: top > base + h - 0.01 ? 0 : -0.6, jump: frame == 20)
                d.hasWeight = true
                motion.update(1.0 / 60, hero, d, space)
                if motion.standing { top = max(top, motion.y) }
            }
            XCTAssertEqual(top, base + h, accuracy: 0.03, "a stone of \(Int((h * 100).rounded())) cm")
        }
    }

    func testStoppingTakesTheWayOfTheSpeed() {
        for (run, least, most) in [(false, 0.25, 0.6), (true, 2.0, 3.0)] {
            let man = Man()
            man.body.heading = .pi / 2
            for _ in 0..<240 { man.step(1, 0, run: run) }
            XCTAssertEqual(man.speed, run ? man.m.weight.run : man.m.weight.walk, accuracy: 0.05)
            let x = man.body.pos.x
            for _ in 0..<120 { man.step(0, 0) }
            XCTAssertEqual(man.speed, 0, accuracy: 1e-9)
            XCTAssertGreaterThan(man.body.pos.x - x, least)
            XCTAssertLessThan(man.body.pos.x - x, most)
        }
    }

    func testABendAtARunIsWide() {
        let man = Man()
        man.body.heading = .pi / 2
        for _ in 0..<200 { man.step(1, 0, run: true) }
        let from = man.body.pos
        for _ in 0..<200 { man.step(0, 1, run: true) }
        XCTAssertGreaterThan(man.body.pos.x - from.x, 1.2)
        XCTAssertLessThan(man.body.pos.x - from.x, 5)
        XCTAssertEqual(turnBetween(man.body.heading, .pi), 0, accuracy: 0.05)
    }

    func testTheBodyTurnsBeforeItWalksBack() {
        let man = Man()
        for _ in 0..<12 { man.step(0, 1) }
        XCTAssertGreaterThan(abs(man.body.heading), 0.4)
        XCTAssertLessThan(man.speed, 0.45)
        for _ in 0..<60 { man.step(0, 1) }
        XCTAssertEqual(abs(turnBetween(man.body.heading, .pi)), 0, accuracy: 0.05)
    }

    func testASlopeCostsSpeedAndTheRateOfFramesDoesNot() {
        func way(_ slope: Double, hz: Double) -> Double {
            let man = Man { x, _ in 2 + x * slope }
            man.body.heading = .pi / 2
            for _ in 0..<Int(4 * hz) { man.step(1, 0, 1 / hz) }
            return man.body.pos.x
        }
        XCTAssertLessThan(way(0.25, hz: 60), way(0, hz: 60) * 0.72)
        XCTAssertGreaterThan(way(-0.05, hz: 60), way(0, hz: 60))
        for hz in [20.0, 30, 120] { XCTAssertEqual(way(0, hz: hz), way(0, hz: 60), accuracy: 0.03) }
    }

    func testTheBodyLeansWithItsMassAndComesToRest() {
        let b = Balance(.command)
        var x = 0.0, v = 0.0, most = 0.0, back = 0.0
        func step(_ a: Double, _ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                v = max(0, v + a / 60); x += v / 60
                b.update(1.0 / 60, Triple(x, 0, 0), heading: .pi / 2, speed: v, weight: 1)
                most = max(most, b.forward); back = min(back, b.forward)
            }
        }
        step(0, 1); step(3, 0.65); step(0, 1.5)
        XCTAssertGreaterThan(most, 0.05)
        XCTAssertLessThan(most, 0.14)
        XCTAssertEqual(b.forward, 0, accuracy: 0.004)
        step(-5, 0.4); step(0, 0.2)
        XCTAssertLessThan(back, -0.04)
        step(0, 2)
        XCTAssertEqual(b.forward, 0, accuracy: 0.002)
        XCTAssertEqual(b.arms, 0, accuracy: 0.01)
        // A bend to the right leans to the right, and the gaze goes ahead.
        var h = 0.0, p = Triple()
        for _ in 0..<90 {
            h += 1.4 / 60
            p += Triple(sin(h), 0, -cos(h)) * (2.0 / 60)
            b.update(1.0 / 60, p, heading: h, speed: 2, weight: 1)
        }
        XCTAssertGreaterThan(b.sideways, 0.03)
        XCTAssertGreaterThan(b.lead, 0.05)
        // Somewhere else at once: nothing swings.
        b.update(1.0 / 60, Triple(50, 0, 0), heading: 0, speed: 0, weight: 1)
        XCTAssertEqual(b.forward, 0)
    }

    /// With the private body of the workshop, where it was imported.
    func testTheFeetStayOnTheGroundWhileTheBodySways() throws {
        guard let data = try? Repo.data("ios/PrivateAssets/jesus.glb") else { throw XCTSkip("Corpo privado ausente") }
        let g = try GameVillageTests.game(), model = try SkinnedModel(glb: data, walk: "walk")
        XCTAssertTrue(g.wear(model))
        var slides = 0.0, lean = 0.0, held: [Point3?] = [nil, nil], neck = 0.0
        for i in 0..<210 {
            var input = GameInput()
            if i > 60 && i < 110 { input.moveY = 1 }
            g.update(1.0 / 60, input, now: Double(i) / 60)
            let body = try XCTUnwrap(g.body)
            for k in 0..<2 where i < 55 || i > 170 {
                let ball = body.points.balls[k]
                if let was = held[k] { slides = max(slides, hypot(was.x - ball.x, was.z - ball.z)) }
                held[k] = ball
            }
            let h = body.points.head, n = body.points.hips
            lean = max(lean, hypot(h.x - n.x, h.z - n.z))
            neck = max(neck, abs(h.y - g.motion.y))
            if i == 55 { held = [nil, nil] }
        }
        XCTAssertLessThan(slides, 0.0015, "a standing foot slides")
        XCTAssertLessThan(lean, 0.24)
    }
}
