// The cases of test/galilee-physics.test.ts, and the scenes that ios/tools/gerar-objetos.mjs records with the original engine.
import Foundation
import XCTest
@testable import GTACore

/// Endless level ground with the walls a test gives it.
private final class FlatLand: ObjectLand {
    var height = 0.0
    var walls: [Obstacle] = []
    let groundLattice = 12.0
    func ground(_ x: Double, _ z: Double) -> Double { height }
    func surfaces(near p: Vec2, within r: Double) -> [Obstacle] { walls }
    func addObstacle(_ o: Obstacle) { walls.append(o) }
    func replaceObstacle(_ o: Obstacle, with next: Obstacle) { o.assign(next) }
    func supportAt(_ x: Double, _ z: Double, feetY: Double, grounded: Bool) -> Double { height }
    func clearLine(_ a: Vec2, _ b: Vec2) -> Bool { true }
}

/// What Rapier did in the same scenes.
private struct Original: Decodable {
    struct Nudge: Decodable { let kind: ObjectKind; let speed: Double; let door: String; let start, lean, farthest, back, end, height: Double }
    struct Release: Decodable { let kind: ObjectKind; let toss: Bool; let from: [Double]; let high, flight: Double; let end: [Double] }
    struct Float: Decodable { let kind: ObjectKind; let density: Double; let end: [Double]; let depth: Double }
    struct Skip: Decodable { let skips: Int; let strikes: [[Double]]; let end: [Double] }
    let nudges: [Nudge]
    let releases: [Release]
    let floats: [Float]
    let skip: Skip
    static let shared = try! JSONDecoder().decode(Original.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/object-physics.json"))
}

private let step = Motion.step
private func size(_ kind: ObjectKind) -> Point3 {
    let y = kind == .bench ? 0.237 : kind == .jar ? 0.3835 : 0.225, x = kind == .bench ? 0.854 : kind == .jar ? 0.271 : 0.31
    return Point3(x: x, y: y, z: kind == .bench ? 0.232 : x)
}
private func flatDistance(_ a: Point3, _ b: Point3) -> Double { hypot(a.x - b.x, a.z - b.z) }

final class ObjectPhysicsTests: XCTestCase {
    private func scene(_ placements: [ObjectPlacement], land: FlatLand = FlatLand(), budget: ObjectBudget = .desktop) -> ObjectPhysics {
        ObjectPhysics(land: land, layout: ObjectLayout(placements: placements), budget: budget)
    }

    // MARK: Time and range

    func testStepsAreFixedAndIndependentOfTheFrameRate() {
        func run(_ frames: Int, _ dt: Double) -> (ObjectPhysics, Int) {
            let sim = scene([ObjectPlacement(id: "a", kind: .jar, center: Point3(x: 0, y: 3, z: 0), half: size(.jar))])
            sim.focus(Vec2(0, 0))
            sim.activate(sim.items[0])
            var ticks = 0
            for _ in 0..<frames { ticks += sim.advance(dt, hero: Vec2(0, 0)) }
            return (sim, ticks)
        }
        let (a, atSixty) = run(30, 1.0 / 60), (b, atHigh) = run(72, 1.0 / 144)
        XCTAssertEqual(atSixty, 60)
        XCTAssertEqual(atHigh, 60)
        XCTAssertEqual(a.world.state(a.items[0].body!).position, b.world.state(b.items[0].body!).position)
        for bad in [0, -0.01, .nan, .infinity] { XCTAssertEqual(a.advance(bad), 0) }
        XCTAssertEqual(a.advance(3600), 10)
        XCTAssertEqual(ObjectPhysics.engineVersion, "5.7.0")
    }

