// The hand of Jesus reaches the one whom he helps: measured on his real body in the game, not on the plan of the act.
import Foundation
import XCTest
@testable import GTACore

final class CareHandsTests: XCTestCase {
    private func wrist(_ g: GameSimulation) throws -> Point3 {
        guard let hand = g.body?.rig["RightHand"] else { throw XCTSkip("the private hero was not imported") }
        let p = hand.livePosition
        return Point3(x: p.x, y: p.y, z: p.z)
    }

    /// From the mat to her feet her hand stays in his, and he is upright all the while.
    func testHeRaisesHerByTheHand() throws {
        let p = try MissionPlayer("mc-sogra", step: 4), g = p.g, who = p.who("sogra")
        _ = try wrist(g)
        p.press("Tomar pela mão")
        XCTAssertTrue(p.run(9) { g.care.phase == .hold }, p.where)
        var worst = 0.0, frames = 0
        while g.care.phase == .hold, frames < 400 {
            p.run(1.0 / 30)
            frames += 1
            guard g.care.phase == .hold else { break }
            let his = try wrist(g), hers = [who.point(.leftHand), who.point(.rightHand)].map { ($0 - his).size }.min()!
            worst = max(worst, hers)
            // Wrist to wrist, with both palms between them.
            XCTAssertLessThan(hers, 0.26, "after \(frames) frames, knee \(g.care.knee)")
        }
        XCTAssertGreaterThan(frames, 40)
        XCTAssertLessThan(worst, 0.16)
        XCTAssertTrue(p.run(2) { !g.care.isActive && who.isUp }, p.where)
        XCTAssertEqual(g.care.knee, 0)
    }

    /// A hand on the shoulder of somebody who stands lies on it.
    func testHisHandLiesOnTheShoulder() throws {
        let p = try MissionPlayer("mc-sogra", step: 9), g = p.g, who = p.who("carregador")
        _ = try wrist(g)
        XCTAssertTrue(p.go(to: who.pos, within: 1.3), p.where)
        p.press("Tocar o ombro dele")
        XCTAssertTrue(p.run(9) { g.care.phase == .hold }, p.where)
        p.run(0.3)
        let far = (try wrist(g) - who.point(.shoulder)).size
        XCTAssertLessThan(far, 0.15)
    }

    /// In the crowd at the door people stand in his way. He finds a place beside the one who waits for him, and where he is
    /// shut in between jars and shoulders the player hears of it soon.
    func testHeFindsHisWayToSomebodyInTheCrowd() throws {
        let p = try MissionPlayer("mc-sogra", step: 9), g = p.g
        var sides = 0, touched = 0
        for name in ["carregador", "idosa", "moca"] {
            let who = p.who(name)
            for k in 0..<8 {
                let a = Double(k) * .pi / 4, from = Vec2(who.pos.x + sin(a) * 1.35, who.pos.z - cos(a) * 1.35)
                guard g.canStand(from), g.world.physics.clearLine(from, who.pos), g.stage?.occupied(from.x, from.z, radius: 0.25) != true else { continue }
                g.put(at: from, heading: a + .pi)
                sides += 1
                var isTouched = false, plan = Care.Plan(.lay(.shoulder), for: who, hold: 0.3)
                plan.onTouch = { isTouched = true }
                XCTAssertTrue(g.care(plan), "\(name) from \(k)")
                let start = g.time
                XCTAssertTrue(p.run(9) { isTouched || !g.care.isActive }, "\(name) from \(k): \(from), he is at \(g.hero.pos), \(p.where)")
                if isTouched { touched += 1 } else { XCTAssertLessThan(g.time - start, 4.5, "\(name) from \(k)") }
                p.run(4) { !g.care.isActive }
            }
        }
        XCTAssertGreaterThan(sides, 6)
        XCTAssertGreaterThanOrEqual(touched, sides - 1, "of \(sides)")
    }
}
