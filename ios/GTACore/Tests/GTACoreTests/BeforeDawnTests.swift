// Marcos 1:35-39 from the mat to the road of the villages, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class BeforeDawnTests: XCTestCase {
    func testItIsPlayedFromTheMatToTheRoad() throws {
        let p = try MissionPlayer("mc-deserto")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    /// Without the bodies of the four nobody comes up the hill, and the verses tell it.
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-deserto", isAlone: true)) }

    /// He runs between those who sleep. Somebody wakes, and sleeps again as soon as it is quiet.
    func testWhoRunsWakesSomebodyAndMayWait() throws {
        let p = try MissionPlayer("mc-deserto"), scene = try XCTUnwrap(p.play.scene as? BeforeDawn)
        try out(p)
        XCTAssertLessThan(scene.unrest.values.max() ?? 0, 0.5, "slow steps wake nobody")
        XCTAssertTrue(p.go(to: Vec2(-9.6, 243.4), within: 0.7, runs: true) { p.play.line?.ref == nil && scene.unrest.values.contains(1) }, p.where)
        for _ in 0..<6 where !scene.unrest.values.contains(1) { p.go(to: Vec2(-9.6, 246.5), within: 0.7, runs: true); p.go(to: Vec2(-9.6, 241), within: 0.7, runs: true) }
        let woken = try XCTUnwrap(scene.unrest.first { $0.value == 1 }?.key)
        XCTAssertEqual(p.who(woken).posture, .propped)
        XCTAssertTrue(p.play.hint.contains("Fique parado"), p.play.hint)
        XCTAssertTrue(p.run(9) { p.who(woken).posture == .lying }, "\(woken) \(p.where)")
        XCTAssertTrue(p.go(to: p.place("esquina"), within: 2), p.where)
        XCTAssertTrue(p.reach("padeira"), p.where)
    }

    /// He leaves the game with the basket in the field, and goes on by night from there.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-deserto", step: 4, memory: memory)
        XCTAssertEqual(first.play.step.id, "subir")
        first.go(to: first.place("deserto"), within: 60, runs: true)
        first.play.keep()
        let p = try MissionPlayer("mc-deserto", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "subir")
        XCTAssertEqual(p.g.life.period, .night)
        XCTAssertEqual(p.g.light.power, DayLight(.night).power, accuracy: 0.001, "still dark from the first picture on")
        XCTAssertLessThan(distance(p.g.hero.pos, p.place("deserto")), 62)
        XCTAssertNil(p.play["dorme-1"])
        XCTAssertNotNil(p.play["vigia"])
        try onTheHill(p)
    }

    private func out(_ p: MissionPlayer) throws {
        let g = p.g, home = try XCTUnwrap(g.world.physics.home(at: p.place("esteira"))?.id)
        XCTAssertEqual(g.world.physics.doors[home]?.open, false)
        XCTAssertEqual(g.stage?.people.filter { $0.posture == .lying }.count, 6)
        // Out of the room, and to the handle of the door, with the stick only half way.
        slowly(p, to: try XCTUnwrap(g.world.physics.home(at: p.place("esteira"))).insideHandle, within: 0.2)
        p.press("Abrir porta")
        XCTAssertTrue(p.run(4) { g.world.physics.doors[home]?.open == true && !g.world.physics.isMoving }, p.where)
        slowly(p, to: p.place("porta"), within: 0.7)
    }
    private func slowly(_ p: MissionPlayer, to goal: Vec2, within d: Double) {
        let mesh = p.g.stage!.ground.mesh
        for _ in 0..<900 where distance(p.g.hero.pos, goal) > d {
            let way = FootpathSearch(mesh, from: p.g.hero.pos, to: goal).finish().points
            p.g.yaw = heading(from: p.g.hero.pos, to: way.dropFirst().first { distance($0, p.g.hero.pos) > 0.3 } ?? goal)
            p.run(1.0 / 30, stick: Vec2(0, 0.4))
        }
        XCTAssertLessThan(distance(p.g.hero.pos, goal), d + 0.05, p.where)
    }

    private func onTheHill(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.go(to: p.place("deserto"), within: 3, seconds: 160), p.where)
        XCTAssertTrue(p.reach("orar"), p.where)
        XCTAssertGreaterThan(g.world.floor(g.hero.pos.x, g.hero.pos.z), 9, "above the lake")
        XCTAssertEqual(g.people?.crowd.near.count, 0)
        p.press("Orar")
        XCTAssertTrue(p.run(6) { p.heard.contains { $0.ref == "Marcos 1:35" } }, p.where)
        // It is still dark while the verse is read. Then the day breaks while he prays, and does not jump.
        p.run(4)
        XCTAssertEqual(g.life.period, .night)
        XCTAssertGreaterThan(g.light.sky.z, 0.95)
        var steepest: Float = 0, before = g.light.sky.x
        XCTAssertTrue(p.run(24) { steepest = max(steepest, g.light.sky.x - before); before = g.light.sky.x; return p.play.step.id == "procuram" }, p.where)
        XCTAssertEqual(g.life.period, .morning)
        XCTAssertLessThan(steepest, 0.05)
        XCTAssertGreaterThan(g.light.sky.x, 0.5)
        p.run(6)
        // The sky of half past seven.
        XCTAssertGreaterThan(g.light.sky.x, 0.85)

        if g.calling?[.simao] != nil {
            XCTAssertGreaterThan(distance(p.play.performer("simao")!.pos, g.hero.pos), 25)
            p.press("Erguer a mão")
            XCTAssertTrue(p.reach("acharam", seconds: 50), p.where)
            XCTAssertLessThan(distance(p.play.performer("simao")!.pos, g.hero.pos), 6)
        }
        XCTAssertTrue(p.reach("resposta"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:37" })
        XCTAssertTrue(p.run(12) { p.play.choices.count == 3 }, p.where)
        p.play.choose("betsaida")
        XCTAssertTrue(p.reach("caminho"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:38" })
        XCTAssertTrue(p.go(to: p.place("para-betsaida"), within: 4), p.where)
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:39" })
        p.check()
        XCTAssertEqual(g.dayPace, 1)
        XCTAssertEqual(g.people?.crowd.isAsleep, false)
        // The watchman is still in his field, and his daughter at her oven.
        g.episodes?.closeEnd()
        p.run(3)
        XCTAssertEqual((g.stage?.people ?? []).filter { !$0.isLeaving && $0.name.hasPrefix("mc-") }.map(\.name).sorted(), ["mc-deserto/filha", "mc-deserto/vigia"])
    }

    private func play(_ p: MissionPlayer) throws {
        XCTAssertEqual(p.play.step.id, "sair")
        XCTAssertEqual(p.g.life.period, .night)
        XCTAssertEqual(p.g.calling?.present.count ?? 0, 0, "the four sleep on the roof")
        XCTAssertEqual(p.g.people?.crowd.near.count, 0, "nobody is in the street but those who sleep there")
        try out(p)
        XCTAssertTrue(p.go(to: p.place("esquina"), within: 2), p.where)
        XCTAssertTrue(p.reach("padeira"), p.where)
        XCTAssertTrue(p.go(to: p.place("forno-da-filha"), within: 2, seconds: 150), p.where)
        XCTAssertTrue(p.reach("cesto"), p.where)
        XCTAssertTrue(p.go(to: p.place("cesto"), within: 1), p.where)
        p.press("Pegar cesto de pães")
        p.run(1.5)
        XCTAssertNotNil(p.g.objects?.hands.carried, p.where)
        XCTAssertTrue(p.go(to: p.place("vigia"), within: 1.5), p.where)
        p.press("Entregar o cesto")
        XCTAssertTrue(p.reach("subir"), p.where)
        try onTheHill(p)
        print("RASTRO", "seconds", p.g.time, "lines", p.heard.count)
    }
}