    func testLeavingAndReturningKeepsTheDisplacedPose() {
        func run() -> [ObjectView] {
            var random = SeededRandom(502)
            let sim = scene([ObjectPlacement(id: "reed", kind: .basket, center: Point3(x: -12, y: 0.2, z: 0), half: Point3(x: 0.22, y: 0.2, z: 0.22))])
            let o = sim.items[0]
            sim.advance(step, hero: Vec2(0.01, 0))
            XCTAssertEqual(sim.current.count, 0)
            sim.advance(step, hero: Vec2(0, 0))
            XCTAssertEqual(sim.diagnostics().sleeping, 1)
            sim.advance(step, hero: Vec2(8, 0))
            XCTAssertNotNil(o.body, "the way out is wider than the way in")
            sim.activate(o)
            sim.world.setVelocity(o.body!, Point3(x: random.next() * 3 + 2, y: 1.3, z: random.next()), Point3(x: 0, y: 0, z: 0))
            for _ in 0..<400 { sim.advance(1.0 / 60, hero: Vec2(0, 0)) }
            XCTAssertEqual(sim.diagnostics().sleeping, 1)
            let end = o.position
            XCTAssert(end.x > -11.6 && end.y > 0, "\(end)")
            sim.advance(step, hero: Vec2(20, 0))
            XCTAssertNil(o.body)
            sim.advance(step, hero: o.ground)
            XCTAssertEqual(sim.diagnostics().sleeping, 1)
            XCTAssertEqual(o.position, end)
            return [sim[0]]
        }
        XCTAssertEqual(run(), run())
    }

    func testAWakeOfEverythingStaysInsideTheBudget() {
        for budget in [ObjectBudget.phone, .desktop] {
            let pots = (0..<130).map { i -> ObjectPlacement in
                let x = Double(i % 13 - 6), z = Double(i / 13 - 5)
                return ObjectPlacement(id: "pot\(i)", kind: .jar, center: Point3(x: x, y: 1, z: z), half: Point3(x: 0.12, y: 0.2, z: 0.12))
            }
            let sim = scene(pots, budget: budget)
            sim.focus(Vec2(0, 0))
            for o in sim.current { sim.activate(o) }
            sim.advance(step)
            let d = sim.diagnostics()
            XCTAssertEqual(d.awake, budget.rawValue)
            XCTAssertEqual(d.sleeping, 130 - budget.rawValue)
            XCTAssertFalse(d.overflowed)
            sim.focus(Vec2(200, 1))
            XCTAssertEqual(sim.current.count, 0)
        }
    }

    func testAThrownThingIsNotFrozenInTheAirByTheEdgeOfRange() {
        let sim = scene([ObjectPlacement(id: "arc", kind: .basket, center: Point3(x: -1, y: 2, z: 0), half: Point3(x: 0.24, y: 0.22, z: 0.24))])
        let o = sim.items[0]
        sim.advance(step, hero: Vec2(0, 0))
        sim.activate(o)
        sim.world.setVelocity(o.body!, Point3(x: 0, y: 1.8, z: 0), Point3(x: 0, y: 0, z: 0))
        for _ in 0..<24 { sim.advance(step, hero: Vec2(20, 0)) }
        XCTAssert(o.body != nil && o.position.y > 2.1)
        let position = o.position, velocity = sim.world.state(o.body!).velocity
        sim.focus(Vec2(400, 25))
        XCTAssertNil(o.body)
        sim.focus(Vec2(0, 0))
        let resumed = sim.world.state(o.body!)
        XCTAssertEqual(resumed.position, position)
        XCTAssertEqual(resumed.velocity, velocity)
        for _ in 0..<900 { sim.advance(step, hero: Vec2(20, 0)) }
        XCTAssert(o.position.y > 0.18 && o.position.y < 0.31, "\(o.position)")
        XCTAssertEqual(sim.current.count, 0)
    }

    // MARK: Pushing

    private struct Push { var start = 0.0, lean = 0.0, farthest = 0.0, back = 0.0, end = 0.0, height = 0.0, widest = 0.0 }

    private func nudge(_ kind: ObjectKind, _ speed: Double, door: String = "") -> Push {
        let half = size(kind), land = FlatLand(), at = Vec2(2, 2 - half.z - 0.31)
        let leaf = Obstacle(x: 2, z: 3.14, hx: 0.86, hz: 0.028, rot: 0, bottom: 0, top: 2.2)
        if door != "" { land.walls = [leaf] }
        let sim = scene([ObjectPlacement(id: "load", kind: kind, center: Point3(x: 2, y: half.y, z: 2), half: half)], land: land)
        let o = sim.items[0]
        sim.advance(1.0 / 60, hero: at)
        sim.touch(at, feet: 0, vx: 0, vz: -speed)
        XCTAssertEqual(sim.push.hits, 0, "leaving is not pushing")
        sim.touch(at, feet: 0, vx: 0, vz: speed)
        XCTAssertEqual(sim.push.hits, 1)
        var r = Push()
        r.start = sim.world.state(o.body!).velocity.z
        for tick in 0..<720 {
            if door == "open" && tick == 1 { leaf.rot = .pi / 2; leaf.x = 1.14; leaf.z = 4 }
            let before = o.position
            sim.advance(step, hero: at)
            r.lean = max(r.lean, 2 * (o.rotation.x * o.rotation.x + o.rotation.z * o.rotation.z))
            r.farthest = max(r.farthest, o.position.z - 2)
            r.back = min(r.back, sim.world.state(o.body!).velocity.z)
            r.widest = max(r.widest, flatDistance(before, o.position))
            XCTAssertGreaterThan(o.position.y, 0)
        }
        r.end = o.position.z - 2
        r.height = o.position.y
        return r
    }

