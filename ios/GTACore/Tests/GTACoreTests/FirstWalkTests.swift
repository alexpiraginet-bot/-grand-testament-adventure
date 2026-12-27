// The first minute of somebody who only pushes the stick forward, and the camera with a wall at his back.
import Foundation
import XCTest
@testable import GTACore

final class FirstWalkTests: XCTestCase {
    /// Between the wall of a house and a low block of stone, where the straight line from the start to the beach ended.
    private static let corner = Vec2(-9.1, 52.6), toBeach = -179.446 * Double.pi / 180
    /// Between the trunk of a tree and the wall of a house: there a phone stood still for half a minute.
    private static let gap = Vec2(-11.03, 48.0)

    private func step(_ g: GameSimulation, _ forward: Double = 0, side: Double = 0, runs: Bool = false, look: Double = 0, dt: Double = 1 / 60.0) -> CameraPose {
        var i = GameInput()
        (i.moveY, i.moveX, i.run, i.lookX) = (forward, side, runs, look)
        g.update(dt, i, now: 1)
        return g.camera(portrait: true, aspect: 0.46)
    }

    private func put(_ g: GameSimulation, _ p: Vec2, _ heading: Double) {
        (g.hero.pos, g.hero.heading, g.yaw) = (p, heading, heading)
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        _ = step(g)
    }

    /// Whoever begins for the first time, begins again or comes back to a mission without a saved place looks down the same street.
    func testEveryBeginningLooksDownTheStreet() throws {
        let g = try GameVillageTests.game(region: true, wide: true), first = g.yaw
        XCTAssertEqual(first * 180 / .pi, 172.6, accuracy: 0.5)
        put(g, Vec2(-6, 60), 1)
        g.restart(now: 1)
        XCTAssertEqual(g.yaw, first, accuracy: 1e-9)
        XCTAssertEqual(g.hero.heading, first, accuracy: 1e-9)
        g.visit(resume: false, now: 1)
        g.save.current = nil
        g.returnToMissions(now: 1)
        XCTAssertEqual(g.hero.heading, first, accuracy: 1e-9)
    }

