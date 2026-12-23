// Marcos 1:29-34 from the street to the last lamp, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class HouseOfSimonTests: XCTestCase {
    func testItIsPlayedFromTheStreetToTheLastLamp() throws {
        let p = try MissionPlayer("mc-sogra"), g = p.g
        XCTAssertEqual(p.play.step.id, "caminho")
        if g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }

        // With Simão, at his pace, to the door. It is shut until then.
        let home = try XCTUnwrap(g.world.physics.home(at: p.place("esteira"))?.id)
        XCTAssertEqual(g.world.physics.doors[home]?.open, false)
        let simao = try XCTUnwrap(p.play.performer("simao"))
        let from = simao.pos
        while p.play.step.id == "caminho", p.play.phase == .play, g.time < 150 { p.go(to: simao.pos, within: 1.8, seconds: 2) { p.play.phase == .after }; p.run(0.2) }
        XCTAssertGreaterThan(distance(from, simao.pos), 45, p.where)
        XCTAssertTrue(p.reach("ouvir"), p.where)
        XCTAssertTrue(p.go(to: p.place("porta"), within: 1.4), p.where)

        // The family tells him of her, and he brings her water.
        XCTAssertTrue(p.reach("agua"), p.where)
        XCTAssertEqual(g.world.physics.doors[home]?.open, true)
        XCTAssertTrue(p.who("sogra").posture.isLow)
        XCTAssertEqual(p.who("sogra").pos.x, p.place("esteira").x, accuracy: 0.3)
        XCTAssertTrue(p.go(to: p.place("jarros"), within: 1.1), p.where)
        p.press("Pegar jarro de barro")
        p.run(1.5)
        XCTAssertNotNil(g.objects?.hands.carried)
        XCTAssertTrue(p.go(to: p.place("cabeceira"), within: 0.7), p.where)
        p.press("Pousar")
        XCTAssertTrue(p.reach("levantar"), p.where)

        // He takes her by the hand.
        XCTAssertEqual(g.target?.label, "Tomar pela mão", p.where)
        p.press("Tomar pela mão")
        XCTAssertTrue(p.run(12) { p.who("sogra").isUp }, p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:31" })
        XCTAssertTrue(p.reach("mesa"), p.where)

        // She serves the house until the sun goes down.
        XCTAssertTrue(p.go(to: p.place("patio"), within: 1), p.where)
        let oven = p.place("forno")
        p.press("Ficar com a família")
        XCTAssertTrue(p.run(20) { distance(p.who("sogra").pos, oven) > 1.1 && p.who("sogra").bearings == .offer }, p.where)
        XCTAssertTrue(p.reach("porta"), p.where)
        XCTAssertEqual(g.life.period, .sunset)

        // The town at the door.
        XCTAssertTrue(p.go(to: p.place("porta"), within: 1.2), p.where)
        XCTAssertTrue(p.reach("multidao", seconds: 90), p.where)
        let town = try XCTUnwrap(p.play.group("cidade"))
        XCTAssertGreaterThanOrEqual(town.members.count, 12)
        XCTAssertGreaterThan(town.count(within: 6, of: p.place("praca")), town.members.count / 2)

        // Through the people to the stretcher, asking them to let him pass.
        var asked = 0
        for _ in 0..<12 where p.play.step.id == "multidao" && p.play.phase == .play {
            if p.offers("Pedir passagem") { p.press("Pedir passagem"); asked += 1 }
            p.go(to: p.place("fundo"), within: 1.5, seconds: 5) { p.play.phase == .after || p.offers("Pedir passagem") }
        }
        XCTAssertGreaterThan(asked, 0)
        XCTAssertTrue(p.reach("maca"), p.where)

        // The four carry him after Jesus to the door.
        let litter = try XCTUnwrap(p.play.litter("padiola")), ill = p.who("enfermo")
        XCTAssertTrue(litter.patient === ill)
        XCTAssertTrue(p.go(to: p.place("diante"), within: 1), p.where)
        XCTAssertTrue(p.reach("doentes", seconds: 60), p.where)
        XCTAssertLessThan(distance(litter.pos, p.place("diante")), 6)

        // Each of them, in the order that is nearest.
        let names = ["enfermo": "Tomar pela mão", "idosa": "Pôr as mãos sobre ela", "carregador": "Tocar o ombro dele", "moca": "Pôr a mão sobre ela", "atormentado": "Ordenar que saia"]
        for n in 1...5 {
            let left = p.play.step.alvos.map(\.quem).filter { !p.play.state.done.contains($0) }
            let next = try XCTUnwrap(left.min { distance(p.who($0).pos, g.hero.pos) < distance(p.who($1).pos, g.hero.pos) })
            XCTAssertTrue(p.go(to: p.who(next).pos, within: next == "atormentado" ? 2.4 : 1.35), "\(next) \(p.where)")
            p.run(0.4)
            g.hero.heading = heading(from: g.hero.pos, to: p.who(next).pos)
            p.press(names[next]!)
            XCTAssertTrue(p.run(14) { p.play.state.done.count == n || p.play.phase == .after }, "\(next) \(p.where)")
            XCTAssertTrue(p.run(8) { !g.care.isActive }, p.where)
        }
        XCTAssertTrue(ill.isUp)
        XCTAssertNil(litter.patient)
        XCTAssertEqual(p.who("atormentado").tremble, 0)
        XCTAssertTrue(p.run(12) { distance(p.who("atormentado").pos, p.who("irmao").pos) < 0.5 }, "os irmãos se abraçam")
        XCTAssertTrue(p.reach("noite"), p.where)
        XCTAssertEqual(g.life.period, .night)

        // Home, by the light of the lamp.
        XCTAssertTrue(p.go(to: p.place("patio"), within: 1), p.where)
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertTrue(g.life.lamps.contains(home))
        let end = try XCTUnwrap(g.episodes?.ending)
        XCTAssertEqual(end.verse?.texto, "Ele curou muitos que se achavam mal de diversas enfermidades, e expulsou muitos demônios.")
        p.check()

        // The change stays: those who were healed are at the door, and the crowd has gone home.
        g.episodes?.closeEnd()
        p.run(75)
        let stay = (g.stage?.people ?? []).map(\.name).sorted()
        XCTAssertEqual(stay, ["mc-sogra/atormentado", "mc-sogra/enfermo", "mc-sogra/irmao", "mc-sogra/sogra"])
        XCTAssertTrue(g.episodes!.isLived("mc-sogra"))
        XCTAssertEqual(g.save.progress("mc-sogra").completions, 1)
        print("RASTRO", p.where, "seconds", g.time, "lines", p.heard.count)
    }
}