    func testRunningPushesHarderThanWalkingAndHeavyThingsOnlyRock() {
        for kind in [ObjectKind.bench, .basket, .jar] {
            let walk = nudge(kind, 1.6), run = nudge(kind, 5.2), again = nudge(kind, 5.2)
            near(run.start / walk.start, 5.2 / 1.6, 0.001, kind.rawValue)
            XCTAssert(walk.end > 0 && run.farthest > walk.farthest && run.lean > 0.9, "\(kind) \(walk) \(run)")
            XCTAssertLessThan(run.widest, 0.064)
            XCTAssertEqual(again.end, run.end, "the same push gives the same result")
        }
        for kind in [ObjectKind.amphora, .stall] {
            let run = nudge(kind, 5.2)
            XCTAssert(run.lean > 0.0003 && run.lean < 0.008, "\(run)")
            XCTAssertEqual(run.end, 0)
        }
    }

    func testABasketStopsAtAClosedDoorAndPassesAnOpenOne() {
        let stop = nudge(.basket, 5.2, door: "closed"), pass = nudge(.basket, 5.2, door: "open")
        XCTAssert(stop.back < -0.2 && stop.farthest < 1.1, "\(stop)")
        XCTAssertGreaterThan(pass.farthest, 2)
    }

    /// The first instant is arithmetic and must agree. Afterwards each engine tumbles its own way, so only the size of the
    /// journey is compared. The largest difference seen is 24%, for the basket at a run.
    func testPushesGoAboutAsFarAsInTheOriginal() {
        for o in Original.shared.nudges {
            let r = nudge(o.kind, o.speed, door: o.door), what = "\(o.kind) \(o.speed) \(o.door)"
            near(r.start, o.start, 1e-4, what + " start")
            if o.kind.anchored {
                near(r.lean, o.lean, 1e-4, what + " lean")
                near(r.farthest, o.farthest, 1e-4, what + " farthest")
            } else {
                near(r.farthest, o.farthest, max(0.1, 0.35 * o.farthest), what + " farthest")
            }
        }
    }

    func testTheHeroIsSolidForWhatIsAlreadyLoose() {
        let sim = scene([ObjectPlacement(id: "b", kind: .basket, center: Point3(x: 0, y: 0.225, z: 0), half: size(.basket))])
        let o = sim.items[0]
        sim.advance(step, hero: Vec2(0, 1.2), feet: 0)
        XCTAssert(o.primed)
        for i in 0..<60 { sim.advance(1.0 / 60, hero: Vec2(0, 1.2 - Double(i) / 60 * 1.2), feet: 0) }
        XCTAssertEqual(o.position.z, 0, "his capsule alone does not move what nobody pushed")
        sim.advance(step, hero: Vec2(0, 1.2), feet: 0)
        sim.activate(o)
        for i in 0..<90 {
            let z = 1.2 - Double(i) / 60 * 1.4
            sim.advance(1.0 / 60, hero: Vec2(0, z), feet: 0)
            XCTAssertGreaterThan(z - o.position.z, bodyRadius + 0.2, "frame \(i)")
        }
        XCTAssertLessThan(o.position.z, -1.2)
    }

    func testOnlyARunKicksAPebble() {
        let sim = scene([ObjectPlacement(id: "s", kind: .stone, center: Point3(x: 0, y: 0.024, z: 0), half: Point3(x: 0.081, y: 0.024, z: 0.064))])
        sim.advance(step, hero: Vec2(0, 0.4))
        sim.touch(Vec2(0, 0.4), feet: 0, vx: 0, vz: -1.6)
        XCTAssertEqual(sim.push.hits, 0)
        sim.touch(Vec2(0, 0.4), feet: 0, vx: 0, vz: -4)
        XCTAssertEqual(sim.push.hits, 1)
        for _ in 0..<240 { sim.advance(1.0 / 60, hero: Vec2(0, 0.4)) }
        XCTAssertLessThan(sim[0].position.z, -0.5)
        near(sim[0].position.y, 0.024, 0.02)
    }

