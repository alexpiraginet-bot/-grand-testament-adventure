// Marcos 8:22-26 from the edge of Bethsaida up to the wall and back out into the fields, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class ManOfBethsaidaTests: XCTestCase {
    private func player(step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, isAlone: Bool = true) throws -> MissionPlayer {
        try MissionPlayer("mc-betsaida", step: step, memory: memory, resumes: resumes, region: true, isAlone: isAlone)
    }

    func testTheWholeWay() throws {
        let p = try player(isAlone: false)
        XCTAssertTrue(p.stays(with: p.who("amigo"), during: "chamado", within: 2.4), p.where)
        XCTAssertTrue(p.arrives("mao"), p.where)
        XCTAssertGreaterThan(try XCTUnwrap(p.play.group("vizinhos")).members.count, 9)
        p.press("Tomar pela mão", on: p.who("cego"))
        XCTAssertTrue(p.arrives("fora"), p.where)
        try walkOut(p)
        try see(p)
        try home(p)
    }

    /// He runs, and the hand slips out of his. He leads him over the jar, and he stumbles. Both times he takes his hand again.
    func testHeLosesTheHandAndTakesItAgain() throws {
        let p = try player(step: 3), man = p.who("cego")
        p.press("Tomar pela mão", on: man)
        XCTAssertTrue(p.arrives("fora"), p.where)
        XCTAssertTrue(p.run(8) { p.g.care.led === man }, p.where)
        p.go(to: p.place("fora"), within: 3, seconds: 12, runs: true) { p.g.care.led == nil }
        XCTAssertNil(p.g.care.led, p.where)
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.text.hasPrefix("Espere") } }, p.where)
        XCTAssertTrue(p.isAt("fora"))
        p.press("Tomar pela mão", on: man)
        XCTAssertTrue(p.run(8) { p.g.care.led === man }, p.where)
        // Straight over what lies there: the man walks 64 cm to the right of him, which is west on the way down.
        for name in ["jarro", "cesto", "pedra", "saco", "corda"] where p.g.care.led != nil {
            let at = p.place(name)
            if at.z < p.g.hero.pos.z + 1 { continue }
            p.go(to: Vec2(at.x + 0.64, at.z - 1.5), within: 0.3, seconds: 30) { p.g.care.led == nil }
            p.go(to: Vec2(at.x + 0.64, at.z + 2.4), within: 0.3, seconds: 12) { p.g.care.led == nil }
        }
        XCTAssertNil(p.g.care.led, p.where)
        XCTAssertTrue(p.run(12) { man.posture == .oneKnee && man.isSettled }, p.where)
        p.press("Tomar pela mão", on: man)
        XCTAssertTrue(p.run(12) { p.g.care.led === man && man.posture == .standing }, p.where)
        try walkOut(p)
        XCTAssertTrue(p.arrives("primeira"), p.where)
    }

    /// He leaves the game after the first touch, when the man sees people like trees.
    func testItGoesOnBetweenTheTwoTouches() throws {
        let memory = PhoneMemory(), first = try player(step: 5, memory: memory)
        first.run(3)
        first.press("Pôr as mãos sobre os olhos dele", on: first.who("cego"))
        XCTAssertTrue(first.arrives("segunda", seconds: 80), first.where)
        let p = try player(memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "segunda")
        XCTAssertLessThan(distance(p.who("cego").pos, p.g.hero.pos), 6, p.where)
        p.press("Pôr as mãos de novo", on: p.who("cego"))
        XCTAssertTrue(p.arrives("clareza"), p.where)
        XCTAssertTrue(p.arrives("casa"), p.where)
        try home(p)
    }

    /// Around everything that lies in the street, at the pace of a man who feels his way.
    private func walkOut(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("cego")
        XCTAssertTrue(p.run(8) { g.care.led === man }, p.where)
        var apart: [Double] = []
        p.each = {
            guard g.care.led === man else { return }
            let hand = Care.hands(of: g.hero, y: g.motion.y), his = man.point(.leftHand)
            if g.pace > 0.5 { apart.append((his - hand).size) }
        }
        for name in ["jarro", "cesto", "pedra", "saco", "corda"] {
            let at = p.place(name)
            if at.z < g.hero.pos.z { continue }
            for z in [-1.8, 1.2] { XCTAssertTrue(p.go(to: Vec2(at.x + 1.8, at.z + z), within: 0.5, seconds: 40), "\(name) \(p.where)") }
        }
        XCTAssertTrue(p.go(to: p.place("fora"), within: 2.6), p.where)
        p.each = nil
        XCTAssertGreaterThan(apart.count, 600)
        // Most of the way one hand lies in the other.
        apart.sort()
        print("RASTRO hands apart: median \(apart[apart.count / 2]), nine of ten below \(apart[apart.count * 9 / 10]), most \(apart.last!)")
        XCTAssertLessThan(apart[apart.count / 2], 0.2)
    }

    private func see(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("cego")
        XCTAssertTrue(p.arrives("primeira"), p.where)
        p.run(3)
        XCTAssertEqual(g.senses.haze, 0)
        p.press("Pôr as mãos sobre os olhos dele", on: man)
        XCTAssertTrue(p.arrives("arvores"), p.where)
        XCTAssertTrue(p.run(6) { g.senses.eye != nil }, p.where)
        // People, but not clearly.
        p.run(3)
        XCTAssertGreaterThan(g.senses.haze, 0.8)
        XCTAssertLessThan((try XCTUnwrap(g.senses.eye).eye - man.point(.eyes)).size, 0.2)
        XCTAssertTrue(p.arrives("segunda"), p.where)
        XCTAssertNil(g.senses.eye)
        p.press("Pôr as mãos de novo", on: man)
        XCTAssertTrue(p.arrives("clareza"), p.where)
        XCTAssertTrue(p.run(9) { g.senses.eye != nil && g.senses.haze < 0.01 }, p.where)
        XCTAssertTrue(p.arrives("casa"), p.where)
        XCTAssertEqual(g.senses.haze, 0)
    }

    private func home(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.stays(with: p.who("cego"), during: "casa", within: 2), p.where)
        XCTAssertTrue(p.run(60) { p.isOver }, p.where)
        p.check()
        for r in ["Marcos 8:25", "Marcos 8:26"] { XCTAssertTrue(p.has(r), r) }
        XCTAssertNil(g.care.led)
        p.note("mc-betsaida")
        g.episodes?.closeEnd()
        p.run(40)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-betsaida/amigo", "mc-betsaida/cego"])
        XCTAssertTrue(g.episodes!.isLived("mc-betsaida"))
    }
}
