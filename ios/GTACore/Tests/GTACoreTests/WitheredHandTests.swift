// Marcos 3:1-6 on a sabbath of rain in the synagogue, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

/// Ends a play that got stuck, so that the first reason is the one that is read.
struct Stuck: Error, CustomStringConvertible { let description: String }
func must(_ ok: Bool, _ what: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) throws {
    guard !ok else { return }
    XCTFail(what(), file: file, line: line)
    throw Stuck(description: what())
}

final class WitheredHandTests: XCTestCase {
    func testItIsPlayedFromTheStreetToTheWall() throws {
        let p = try MissionPlayer("mc-mao")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-mao", isAlone: true)) }

    /// He leaves the game when one of the three has already looked away.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-mao", step: 6, memory: memory)
        XCTAssertEqual(first.play.step.id, "pergunta")
        try must(first.go(to: first.place("meio"), within: 1.6), first.where)
        first.press("Perguntar a todos")
        try must(first.run(14) { first.play.fact("perguntou") != nil && !first.g.care.isActive }, first.where)
        try look(first, "calado-1")

        let p = try MissionPlayer("mc-mao", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "pergunta")
        p.run(0.5)
        XCTAssertEqual(p.play.fact("olhou"), "calado-1")
        try must(p.who("homem").isUp && !p.who("homem").posture.isLow, "ele espera no meio")
        XCTAssertLessThan(distance(p.who("homem").pos, p.place("meio")), 0.6)
        try must(p.who("construtor").posture.isLow)
        XCTAssertEqual(p.g.life.period, .morning)
        for name in ["calado-2", "calado-3"] { try look(p, name) }
        try finish(p)
    }

    private func look(_ p: MissionPlayer, _ name: String) throws {
        try must(p.go(to: p.who(name).pos, within: 2.2), "\(name) \(p.where)")
        p.g.hero.heading = heading(from: p.g.hero.pos, to: p.who(name).pos)
        p.press("Olhar nos olhos dele")
        try must(p.run(8) { p.play.fact("olhou")?.contains(name) == true && !p.g.care.isActive }, "\(name) \(p.where)")
    }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertEqual(p.play.step.id, "rua")
        XCTAssertEqual(g.life.period, .morning)
        let old = p.who("construtor"), man = p.who("homem")
        try must(man.posture.isLow)
        let hall = try XCTUnwrap(g.world.physics.halls.first)
        XCTAssertGreaterThanOrEqual((g.stage?.people ?? []).filter { hall.contains($0.pos) }.count, 15, "a sala está cheia")

        // Beside the old man, who waits when he runs ahead.
        while p.play.step.id == "rua", p.play.phase == .play, g.time < 120 { p.go(to: old.pos, within: 1.6, seconds: 2) { p.play.phase == .after }; p.run(0.2) }
        try must(p.reach("degraus"), p.where)
        try must(p.go(to: old.pos, within: 1.5), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: old.pos)
        p.press("Amparar o velho construtor")
        try must(p.reach("banco"), p.where)
        try must(p.go(to: p.place("porta"), within: 0.8), p.where)
        try must(p.go(to: hall.at(0, 4), within: 0.8), p.where)
        try must(p.go(to: p.place("ate-mestre"), within: 1.2), p.where)
        try must(p.reach("homem", seconds: 40), p.where)
        try must(p.heard.contains { $0.ref == "Marcos 3:1" })
        try must(p.run(20) { old.posture.isLow }, "ele senta no lugar dele \(old.pos)")

        // First the wrong man, who says how to find him.
        try must(p.go(to: p.who("velho").pos, within: 1.7), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: p.who("velho").pos)
        p.press("Falar com ele")
        try must(p.run(3) { p.heard.last?.text.contains("ao pé da coluna") == true }, p.where)
        XCTAssertEqual(p.play.step.id, "homem")
        try must(p.go(to: man.pos, within: 1.7), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: man.pos)
        p.press("Falar com ele")
        try must(p.reach("meio"), p.where)