    // MARK: People

    func testAThrownBasketStopsAtAPersonWhoDoesNotMove() {
        let sim = scene([ObjectPlacement(id: "b", kind: .basket, center: Point3(x: 0, y: 1, z: 0), half: size(.basket))])
        let o = sim.items[0]
        func people(_ z: Double) { sim.people.begin(around: Vec2(0, 0)); sim.people.add("simao", at: Vec2(0, z), ground: 0); sim.people.end() }
        people(3)
        sim.advance(step, hero: Vec2(0, 0))
        sim.activate(o)
        sim.world.setVelocity(o.body!, Point3(x: 0, y: 2, z: 6), Point3(x: 0, y: 0, z: 0))
        for _ in 0..<300 {
            people(3)
            sim.advance(1.0 / 60, hero: Vec2(0, 0))
            XCTAssertLessThan(o.position.z, 2.43)
        }
        XCTAssertGreaterThan(o.position.z, 1.9)
        XCTAssertGreaterThan(sim.people.stops, 0)
        XCTAssertEqual(sim.people.last?.id, "simao")
        sim.people.begin(around: Vec2(0, 0))
        sim.people.end()
        XCTAssertEqual(sim.people.count, 0)
    }

    // MARK: Hands

    private func hands(_ kind: ObjectKind, floor: Double = 0) -> (sim: ObjectPhysics, o: LooseObject, hero: Walker, wait: (Double) -> (high: Double, flight: Double)) {
        let stone = kind == .stone, half = stone ? Point3(x: 0.081, y: 0.024, z: 0.064) : Point3(x: 0.26, y: 0.21, z: 0.26)
        let land = FlatLand()
        land.height = floor
        let sim = scene([ObjectPlacement(id: "tray:4", kind: kind, center: Point3(x: 1, y: half.y, z: 1.73), half: half)], land: land)
        let o = sim.items[0], hero = Walker(pos: Vec2(1, 1), heading: .pi)
        // The deck under him, in the scenes on the lake.
        if floor < 0 { sim.hands.deck = { x, z in hypot(x - 1, z - 1) < 0.3 ? 0 : nil } }
        sim.advance(1.0 / 60, hero: hero.pos)
        return (sim, o, hero, { seconds in
            var high = 0.0, flight = 0.0
            for i in 0..<Int((seconds / step).rounded()) {
                sim.advance(step, hero: hero.pos)
                sim.hands.follow(step, hero, feet: 0)
                high = max(high, o.position.y)
                if flight == 0 && !sim.hands.carrying && o.position.y < o.half.y + 0.03 { flight = Double(i + 1) * step }
            }
            return (high, flight)
        })
    }

    func testOnlyLightThingsCanBeTaken() {
        for kind in ObjectKind.allCases {
            let (sim, _, hero, _) = hands(kind)
            let offered = sim.hands.prompts(hero, feet: 0).map(\.label)
            XCTAssertEqual(offered, kind.goods.mass <= 5 ? ["Pegar " + kind.goods.name] : [], kind.rawValue)
            XCTAssertEqual(sim.hands.use(.take(0), hero, feet: 0), kind.goods.mass <= 5)
        }
    }

    func testReachIsTheOneOfTheOriginal() {
        let (sim, _, _, _) = hands(.jar)
        func offered(_ x: Double, _ z: Double, _ heading: Double, _ y: Double = 0) -> Bool { !sim.hands.prompts(Walker(pos: Vec2(x, z), heading: heading), feet: y).isEmpty }
        XCTAssert(offered(1, 0.24, .pi))
        XCTAssertFalse(offered(1, 0.2, .pi), "further than 1.5 m")
        XCTAssertFalse(offered(1, 1, 0), "behind his back")
        XCTAssertFalse(offered(1, 1, .pi, 0.8), "below his hands")
        XCTAssertFalse(offered(1, 1, .pi, -1.4), "above his hands")
    }

