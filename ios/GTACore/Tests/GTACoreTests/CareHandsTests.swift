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

    /// With both hands his right one is on the right: on the ears of the deaf man they lie on both sides of the head, and his arms never cross.
    func testBothHandsLieOnTheirOwnSide() throws {
        for (id, step, name, label) in [("mc-decapolis", 5, "homem", "Tocar os ouvidos dele"), ("mc-sogra", 9, "idosa", "Pôr as mãos sobre ela")] {
            let p = try MissionPlayer(id, step: step, region: id == "mc-decapolis"), g = p.g, who = p.who(name)
            _ = try wrist(g)
            p.press(label, on: who)
            XCTAssertTrue(p.run(12) { g.care.phase == .hold }, p.where)
            p.run(0.6)
            let rig = try XCTUnwrap(g.body?.rig), side = Vec2(cos(g.hero.heading), sin(g.hero.heading)), ahead = Vec2(sin(g.hero.heading), -cos(g.hero.heading))
            func palm(_ s: String) throws -> Triple { try XCTUnwrap(rig[s + "HandMiddle1"] ?? rig[s + "Hand"]).livePosition }
            let r = try palm("Right"), l = try palm("Left"), apart = (r.x - l.x) * side.x + (r.z - l.z) * side.z
            XCTAssertGreaterThan(apart, 0.06, "\(id): his arms cross")
            guard id == "mc-decapolis" else { continue }
            let head = try XCTUnwrap(rig["Head"]).livePosition, hips = try XCTUnwrap(rig["Hips"]).livePosition
            XCTAssertLessThan(hypot(head.x - hips.x, head.z - hips.z), 0.12, "he leans")
            let ear = who.point(.ear)
            for s in ["Right", "Left"] {
                let tip = try XCTUnwrap(rig[s + "HandMiddle4"] ?? rig[s + "HandMiddle3"]).livePosition, off = Vec2(tip.x - ear.x, tip.z - ear.z)
                XCTAssertLessThan(abs(off.x * ahead.x + off.z * ahead.z), 0.05, "\(s): before his face, and not at his ears")
                XCTAssertLessThan(abs(tip.y - ear.y), 0.06, s)
                XCTAssertLessThan(abs(off.x * side.x + off.z * side.z), 0.12, "\(s): in the air")
            }
        }
    }

    /// To command he comes face to face with the man, and stands upright: his head over his hips, whatever his arm does.
    func testHeCommandsFaceToFaceAndUpright() throws {
        let p = try MissionPlayer("mc-sogra", step: 9), g = p.g, who = p.who("atormentado")
        _ = try wrist(g)
        var ways = 0
        for from in [Vec2(-9.15, 242.36), Vec2(-9.15, 241.5), Vec2(-7.6, 243.2)] where g.canStand(from) && g.stage?.occupied(from.x, from.z, radius: 0.25) != true {
            g.put(at: from, heading: heading(from: from, to: who.pos))
            var isDone = false, plan = Care.Plan(.command, for: who, hold: 1.5)
            plan.onTouch = { isDone = true }
            XCTAssertTrue(g.care(plan), "\(from)")
            XCTAssertTrue(p.run(12) { isDone }, "\(from), he is at \(g.hero.pos)")
            p.run(0.4)
            ways += 1
            XCTAssertLessThan(distance(g.hero.pos, who.pos), 2.2, "\(from)")
            XCTAssertLessThan(abs(turnBetween(g.hero.heading, heading(from: g.hero.pos, to: who.pos))), 0.2)
            let rig = try XCTUnwrap(g.body?.rig), head = try XCTUnwrap(rig["Head"]).livePosition, hips = try XCTUnwrap(rig["Hips"]).livePosition
            XCTAssertLessThan(hypot(head.x - hips.x, head.z - hips.z), 0.1, "he leans")
            XCTAssertGreaterThan(try wrist(g).y - g.motion.y, 1.15, "his arm is not raised")
            p.run(4) { !g.care.isActive }
        }
        XCTAssertGreaterThan(ways, 1)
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
