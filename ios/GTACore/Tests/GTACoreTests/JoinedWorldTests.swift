// The missions, the healings of the streets, his house and the passing day in one world, played together: a mission keeps its hour and
// waits for whoever sleeps, those who were healed keep the hours of the village, and nobody stands in somebody else.
import Foundation
import XCTest
@testable import GTACore

final class JoinedWorldTests: XCTestCase {
    /// The phone of somebody who has lived all of these.
    private func lived(_ ids: [String]) -> PhoneMemory {
        let memory = PhoneMemory(), record = EpisodeRecord(memory, save: "teste")
        for id in ids { record.live(id) }
        return memory
    }
    private func put(_ g: GameSimulation, at p: Vec2, _ heading: Double = 0) { g.put(at: g.stage!.ground.standing(near: p), heading: heading) }

    /// Down on his bed, through the night and up again, with the button.
    private func sleep(_ g: GameSimulation, _ run: (Double, Bool, () -> Bool) -> Void) throws {
        let bed = try XCTUnwrap(g.bed), plan = try XCTUnwrap(g.world.home).plan
        let p = buildingPoint(plan, 1.7, -1.1), day = g.home.clock.day
        g.put(at: p, heading: heading(from: p, to: buildingPoint(plan, HomeHouse.Bed.feet.x, HomeHouse.Bed.z)))
        run(0.2, false) { false }
        // By day he can only sit there, and the hours go by until it is evening.
        for label in g.isBedtime ? ["Deitar-se"] : ["Sentar-se e descansar", "Deitar-se"] {
            run(120, false) { bed.isSitting ? g.isBedtime : !bed.isActive }
            for _ in 0..<16 where g.target?.label != label { g.switchTarget(); run(1.0 / 30, false) { false } }
            XCTAssertEqual(g.target?.label, label, "at \(g.home.clock.hour)")
            run(1.0 / 30, true) { false }
        }
        run(60, false) { !bed.isActive }
        XCTAssertFalse(bed.isActive)
        XCTAssertEqual(g.home.clock.day, day + 1)
        XCTAssertEqual(g.life.period, .morning)
    }

    // MARK: The list

    private func verse(_ reference: String) throws -> (Int, Int) {
        let all = reference.split { !$0.isNumber }.compactMap { Int($0) }
        return (try XCTUnwrap(all.first, reference), try XCTUnwrap(all.dropFirst().first, reference))
    }
    /// The Gospel of Mark from its first chapter on, and what the end page offers is the next line of the same list.
    func testTheListFollowsThePassage() throws {
        let p = try MissionPlayer("mc-sinagoga"), temple = try JSONDecoder().decode(TempleData.self, from: Repo.data("src/data/templo.json")), cards = p.g.missionCards(temple: temple)
        XCTAssertEqual(cards.count, try MissionPlayer.book().count + 2)
        let places = try cards.map { try verse($0.reference) }
        for (a, b) in zip(places, places.dropFirst()) { XCTAssertTrue(a < b, "\(a) before \(b)") }
        // The Temple is told after Matthew 21, in his last days, and stands at the end.
        XCTAssertTrue(cards.dropLast().allSatisfy { $0.reference.hasPrefix("Marcos") }, "\(cards.map(\.reference))")
        XCTAssertEqual(cards.last?.kind, .temple)
    }

    // MARK: The hour

