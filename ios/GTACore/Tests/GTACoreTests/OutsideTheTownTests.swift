// Marcos 1:40-45 from the last houses in the rain to the desert place, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class OutsideTheTownTests: XCTestCase {
    func testItIsPlayedFromTheLastHousesToTheDesertPlace() throws {
        let p = try MissionPlayer("mc-leproso")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-leproso", isAlone: true)) }

    /// Many people and quick steps frighten him. Nothing is lost by it: he comes as soon as somebody stands still for him.
    func testWhoRunsFrightensHimAndMayWait() throws {
        let p = try MissionPlayer("mc-leproso", step: 2), man = p.who("homem"), scene = try XCTUnwrap(p.play.scene as? OutsideTheTown)
        XCTAssertTrue(p.go(to: p.place("pedra"), within: 1.5), p.where)
        let before = distance(man.pos, p.place("pedra"))
        XCTAssertTrue(p.run(14) { p.play.choices.count == 3 }, p.where)
        p.play.choose("todos")
        p.run(6)
        XCTAssertGreaterThan(distance(man.pos, p.place("pedra")), before + 5, "he draws back from so many")
        XCTAssertEqual(p.play.step.id, "medo")
        p.play.choose("sozinho")
        XCTAssertTrue(p.reach("perto"), p.where)
        let was = man.pos
        p.go(to: man.pos, within: 3, seconds: 14, runs: true) { distance(man.pos, was) > 6 }
        XCTAssertGreaterThan(distance(man.pos, was), 6, "he runs from who runs")
        XCTAssertTrue(p.play.hint.contains("Ande devagar"), p.play.hint)
        p.run(3)
        XCTAssertTrue(p.go(to: man.pos, within: 9), p.where)
        XCTAssertTrue(p.run(25) { scene.hasKnelt }, p.where)
        XCTAssertTrue(p.reach("tocar"), p.where)
    }

    /// He leaves the game after the touch, and finds the man healed where the road is.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-leproso", step: 5, memory: memory)
        XCTAssertEqual(first.play.step.id, "manto")
        first.play.keep()
        let p = try MissionPlayer("mc-leproso", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "manto")
        XCTAssertEqual(p.who("homem").marks.sores, 0, accuracy: 0.01)
        XCTAssertEqual(p.who("homem").posture, .standing)
        try basket(p)
    }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertEqual(g.climate.held, .rain)
        XCTAssertTrue(p.go(to: p.place("cesto"), within: 1), p.where)
        p.press("Pegar cesto de frutas")
        p.run(1.5)
        XCTAssertNotNil(g.objects?.hands.carried, p.where)
        XCTAssertTrue(p.go(to: p.place("pedra"), within: 1, seconds: 120), p.where)
        XCTAssertTrue(p.run(8) { p.heard.contains { $0.text.hasPrefix("Impuro") } }, p.where)
        p.press("Pousar")
        XCTAssertTrue(p.reach("medo"), p.where)
        XCTAssertTrue(p.run(14) { p.play.choices.count == 3 }, p.where)
        p.play.choose("sozinho")
        XCTAssertTrue(p.reach("perto"), p.where)

        let man = p.who("homem"), scene = try XCTUnwrap(p.play.scene as? OutsideTheTown)
        XCTAssertGreaterThan(man.marks.sores, 0.95)
        XCTAssertTrue(p.go(to: man.pos, within: 8), p.where)
        XCTAssertTrue(p.run(20) { scene.hasKnelt }, p.where)
        XCTAssertLessThan(distance(man.pos, g.hero.pos), 1.7)
        XCTAssertTrue(p.reach("tocar"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:40" })
        XCTAssertEqual(man.posture, .kneeling)
        // The hand touches him before anything is healed.
        var sores = 1.0
        p.each = { if g.care.phase == .hold, sores == 1 { sores = man.marks.sores } }
        p.press("Estender a mão e tocá-lo")
        XCTAssertTrue(p.reach("manto"), p.where)
        p.each = nil
        XCTAssertGreaterThan(sores, 0.9)
        XCTAssertLessThan(man.marks.sores, 0.05)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:41" } && p.heard.contains { $0.ref == "Marcos 1:42" })
        try basket(p)

        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:44" })
        XCTAssertTrue(p.run(40) { (p.play.group("povo")?.count(within: 3.6, of: g.hero.pos) ?? 0) >= 6 }, p.where)
        p.press("Pedir passagem")
        XCTAssertTrue(p.go(to: p.place("retiro"), within: 3, seconds: 150), p.where)
        XCTAssertTrue(p.reach("deserto"), p.where)
        XCTAssertTrue(p.run(12) { p.offers("Receber os que vieram") }, p.where)
        p.press("Receber os que vieram")
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:45" && $0.text.hasSuffix("vinham até ele.") })
        p.check()
        g.episodes?.closeEnd()
        // Back at the last houses he finds the two together, and hears how it went on.
        let home = Vec2(-14.1, -146.6)
        XCTAssertTrue(p.go(to: home, within: 1.2, seconds: 150, runs: true), p.where)
        XCTAssertTrue(p.run(20) { (g.stage?.people ?? []).filter { !$0.isLeaving && $0.name.hasPrefix("mc-") }.count == 2 }, "\((g.stage?.people ?? []).map(\.name))")
        XCTAssertEqual((g.stage?.people ?? []).filter { !$0.isLeaving && $0.name.hasPrefix("mc-") }.map(\.name).sorted(), ["mc-leproso/homem", "mc-leproso/mulher"])
        if let man = g.stage?["mc-leproso/homem"] { XCTAssertTrue(p.go(to: man.pos, within: 1.5), "\(g.hero.pos)") }
        XCTAssertTrue(p.offers("Conversar"), "\(g.hero.pos)")
        XCTAssertTrue(p.press("Conversar"))
        let said = g.episodes?.said?.text ?? ""
        XCTAssertTrue(said.hasPrefix("Fui ao sacerdote") || said.hasPrefix("Hoje eu mesma"), said)
        XCTAssertEqual(g.stage?["mc-leproso/homem"]?.marks.sores, 0)
        print("RASTRO", "seconds", g.time, "lines", p.heard.count)
    }

    private func basket(_ p: MissionPlayer) throws {
        let thing = p.g.objects?.items.first { $0.kind == .fruit && distance($0.ground, p.place("pedra")) < 2.6 }
        XCTAssertNotNil(thing, "the basket stands beside the road")
        XCTAssertTrue(p.go(to: thing?.ground ?? p.place("pedra"), within: 1), p.where)
        p.press("Pegar cesto de frutas")
        p.run(1.5)
        XCTAssertNotNil(p.g.objects?.hands.carried, p.where)
        XCTAssertTrue(p.go(to: p.who("homem").pos, within: 1.4), p.where)
        p.press("Entregar nas mãos dele")
        XCTAssertTrue(p.reach("aviso"), p.where)
        XCTAssertTrue(p.run(8) { p.who("homem").marks.torn < 0.1 }, "the dry cloak")
        XCTAssertTrue(p.reach("fama", seconds: 80), p.where)
    }
}
