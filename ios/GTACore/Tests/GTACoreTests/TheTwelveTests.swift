// Marcos 3:13-19 from the camp at the foot of the hill to the bread at the top, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class TheTwelveTests: XCTestCase {
    private static let camp = [("Filipe", "filipe"), ("Bartolomeu", "bartolomeu"), ("Mateus", "mateus"), ("Tomé", "tome"), ("Tiago, filho de Alfeu", "tiago-de-alfeu")]
    private static let slope = [("Tadeu", "tadeu"), ("Simão, o zelote", "zelote"), ("Judas Iscariotes", "judas")]
    private static let hands = [("Filipe", "filipe"), ("Bartolomeu", "bartolomeu"), ("Mateus", "mateus"), ("Tomé", "tome"), ("Tiago, filho de Alfeu", "tiago-de-alfeu"), ("Tadeu", "tadeu"),
                                ("Simão, o zelote", "zelote"), ("Judas Iscariotes", "judas")]

    func testItIsPlayedFromTheCampToTheBread() throws {
        let p = try MissionPlayer("mc-monte")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-monte", isAlone: true)) }

    /// He walks past one of them: the hill waits, and he goes back and calls him.
    func testWhoWasPassedByIsStillCalled() throws {
        let p = try MissionPlayer("mc-monte", step: 3)
        XCTAssertEqual(p.play.step.id, "subida")
        try call(p, [Self.slope[0], Self.slope[1]])
        XCTAssertTrue(p.go(to: p.place("ombro"), within: 2, seconds: 150), p.where)
        p.run(3)
        XCTAssertEqual(p.play.step.id, "subida")
        XCTAssertTrue(p.play.hint.contains("Judas Iscariotes"), p.play.hint)
        try call(p, [Self.slope[2]])
        XCTAssertTrue(p.go(to: p.place("ombro"), within: 2, seconds: 150), p.where)
        XCTAssertTrue(p.reach("falta"), p.where)
        // He goes ahead, and the one with the bare foot waits for him.
        try fetch(p)
        XCTAssertTrue(p.go(to: p.place("alto"), within: 4, seconds: 60), p.where)
        let tadeu = p.who("tadeu")
        p.run(2)
        let was = tadeu.pos
        p.run(3)
        XCTAssertLessThan(distance(tadeu.pos, was), 0.6, "he stands and waits")
        XCTAssertTrue(p.play.hint.contains("esperando"), p.play.hint)
        XCTAssertTrue(p.go(to: tadeu.pos, within: 2.2, seconds: 60), p.where)
        try lead(p)
    }

    /// He leaves the game among the names, and goes on with those that are missing.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-monte", step: 6, memory: memory)
        try name(first, Array(Self.hands.prefix(3)))
        first.play.keep()
        let p = try MissionPlayer("mc-monte", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "nomes")
        XCTAssertTrue(p.play.hint.hasPrefix("3 de"), p.play.hint)
        XCTAssertFalse(p.offers("Pôr a mão em Filipe"))
        for (_, id) in Self.hands { XCTAssertLessThan(distance(p.who(id).pos, p.place("alto")), 3.4, id) }
        try name(p, Array(Self.hands.dropFirst(3)))
        try four(p)
        XCTAssertTrue(p.reach("pao"), p.where)
        XCTAssertEqual(p.g.life.period, .night)
        // Once more, by night.
        p.play.keep()
        let q = try MissionPlayer("mc-monte", memory: memory, resumes: true)
        XCTAssertEqual(q.play.step.id, "pao")
        XCTAssertEqual(q.who("tome").posture, .sitting)
        try bread(q)
    }

    private func call(_ p: MissionPlayer, _ list: [(String, String)], runs: Bool = false) throws {
        for (name, id) in list {
            XCTAssertTrue(p.go(to: p.who(id).pos, within: 2.3, seconds: 120, runs: runs), "\(name) \(p.where)")
            p.press("Chamar " + name)
            XCTAssertTrue(p.run(12) { p.heard.last?.voice == id }, "\(name) answers \(p.where)")
        }
    }
    private func fetch(_ p: MissionPlayer) throws {
        let tadeu = p.who("tadeu")
        XCTAssertGreaterThan(distance(tadeu.pos, p.g.hero.pos), 9, "he stayed behind")
        XCTAssertTrue(p.go(to: tadeu.pos, within: 1.3, seconds: 60), p.where)
        XCTAssertTrue(p.run(10) { tadeu.posture == .sitting && tadeu.isSettled }, p.where)
        p.press("Tomar Tadeu pela mão")
        XCTAssertTrue(p.reach("junto"), p.where)
        XCTAssertEqual(tadeu.posture, .standing)
    }
    /// Beside him, at his pace.
    private func lead(_ p: MissionPlayer) throws {
        let tadeu = p.who("tadeu")
        for _ in 0..<60 where p.play.step.id == "junto" {
            p.go(to: tadeu.pos, within: 1.8, seconds: 8) { p.play.step.id != "junto" }
            p.run(1) { p.play.step.id != "junto" }
        }
        XCTAssertTrue(p.reach("nomes", seconds: 20), p.where)
    }
    private func name(_ p: MissionPlayer, _ list: [(String, String)]) throws {
        for (name, id) in list {
            let who = p.who(id)
            XCTAssertTrue(p.run(25) { !who.isGoing }, "\(name) in his place \(p.where)")
            // Through the middle of the ring to each of them.
            p.go(to: p.place("alto"), within: 0.9, seconds: 12)
            XCTAssertTrue(p.go(to: who.pos, within: 1.5, seconds: 20), "\(name) \(p.where)")
            XCTAssertTrue(p.run(16) { p.offers("Pôr a mão em " + name) }, "\(name) \(p.where)")
            p.press("Pôr a mão em " + name)
            XCTAssertTrue(p.run(12) { (p.play.fact("nomeados") ?? "").split(separator: " ").contains(Substring(id)) }, "\(name) \(p.where)")
            XCTAssertTrue(p.run(12) { !p.g.care.isActive }, p.where)
        }
    }
    private func four(_ p: MissionPlayer) throws {
        for (label, name) in [("Dar o nome a Simão", Disciple.Name.simao), ("Dar o nome aos filhos de Zebedeu", .tiago), ("Abençoar André", .andre)] {
            guard let d = p.g.calling?[name] else { continue }
            p.go(to: p.place("alto"), within: 0.9, seconds: 12)
            // They shift about while he comes, so he looks for them again and turns to them, as a player does.
            for _ in 0..<4 where !p.offers(label) {
                p.go(to: d.pos, within: 1.5, seconds: 20)
                p.g.hero.heading = heading(from: p.g.hero.pos, to: d.pos)
                p.run(0.5)
            }
            if !p.offers(label) { print("RASTRO", label, d.pos, d.y, p.g.hero.pos, p.g.motion.y, p.g.world.physics.clearLine(p.g.hero.pos, d.pos)) }
            p.press(label)
            XCTAssertTrue(p.run(12) { !p.g.care.isActive }, p.where)
        }
    }
    private func bread(_ p: MissionPlayer) throws {
        XCTAssertTrue(p.go(to: p.place("alto"), within: 0.8, seconds: 20), p.where)
        XCTAssertTrue(p.run(14) { Self.hands.allSatisfy { p.who($0.1).posture == .sitting } }, "they sit \(p.where)")
        p.press("Partir o pão com eles")
        var passed = Set<String>()
        p.each = { for (_, id) in Self.hands where p.play[id]?.cargo == .bread { passed.insert(id) } }
        XCTAssertTrue(p.finish(), p.where)
        p.run(12)
        p.each = nil
        XCTAssertGreaterThanOrEqual(passed.count, 5, "the bread goes around: \(passed)")
    }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertEqual(g.climate.held, .windy)
        XCTAssertGreaterThanOrEqual(p.play.stage.people.count, 25, "a camp, and not a field with five men in it")
        XCTAssertTrue(p.run(12) { p.play.isQuiet }, p.where)
        try call(p, Self.camp)
        XCTAssertTrue(p.reach("fica"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 3:13" })
        XCTAssertTrue(p.go(to: p.who("homem").pos, within: 2.2), p.where)
        XCTAssertTrue(p.run(14) { p.play.choices.count == 2 }, p.where)
        p.play.choose("fogo")
        XCTAssertTrue(p.reach("subida"), p.where)
        print("RASTRO", "subida", g.time)
        // Up the hill he runs, as most players will.
        try call(p, Self.slope, runs: true)
        XCTAssertTrue(p.go(to: p.place("ombro"), within: 2, seconds: 150, runs: true), p.where)
        XCTAssertTrue(p.reach("falta"), p.where)
        print("RASTRO", "falta", g.time)
        try fetch(p)
        try lead(p)
        print("RASTRO", "nomes", g.time)
        XCTAssertTrue(p.heard.contains { $0.text == "então vieram a ele." })
        try name(p, Self.hands)
        try four(p)
        XCTAssertTrue(p.reach("pao"), p.where)
        // Every one of the twelve was named with the words of the Gospel.
        for word in ["Simão, a quem", "Boanerges", "André", "Filipe", "Bartolomeu", "Mateus", "Tomé", "filho de Alfeu", "Tadeu", "zelote", "Judas Iscariotes"] {
            XCTAssertTrue(p.heard.contains { $0.ref?.hasPrefix("Marcos 3:1") == true && $0.text.contains(word) }, word)
        }
        let length = g.time
        try bread(p)
        p.check()
        g.episodes?.closeEnd()
        // At the top one of them keeps the fire after the others have gone down.
        XCTAssertTrue(p.run(6) { g.stage?["mc-monte/zelote"] != nil && g.stage?.lamps.values.contains { $0.isFire && $0.at.y > 40 } == true }, "the fire at the top")
        // The man whom he left at the fire of the camp keeps it, and it burns.
        XCTAssertTrue(p.go(to: Vec2(-225, -130), within: 3.4, seconds: 200, runs: true), "\(g.hero.pos)")
        let man = try XCTUnwrap(g.stage?["mc-monte/homem"])
        XCTAssertTrue(p.go(to: man.pos, within: 1.5, seconds: 40), "\(g.hero.pos)")
        XCTAssertTrue(p.press("Conversar"))
        XCTAssertTrue(g.episodes?.said?.text.hasPrefix("O fogo não apagou") == true, g.episodes?.said?.text ?? "")
        XCTAssertTrue(g.stage?.lamps.values.contains { $0.isFire } == true)
        print("RASTRO", "seconds", length, "lines", p.heard.count, "people", g.stage?.people.count ?? 0)
    }
}