    func testTakeCarryAndSetDown() {
        let (sim, o, hero, wait) = hands(.basket)
        XCTAssert(sim.hands.use(.take(0), hero, feet: 0))
        XCTAssert(sim.hands.carrying && sim[0].carried)
        XCTAssertEqual(sim.hands.prompts(hero, feet: 0), [], "still on its way to his chest")
        _ = wait(0.5)
        XCTAssertEqual(sim.hands.prompts(hero, feet: 0).map(\.label), ["Pousar", "Arremessar"])
        near(o.position.y, 1.045, 1e-9)
        near(o.ground, Vec2(1, 1.43), 1e-9)
        let hand = Point3(x: 1.1, y: 1.2, z: 1.4)
        sim.hands.follow(step, hero, feet: 0, hand: hand)
        near(o.position.y, hand.y, 1e-9)
        near(o.ground, Vec2(hand.x, hand.z), 1e-9)
        XCTAssert(sim.hands.use(.place, hero, feet: 0))
        _ = wait(3)
        XCTAssertFalse(sim[0].carried)
        XCTAssert(o.position.z > 1.5 && o.position.z < 2.2, "\(o.position)")
        near(o.position.y, 0.21, 0.025)
        XCTAssertEqual(sim.diagnostics().awake, 0)
    }

    func testAShortPressSetsDownAndALongOneThrows() {
        for (seconds, thrown) in [(0.2, false), (0.5, true)] {
            let (sim, _, hero, wait) = hands(.basket)
            var released: Bool?
            sim.hands.onRelease = { released = $0 }
            sim.hands.use(.take(0), hero, feet: 0, down: true)
            _ = wait(0.5)
            XCTAssert(sim.hands.use(.place, hero, feet: 0, down: true))
            XCTAssertEqual(sim.hands.prompts(hero, feet: 0).map(\.label), ["Segure para lançar"])
            for _ in 0..<Int(seconds * 60) { sim.hands.button(hero, feet: 0, 1.0 / 60, down: true) }
            XCTAssertEqual(sim.hands.prompts(hero, feet: 0).map(\.label), [thrown ? "Solte para lançar" : "Segure para lançar"])
            sim.hands.button(hero, feet: 0, 1.0 / 60, down: false)
            _ = wait(1)
            XCTAssertEqual(released, thrown)
        }
        let (sim, _, hero, wait) = hands(.basket)
        sim.hands.use(.take(0), hero, feet: 0)
        _ = wait(0.5)
        sim.hands.use(.place, hero, feet: 0, down: true)
        sim.hands.cancelPress()
        sim.hands.button(hero, feet: 0, 1, down: false)
        XCTAssert(sim.hands.carrying, "a cancelled press does nothing")
        sim.hands.follow(step, hero, feet: 0, wet: true)
        XCTAssertFalse(sim.hands.carrying, "a swimmer lets go")
    }

    /// The arc is the same. After the first bounce the resting places are up to 1.7 m apart.
    func testReleasesFlyLikeInTheOriginal() {
        for r in Original.shared.releases {
            let (sim, o, hero, wait) = hands(r.kind), what = "\(r.kind) \(r.toss ? "thrown" : "set down")"
            sim.hands.use(.take(0), hero, feet: 0)
            _ = wait(0.5)
            near(o.position.x, r.from[0], 1e-4, what); near(o.position.y, r.from[1], 1e-4, what); near(o.position.z, r.from[2], 1e-4, what)
            sim.hands.use(r.toss ? .toss : .place, hero, feet: 0)
            let (high, flight) = wait(6)
            near(high, r.high, 0.012, what + " height of the arc")
            if r.toss {
                XCTAssertLessThan(hypot(o.position.x - r.end[0], o.position.z - r.end[2]), 2.2, what)
                XCTAssertGreaterThan(o.position.z, 3.5, what)
            } else {
                near(o.position.z, r.end[2], 0.03, what)
                near(o.position.x, r.end[0], 0.03, what)
                near(o.position.y, r.end[1], 0.01, what)
                near(flight, r.flight, 0.03, what)
            }
            XCTAssertEqual(sim.diagnostics().awake, 0, what)
        }
    }

    func testCarryingStopsAtAWall() {
        let (sim, o, hero, wait) = hands(.basket)
        (sim.land as! FlatLand).walls = [Obstacle(x: 1, z: 1.5, hx: 2, hz: 0.05, rot: 0, bottom: 0, top: 3)]
        sim.hands.use(.take(0), hero, feet: 0)
        _ = wait(0.5)
        XCTAssertLessThan(o.position.z, 1.45 - 0.2)
        sim.hands.use(.place, hero, feet: 0)
        _ = wait(3)
        XCTAssertLessThan(o.position.z, 1.45, "it does not cross the wall when set down")
    }

