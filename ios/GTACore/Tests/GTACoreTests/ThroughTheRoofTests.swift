// The mission Marcos 2:1-12: the full house, the four on the roof, the bed on its ropes, and the man who carries it home.
import XCTest
@testable import GTACore

final class ThroughTheRoofTests: XCTestCase {
    private func bed(_ p: MissionPlayer) -> Litter? { p.play.litters["leito"] }

    private func play(isAlone: Bool) throws {
        let p = try MissionPlayer("mc-telhado", isAlone: isAlone), g = p.g
        XCTAssertNil(g.stage?.hatch)
        XCTAssertTrue(p.run(16) { p.play.isQuiet && !p.play.isOpening }, p.where)
        XCTAssertTrue(p.go(to: p.place("rua"), within: 2.6, seconds: 90), p.where)
        XCTAssertTrue(p.reach("entrar"), p.where)
        // The court is full of people, and they let him through.
        XCTAssertGreaterThanOrEqual(g.stage!.people.count, 32)
        for _ in 0..<4 where p.play.step.id == "entrar" && p.play.phase == .play {
            if p.offers("Pedir passagem") { p.press("Pedir passagem") }
            p.go(to: p.place("lugar-dele"), within: 1.1, seconds: 14)
        }
        XCTAssertTrue(p.reach("ensinar"), p.where)
        p.press("Ensinar")
        // The picture goes to the street, where the four come to the full door.
        XCTAssertTrue(p.run(20) { p.play.sight(aspect: 2) != nil }, p.where)
        let man = p.who("paralitico")
        XCTAssertEqual(man.posture, .lying)
        XCTAssertTrue(p.run(40) { p.offers("Continuar a ensinar") }, p.where)
        XCTAssertLessThan(distance(man.pos, p.place("esquina")), 2.5)
        p.press("Continuar a ensinar")
        XCTAssertTrue(p.run(30) { man.y > 2.6 }, "\(man.y) \(p.where)")
        XCTAssertTrue(p.reach("espaco"), p.where)
        XCTAssertNotNil(g.stage?.hatch)
        for id in ["sob-1", "sob-2", "sob-3", "sob-4"] {
            let who = p.who(id)
            XCTAssertTrue(who.posture.isLow, id)
            XCTAssertTrue(p.go(to: who.pos, within: 1.6, seconds: 12) { p.play.step.id != "espaco" }, "\(id) \(p.where)")
            for _ in 0..<8 where g.target?.anchor != who.pos { g.switchTarget(); p.run(1.0 / 30) }
            p.press("Fazer sinal para que saia")
            XCTAssertTrue(p.run(6) { !g.care.isActive }, p.where)
        }
        XCTAssertTrue(p.reach("cordas"), p.where)
        XCTAssertEqual(g.stage?.hatch?.w ?? 0, 2.6, accuracy: 0.01)
        try lower(p, waits: false)
        for id in ["sob-1", "sob-2", "sob-3", "sob-4"] { XCTAssertGreaterThan(distance(p.who(id).pos, p.place("leito")), 1.3, id) }
        XCTAssertTrue(p.reach("perdao"), p.where)
        XCTAssertLessThan(man.y, 0.65)
        XCTAssertTrue(p.heard.contains { $0.text.hasPrefix("e baixaram por ele o leito") })
        p.press("Falar ao homem do leito")
        XCTAssertTrue(p.reach("rostos"), p.where)
        XCTAssertEqual(p.heard.last { $0.ref != nil }?.ref, "Marcos 2:5")
        XCTAssertEqual(man.posture, .lying, "forgiven, and not yet healed")
        XCTAssertTrue(p.go(to: p.who("sob-1").pos, within: 1.7, seconds: 12), p.where)
        if p.offers("Olhar para o velho") { p.press("Olhar para o velho") }
        let scribe = p.who("escriba-2")
        XCTAssertTrue(p.go(to: scribe.pos, within: 1.9, seconds: 20), p.where)
        p.press("Olhar para ele")
        XCTAssertTrue(p.reach("pergunta"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 2:7" })
        p.press("Perguntar aos escribas")
        XCTAssertTrue(p.reach("levanta"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 2:9" })
        XCTAssertTrue(p.go(to: p.place("beira"), within: 0.45, seconds: 14), p.where)
        XCTAssertTrue(p.go(to: man.pos, within: 1.5, seconds: 8), p.where)
        // He stands upright while he commands.
        p.press("Mandar que se levante")
        XCTAssertTrue(p.reach("saida"), p.where)
        XCTAssertTrue(p.run(3) { man.isUp }, "he comes up from the bed that he has rolled")
        XCTAssertNil(bed(p), "he has taken it up himself")
        XCTAssertEqual(g.stage?.has("leito-nas-costas"), true)
        XCTAssertTrue(p.go(to: man.pos, within: 2.2, seconds: 60) { p.play.phase == .after }, p.where)
        XCTAssertTrue(p.run(60, stick: Vec2(0, 0)) { p.go(to: man.pos, within: 2.2, seconds: 2); return p.play.phase != .play }, p.where)
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertTrue(p.heard.contains { $0.text.hasSuffix("Nunca vimos algo assim.") })
        p.check()
        g.episodes?.closeEnd()
        XCTAssertEqual(g.stage?.hatch?.isMended, true)
        XCTAssertFalse(g.stage!.has("cordas") || g.stage!.has("barro"))
        XCTAssertTrue(p.run(40) { g.stage?["mc-telhado/amigo-2"] != nil }, "a friend mends the roof")
        XCTAssertGreaterThan(g.stage?["mc-telhado/amigo-2"]?.y ?? 0, 3)
        XCTAssertTrue(p.run(60) { g.stage?["mc-telhado/paralitico"]?.isGoing == false })
        if let man = g.stage?["mc-telhado/paralitico"] { XCTAssertTrue(p.go(to: man.pos, within: 1.6, seconds: 60), "\(g.hero.pos) \(man.pos)") }
        p.press("Conversar")
        XCTAssertFalse((g.episodes?.said?.text ?? "").isEmpty)
        print("RASTRO", "seconds", g.time, "lines", p.heard.count, "people", g.stage!.people.count)
    }

    /// Goes to each corner that sinks. `waits`: the first time he does nothing, and they pull the bed up again.
    private func lower(_ p: MissionPlayer, waits: Bool) throws {
        let g = p.g
        var most = 0.0
        p.each = { [unowned p] in if let b = p.play.litters["leito"] { most = max(most, abs(b.tilt.side), abs(b.tilt.end)) } }
        defer { p.each = nil }
        if waits {
            let start = p.who("paralitico").y
            XCTAssertTrue(p.run(40) { p.heard.contains { $0.text.hasPrefix("Para, para!") } }, p.where)
            XCTAssertTrue(p.run(3) { false } || true)
            XCTAssertLessThan(p.who("paralitico").y, start)
            XCTAssertEqual(p.play.step.id, "cordas", "nothing is lost")
        }
        for _ in 0..<5 {
            guard p.run(40, until: { p.play.step.id != "cordas" || p.play.phase != .play || p.play.scene.goal(p.play.step) != nil }) else { break }
            guard p.play.step.id == "cordas", p.play.phase == .play, let at = p.play.scene.goal(p.play.step) else { break }
            p.go(to: at, within: 1.3, seconds: 8)
            p.press("Erguer a mão: devagar")
            p.run(3) { !g.care.isActive }
        }
        XCTAssertLessThan(most, 0.2, "nobody could lie on it")
        XCTAssertGreaterThan(most, 0.02)
        XCTAssertTrue(p.run(40) { p.play.step.id != "cordas" || p.play.phase == .after }, p.where)
    }

    func testItIsPlayedFromThePierToTheStreet() throws { try play(isAlone: false) }
    func testItIsPlayedWithoutTheFour() throws { try play(isAlone: true) }

    /// Nobody is moved in time, and nobody helps with the ropes: mud falls, the bed is pulled up again, and he goes on.
    func testWhatGoesWrongIsPutRight() throws {
        let p = try MissionPlayer("mc-telhado", step: 4, isAlone: true), g = p.g
        XCTAssertEqual(p.play.step.id, "espaco")
        XCTAssertTrue(p.run(80) { p.heard.contains { $0.text.hasPrefix("Um torrão grande") } }, p.where)
        XCTAssertEqual(p.play.step.id, "espaco")
        for id in ["sob-1", "sob-2", "sob-3", "sob-4"] {
            let who = p.who(id)
            p.go(to: who.pos, within: 1.6, seconds: 12)
            for _ in 0..<8 where g.target?.anchor != who.pos { g.switchTarget(); p.run(1.0 / 30) }
            p.press("Fazer sinal para que saia")
            p.run(6) { !g.care.isActive }
        }
        XCTAssertTrue(p.reach("cordas"), p.where)
        try lower(p, waits: true)
        XCTAssertTrue(p.reach("perdao"), p.where)
        // Whoever leaves in the middle leaves no hole behind.
        g.leaveEpisode()
        XCTAssertNil(g.stage?.hatch)
        XCTAssertFalse(g.stage!.has("barro"))
    }

    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory()
        do {
            let p = try MissionPlayer("mc-telhado", step: 8, memory: memory, isAlone: true)
            XCTAssertEqual(p.play.step.id, "pergunta")
            p.press("Perguntar aos escribas")
            XCTAssertTrue(p.reach("levanta"), p.where)
            p.g.keepPlace()
        }
        let p = try MissionPlayer("mc-telhado", memory: memory, resumes: true, isAlone: true), g = p.g
        XCTAssertEqual(p.play.step.id, "levanta")
        XCTAssertEqual(g.stage?.hatch?.isMended, false)
        p.run(1)
        let man = p.who("paralitico")
        XCTAssertEqual(man.posture, .lying)
        XCTAssertLessThan(distance(man.pos, p.place("leito")), 0.3)
        // The four look down from the roof.
        XCTAssertEqual((1...4).filter { (p.play["leito#\($0)"]?.y ?? 0) > 3 }.count, 4)
        p.go(to: man.pos, within: 2.2, seconds: 10)
        p.press("Mandar que se levante")
        XCTAssertTrue(p.reach("saida"), p.where)
        g.keepPlace()
        // And once more in the last step.
        let q = try MissionPlayer("mc-telhado", memory: memory, resumes: true, isAlone: true)
        XCTAssertEqual(q.play.step.id, "saida")
        let again = q.who("paralitico")
        XCTAssertTrue(q.run(90) { q.go(to: again.pos, within: 2.2, seconds: 2); return q.play.phase != .play }, q.where)
        XCTAssertTrue(q.finish(), q.where)
        q.check()
    }
}
