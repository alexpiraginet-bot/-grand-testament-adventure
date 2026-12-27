// The first minute of somebody who only pushes the stick forward, and the camera with a wall at his back.
import Foundation
import XCTest
@testable import GTACore

final class FirstWalkTests: XCTestCase {
    /// Between the wall of a house and a low block of stone, where the straight line from the start to the beach ended.
    private static let corner = Vec2(-9.1, 52.6), toBeach = -179.446 * Double.pi / 180

    private func step(_ g: GameSimulation, _ forward: Double = 0, look: Double = 0) -> CameraPose {
        var i = GameInput()
        (i.moveY, i.lookX) = (forward, look)
        g.update(1.0 / 60, i, now: 1)
        return g.camera(portrait: true, aspect: 0.46)
    }

    private func put(_ g: GameSimulation, _ p: Vec2, _ heading: Double) {
        (g.hero.pos, g.hero.heading, g.yaw) = (p, heading, heading)
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        _ = step(g)
    }

    func testTheStickHeldForwardLeadsDownTheStreet() throws {
        let g = try GameVillageTests.game(region: true, wide: true), start = g.hero.pos
        var still = 0, longest = 0
        for _ in 0..<(35 * 60) {
            _ = step(g, 1)
            still = g.pace < 0.3 ? still + 1 : 0
            longest = max(longest, still)
        }
        XCTAssertGreaterThan(distance(start, g.hero.pos), 60)
        XCTAssertLessThan(longest, 30, "he stands for half a second")
    }

    func testHeWalksRoundALowBlockAndNotAlongAWall() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        put(g, Self.corner, Self.toBeach)
        for _ in 0..<(4 * 60) { _ = step(g, 1) }
        XCTAssertGreaterThan(g.hero.pos.z, 55.5, "the block holds him")
        // Straight at the wall of the house, with no gap within reach, he stays where he is.
        put(g, Vec2(-9.1, 49.6), -98 * .pi / 180)
        let before = g.hero.pos
        for _ in 0..<(3 * 60) { _ = step(g, 1) }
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
}