    // MARK: Water

    private func lake(_ kind: ObjectKind, _ dt: Double, _ frames: Int) -> (ObjectPhysics, LooseObject) {
        let (sim, o, hero, _) = hands(kind, floor: -2)
        sim.water.lake = ObjectWater.Lake(wave: { _, _ in 0 }, bed: { _, _ in -2 })
        sim.activate(o)
        sim.world.setVelocity(o.body!, Point3(x: 0.3, y: -0.3, z: 0.1), Point3(x: 0, y: 0, z: 0))
        for _ in 0..<frames { sim.advance(dt, hero: hero.pos) }
        return (sim, o)
    }

    func testThingsFloatAtTheDepthOfTheirDensityOrSink() {
        for f in Original.shared.floats {
            let (sim, o) = lake(f.kind, 1.0 / 60, 360)
            if f.density < 1000 {
                let depth = (o.half.y - o.position.y) / (2 * o.half.y)
                near(depth, f.density / 1000, 0.06, f.kind.rawValue)
                near(depth, f.depth, 0.03, f.kind.rawValue)
                XCTAssertEqual(sim.diagnostics().afloat, 1)
            } else {
                near(o.position.y, f.end[1], 0.05, f.kind.rawValue)
                XCTAssertEqual(sim.diagnostics().submerged, 1)
            }
            XCTAssertLessThan(hypot(o.position.x - f.end[0], o.position.z - f.end[2]), 0.12, f.kind.rawValue)
            XCTAssertEqual(sim.water.entries, 1)
        }
    }

    func testFloatingDoesNotDependOnTheFrameRate() {
        let slow = lake(.basket, 1.0 / 30, 120).1, fast = lake(.basket, 1.0 / 120, 480).1
        XCTAssertEqual(slow.position, fast.position)
    }

    func testAFlatStoneSkipsAndThenSinks() {
        let (sim, o, hero, wait) = hands(.stone, floor: -2)
        var strikes: [ObjectWater.Splash] = []
        sim.water.lake = ObjectWater.Lake(wave: { _, _ in 0 }, bed: { _, _ in -2 })
        sim.water.onSplash = { strikes.append($0) }
        XCTAssert(sim.hands.use(.take(0), hero, feet: 0))
        _ = wait(0.6)
        XCTAssert(sim.hands.use(.toss, hero, feet: 0))
        _ = wait(6)
        let original = Original.shared.skip
        XCTAssertEqual(sim.water.skips, original.skips)
        XCTAssertEqual(strikes.count, original.strikes.count)
        for (a, b) in zip(strikes, original.strikes) {
            near(a.at, Vec2(b[0], b[1]), 0.2)
            near(a.power, b[2], 0.03)
        }
        near(o.position.z, original.end[2], 0.4)
        near(o.position.y, original.end[1], 0.03)
    }

    // MARK: Reading

    func testChangesListOnlyWhatMovedAndResetPutsItBack() {
        let half = size(.basket)
        let sim = scene([ObjectPlacement(id: "a", kind: .basket, center: Point3(x: 0, y: 0.225, z: 0), half: half),
                         ObjectPlacement(id: "b", kind: .jar, center: Point3(x: 4, y: 0.3835, z: 0), half: size(.jar), angle: 0.7)])
        XCTAssertEqual(sim.count, 2)
        sim.advance(step, hero: Vec2(0, 0.7))
        XCTAssertEqual(sim.takeChanges(), [])
        sim.touch(Vec2(0, 0.61), feet: 0, vx: 0, vz: -4)
        for _ in 0..<60 { sim.advance(1.0 / 60, hero: Vec2(0, 0.7)) }
        XCTAssertEqual(sim.takeChanges(), [0])
        XCTAssertEqual(sim.takeChanges(), [])
        XCTAssertLessThan(sim[0].position.z, -0.3)
        near(sim[1].rotation.y, sin(0.35), 1e-12)
        sim.reset()
        XCTAssertEqual(sim.takeChanges(), [0])
        XCTAssertEqual(sim[0].position, Point3(x: 0, y: 0.225, z: 0))
        sim.advance(step, hero: Vec2(0, 0.7))
        XCTAssertEqual(sim.diagnostics().sleeping, 2)
    }
}
