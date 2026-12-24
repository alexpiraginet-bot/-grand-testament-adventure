// While his hands help somebody the picture shows both of them, from the side, in the room as in the street.
import Foundation
import XCTest
@testable import GTACore

final class CareCameraTests: XCTestCase {
    /// Where a point is in the picture: -1...1 across and up, nil behind the eye.
    static func shown(_ p: Point3, _ c: CameraPose, _ aspect: Double) -> Vec2? {
        let to = c.target - c.eye, l = to.size, f = to * (1 / l), flat = max(1e-6, hypot(f.x, f.z))
        let right = Point3(x: -f.z / flat, y: 0, z: f.x / flat), up = Point3(x: right.y * f.z - right.z * f.y, y: right.z * f.x - right.x * f.z, z: right.x * f.y - right.y * f.x)
        func dot(_ a: Point3, _ b: Point3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
        let d = p - c.eye, depth = dot(d, f), k = tan(c.fov * .pi / 360)
        return depth > 0.05 ? Vec2(dot(d, right) / (depth * k * aspect), dot(d, up) / (depth * k)) : nil
    }
    /// Runs until the hand rests, and looks at the picture.
    private func look(_ p: MissionPlayer, _ name: String, _ button: String) throws {
        let g = p.g, who = p.who(name)
        p.press(button)
        XCTAssertTrue(p.run(9) { g.care.phase == .hold }, p.where)
        p.run(0.5)
        XCTAssertGreaterThan(g.careCamera.share, 0.9, name)
        let pose = g.camera(portrait: true), body = Point3(g.hero.pos, y: g.motion.y + 1.5 - 0.45 * g.care.knee)
        for at in [body, who.point(.head)] {
            let s = try XCTUnwrap(Self.shown(at, pose, 0.46), name)
            XCTAssertLessThan(abs(s.x), 1, name)
            XCTAssertLessThan(abs(s.z), 0.85, name)
        }
        // Neither from behind his back nor over the shoulder of the other one.
        let line = heading(from: g.hero.pos, to: Vec2(g.care.aim.x, g.care.aim.z)), mid = pose.target
        let angle = abs(turnBetween(line, atan2(pose.eye.x - mid.x, -(pose.eye.z - mid.z))))
        XCTAssertGreaterThan(angle, 0.4, name)
        XCTAssertLessThan(angle, 2.45, name)
        XCTAssertLessThan(pose.fov, 81, name)
        XCTAssertGreaterThan(g.world.physics.cameraRay(mid, pose.eye, radius: 0.1), 0.99, "the eye is in a wall")
    }

    func testBothAreInThePicture() throws {
        let room = try MissionPlayer("mc-sogra", step: 4)
        try look(room, "sogra", "Tomar pela mão")
        // Afterwards the picture is the usual one again.
        XCTAssertTrue(room.run(12) { !room.g.care.isActive && room.g.careCamera.share == 0 }, room.where)

        let door = try MissionPlayer("mc-sogra", step: 9)
        XCTAssertTrue(door.go(to: door.who("idosa").pos, within: 1.3), door.where)
        try look(door, "idosa", "Pôr as mãos sobre ela")
    }

    /// The player turns the picture: from then on it is his.
    func testItGivesWayToThePlayer() throws {
        let p = try MissionPlayer("mc-sogra", step: 4), g = p.g
        p.press("Tomar pela mão")
        XCTAssertTrue(p.run(9) { g.careCamera.share > 0.5 }, p.where)
        for _ in 0..<15 {
            var input = GameInput()
            input.lookX = 4
            g.update(1.0 / 30, input, now: 1)
            _ = g.camera(portrait: true)
        }
        XCTAssertEqual(g.careCamera.share, 0)
        // It does not come back by itself in the middle of the act.
        p.run(1.2)
        XCTAssertEqual(g.careCamera.share, 0)
        XCTAssertTrue(p.run(12) { !g.care.isActive }, p.where)
    }
}
