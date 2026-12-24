// Marcos 7:31-37 on the shore below Hippos, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class DeafManOfDecapolisTests: XCTestCase {
    private func player(step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, isAlone: Bool = true) throws -> MissionPlayer {
        try MissionPlayer("mc-decapolis", step: step, memory: memory, resumes: resumes, region: true, isAlone: isAlone)
    }

    func testTheWholeShore() throws {
        let p = try player(isAlone: false), g = p.g
        XCTAssertEqual(g.climate.held, .rain)
        XCTAssertTrue(p.go(to: p.place("diante"), within: 2.6), p.where)
        XCTAssertTrue(p.arrives("chamar", seconds: 90), p.where)
        // For a moment the world is dull, as it is for him.
        XCTAssertTrue(p.run(4) { g.senses.hush > 0.8 }, p.where)
        call(p)
        XCTAssertTrue(p.arrives("aparte"), p.where)
        // They all come along, and are asked to wait.
        p.go(to: p.place("sombra"), within: 30, seconds: 40)
        p.press("Pedir que esperem")
        XCTAssertTrue(p.go(to: p.place("sombra"), within: 1.6), p.where)
        XCTAssertTrue(p.arrives("ouvidos"), p.where)
        let crowd = try XCTUnwrap(p.play.group("povo"))
        XCTAssertEqual(crowd.count(within: 9, of: g.hero.pos), 0, "em separado da multidão")
        try heal(p)
        try home(p)
    }

    /// Whoever waves behind his back is not seen. Whoever runs away is looked for, and the others come along until they are asked.
    func testHeOnlyGoesWithWhomHeSees() throws {
        let p = try player(step: 3), g = p.g, man = p.who("homem")
        XCTAssertEqual(p.play.step.id, "chamar")
        // Behind him, just after he has turned to somebody.
        var tries = 0
        while p.isAt("chamar"), tries < 12, g.episodes?.play?.scene.hint(p.play.step) == nil {
            tries += 1
            let back = Vec2(man.pos.x - sin(man.heading) * 1.9, man.pos.z + cos(man.heading) * 1.9)
            p.go(to: back, within: 0.5, seconds: 6)
            // Nothing is offered to who still walks.
            p.run(0.6)
            g.hero.heading = heading(from: g.hero.pos, to: man.pos)
            if abs(turnBetween(man.heading, heading(from: man.pos, to: g.hero.pos))) > 1.3, p.offers("Acenar para ele") { p.press("Acenar para ele"); p.run(3) }
        }
        XCTAssertNotNil(p.play.scene.hint(p.play.step), p.where)
        XCTAssertTrue(p.isAt("chamar"))
        call(p)
        XCTAssertTrue(p.arrives("aparte"), p.where)
        p.go(to: p.place("sombra"), within: 5, seconds: 40, runs: true)
        XCTAssertTrue(p.isAt("aparte"))
        XCTAssertGreaterThan(distance(man.pos, g.hero.pos), 6, p.where)
        XCTAssertTrue(try XCTUnwrap(p.play.scene.hint(p.play.step)).contains("perdeu você de vista"))
        call(p)
        XCTAssertTrue(p.run(20) { p.offers("Pedir que esperem") }, p.where)
        p.press("Pedir que esperem")
        XCTAssertTrue(p.go(to: p.place("sombra"), within: 1.6), p.where)
        XCTAssertTrue(p.arrives("ouvidos"), p.where)
    }

    /// He leaves the game when the ears are touched and the tongue is not.
    func testItGoesOnUnderTheTree() throws {
        let memory = PhoneMemory(), first = try player(step: 5, memory: memory)
        first.press("Tocar os ouvidos dele", on: first.who("homem"))
        XCTAssertTrue(first.arrives("lingua"), first.where)
        let p = try player(memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "lingua")
        XCTAssertLessThan(distance(p.who("homem").pos, p.g.hero.pos), 3, p.where)
        XCTAssertEqual(try XCTUnwrap(p.play.group("povo")).count(within: 9, of: p.g.hero.pos), 0)
        p.press("Tocar a língua dele", on: p.who("homem"))
        XCTAssertTrue(p.arrives("ceu"), p.where)
        try open(p)
        try home(p)
    }

    /// Before his eyes, and a sign with the hand.
    private func call(_ p: MissionPlayer) {
        let g = p.g, man = p.who("homem"), step = p.stepID
        p.go(to: man.pos, within: 3, seconds: 40)
        for _ in 0..<14 {
            let front = Vec2(man.pos.x + sin(man.heading) * 1.8, man.pos.z - cos(man.heading) * 1.8)
            p.go(to: front, within: 0.7, seconds: 5)
            g.hero.heading = heading(from: g.hero.pos, to: man.pos)
            p.run(0.2)
            if abs(turnBetween(man.heading, heading(from: man.pos, to: g.hero.pos))) < 0.85, distance(man.pos, g.hero.pos) < 3, p.offers("Acenar para ele") {
                p.press("Acenar para ele")
                p.run(5) { p.stepID != step }
            }
            if p.stepID != step || !p.offers("Acenar para ele") { return }
        }
        XCTFail("he never saw him: \(p.where)")
    }
    private func heal(_ p: MissionPlayer) throws {
        let man = p.who("homem")
        p.press("Tocar os ouvidos dele", on: man)
        XCTAssertTrue(p.run(6) { p.g.care.phase == .hold }, p.where)
        // He stands upright, and both hands are at his head.
        XCTAssertLessThan((p.g.care.aim - man.point(.ear)).size, 0.05)
        XCTAssertTrue(p.arrives("lingua"), p.where)
        XCTAssertGreaterThan(p.g.senses.hush, 0.8)
        p.press("Tocar a língua dele", on: man)
        XCTAssertTrue(p.arrives("ceu"), p.where)
        try open(p)
    }
    private func open(_ p: MissionPlayer) throws {
        p.press("Levantar os olhos ao céu")
        XCTAssertTrue(p.arrives("ouvir"), p.where)
        XCTAssertTrue(p.has("Marcos 7:34"))
        XCTAssertTrue(p.run(6) { p.g.senses.hush < 0.01 }, p.where)
        XCTAssertNotEqual(p.g.climate.held, .rain)
        XCTAssertTrue(p.arrives("volta"), p.where)
        XCTAssertTrue(p.heard.contains { $0.voice == "homem" })
    }
    private func home(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.stays(with: p.who("homem"), during: "volta", within: 2), p.where)
        XCTAssertTrue(p.arrives("silencio"), p.where)
        p.press("Pedir que não contem a ninguém")
        XCTAssertTrue(p.run(60) { p.isOver }, p.where)
        p.check()
        for r in ["Marcos 7:33", "Marcos 7:35", "Marcos 7:36", "Marcos 7:37"] { XCTAssertTrue(p.has(r), r) }
        p.note("mc-decapolis")
        g.episodes?.closeEnd()
        p.run(70)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-decapolis/homem", "mc-decapolis/irmao"])
        XCTAssertTrue(g.episodes!.isLived("mc-decapolis"))
    }
}
