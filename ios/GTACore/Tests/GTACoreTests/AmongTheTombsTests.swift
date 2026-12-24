// Marcos 5:1-20 on the eastern shore, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class AmongTheTombsTests: XCTestCase {
    func testItIsPlayedFromTheShoreToTheSister() throws {
        let p = try MissionPlayer("mc-sepulcros", region: true)
        try play(p)
    }

    /// He leaves the game between the second word and the third, without the four.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-sepulcros", step: 3, memory: memory, region: true, isAlone: true)
        XCTAssertEqual(first.play.step.id, "encontro")
        try meet(first)
        try say(first, "Ordenar que saia", 1)
        try say(first, "Perguntar o nome", 2)
        let lay = first.who("homem").pos

        let p = try MissionPlayer("mc-sepulcros", memory: memory, resumes: true, region: true, isAlone: true)
        XCTAssertEqual(p.play.step.id, "ordem")
        XCTAssertEqual(p.play.fact("ordem"), "2")
        let man = p.who("homem")
        p.run(0.5)
        XCTAssertLessThan(distance(man.pos, lay), 0.6, "ele está onde caiu")
        XCTAssertEqual(man.posture, .bowed)
        XCTAssertGreaterThan(man.marks.gloom, 0.7)
        try finish(p)
    }

    // MARK: The way

    private func turn(_ p: MissionPlayer, _ to: Vec2) { p.g.hero.heading = heading(from: p.g.hero.pos, to: to) }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("homem")
        XCTAssertEqual(g.life.period, .morning)
        XCTAssertEqual(man.marks, AmongTheTombs.bound)
        // The herdsman, who will not go up.
        try must(p.go(to: p.place("aviso"), within: 1.7), p.where)
        turn(p, p.place("aviso"))
        p.press("Falar com ele")
        try must(p.reach("rastros"), p.where)
        try must(p.heard.contains { $0.ref == "Marcos 5:1" })

        var tombs: [Vec2] = [], fastest = 0.0
        p.each = { if man.isGoing { fastest = max(fastest, man.speed) } }
        for (label, at) in [("Olhar os ferros", EasternTombs.iron), ("Olhar o jarro", p.place("jarro")), ("Olhar o pano", EasternTombs.bush)] {
            try must(p.go(to: at, within: 1.9), "\(label) \(p.where)")
            turn(p, at)
            p.press(label)
            try must(p.run(10) { !g.care.isActive }, p.where)
            p.run(9) { !man.isGoing && man.isSettled }
            tombs.append(man.pos)
        }
        XCTAssertGreaterThan(distance(tombs[0], tombs[1]) + distance(tombs[1], tombs[2]), 8, "ele muda de sepultura")
        XCTAssertGreaterThan(fastest, 2.1, "ele corre")
        try must(p.reach("encontro"), p.where)
        for r in ["Marcos 5:3", "Marcos 5:4", "Marcos 5:5"] { try must(p.heard.contains { $0.ref == r }, r) }

        // Running at him only drives him away.
        let before = man.pos
        p.go(to: before, within: 5, seconds: 12, runs: true) { distance(man.pos, before) > 4 }
        try must(distance(man.pos, before) > 4, "ele foge \(p.where)")
        XCTAssertEqual(p.play.step.id, "encontro", "nada se perde")
        try meet(p)
        try say(p, "Ordenar que saia", 1)
        try say(p, "Perguntar o nome", 2)
        try finish(p)
    }

    /// In the clearing he stands still until the man comes by himself.
    private func meet(_ p: MissionPlayer) throws {
        let man = p.who("homem")
        try must(p.go(to: p.place("clareira"), within: 1), p.where)
        try must(p.run(40) { man.posture == .bowed }, "ele vem \(man.pos) \(man.posture) \(p.where)")
        XCTAssertLessThan(distance(man.pos, p.g.hero.pos), 2.6)
        try must(p.reach("ordem"), p.where)
        try must(p.heard.contains { $0.ref == "Marcos 5:6" })
    }
    private func say(_ p: MissionPlayer, _ label: String, _ n: Int) throws {
        try must(p.run(60) { p.offers(label) }, "\(label) \(p.where)")
        p.press(label)
        try must(p.run(14) { p.play.fact("ordem") == "\(n)" && !p.g.care.isActive }, "\(label) \(p.where)")
    }

    /// From the third word to the arms of his sister.
    private func finish(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("homem")
        try say(p, "Permitir", 3)
        for r in ["Marcos 5:7", "Marcos 5:13"] where r != "Marcos 5:7" || p.heard.contains(where: { $0.ref == "Marcos 5:8" }) { try must(p.heard.contains { $0.ref == r }, r) }
        XCTAssertFalse(g.stage!.picture.glooms.isEmpty, "a sombra sai dele")
        try must(p.reach("levanta"), p.where)
        XCTAssertLessThan(man.marks.gloom, 0.1)
        XCTAssertEqual(man.tremble, 0, accuracy: 0.05)
        XCTAssertEqual(g.climate.held, .fair)
        try must(p.go(to: man.pos, within: 1.7), p.where)
        turn(p, man.pos)
        p.press("Tomar pela mão")
        try must(p.reach("agua"), p.where)
        try must(p.run(20) { man.posture == .sitting }, "ele senta \(man.pos)")

        try must(p.go(to: p.place("jarro"), within: 0.9), p.where)
        p.press("Pegar jarro de barro")
        try must(p.run(4) { g.objects?.hands.carried != nil }, p.where)
        try must(p.go(to: man.pos, within: 1.4), p.where)
        turn(p, man.pos)
        p.press("Dar de beber")
        try must(p.reach("tunica"), p.where)
        try must(p.go(to: man.pos, within: 1.6), p.where)
        turn(p, man.pos)
        p.press("Vestir a túnica nele")
        try must(p.reach("povo"), p.where)
        p.run(3)
        XCTAssertLessThan(man.marks.torn, 0.1, "vestido")

        try must(p.run(90) { p.play.step.id == "barco" }, "\(p.where)")
        for r in ["Marcos 5:14", "Marcos 5:15", "Marcos 5:16", "Marcos 5:17"] { try must(p.heard.contains { $0.ref == r }, r) }
        let people = (g.stage?.people ?? []).filter { $0.name.contains("/povo#") }
        XCTAssertGreaterThanOrEqual(people.count, 8)
        XCTAssertGreaterThan(people.filter { distance($0.pos, man.pos) < 14 }.count, 5, "o povo chegou")

        try must(p.go(to: p.place("barco"), within: 1.6, seconds: 120), p.where)
        try must(p.reach("casa", seconds: 60), "\(p.where) \(man.pos)")
        try must(p.go(to: man.pos, within: 1.6), p.where)
        turn(p, man.pos)
        p.press("Enviá-lo para casa")
        try must(p.reach("irma"), p.where)
        try must(p.heard.contains { $0.ref == "Marcos 5:19" })
        try must(p.run(40) { man.bearings == .embrace }, "os braços da irmã \(p.who("irma").pos) \(man.pos) \(man.posture) \(p.where)")
        try must(p.finish(seconds: 90), p.where)
        p.check()
        print("RASTRO sepulcros \(Int(g.time)) s de jogo")

        // Afterwards he stands on the shore and tells it.
        g.episodes?.closeEnd()
        XCTAssertEqual(g.save.progress("mc-sepulcros").completions, 1)
        let him = try XCTUnwrap(g.stage?["mc-sepulcros/homem"])
        try must(p.run(40) { !him.isGoing && distance(him.pos, Vec2(6409.2, 7228.4)) < 1.2 }, "\(him.pos)")
        XCTAssertTrue(him.marks.isNone)
        try must(p.go(to: him.pos, within: 1.7), "\(g.hero.pos)")
        turn(p, him.pos)
        p.press("Conversar")
    }
}
