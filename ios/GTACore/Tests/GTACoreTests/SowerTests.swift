// Marcos 4:1-20 lived from the sack beside the road to the handful in the good soil, with the seat in the boat, also when it is left in
// the middle and taken up again, and without the four.
import Foundation
import XCTest
@testable import GTACore

final class SowerTests: XCTestCase {
    /// From the beach to the pier, on board and in front of the crowd.
    private func embark(_ p: MissionPlayer) throws {
        try must(p.go(to: SowerOnTheShore.pier, within: 0.6, seconds: 120), p.where)
        p.press("Embarcar")
        try must(p.reach("remar", seconds: 40), p.where)
        try row(p)
    }
    /// With the stick, as a player: the bow to the place and forward.
    private func row(_ p: MissionPlayer) throws {
        let ride = p.g.ride!, to = p.place("largo")
        for _ in 0..<(30 * 100) where p.play.step.id == "remar" {
            let left = turnBetween(ride.pilot.heading, heading(from: ride.pilot.pos, to: to))
            p.run(1.0 / 30, stick: Vec2(max(-1, min(1, left * 1.6)), abs(left) < 0.9 ? 1 : 0.15))
        }
        try must(p.play.step.id == "parabola", "\(p.where) \(ride.pilot.pos)")
    }
    /// The five parts of the parable, each as soon as the sower has come to its soil.
    private func tell(_ p: MissionPlayer, from first: Int = 0) throws {
        for label in ["Começar a parábola", "Falar do caminho", "Falar das pedras", "Falar dos espinhos", "Falar da terra boa"].dropFirst(first) {
            try must(p.run(70) { p.offers(label) }, "\(label): \(p.where)")
            p.press(label)
        }
        try must(p.reach("volta", seconds: 90), p.where)
    }
    private func land(_ p: MissionPlayer) throws {
        // What the panel says is what the button says, and it comes first.
        let home = p.g.ride!.homeward
        XCTAssertEqual(p.play.hint, "Escolha \(home).")
        XCTAssertTrue(p.run(3) { p.g.target?.label == home }, p.where)
        p.press(home)
        try must(p.run(120) { p.g.ride?.pilot.phase == .moored }, p.where)
        p.press("Desembarcar")
        try must(p.reach("terras", seconds: 60), p.where)
    }
    private func walkTheField(_ p: MissionPlayer) throws {
        for (soil, label) in [(Soil.path, "Mostrar o caminho pisado"), (.stones, "Mostrar as pedras"), (.thorns, "Mostrar os espinhos"), (.good, "Mostrar a terra boa")] {
            try must(p.go(to: soil.at, within: 1.6, seconds: 90), "\(soil): \(p.where)")
            try must(p.run(40) { p.offers(label) }, "\(soil): \(p.where)")
            p.press(label)
            p.run(3)
        }
        try must(p.reach("punhado", seconds: 60), p.where)
    }
    private func sow(_ p: MissionPlayer, on soil: Soil) throws {
        try must(p.go(to: p.who("semeador").pos, within: 1.5, seconds: 60) { p.offers("Receber um punhado") }, p.where)
        try must(p.run(20) { p.offers("Receber um punhado") }, p.where)
        p.press("Receber um punhado")
        try must(p.run(8) { p.play.fact("punhado") == "sim" }, p.where)
        try must(p.run(8) { !p.g.care.isActive }, p.where)
        try must(p.go(to: soil.at, within: 1.4, seconds: 60), p.where)
        try must(p.run(8) { p.offers("Semear aqui") }, p.where)
        p.press("Semear aqui")
        try must(p.run(8) { p.play.fact("punhado") == nil }, p.where)
    }