    /// Two of the five are healed when he goes to sleep. The others are still at the door, and it is evening again when he is back.
    func testSleepLosesNothingOfAMission() throws {
        let p = try MissionPlayer("mc-sogra", step: 9), g = p.g
        XCTAssertEqual(p.play.step.id, "doentes")
        XCTAssertEqual(g.life.period, .sunset)
        for _ in 1...2 { try HouseOfSimonTests.heal(p) }
        let before = p.play.state
        XCTAssertEqual(before.done.count, 2)
        try sleep(g) { p.run($0, action: $1, until: $2) }
        XCTAssertEqual(g.episodes?.play?.state.step, before.step)
        XCTAssertEqual(g.episodes?.play?.state.done, before.done)
        XCTAssertEqual(g.life.period, .morning, "in his house it is the next day")
        // The day goes on while he is somewhere else.
        let hour = g.home.clock.hour
        put(g, at: Vec2(-9, 184.5))
        p.run(20)
        XCTAssertGreaterThan(g.home.clock.hour, hour)
        // On the way back to them the evening comes.
        var notices: Set<String> = []
        p.each = { notices.insert(g.notice) }
        put(g, at: Vec2(-6, 262))
        XCTAssertTrue(p.go(to: p.place("porta"), within: 2.6), p.where)
        XCTAssertTrue(p.run(8) { g.life.period == .sunset && !g.home.clock.isRunning }, "\(g.home.clock.hour)")
        XCTAssertTrue(notices.contains { $0.hasPrefix("As horas passam") }, "\(notices)")
        for who in before.done { XCTAssertTrue(p.who(who).isUp, who) }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(p.play.group("cidade")).members.count, 12)
        let held = g.home.clock.hour
        p.run(30)
        XCTAssertEqual(g.home.clock.hour, held, accuracy: 1e-9, "the sun waits for the scene")
        for _ in 3...5 { try HouseOfSimonTests.heal(p) }
        XCTAssertTrue(p.reach("noite"), p.where)
        XCTAssertTrue(p.go(to: p.place("patio"), within: 1), p.where)
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertEqual(g.ending(temple: nil)?.next?.id, "mc-deserto")
        p.check()
    }

    /// What he had to carry is where he took it up, however things lay about in the night.
    func testAThingOfAMissionIsThereAfterANight() throws {
        for e in try MissionPlayer.book() {
            guard let i = e.script.passos.firstIndex(where: { $0.tipo == .levar && $0.coisa != nil }), Self.isInTheVillage(e) else { continue }
            let p = try MissionPlayer(e.id, step: i + 1), g = p.g
            p.run(0.5)
            guard let at = p.play.step.de.flatMap(e.at) else { continue }
            let goal = try XCTUnwrap(p.play.goal, e.id)
            XCTAssertLessThan(distance(goal, at), 1.2, e.id)
            try sleep(g) { p.run($0, action: $1, until: $2) }
            XCTAssertEqual(p.play.state.step, i, e.id)
            XCTAssertLessThan(distance(try XCTUnwrap(p.play.goal), at), 1.2, "\(e.id): the thing is gone")
        }
    }
    private static func isInTheVillage(_ e: Episode) -> Bool { e.script.lugares.values.allSatisfy { abs($0[0]) < 130 && $0[1] > 60 && $0[1] < 420 } }

    /// From the list by night: the light, the streets and the day are those of the morning at once.
    func testAMissionOfTheMorningIsOpenedAtNight() throws {
        let p = try MissionPlayer("mc-sinagoga"), g = p.g, crowd = try XCTUnwrap(g.people).crowd
        g.leaveEpisode()
        g.home.set(23)
        g.people?.isSettled = false
        p.run(1)
        func out() -> Double { Double(crowd.people.prefix(crowd.villagers).filter { !crowd.isHome($0.id) }.count) / Double(crowd.villagers) }
        XCTAssertLessThan(out(), 0.25)
        let day = g.home.clock.day
        g.home.oil = 0.2
        XCTAssertTrue(g.playEpisode("mc-telhado"))
        p.run(1.0 / 30)
        XCTAssertEqual(g.life.period, .morning)
        XCTAssertEqual(g.home.clock.day, day + 1)
        XCTAssertEqual(g.home.oil, 1, "a new morning")
        XCTAssertGreaterThan(out(), 0.95)
        XCTAssertGreaterThan(g.light.power, 3)
        // And one of the evening finds the evening of the same day.
        XCTAssertTrue(g.rehearse("mc-sogra", step: 6))
        p.run(1.0 / 30)
        XCTAssertEqual(g.life.period, .sunset)
        XCTAssertEqual(g.home.clock.day, day + 1)
    }

    // MARK: Those who were healed

    /// In the evening the people of a finished mission go home on their feet, and in the morning they are at their places again.
    func testThoseWhoStayedGoHomeAtNight() throws {
        let p = try WayPlayer(memory: lived(["mc-sogra"]), at: Vec2(-9.6, 238), heading: -0.6, missions: MissionPlayer.book()), g = p.g
        let names = ["sogra", "enfermo", "atormentado", "irmao"].map { "mc-sogra/" + $0 }
        func here() -> [StagedPerson] { names.compactMap { g.stage?[$0] } }
        p.run(2)
        XCTAssertEqual(here().count, 4)
        let places = Dictionary(uniqueKeysWithValues: here().map { ($0.name, $0.pos) })
        g.home.set(20.4)
        g.life.follow(.night)
        var last: [String: Vec2] = [:], walked = Set<String>()
        p.each = {
            for q in here() {
                if let old = last[q.name] { XCTAssertLessThan(distance(old, q.pos), 0.12, "\(q.name) jumps"); if distance(q.pos, places[q.name]!) > 1 { walked.insert(q.name) } }
                last[q.name] = q.pos
            }
        }
        XCTAssertTrue(p.run(90) { here().isEmpty }, "\(here().map { ($0.name, $0.pos) }) \(p.where)")
        XCTAssertFalse(walked.isEmpty, "nobody was seen to walk home")
        p.each = nil
        // Not before his eyes, but when he comes around the corner they are back.
        g.home.set(8)
        g.life.follow(.morning)
        put(g, at: Vec2(-9, 184.5))
        p.run(3)
        XCTAssertEqual(here().count, 4)
        for q in here() { XCTAssertLessThan(distance(q.pos, places[q.name]!), 0.3, q.name) }
        XCTAssertEqual(g.stage?["mc-sogra/irmao"]?.watches, .person(try XCTUnwrap(g.stage?["mc-sogra/atormentado"])))
    }

    /// Whoever was healed in the street does the same, and is told by the same clock.
    func testTheHealedOfTheStreetGoHomeAtNight() throws {
        let p = try WayPlayer(at: Vec2(-9, 184.5)), g = p.g, e = try XCTUnwrap(p.road.bring(.blind))
        p.heal(e)
        p.isDown = false
        XCTAssertTrue(p.run(45) { e.phase == .over }, p.where)
        p.run(100)
        func here() -> [StagedPerson] { g.stage!.people.filter { $0.name.hasPrefix(Encounter.prefix + String(e.n)) } }
        XCTAssertFalse(here().isEmpty)
        g.home.set(21)
        g.life.follow(.night)
        XCTAssertTrue(p.run(150) { here().isEmpty }, "\(here().map(\.pos)) \(p.where)")
        g.home.set(9)
        g.life.follow(.morning)
        put(g, at: Vec2(-9, 230))
        XCTAssertTrue(p.run(30) { !here().isEmpty }, "he does not come back")
        p.check()
    }

    /// The town hears of a healing, whether it was in a mission or on the way.
    func testTheEveningComesToTheHouseOfSimon() throws {
        let five = ["mc-sinagoga", "mc-sogra", "mc-leproso", "mc-telhado", "mc-mao"]
        let p = try WayPlayer(memory: lived(five), at: Vec2(-9, 184.5), missions: MissionPlayer.book()), g = p.g
        XCTAssertEqual(p.road.healings, 5)
        XCTAssertTrue(p.road.evening.isExpected)
        // Mark 1:29-34 is one house: that of Simon, whose mother-in-law was healed there on the same day.
        let e = try XCTUnwrap(g.episodes?["mc-sogra"]), simon = try XCTUnwrap(g.world.physics.home(at: try XCTUnwrap(e.at("esteira"))))
        XCTAssertLessThan(distance(try XCTUnwrap(p.road.evening.door), simon.doorstep), 0.01)
        g.home.set(17.6)
        g.life.follow(.sunset)
        put(g, at: Vec2(-9, 215))
        XCTAssertTrue(p.run(40) { p.road.evening.isOn }, p.where)
        p.run(1)
        let all = g.stage!.people.filter { !$0.isLeaving }
        XCTAssertGreaterThan(all.filter { $0.name.hasPrefix("mc-sogra/") }.count, 3, "those of the first evening are among them")
        XCTAssertGreaterThan(all.count, 14)
        for (i, a) in all.enumerated() { for b in all[(i + 1)...] { XCTAssertGreaterThan(distance(a.pos, b.pos), 0.55, "\(a.name) \(b.name)") } }
        // A mission at the same door has people of its own.
        XCTAssertTrue(g.rehearse("mc-sogra", step: 6))
        p.run(1)
        XCTAssertFalse(p.road.evening.isOn)
        XCTAssertFalse(g.stage!.people.contains { $0.name.hasPrefix(Encounter.prefix) && !$0.isLeaving })
    }

    // MARK: Places

    /// His own house, that of Simon, the full house and that of Levi are four.
    func testEachStoryHasItsOwnHouse() throws {
        let p = try MissionPlayer("mc-sogra"), g = p.g, physics = g.world.physics
        func house(_ id: String, _ place: String) throws -> Int { try XCTUnwrap(physics.home(at: try XCTUnwrap(g.episodes?[id]?.at(place))), "\(id) \(place)").id }
        let ids = [try XCTUnwrap(g.world.home).id, try house("mc-sogra", "esteira"), try house("mc-telhado", "lugar-dele"), try house("mc-levi", "mesa")]
        XCTAssertEqual(Set(ids).count, 4, "\(ids)")
    }

    /// In the world of the app, with everything lived: whoever stays after a mission stands free, on the ground, beside the others and the
    /// things of the day, and the missions that he has lived do not stand in the way of any that he opens again.
    func testNobodyStandsInSomebodyElse() throws {
        let book = try MissionPlayer.book()
        let p = try WayPlayer(memory: lived(book.map(\.id)), at: Vec2(-9, 184.5), region: true, missions: book), g = p.g, stage = g.stage!, physics = g.world.physics
        var seen: [String: (at: Vec2, isLow: Bool)] = [:], wrong: [String] = []
        for e in book {
            for m in e.script.permanece {
                guard let name = m.nome, let place = m.em, let at = e.at(place), seen["\(e.id)/\(name)"] == nil else { continue }
                put(g, at: Vec2(at.x + 6, at.z + 6))
                p.run(1.5)
                for q in stage.people where !q.isLeaving && seen[q.name] == nil {
                    seen[q.name] = (q.pos, q.posture.isLow)
                    if q.isAloft { continue }
                    if !q.posture.isLow, physics.blocked(q.pos.x, q.pos.z, radius: 0.12) { wrong.append("\(q.name) stands in a wall or a thing at \(q.pos)") }
                    if abs(q.y - g.world.floor(q.pos.x, q.pos.z)) > 0.35, !q.posture.isLow { wrong.append("\(q.name) hangs at \(q.y) over \(g.world.floor(q.pos.x, q.pos.z))") }
                    if let r = g.people?.crowd.near.first(where: { distance($0.pos, q.pos) < 0.42 }) { wrong.append("\(q.name) stands in the neighbour \(r.id) at \(q.pos)") }
                }
            }
        }
        for e in book { for m in e.script.permanece { if let n = m.nome, seen["\(e.id)/\(n)"] == nil { wrong.append("\(e.id)/\(n) is not there") } } }
        let all = seen.sorted { $0.key < $1.key }
        for (i, a) in all.enumerated() { for b in all[(i + 1)...] where distance(a.value.at, b.value.at) < 0.5 { wrong.append("\(a.key) and \(b.key) at \(a.value.at)") } }
        XCTAssertEqual(wrong, [])
        XCTAssertGreaterThan(seen.count, 40)
    }

    /// The app plays in the land without an edge, whose roads, wells and fields are newer than the missions: every place can be walked to.
    func testEveryPlaceOfAMissionHoldsInTheWiderLand() throws {
        let book = try MissionPlayer.book(), p = try WayPlayer(at: Vec2(-9, 184.5), region: true, missions: book), g = p.g, ground = g.stage!.ground
        var wrong: [String] = []
        for e in book {
            if !g.canStand(e.script.inicio.at) { wrong.append("\(e.id): início") }
            for s in e.script.passos where [.ir, .acompanhar, .conduzir, .abrir, .escutar, .levar].contains(s.tipo) {
                guard let name = s.ate, e.height(name) == nil, let at = e.at(name) else { continue }
                let to = ground.standing(near: at)
                if distance(to, at) > 0.9 || !ground.isFree(to) { wrong.append("\(e.id)/\(s.id): \(name) at \(at)") }
            }
            for m in e.script.permanece {
                guard let name = m.em, m.nome != nil, e.height(name) == nil, m.poses?.isLow != true, let at = e.at(name) else { continue }
                if distance(ground.standing(near: at), at) > 0.9 { wrong.append("\(e.id) stays: \(name) at \(at)") }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    /// The boards of a pier are firm ground for the four, too: they keep their places beside him there, and nobody stands in him.
    func testOnThePierTheFourStandApart() throws {
        let p = try MissionPlayer("mc-semeador", step: 5), g = p.g, four = g.calling?.present ?? []
        try XCTSkipIf(four.isEmpty, "the private bodies were not imported")
        p.run(3)
        XCTAssertGreaterThan(g.motion.y, 0.4, "he is not on the pier")
        for _ in 0..<8 {
            p.run(0.5)
            let all = [g.hero.pos] + four.map(\.pos)
            for i in all.indices { for j in all.indices where j > i { XCTAssertGreaterThan(distance(all[i], all[j]), 0.62, "\(i) and \(j)") } }
            for d in four { XCTAssertEqual(d.y, g.motion.y, accuracy: 0.1, "\(d.name) is not on the boards") }
        }
    }
}