        // Called and then left alone: he goes back to his place, and is called again.
        p.press("Chamar para o meio")
        try must(p.run(12) { man.isUp && !man.posture.isLow && !g.care.isActive }, p.where)
        try must(p.heard.contains { $0.text.contains("Levanta-te, e vem para o meio") })
        // All at once, because on foot the man keeps up with him as far as the middle.
        g.put(at: hall.at(-3, -5), heading: 0)
        try must(p.run(25) { man.posture.isLow }, "ele volta para o banco \(p.where)")
        XCTAssertEqual(p.play.step.id, "meio", "nada se perde")
        try must(p.go(to: Vec2(man.pos.x - 1.6, man.pos.z - 0.1), within: 0.9), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: man.pos)
        p.press("Chamar para o meio")
        try must(p.run(12) { man.isUp && !man.posture.isLow && !g.care.isActive }, p.where)
        for _ in 0..<12 where p.play.step.id == "meio" {
            let to = p.place("meio"), d = distance(g.hero.pos, to)
            if d > 0.9 { p.go(to: Vec2(mix(g.hero.pos.x, to.x, min(1, 1.6 / d)), mix(g.hero.pos.z, to.z, min(1, 1.6 / d))), within: 0.5, seconds: 4) }
            p.run(1.6) { distance(man.pos, g.hero.pos) < 1.9 }
        }
        try must(p.reach("pergunta"), "\(p.where) \(man.pos) \(man.posture) \(man.isGoing) \(man.isCarried) \(g.episodes?.play?.scene.hint(p.play.step) ?? "-") \(p.heard.suffix(3).map(\.text))")
        XCTAssertLessThan(distance(man.pos, p.place("meio")), 2.7)

        p.press("Perguntar a todos")
        try must(p.run(14) { p.play.fact("perguntou") != nil && !g.care.isActive }, p.where)
        for name in ["calado-1", "calado-2", "calado-3"] { try look(p, name) }
        try finish(p)
    }

    /// From the silence of the three to the wall in the morning.
    private func finish(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("homem")
        try must(p.reach("mao"), p.where)
        try must(p.heard.contains { $0.text == "E mantiveram-se calados." })
        XCTAssertEqual(man.bearings, .hiddenHand)
        try must(p.go(to: man.pos, within: 2.2), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: man.pos)
        p.press("Estende a tua mão")
        try must(p.run(12) { man.bearings == .stretch }, "ele estende a mão \(p.where)")
        try must(p.reach("calados"), p.where)
        try must(p.heard.contains { $0.ref == "Marcos 3:5" })
        try must(p.run(30) { p.play.step.id == "noite" }, p.where)
        try must(p.run(30) { p.play["calado-1"] == nil }, "os que calaram saíram")

        try must(p.go(to: p.place("porta"), within: 0.8), p.where)
        try must(p.go(to: p.place("fora"), within: 1.4), p.where)
        XCTAssertEqual(g.life.period, .sunset, "o sábado termina com o sol")
        p.press("Esperar o dia nascer")
        try must(p.reach("agua"), p.where)
        XCTAssertEqual(g.life.period, .morning)
        try must(p.go(to: p.place("jarro"), within: 1), p.where)
        p.press("Pegar jarro de barro")
        p.run(1.5)
        XCTAssertNotNil(g.objects?.hands.carried, p.where)
        try must(p.run(40) { p.who("homem").posture.isLow }, "ele trabalha no muro")
        try must(p.go(to: Vec2(-47.6, 182.1), within: 0.5), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: man.pos)
        p.press("Entregar a água")
        try must(p.finish(), p.where)
        let end = try XCTUnwrap(g.ending(temple: nil))
        XCTAssertEqual(end.verse?.ref, "Marcos 3:5")
        p.check()

        g.episodes?.closeEnd()
        p.run(75)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-mao/calado-1", "mc-mao/construtor", "mc-mao/homem"])
        try must(p.g.stage!["mc-mao/homem"]!.posture.isLow, "ele continua no muro")
        try must(g.episodes!.isLived("mc-mao"))
        XCTAssertEqual(g.save.progress("mc-mao").completions, 1)
        print("RASTRO", p.where, "seconds", g.time, "lines", p.heard.count)
    }
}
