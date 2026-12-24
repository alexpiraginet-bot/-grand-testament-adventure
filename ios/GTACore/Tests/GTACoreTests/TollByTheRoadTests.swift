// Marcos 2:13-17 from the lake to the table of Levi, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class TollByTheRoadTests: XCTestCase {
    func testItIsPlayedFromTheLakeToTheTable() throws {
        let p = try MissionPlayer("mc-levi")
        if p.g.calling?[.simao] == nil { throw XCTSkip("sem os corpos privados dos quatro") }
        try play(p)
    }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-levi", isAlone: true)) }

    /// He leaves the game when one of the three is still in the street.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-levi", step: 6, memory: memory)
        XCTAssertEqual(first.play.step.id, "lugares")
        for name in ["carregador", "malvista"] { try invite(first, name) }
        XCTAssertTrue(first.run(30) { first.who("malvista").posture.isLow }, first.where)

        let p = try MissionPlayer("mc-levi", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "lugares")
        p.run(0.5)
        for name in ["carregador", "malvista"] {
            XCTAssertTrue(p.who(name).posture.isLow, name)
            XCTAssertLessThan(distance(p.who(name).pos, p.place(name == "carregador" ? "lugar-1" : "lugar-2")), 0.5, name)
        }
        XCTAssertGreaterThan(p.who("tropeiro").pos.z, 290)
        XCTAssertLessThan(p.who("tropeiro").pos.z, 299)
        try invite(p, "tropeiro")
        try finish(p)
    }

    private func invite(_ p: MissionPlayer, _ name: String) throws {
        XCTAssertTrue(p.go(to: p.who(name).pos, within: 1.9), "\(name) \(p.where)")
        p.g.hero.heading = heading(from: p.g.hero.pos, to: p.who(name).pos)
        p.press("Chamar para a mesa")
        XCTAssertTrue(p.run(12) { p.play.fact("chamados")?.contains(name) == true }, "\(name) \(p.where)")
        XCTAssertTrue(p.run(8) { !p.g.care.isActive }, p.where)
    }

    private func play(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertEqual(p.play.step.id, "praia")
        XCTAssertTrue(p.who("levi").posture.isLow, "ele está sentado no posto")

        // To the lake, with the people behind him.
        XCTAssertTrue(p.go(to: p.place("margem"), within: 1.2), p.where)
        XCTAssertTrue(p.reach("ensino"), p.where)
        let crowd = try XCTUnwrap(p.play.group("povo"))
        XCTAssertGreaterThanOrEqual(crowd.members.count, 12)
        p.run(10)
        XCTAssertGreaterThan(crowd.count(within: 6.5, of: g.hero.pos), crowd.members.count * 2 / 3, p.where)
        p.press("Ensinar a multidão")
        XCTAssertTrue(p.run(14) { crowd.members.filter { $0.posture.isLow }.count > crowd.members.count / 2 }, "sentam na areia")
        XCTAssertTrue(p.reach("cesto"), p.where)

        // The basket of the old man. On the way he puts it down, and takes it up again.
        XCTAssertTrue(p.go(to: p.place("cesto"), within: 1), p.where)
        p.press("Pegar cesto")
        p.run(1.5)
        XCTAssertNotNil(g.objects?.hands.carried, p.where)
        XCTAssertTrue(p.go(to: Vec2(10, 312.3), within: 1), p.where)
        p.press("Pousar")
        p.run(2)
        XCTAssertNil(g.objects?.hands.carried)
        XCTAssertEqual(p.play.step.id, "cesto", "pousou antes: nada se perde")
        p.press("Pegar cesto")
        p.run(1.5)
        XCTAssertTrue(p.go(to: p.place("balcao"), within: 0.9), p.where)
        p.press("Pousar")
        XCTAssertTrue(p.reach("chamado"), p.where)

        // Two words, and he leaves the table.
        let levi = p.who("levi")
        XCTAssertTrue(levi.posture.isLow)
        XCTAssertTrue(p.go(to: p.place("diante"), within: 0.7), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: levi.pos)
        p.press("Chamar Levi")
        XCTAssertTrue(p.run(10) { g.care.plan?.act == .invite && g.care.phase == .hold }, p.where)
        XCTAssertTrue(p.reach("casa"), p.where)
        XCTAssertTrue(p.heard.contains { $0.text.contains("Segue-me") })
        XCTAssertTrue(levi.isUp, p.where)
        while p.play.step.id == "casa", p.play.phase == .play, g.time < 420 { p.go(to: levi.pos, within: 1.9, seconds: 2) { p.play.phase == .after }; p.run(0.2) }
        XCTAssertTrue(p.reach("lugares"), p.where)
        for name in ["carregador", "malvista", "tropeiro"] { try invite(p, name) }
        try finish(p)
    }

    /// Wherever the button is there, he gets to his seat.
    func testHeSitsDownFromWhereverItIsOffered() throws {
        let p = try MissionPlayer("mc-levi", step: 7), g = p.g, end = TollByTheRoad.end
        XCTAssertTrue(p.reach("mesa", seconds: 90), p.where)
        XCTAssertTrue(p.run(25) { p.who("levi").posture.isLow }, p.where)
        var tried = 0, failed: [String] = []
        for r in [0.0, 0.35, 0.7, 1.05, 1.5] { for k in 0..<(r == 0 ? 1 : 12) {
            let at = Vec2(end.x + cos(Double(k) * .pi / 6) * r, end.z + sin(Double(k) * .pi / 6) * r)
            guard !g.world.physics.blocked(at.x, at.z), !g.rest.busy(at.x, at.z) else { continue }
            g.put(at: at, heading: Double(k))
            p.run(0.3)
            guard distance(g.hero.pos, at) < 0.05, p.offers("Sentar-se à mesa") else { continue }
            tried += 1
            p.run(1.0 / 30, action: true)
            if !p.run(7, until: { g.rest.stage == .sit }) { failed.append("\((at.x * 100).rounded() / 100) \((at.z * 100).rounded() / 100) \(g.rest.stage.map { "\($0)" } ?? "-")") }
            g.rest.leave()
            p.run(1.5)
        } }
        XCTAssertGreaterThan(tried, 9)
        XCTAssertEqual(failed, [], "of \(tried)")
    }

    /// Behind the bench of the toll the way of Jesus is not his own way. He finds one, whether he follows or is sent somewhere.
    func testNobodyOfTheFourStaysBehindTheTable() throws {
        for isSent in [false, true] {
            let p = try MissionPlayer("mc-levi", step: 4), g = p.g, calling = try XCTUnwrap(g.calling)
            guard let d = calling[.andre] else { throw XCTSkip("sem os corpos privados dos quatro") }
            let corner = Vec2(2.7782, 319.4033)
            calling.put(d, at: corner, facing: nil)
            XCTAssertTrue(g.world.physics.solids(at: corner.x, corner.z).contains { contact(corner.x, corner.z, $0, bodyRadius + 0.05) != nil }, "nothing holds him there any more")
            if isSent {
                let to = Vec2(-37, 299)
                DisciplePerformer(d).send(to: to, pace: 1.6, facing: nil)
                XCTAssertTrue(p.run(60) { d.errand?.isThere == true }, "sent: \(d.pos)")
            } else {
                XCTAssertTrue(p.go(to: Vec2(20, 310), within: 1), p.where)
                XCTAssertTrue(p.run(14) { distance(d.pos, g.hero.pos) < 3.5 }, "follows: \(d.pos), he is at \(g.hero.pos)")
                p.run(3)
                XCTAssertNil(d.detour)
            }
        }
    }

    /// From the court with its places to the end, and what stays.
    private func finish(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.reach("mesa", seconds: 90), p.where)
        XCTAssertTrue(p.run(25) { p.who("levi").posture.isLow }, "ele se senta no banco dele")
        XCTAssertTrue(p.go(to: TollByTheRoad.his.front, within: 0.8), p.where)
        p.press("Sentar-se à mesa")
        XCTAssertTrue(p.run(8) { g.rest.stage == .sit }, p.where)
        // Everybody who came along has got through the door and sits at the mat, and the door is free.
        let guests = try XCTUnwrap(p.play.group("fila")).members
        XCTAssertTrue(p.run(25) { guests.allSatisfy { $0.posture.isLow && distance($0.pos, TollByTheRoad.mat) < 1.6 } }, "\(guests.map { "\($0.pos.x) \($0.pos.z) \($0.posture) \($0.isGoing)" })")
        XCTAssertTrue(p.run(12) { g.calling!.present.allSatisfy { $0.errand?.isThere == true } }, "\(g.calling!.present.map { "\($0.name) \($0.pos)" })")
        // He breaks the bread sitting, and still sits when it is broken.
        p.press("Partir o pão")
        XCTAssertTrue(p.run(8) { p.play.fact("pao") != nil }, p.where)
        XCTAssertTrue(g.rest.isOwn, "ele continua sentado")
        XCTAssertTrue(p.reach("escribas"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 2:15" })
        let porter = p.who("carregador")
        XCTAssertTrue(porter.posture.isLow)
        XCTAssertTrue(p.reach("resposta"), p.where)
        XCTAssertFalse(porter.posture.isLow, "ele se levanta e sai")

        XCTAssertTrue(p.go(to: p.who("escriba").pos, within: 1.7), p.where)
        XCTAssertFalse(g.rest.isActive)
        p.press("Responder aos escribas")
        XCTAssertTrue(p.reach("ausente"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 2:17" })

        // The one who went away sits behind the house.
        XCTAssertTrue(p.run(40) { porter.posture.isLow }, p.where)
        XCTAssertTrue(p.go(to: porter.pos, within: 1.3), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: porter.pos)
        p.press("Tomar pela mão")
        XCTAssertTrue(p.reach("volta"), p.where)
        XCTAssertTrue(porter.isUp)
        XCTAssertTrue(p.go(to: p.place("mesa"), within: 1), p.where)
        XCTAssertTrue(p.run(30) { p.play.phase == .after || p.play.phase == .done }, p.where)
        XCTAssertTrue(p.finish(), p.where)
        let end = try XCTUnwrap(g.ending(temple: nil))
        XCTAssertEqual(end.verse?.texto, "Eu não vim para chamar os justos, mas sim, os pecadores, ao arrependimento.")
        p.check()

        // The other man has the toll now, and Levi stands at his open door.
        g.episodes?.closeEnd()
        // The four stand close together beside him: nobody stays shut in between them.
        p.run(75)
        XCTAssertEqual((g.stage?.people ?? []).map(\.name).filter { $0.hasPrefix("mc-") }.sorted(), ["mc-levi/carregador", "mc-levi/cobrador", "mc-levi/levi", "mc-levi/malvista"])
        XCTAssertTrue(g.episodes!.isLived("mc-levi"))
        XCTAssertEqual(g.save.progress("mc-levi").completions, 1)
        print("RASTRO", p.where, "seconds", g.time, "lines", p.heard.count)
    }
}