    func testTheWholeParable() throws {
        let p = try MissionPlayer("mc-semeador")
        for s in Soil.allCases { XCTAssertEqual(p.place(s.rawValue), s.at, "the data and the field say the same place") }
        var clock = 0.0, seated = 0.0, worst = ""
        p.each = {
            clock += 1.0 / 30
            if let b = p.g.ride?.berth, b.sit >= 1 { seated += 1.0 / 30 }
            // In the boat he never stands in the water, and nobody of the crowd does.
            for q in p.g.stage?.people ?? [] where q.y < -0.35 { worst = "\(q.name) \(q.pos)" }
        }
        try must(p.go(to: p.place("estrada"), within: 1.1, seconds: 40) { p.offers("Pegar saco de grãos") }, p.where)
        p.press("Pegar saco de grãos")
        try must(p.go(to: p.place("beirada"), within: 1.2, seconds: 90), p.where)
        p.press("Pousar")
        try must(p.reach("margem", seconds: 40), p.where)
        try must(p.go(to: p.place("margem"), within: 1.5, seconds: 60), p.where)
        try must(p.reach("aperto"), p.where)
        try must(p.run(20) { (p.play.group("povo")?.count(within: 2.6, of: p.g.hero.pos) ?? 0) > 5 }, "nobody presses: \(p.where)")
        try embark(p)
        // He sits in the bow, the boat lies off the beach, and they sit and stand along the water.
        try must(p.run(60) { p.g.ride?.berth?.sit == 1 }, p.where)
        XCTAssertLessThan(distance(Vec2(p.g.ride!.pose.x, p.g.ride!.pose.z), SowerOnTheShore.mooring.at), 0.3)
        let crowd = p.play.group("povo")!.members + p.play.group("mais")!.members
        XCTAssertGreaterThan(crowd.filter { $0.pos.z > 328 && abs($0.pos.x - 42) < 7 }.count, 18)
        XCTAssertGreaterThan(crowd.filter(\.posture.isLow).count, 5)
        try tell(p)
        XCTAssertGreaterThan(seated, 40)
        try land(p)
        XCTAssertLessThan(distance(p.g.hero.pos, SowerOnTheShore.pier), 3)
        try walkTheField(p)
        // First where it is lost, and nothing is lost by that.
        try sow(p, on: .stones)
        try must(p.run(10) { p.heard.contains { $0.text.hasPrefix("Os grãos batem na laje") } }, p.where)
        XCTAssertEqual(p.play.phase, .play)
        try sow(p, on: .good)
        try must(p.finish(seconds: 60), p.where)
        XCTAssertEqual(worst, "")
        XCTAssertGreaterThan(clock, 180)
        XCTAssertLessThan(clock, 540)
        print("RASTRO semeador \(Int(clock)) s de jogo, sentado \(Int(seated)) s")
        for v in ["Ouvi: eis que", "uma parte das sementes", "E outra caiu em pedregulhos", "Mas, quando saiu o sol", "E outra caiu entre espinhos", "Mas outra caiu em boa terra", "Quem tem ouvidos", "O semeador", "E estes são os que foram semeados em boa terra"] {
            XCTAssertTrue(p.heard.contains { $0.text.contains(v) } || v == "O semeador", v)
        }
        XCTAssertTrue(p.g.episodes!.isLived("mc-semeador"))
        XCTAssertNil(p.g.ride?.berth)
        p.check()
        // The sower stays. The field is bare until he has been away.
        func green() -> Int { p.g.stage!.picture.cords.filter { $0.by > $0.ay && $0.radius < 0.0055 }.count }
        p.g.episodes?.closeEnd()
        p.run(3)
        XCTAssertNotNil(p.g.stage?["mc-semeador/semeador"])
        XCTAssertLessThan(green(), 60)
        p.g.put(at: Vec2(0, 317), heading: 90)
        p.run(2)
        p.g.put(at: Vec2(44, 319.6), heading: 0)
        p.run(2)
        XCTAssertGreaterThan(green(), 400)
    }

    /// Left while he sits in the boat. He goes on from the land, and what he has told is told.
    func testItGoesOnWhereItWasLeft() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-semeador", step: 3, memory: memory)
        try embark(first)
        for label in ["Começar a parábola", "Falar do caminho"] {
            try must(first.run(70) { first.offers(label) }, "\(label): \(first.where)")
            first.press(label)
            first.run(4)
        }
        first.g.leaveEpisode()
        XCTAssertNil(first.g.ride?.berth)
        XCTAssertNil(first.g.ride?.pilot.mooring)
        XCTAssertEqual(first.g.episodes?.open?.id, "mc-semeador")

        let p = try MissionPlayer("mc-semeador", memory: memory, resumes: true, isAlone: true)
        XCTAssertEqual(p.play.step.id, "parabola")
        XCTAssertEqual(p.play.fact("partes"), "2")
        XCTAssertTrue(p.g.canStand(p.g.hero.pos), "\(p.g.hero.pos)")
        XCTAssertEqual(p.play.hint, "Embarque outra vez no segundo cais.")
        try must(p.go(to: SowerOnTheShore.pier, within: 0.6, seconds: 120), p.where)
        p.press("Embarcar")
        try must(p.run(40) { p.g.ride?.pilot.phase == .free }, p.where)
        try tell(p, from: 2)
        try land(p)
        try walkTheField(p)
        try sow(p, on: .good)
        try must(p.finish(seconds: 60), p.where)
        p.check()
    }
}