    /// As on the phone: pressed for five seconds and let go, again and again, with the finger straight or a little aside of the middle.
    func testTheStickHeldForwardLeadsDownTheStreet() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        for (side, runs) in [(0, false), (0, true), (-0.06, true), (0.06, true)] {
            g.restart(now: 1)
            let start = g.hero.pos
            for k in 0..<(30 * 30) { _ = k % 150 > 145 ? step(g, dt: 1 / 30.0) : step(g, 0.99, side: side, runs: runs, dt: 1 / 30.0) }
            XCTAssertGreaterThan(distance(start, g.hero.pos), runs ? 45 : 50, "finger \(side), runs \(runs): he stands at \(g.hero.pos)")
        }
    }

    func testHeWalksRoundWhatIsSmallAndNotAlongAWall() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        put(g, Self.corner, Self.toBeach)
        for _ in 0..<(4 * 60) { _ = step(g, 1) }
        XCTAssertGreaterThan(g.hero.pos.z, 55.5, "the block holds him")
        put(g, Self.gap, Self.toBeach)
        for _ in 0..<(8 * 60) { _ = step(g, 1) }
        XCTAssertGreaterThan(g.hero.pos.z, 50, "the gap beside the tree holds him")
        // Straight at the long wall of the synagogue he stays where he is.
        let h = try XCTUnwrap(g.world.physics.halls.first), wall = h.at(-10, 2)
        put(g, wall, heading(from: wall, to: h.at(0, 2)))
        for _ in 0..<(4 * 60) { _ = step(g, 1) }
        let before = g.hero.pos
        for _ in 0..<(4 * 60) { _ = step(g, 1) }
        XCTAssertLessThan(distance(before, g.hero.pos), 1.0)
    }

    func testAWallAtHisBackNeverFillsThePictureWithHim() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        put(g, Vec2(-9.15, 53.0), Self.toBeach)
        // Five degrees a frame, once around him.
        let look = 5 * Double.pi / 180 / (1.6 * g.sensitivity / 100 * 0.0042)
        var least = 9.0, leap = 0.0, last: Double?
        for _ in 0..<72 {
            let eye = step(g, look: look).eye, away = (eye - Point3(g.hero.pos, y: g.motion.followY + 1.55)).size
            least = min(least, away)
            if away < 0.6 { XCTAssertEqual(g.heroSeen, 0, accuracy: 0.001, "\(away) m") }
            if away > 0.95 { XCTAssertEqual(g.heroSeen, 1, accuracy: 0.001, "\(away) m") }
            if let last { leap = max(leap, away - last) }
            last = away
        }
        XCTAssertLessThan(least, 0.3, "no wall at his back here: the test shows nothing")
        XCTAssertLessThan(leap, 0.25, "the camera leaps out")
        for _ in 0..<60 { _ = step(g) }
        XCTAssertEqual(g.heroSeen, 1, accuracy: 0.001)
    }

    /// With a wall behind and another right ahead there is nothing to see but stone, unless the eye steps aside. Then he is in the picture.
    func testBetweenTwoWallsHeStaysInThePicture() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        var closed = 0
        for p in [Self.gap, Vec2(-9.15, 53.05), Vec2(-5.82, 80.56), Vec2(-2.90, 102.45), Vec2(0.15, 118.08), Vec2(-11.31, 70.44)] {
            for d in stride(from: 0.0, to: 360, by: 15) {
                put(g, p, d * .pi / 180)
                var pose = step(g)
                for _ in 0..<40 { pose = step(g) }
                let head = Point3(g.hero.pos, y: g.motion.followY + 1.55), way = atan2(pose.target.x - pose.eye.x, -(pose.target.z - pose.eye.z))
                let far = Point3(x: head.x + sin(way) * 5, y: head.y - 0.5, z: head.z - cos(way) * 5), ahead = 5 * g.world.physics.cameraRay(head, far, radius: 0.1)
                if ahead < 2 { closed += 1 }
                XCTAssertTrue(g.heroSeen > 0.9 || ahead > 2, "\(p) \(d)°: he is not seen (\(g.heroSeen)) and the wall is \(ahead) m ahead")
            }
        }
        XCTAssertGreaterThan(closed, 30, "nowhere a wall ahead: the test shows nothing")
    }

    /// The street may lie open ahead: two seconds after the player has let go he is in the picture all the same.
    func testNobodyWaitsLongToSeeHim() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        for p in [Vec2(-9.15, 53.05), Vec2(-5.82, 80.56), Vec2(-11.31, 70.44), Vec2(-3.59, 36.10), Vec2(-24.07, 43.02)] {
            for d in stride(from: 0.0, to: 360, by: 15) {
                put(g, p, d * .pi / 180)
                for _ in 0..<60 { _ = step(g, dt: 1 / 30.0) }
                XCTAssertGreaterThan(g.heroSeen, 0.9, "\(p) \(d)°: \(g.boom.x) m")
            }
        }
    }

    /// "Desça até a praia" was done in the bed of the dry stream, two hundred metres before the lake.
    func testTheBeachIsBesideTheLake() throws {
        let g = try GameVillageTests.game(region: true, wide: true), land = g.world.terrain, bed = Vec2(-2, 132)
        XCTAssertLessThan(land.heightAt(bed), 0.6, "no low ground here: the test shows nothing")
        put(g, bed, 0)
        for _ in 0..<30 { _ = step(g) }
        XCTAssertEqual(g.missions.mission, 0)
        for x in stride(from: -60.0, through: 60, by: 2) { for z in stride(from: 40.0, through: 280, by: 2) where land.heightAt(x, z) <= 0.6 {
            XCTAssertFalse(g.isShore(Vec2(x, z)), "\(x), \(z)")
        } }
        // Whoever comes down to the lake far from the marked place has come to the beach too.
        for x in [-150.0, -90, -40, 40] {
            let edge = try XCTUnwrap(stride(from: 250.0, through: 400, by: 0.5).first { land.heightAt(x, $0) < 0.2 })
            XCTAssertTrue(g.isShore(Vec2(x, edge)), "\(x)")
        }
        put(g, Vec2(-90, 328), 0)
        for _ in 0..<30 { _ = step(g) }
        XCTAssertEqual(g.missions.mission, 1)
    }

    /// Behind the first page the camera goes round him. Whoever has saved in a corner must not look out from inside his body.
    func testTheFirstPageShowsHimFromOutside() throws {
        let g = try GameVillageTests.game(region: true, wide: true, begins: false), start = g.hero.pos
        func nearest(_ p: Vec2) -> (least: Double, turned: Double) {
            put(g, p, 0)
            var least = 9.0, turned = 0.0, last: Point3?
            for _ in 0..<540 {
                let eye = step(g, dt: 0.1).eye
                least = min(least, (eye - Point3(g.hero.pos, y: g.motion.followY + 1.55)).size)
                if let last { turned += (eye - last).size }
                last = eye
            }
            return (least, turned)
        }
        for p in [Self.gap, Vec2(-9.15, 53.05), Vec2(-5.82, 80.56), Vec2(-11.31, 70.44)] {
            let least = nearest(p).least
            XCTAssertGreaterThan(least, CameraDetour.room, "\(p): \(least) m")
        }
        let open = nearest(start)
        XCTAssertGreaterThan(open.least, CameraDetour.room)
        XCTAssertGreaterThan(open.turned, 20, "in the street it stands still")
        XCTAssertNil(OpenArc(arms: Array(repeating: 7, count: 24)), "with room all round it goes round")
    }
}
