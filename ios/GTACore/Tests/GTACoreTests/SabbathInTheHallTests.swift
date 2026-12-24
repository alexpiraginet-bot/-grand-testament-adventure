// Marcos 1:21-28 from the street to the news in the town, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class SabbathInTheHallTests: XCTestCase {
    func testItIsPlayedFromTheStreetToTheNews() throws { try play(MissionPlayer("mc-sinagoga")) }
    func testItIsPlayedWithoutTheFour() throws { try play(MissionPlayer("mc-sinagoga", isAlone: true)) }

    /// He leaves the game after two of the three parts of the room, and finds them as they were.
    func testItGoesOnWhereHeLeftIt() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-sinagoga", step: 3, memory: memory)
        XCTAssertEqual(first.play.step.id, "ensinar")
        let seated = (first.g.stage?.people ?? []).filter { $0.name.contains("banco#") }
        // The benches are full, nobody sits in the lap of another, and nobody where the scene needs the room.
        XCTAssertGreaterThan(seated.count, 44)
        XCTAssertLessThan(seated.count, 66)
        for (i, a) in seated.enumerated() {
            for b in seated[(i + 1)...] { XCTAssertGreaterThan(distance(a.pos, b.pos), abs(a.y - b.y) > 0.2 ? 0.4 : 0.66, "\(a.name) \(b.name)") }
            for o in first.g.stage?.people ?? [] where !o.name.contains("banco#") { XCTAssertGreaterThan(distance(a.pos, o.pos), 0.6, "\(a.name) \(o.name)") }
        }
        print("BANCOS", seated.count, "sentados,", first.g.stage?.people.count ?? 0, "ao todo")
        try teach(first, "Ensinar os da frente", "diante-da-mesa", 1)
        try teach(first, "Ensinar perto do ancião", "coluna-do-anciao", 2)

        let p = try MissionPlayer("mc-sinagoga", memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "ensinar")
        XCTAssertEqual(p.play.fact("ouviram"), "frente anciao")
        XCTAssertGreaterThan(p.who("homem").tremble, 0.6)
        XCTAssertEqual(p.g.stage?.people.filter { $0.name.contains("banco#") }.count, seated.count)
        try teach(p, "Ensinar os que estão de pé", "perto-da-porta", 3)
        XCTAssertTrue(p.reach("grito"), p.where)
        try fromTheCry(p)
    }

    /// Too late: the two men have him at the door, he tears himself away, and Jesus can reach him all the same.
    func testWhoComesTooLateMayComeAgain() throws {
        let p = try MissionPlayer("mc-sinagoga", step: 5)
        XCTAssertEqual(p.play.step.id, "alcancar")
        XCTAssertTrue(p.go(to: p.place("mesa"), within: 1.6), p.where)
        let corner = p.place("canto")
        var farthest = 0.0
        p.each = { farthest = max(farthest, distance(p.who("homem").pos, corner)) }
        XCTAssertTrue(p.run(45) { p.play.line?.text.contains("se soltou") == true }, p.where)
        p.each = nil
        XCTAssertGreaterThan(farthest, 1.6, "they pull him towards the door")
        XCTAssertEqual(p.play.step.id, "alcancar")
        XCTAssertTrue(p.run(8) { distance(p.who("homem").pos, corner) < 0.7 }, p.where)
        try reachHim(p)
        XCTAssertTrue(p.reach("ordem"), p.where)
    }

    /// The older teaching of Mark 1:21-22 happens in the same hall, and leads to the mission.
    func testTheTeachingOfTheJourneyIsInTheSynagogue() throws {
        let world = try GameVillageTests.game(region: false).world, hall = try XCTUnwrap(world.physics.halls.first), court = try XCTUnwrap(Street.complete.teaching)
        let place = court.inside(hall)
        XCTAssertTrue(place.isWhole)
        XCTAssertTrue(world.physics.isInside(place.at))
        XCTAssertEqual(place.onward, court.onward)
        // The line on the map does not run through a house.
        let way = place.street.map { Vec2($0[0], $0[1]) }
        for (a, b) in zip(way, way.dropFirst()) {
            for home in world.homes {
                let h = home.plan
                XCTAssertFalse(pathIntersects(Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: 0), Footprint(x: h.x, z: h.z, hx: h.w / 2, hz: h.d / 2, rot: h.rot)), "\(a) to \(b) through house \(home.id)")
            }
        }
        XCTAssertLessThan(distance(way.last!, place.at), 0.01)
    }

    private func teach(_ p: MissionPlayer, _ label: String, _ place: String, _ n: Int) throws {
        XCTAssertTrue(p.go(to: p.place(place), within: 1.2), p.where)
        p.press(label)
        XCTAssertTrue(p.run(12) { (p.play.fact("ouviram") ?? "").split(separator: " ").count == n }, p.where)
        p.run(0.5)
    }

    private func reachHim(_ p: MissionPlayer) throws {
        for _ in 0..<14 where p.play.step.id == "alcancar" && p.play.phase == .play {
            if p.offers("Pedir passagem") { p.press("Pedir passagem") }
            p.go(to: p.who("homem").pos, within: 1.7, seconds: 4) { p.play.phase == .after || p.offers("Pedir passagem") }
        }
    }

    private func fromTheCry(_ p: MissionPlayer) throws {
        let g = p.g, man = p.who("homem")
        XCTAssertTrue(p.run(3) { man.isUp }, p.where)
        XCTAssertTrue(p.reach("alcancar"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:24" })
        try reachHim(p)
        XCTAssertTrue(p.reach("ordem"), p.where)

        // One word, and he falls down and is quiet.
        XCTAssertTrue(p.go(to: man.pos, within: 2.3), p.where)
        p.press("Ordenar que saia")
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.ref == "Marcos 1:25" } }, p.where)
        XCTAssertGreaterThan(man.tremble, 0.9)
        XCTAssertGreaterThan(man.marks.gloom, 0.05)
        XCTAssertTrue(p.reach("levantar"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:26" })
        XCTAssertEqual(man.posture, .lying)
        XCTAssertEqual(man.tremble, 0, accuracy: 0.02)
        XCTAssertLessThan(man.marks.gloom, 0.1, "the shade has left him")

        XCTAssertTrue(p.go(to: man.pos, within: 1.3), p.where)
        p.press("Tomar pela mão")
        XCTAssertTrue(p.run(12) { man.isUp }, p.where)
        XCTAssertTrue(p.reach("pai"), p.where)

        // To his father, who has kept him a place.
        XCTAssertTrue(p.go(to: p.place("banco-do-pai"), within: 1.2), p.where)
        XCTAssertTrue(p.reach("pergunta"), p.where)
        XCTAssertTrue(p.run(12) { distance(man.pos, p.who("pai").pos) < 0.5 }, "\(man.pos) \(p.who("pai").pos)")
        XCTAssertTrue(p.reach("fama"), p.where)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:27" })
        XCTAssertTrue(p.go(to: p.place("largo"), within: 2), p.where)
        XCTAssertTrue(p.finish(), p.where)
        p.check()

        // He receives people at the door from now on.
        g.episodes?.closeEnd()
        p.run(75)
        XCTAssertEqual((g.stage?.people ?? []).filter { $0.name.hasPrefix("mc-") }.map(\.name).sorted(), ["mc-sinagoga/homem", "mc-sinagoga/pai"])
        XCTAssertTrue(g.episodes!.isLived("mc-sinagoga"))
        XCTAssertEqual(man.tremble, 0)
    }

    private func play(_ p: MissionPlayer) throws {
        XCTAssertEqual(p.play.step.id, "rua")
        XCTAssertTrue(p.go(to: p.place("largo"), within: 3), p.where)
        XCTAssertTrue(p.reach("entrar"), p.where)
        XCTAssertTrue(p.go(to: p.place("diante-da-mesa"), within: 1), p.where)
        XCTAssertTrue(p.reach("ensinar"), p.where)
        XCTAssertGreaterThanOrEqual(p.play.group("povo")?.members.filter { p.g.world.physics.isInside($0.pos) }.count ?? 0, 8)
        try teach(p, "Ensinar os da frente", "diante-da-mesa", 1)
        try teach(p, "Ensinar perto do ancião", "coluna-do-anciao", 2)
        try teach(p, "Ensinar os que estão de pé", "perto-da-porta", 3)
        XCTAssertTrue(p.reach("grito"), p.where)
        try fromTheCry(p)
        print("RASTRO", "seconds", p.g.time, "lines", p.heard.count)
    }
}
