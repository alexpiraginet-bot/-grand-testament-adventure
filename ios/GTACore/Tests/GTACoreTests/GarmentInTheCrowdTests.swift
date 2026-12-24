// Marcos 5:24-34 from the beach to her own door, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class GarmentInTheCrowdTests: XCTestCase {
    func testTheWholeStreet() throws {
        let p = try MissionPlayer("mc-manto")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-manto", isAlone: true)) }

    /// He leaves the game while he looks for her and finds everybody where they were, and whom he has already asked.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-manto", step: 4, memory: memory)
        XCTAssertEqual(first.play.step.id, "quem")
        try ask(first, "tecela")
        let p = try MissionPlayer("mc-manto", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "quem")
        XCTAssertEqual(p.play.state.done, ["tecela"])
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(p.play.group("multidao")).count(within: 8, of: p.place("largo")), 14)
        XCTAssertGreaterThan(p.who("mulher").tremble, 0.3)
        try find(p)
        try home(p)
    }

    /// Whoever runs leaves her behind. She does not come nearer, nothing is lost, and she reaches him when he slows down.
    func testWhoeverRunsIsNotTouched() throws {
        let p = try MissionPlayer("mc-manto", step: 3)
        XCTAssertEqual(p.play.step.id, "toque")
        let out = p.place("rua-norte")
        p.go(to: out, within: 1.2, seconds: 12, runs: true)
        XCTAssertGreaterThan(distance(p.who("mulher").pos, p.g.hero.pos), 4, p.where)
        XCTAssertFalse(p.heard.contains { $0.ref == "Marcos 5:28" })
        XCTAssertTrue(p.run(40) { p.heard.contains { $0.ref == "Marcos 5:28" } }, p.where)
        XCTAssertTrue(p.arrives("quem"), p.where)
    }

    /// She comes also when he stands where they left him.
    func testWhoeverStandsStillIsTouched() throws {
        let p = try MissionPlayer("mc-manto", step: 3)
        var trace = ""
        for _ in 0..<20 where !p.has("Marcos 5:28") {
            p.run(2)
            let her = p.who("mulher")
            trace += " \(Int(p.g.time))s \((her.pos.x * 10).rounded() / 10),\((her.pos.z * 10).rounded() / 10) goal \(her.goal.map { "\($0.x),\($0.z)" } ?? "-") stuck \(her.isStuck);"
        }
        if !p.has("Marcos 5:28") { print("RASTRO", p.where, trace) }
        XCTAssertTrue(p.has("Marcos 5:28"), p.where)
    }

    /// The game is closed on the way up, where houses stand close on both sides, and opened again there. The crowd and the woman are
    /// behind him in the street, not in a house whose door is shut, and she reaches him.
    func testTheyAreBehindHimInTheStreetWhenTheGameOpensAgain() throws {
        let p = try MissionPlayer("mc-manto", step: 3)
        p.run(1)
        for z in [272.0, 268.4, 264] {
            p.g.put(at: Vec2(-8.4, z), heading: 0.1)
            p.g.checkpoint(now: 2)
            let q = try MissionPlayer("mc-manto", memory: p.memory, resumes: true)
            XCTAssertEqual(q.play.step.id, "toque")
            for w in q.g.stage!.people where w.name.hasPrefix("mc-manto") { XCTAssertNil(q.g.stage!.ground.mesh.home(at: w.pos), "\(z): \(w.name) \(w.pos)") }
            XCTAssertTrue(q.run(30) { q.has("Marcos 5:28") }, "\(z): \(q.who("mulher").pos) \(q.where)")
        }
    }

    private func ask(_ p: MissionPlayer, _ name: String) throws {
        p.press("Falar com esta pessoa", on: p.who(name))
        XCTAssertTrue(p.run(6) { p.play.state.done.contains(name) }, "\(name) \(p.where)")
        p.run(5)
    }

    private func find(_ p: MissionPlayer) throws {
        p.press("Falar com esta pessoa", on: p.who("mulher"))
        XCTAssertTrue(p.arrives("verdade"), p.where)
        XCTAssertTrue(p.go(to: p.place("diante"), within: 2.2), p.where)
        XCTAssertTrue(p.run(12) { p.who("mulher").posture == .bowed }, p.where)
        XCTAssertTrue(p.arrives("filha", seconds: 70), p.where)
    }

    private func home(_ p: MissionPlayer) throws {
        let g = p.g, her = p.who("mulher")
        p.press("Tomar pela mão", on: her, within: 1.3)
        XCTAssertTrue(p.run(14) { her.isUp }, p.where)
        XCTAssertTrue(p.arrives("casa"), p.where)
        XCTAssertTrue(p.has("Marcos 5:34"))
        XCTAssertEqual(her.tremble, 0)
        let door = p.place("porta-dela"), friend = p.who("vizinha")
        XCTAssertTrue(p.stays(with: her, during: "casa"), p.where)
        XCTAssertLessThan(distance(her.pos, door), 1.2, p.where)
        XCTAssertTrue(p.run(40) { p.isOver }, p.where)
        p.check()
        XCTAssertLessThan(distance(her.pos, friend.pos), 0.7, "as duas se abraçam")
        XCTAssertEqual(try XCTUnwrap(g.ending(temple: nil)).verse?.ref, "Marcos 5:34")
        p.note("mc-manto")

        // She stays at her door, and the crowd has gone.
        g.episodes?.closeEnd()
        p.run(70)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-manto/idoso", "mc-manto/mulher", "mc-manto/vizinha"])
        XCTAssertTrue(g.episodes!.isLived("mc-manto"))
    }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g, crowd = try XCTUnwrap(p.play.group("multidao"))
        XCTAssertGreaterThanOrEqual(crowd.members.count, 20)
        // Up the street, and they come along.
        XCTAssertTrue(p.go(to: p.place("esquina"), within: 1.6), p.where)
        XCTAssertTrue(p.arrives("cesto", seconds: 60), p.where)
        XCTAssertGreaterThan(crowd.count(within: 9, of: g.hero.pos), 12)
        // The basket of the old man.
        XCTAssertTrue(p.go(to: p.place("cesto-caido"), within: 1.1), p.where)
        p.press("Pegar cesto de frutas")
        p.run(1.5)
        p.press("Devolver o cesto", on: p.who("idoso"))
        XCTAssertTrue(p.arrives("toque"), p.where)
        // On with them, and her hand on the garment.
        var near = 9.0
        p.each = { if p.isAt("toque") { near = min(near, distance(p.who("mulher").pos, g.hero.pos)) } }
        p.go(to: p.place("largo"), within: 1.5) { p.isAt("quem") }
        XCTAssertTrue(p.arrives("quem", seconds: 70), p.where)
        XCTAssertLessThan(near, 1.1)
        for r in ["Marcos 5:28", "Marcos 5:29", "Marcos 5:30"] { XCTAssertTrue(p.has(r), r) }
        // It was not this one, and he knows more now.
        try ask(p, "padeira")
        XCTAssertTrue(p.run(20) { p.heard.contains { $0.voice == "padeira" } }, p.where)
        try find(p)
        try home(p)
    }
}
