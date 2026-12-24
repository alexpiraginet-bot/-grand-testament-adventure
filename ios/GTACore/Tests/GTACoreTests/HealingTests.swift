// The sick and the tormented of the streets, played with the stick and the button: each of them can be healed, stays healed, and
// nobody of them stands in a wall, in somebody's way or in the way of a mission.
import Foundation
import XCTest
@testable import GTACore

final class HealingTests: XCTestCase {
    private static let street = Vec2(-9, 184.5)

    /// Every trouble, through the button of the player and nothing else.
    func testEachOfThemIsHealedByTheButton() throws {
        for kind in Ailment.allCases {
            let p = try WayPlayer(at: Self.street)
            let e = try XCTUnwrap(p.road.bring(kind), "\(kind) has no place")
            XCTAssertFalse(e.who.marks.isNone, "\(kind) shows nothing")
            // The staff is at the side of who leans on it, and not in the robe of Jesus.
            var staff = 9.0
            p.each = { if e.progress > 0.1, e.who.hasStaff { let h = e.who.actor.part(27, up: 0, ahead: 0); staff = min(staff, distance(Vec2(h.x, h.z), p.g.hero.pos)) } }
            p.heal(e)
            if staff < 9 { print("RASTRO staff", kind, staff) }
            XCTAssertGreaterThan(staff, 0.34, "\(kind)")
            p.isDown = false
            XCTAssertTrue(p.run(45) { e.phase == .over }, "\(kind) \(p.where)")
            XCTAssertTrue(e.who.marks.dirt < 0.02 && e.who.marks.gloom < 0.02 && e.who.marks.sores < 0.02 && e.who.marks.torn < 0.02, "\(kind) \(e.who.marks)")
            XCTAssertEqual(e.who.posture, .standing, "\(kind)")
            XCTAssertEqual(e.who.tremble, 0, "\(kind)")
            XCTAssertFalse(e.who.hasStaff)
            XCTAssertEqual(p.road.memory.healed.map(\.n), [e.n])
            XCTAssertTrue(p.heard.contains { $0.text == e.story.kind.change(isWoman: e.story.isWoman) && $0.ref == nil }, "\(kind)")
            XCTAssertTrue(p.heard.contains { $0.ref?.contains("Mateus") == true || $0.ref?.contains("Marcos") == true }, "\(kind) without its verse")
            XCTAssertTrue(p.heard.contains { $0.text == e.story.thanks.text }, "\(kind) says nothing")
            p.check()
            print("RASTRO", kind, e.name, "at", e.spot.at, "seconds", p.clock, "lines", p.heard.count)
        }
    }

    /// He listens before he acts: a name takes the place of what one sees, and the words are those of the story.
    func testHeListensFirst() throws {
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.blind))
        XCTAssertTrue(p.go(to: e.who.pos, within: 1.6, seconds: 60), p.where)
        XCTAssertTrue(p.run(20) { p.heard.contains { $0.text == e.story.call.text } }, "he calls")
        XCTAssertEqual(p.heard.last { $0.text == e.story.call.text }?.speaker, e.title)
        XCTAssertNotEqual(e.title, e.name)
        p.press("Ouvir · \(e.title)")
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.text == e.story.says[0].text && $0.speaker == e.name } }, p.where)
        XCTAssertEqual(e.title, e.name)
        XCTAssertTrue(p.road.memory[waiting: e.n]?.isHeard == true)
        p.press("Ouvir · \(e.name)")
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.text == e.story.says[1].text } }, p.where)
        XCTAssertTrue(p.heard.allSatisfy { $0.ref == nil })
    }

    /// A tap is not enough. The game asks for patience, and the same touch goes on when the finger stays.
    func testAHurriedTouchAsksForPatience() throws {
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.withered))
        XCTAssertTrue(p.go(to: e.who.pos, within: 1.5, seconds: 60), p.where)
        p.press("Tomar a mão ferida")
        XCTAssertTrue(p.run(14) { !p.g.care.isActive }, p.where)
        XCTAssertEqual(e.phase, .waiting, "one tap healed him")
        XCTAssertTrue(p.notices.contains { $0.hasPrefix("Com calma") }, "\(p.notices)")
        XCTAssertTrue(p.road.memory.healed.isEmpty)
        p.press("Tomar a mão ferida", holds: true)
        XCTAssertTrue(p.run(20) { e.phase == .changed }, p.where)
    }

    /// With VoiceOver one can only tap: tap after tap holds the hand as well.
    func testTapsHoldTheHandToo() throws {
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.deaf))
        XCTAssertTrue(p.go(to: e.who.pos, within: 1.5, seconds: 60), p.where)
        p.press("Tocar o ouvido")
        for _ in 0..<30 where e.phase != .changed { p.run(0.9); if p.g.target?.label == "Mantenha a mão" { p.run(1.0 / 30, action: true) } }
        XCTAssertEqual(e.phase, .changed, p.where)
    }

    /// The torment does not give way to somebody who turns away while it rears up, and he who runs at him only frightens him.
    func testTheTormentResists() throws {
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.tormented, within: 45))
        // From afar: he goes up and down, shaking, and his feet never leave his place.
        var gone = 0.0, last = e.who.pos, far = 0.0
        p.run(20) { gone += distance(e.who.pos, last); last = e.who.pos; far = max(far, distance(last, e.spot.at)); return false }
        XCTAssertGreaterThan(gone, 4)
        XCTAssertLessThan(far, 3.4)
        XCTAssertGreaterThan(e.who.tremble, 0.15)
        XCTAssertFalse(p.g.stage!.picture.glooms.isEmpty && e.who.isVisible)

        XCTAssertTrue(p.go(to: e.who.pos, within: 2.4, seconds: 60), p.where)
        p.run(1.5)
        p.press("Ordenar com autoridade", holds: true)
        XCTAssertTrue(p.run(12) { e.progress > 0.24 }, p.where)
        // In the middle of the first surge the finger leaves the button.
        p.isDown = false
        let had = e.progress
        p.run(1.2)
        XCTAssertLessThan(e.progress, had)
        XCTAssertTrue(p.notices.contains { $0.hasPrefix("Ainda não") }, "\(p.notices)")
        XCTAssertEqual(e.phase, .caring)
        XCTAssertEqual(p.g.target?.label, "Permaneça firme")
        p.isDown = true
        p.run(1.0 / 30, action: true)
        XCTAssertTrue(p.run(16) { e.phase == .changed }, p.where)
        p.isDown = false
        XCTAssertTrue(p.run(40) { e.phase == .over }, p.where)
        XCTAssertTrue(p.g.stage!.picture.glooms.isEmpty)
        XCTAssertEqual(e.who.tremble, 0)
        p.check()
    }

    /// He closes the game while one waits and one is healed, and finds both.
    /// The picture stays with both of them until the change is over: head and knees of him who is freed are in it, not hidden behind
    /// the back of Jesus. As soon as the player goes on it is the usual one.
    func testThePictureStaysForTheChange() throws {
        for (kind, aspect) in [(Ailment.tormented, 0.46), (.tormented, 2.17), (.bent, 2.17), (.lame, 0.46)] {
            let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(kind, within: 60))
            p.heal(e)
            p.isDown = false
            p.run(1.2)
            var seconds = 0.0, lost = 0.0
            while e.phase == .changed, !e.beheld.isEmpty {
                p.run(1.0 / 30)
                seconds += 1.0 / 30
                let pose = p.g.camera(portrait: aspect < 1, aspect: aspect), head = CareCameraTests.shown(e.who.point(.head), pose, aspect), knee = CareCameraTests.shown(Point3(e.who.pos, y: e.who.y + 0.5), pose, aspect)
                if head.map({ abs($0.x) < 0.98 && abs($0.z) < 0.98 }) != true || knee.map({ abs($0.x) < 1 && abs($0.z) < 1 }) != true || p.g.careCamera.share < 0.9 { lost += 1.0 / 30 }
            }
            print("RASTRO", kind, aspect, "shown", seconds, "lost", lost)
            XCTAssertGreaterThan(seconds, 6, "\(kind)")
            XCTAssertLessThan(lost, seconds * 0.15, "\(kind) \(aspect)")

            let q = try WayPlayer(at: Self.street), o = try XCTUnwrap(q.road.bring(kind, within: 60))
            q.heal(o)
            q.isDown = false
            q.run(1.2)
            XCTAssertFalse(o.beheld.isEmpty)
            q.run(1.6, stick: Vec2(0, 1))
            XCTAssertTrue(o.beheld.isEmpty)
            XCTAssertEqual(q.g.careCamera.share, 0)
        }
    }

    /// Whoever speaks to him is in the picture, and so is the bed in a court, where the walls press the usual picture to his neck.
    func testHeSeesWhoSpeaksAndWhoLiesThere() throws {
        func isSeen(_ p: WayPlayer, _ who: StagedPerson) -> Bool {
            CareCameraTests.shown(who.point(.head), p.g.camera(portrait: true), 0.46).map { abs($0.x) < 0.98 && abs($0.z) < 0.95 } ?? false
        }
        let p = try WayPlayer(at: Self.street), e = try XCTUnwrap(p.road.bring(.withered))
        XCTAssertTrue(p.go(to: e.who.pos, within: 1.5), p.where)
        p.run(9) { p.road.isQuiet }
        let label = try XCTUnwrap(e.offers().first { $0.label.hasPrefix("Ouvir") }).label
        XCTAssertTrue(p.press(label), p.where)
        XCTAssertTrue(p.run(2) { p.g.careCamera.share == 1 }, p.where)
        XCTAssertTrue(isSeen(p, e.who))
        XCTAssertTrue(p.run(20) { p.g.careCamera.share == 0 }, "the usual picture does not come back")

        let f = try WayPlayer(at: Self.street), ill = try XCTUnwrap(f.road.bring(.fever, within: 60))
        XCTAssertTrue(f.go(to: ill.who.pos, within: 1.6), f.where)
        XCTAssertTrue(f.run(4) { f.g.careCamera.share == 1 }, f.where)
        XCTAssertTrue(isSeen(f, ill.who))
        // Never out of the room behind, through the curtain of the passage.
        let house = try XCTUnwrap(f.g.world.physics.home(at: f.g.hero.pos)), eye = f.g.camera(portrait: true).eye
        XCTAssertGreaterThan(localPoint(house.plan, eye.x, eye.z).z, house.partition + 0.3)
        // From there on to the healing without a swing back and forth.
        f.press(ill.next!.label, holds: true)
        var least = 1.0
        f.run(6) { least = min(least, f.g.careCamera.share); return false }
        XCTAssertGreaterThan(least, 0.9)
        f.isDown = false
    }

    func testWhoWasHealedStaysHealed() throws {
        let memory = PhoneMemory()
        var healed = 0, waits = 0, at = Vec2(0, 0)
        do {
            let p = try WayPlayer(memory: memory, at: Self.street), a = try XCTUnwrap(p.road.bring(.bent)), b = try XCTUnwrap(p.road.bring(.blind))
            p.heal(a)
            p.isDown = false
            XCTAssertTrue(p.run(45) { a.phase == .over }, p.where)
            XCTAssertTrue(p.go(to: b.who.pos, within: 1.6, seconds: 60), p.where)
            p.press("Ouvir · \(b.title)")
            p.run(3)
            (healed, waits, at) = (a.n, b.n, b.spot.at)
        }
        let p = try WayPlayer(memory: memory, at: Self.street)
        p.run(1)
        XCTAssertEqual(p.road.memory.healed.map(\.n), [healed])
        XCTAssertTrue(p.road.memory[waiting: waits]?.isHeard == true)
        let again = try XCTUnwrap(p.road.open.first { $0.n == waits }, "he who waited has gone")
        XCTAssertLessThan(distance(again.spot.at, at), 0.01)
        XCTAssertEqual(again.title, again.name)
        XCTAssertFalse(p.road.open.contains { $0.n == healed })
        // The healed one lives there, upright, and speaks with him.
        let name = LifeStory.number(healed).name
        let one = try XCTUnwrap(p.g.stage?["ruas/\(healed)"], "nobody lives there")
        XCTAssertTrue(one.marks.isNone)
        XCTAssertEqual(one.upright, .standing)
        XCTAssertTrue(p.go(to: one.pos, within: 1.8, seconds: 90), p.where)
        XCTAssertTrue(p.run(12) { p.heard.contains { $0.speaker == name } }, "he does not greet him")
        p.press("Conversar · \(name)")
        XCTAssertTrue(p.run(12) { p.heard.contains { LifeStory.number(healed).story.later.contains($0.text) } }, p.where)
        p.check()
    }

    /// Bread from somebody who was healed goes into his bag, once.
    func testBreadFromTheHealed() throws {
        let p = try WayPlayer(at: Self.street)
        // Of those with an even number, who bake.
        var baker: Encounter?
        for k in [Ailment.bent, .blind, .deaf, .skin, .lame, .withered] where baker == nil { if let e = p.road.bring(k), e.n % 2 == 0 { baker = e } }
        let e = try XCTUnwrap(baker)
        p.heal(e)
        p.isDown = false
        XCTAssertTrue(p.run(45) { e.phase == .over }, p.where)
        let who = e.who, had = p.g.life.bag.bread
        p.run(4)
        p.go(to: who.pos, within: 1.6, seconds: 40)
        p.press("Conversar · \(e.name)")
        p.run(9)
        p.go(to: who.pos, within: 1.6, seconds: 40)
        p.press("Receber o pão · \(e.name)")
        p.run(4)
        XCTAssertEqual(p.g.life.bag.bread, had + 1)
        p.run(9)
        p.go(to: who.pos, within: 1.6, seconds: 40)
        XCTAssertFalse(p.offers("Receber o pão · \(e.name)"))
    }

    /// He greets people in the street, one of them tells him of somebody who suffers, and only then the map knows.
    func testOnlyWhatHeHeardIsOnTheMap() throws {
        let p = try WayPlayer(at: Self.street)
        let e = try XCTUnwrap(p.road.bring(.lame, within: 60))
        p.run(1)
        XCTAssertTrue(p.g.episodes!.streetPins.isEmpty)
        var asked = 0
        for r in p.g.people!.crowd.near where asked < 12 && p.g.episodes!.streetPins.isEmpty { asked += 1; if let t = p.road.hearsay(r) { print("RASTRO", t) } }
        let pin = try XCTUnwrap(p.g.episodes!.streetPins.first, "nobody of \(asked) knows him")
        XCTAssertLessThan(distance(pin.at, e.spot.at), 0.1)
        XCTAssertTrue(p.road.memory[waiting: e.n]?.isKnown == true)
    }

    /// A long walk through the streets: always one within a few minutes, never two of the same beside each other, nobody in a wall, on
    /// the middle of a way, before a door or where a mission has its places.
    func testALongWalkMeetsThemRarelyAndNeverInTheWay() throws {
        let book = try MissionPlayer.book(), p = try WayPlayer(at: Self.street, missions: book)
        var seen: [Int: Double] = [:], met: [(Double, Ailment, Vec2)] = [], alone = 0.0, longest = 0.0, most = 0
        p.each = {
            for e in p.road.open where seen[e.n] == nil {
                seen[e.n] = p.clock
                met.append((p.clock, e.story.kind, e.spot.at))
                self.judge(e.spot, e.story.kind, p.g, book)
                for o in p.road.open where o !== e {
                    XCTAssertGreaterThan(distance(o.spot.at, e.spot.at), 40)
                    XCTAssertNotEqual(o.story.kind, e.story.kind)
                }
            }
            let near = p.road.open.filter { distance($0.spot.at, p.g.hero.pos) < 130 }.count
            most = max(most, near)
            alone = near == 0 ? alone + 1.0 / 30 : 0
            longest = max(longest, alone)
        }
        // Around the whole village at a walk.
        let start = Self.street
        for q in [Vec2(-9, 240), Vec2(-60, 200), Vec2(-100, 120), Vec2(-40, 60), Vec2(20, 40), Vec2(80, 90), Vec2(60, 170), Vec2(10, 230), start] {
            p.go(to: p.g.stage!.ground.standing(near: q), within: 3, seconds: 100, runs: true)
        }
        for m in met { print("RASTRO met", Int(m.0), m.1, (m.2.x * 10).rounded() / 10, (m.2.z * 10).rounded() / 10) }
        print("RASTRO walk", Int(p.clock), "seconds, met", met.count, "most at once", most, "longest without", Int(longest))
        XCTAssertGreaterThanOrEqual(met.count, 3)
        XCTAssertLessThanOrEqual(most, 3)
        XCTAssertLessThan(longest, 150)
        p.check()
    }
    private func judge(_ s: MercySpot, _ kind: Ailment, _ g: GameSimulation, _ book: [Episode]) {
        let physics = g.world.physics
        XCTAssertFalse(physics.blocked(s.at.x, s.at.z, radius: 0.26), "\(kind) in a wall at \(s.at)")
        for e in book {
            XCTAssertGreaterThan(distance(e.script.inicio.at, s.at), 4, "\(kind) at the beginning of \(e.id)")
            for name in e.script.lugares.keys { if let q = e.at(name) { XCTAssertGreaterThan(distance(q, s.at), 2.4, "\(kind) at \(name) of \(e.id)") } }
        }
        for goal in g.world.goals { XCTAssertGreaterThan(distance(goal.at, s.at), 6) }
        if s.house != nil { return }
        for h in physics.homesNear(s.at) { XCTAssertGreaterThan(distance(h.doorstep, s.at), 1.8, "\(kind) before a door") }
        // Somebody can walk by in the middle of the way.
        XCTAssertGreaterThan(distance(s.lane, s.at), 1.1)
        XCTAssertTrue(g.canStand(s.lane))
        XCTAssertTrue(physics.clearLine(s.lane, s.at))
    }

    /// In a mission nobody new comes, and the button belongs to the mission.
    func testAMissionIsNotDisturbed() throws {
        let book = try MissionPlayer.book(), p = try WayPlayer(at: Self.street, missions: book), e = try XCTUnwrap(p.road.bring(.bent))
        XCTAssertTrue(p.go(to: e.who.pos, within: 1.5, seconds: 60), p.where)
        XCTAssertTrue(p.offers("Impor as mãos"))
        let id = try XCTUnwrap(book.first?.id)
        XCTAssertTrue(p.g.playEpisode(id, moves: false))
        p.run(2)
        XCTAssertFalse(p.offers("Impor as mãos"))
        XCTAssertTrue(p.g.episodes!.streetPins.isEmpty)
        let before = p.road.memory.waiting.count
        p.run(40)
        XCTAssertLessThanOrEqual(p.road.memory.waiting.count, before)
        p.g.leaveEpisode()
        p.run(1)
        XCTAssertTrue(p.offers("Impor as mãos") || p.go(to: e.who.pos, within: 1.5) && p.offers("Impor as mãos"), p.where)
    }

    /// Mark 1:32-34: after enough healings the town is at the door of Simon at sunset, and he heals them all.
    func testTheTownAtTheDoorAtSunset() throws {
        let p = try WayPlayer(at: Self.street)
        p.run(0.2)
        for n in 0..<SunsetCrowd.rumour { p.road.memory.heal(200 + n, at: Vec2(300 + Double(n) * 10, 300)) }
        p.run(2)
        XCTAssertNil(p.g.stage?["ruas/porta/0"], "it is still morning")
        p.g.life.show(.sunset)
        p.run(3)
        let sick = (p.g.stage?.people ?? []).filter { !$0.marks.isNone && distance($0.pos, Vec2(-11.9, 242.6)) < 9 }
        XCTAssertEqual(sick.count, 3)
        for who in p.g.stage!.people where who.name.hasPrefix("ruas/") { XCTAssertTrue(p.g.stage!.ground.isFree(who.pos), who.name) }
        XCTAssertGreaterThanOrEqual((p.g.stage?.people ?? []).filter { $0.name.hasPrefix("ruas/porta/") }.count, 6)
        XCTAssertEqual(p.g.episodes?.streetPins.last?.label, "À porta da casa de Simão")
        XCTAssertTrue(p.go(to: Vec2(-10.5, 240), within: 4, seconds: 120), p.where)
        XCTAssertTrue(p.run(20) { p.heard.contains { $0.ref == "Marcos 1:32" } }, p.where)
        for who in sick {
            let n = try XCTUnwrap(Int(who.name.dropFirst(5))), e = try XCTUnwrap(p.road.evenings.first { $0.n == n })
            p.heal(e)
            p.isDown = false
            p.run(6)
        }
        XCTAssertTrue(p.run(90) { p.heard.contains { $0.ref == "Marcos 1:34" } }, p.where)
        XCTAssertEqual(p.road.memory.evening, p.road.memory.count)
        // They go home, and the door is free again.
        p.run(60)
        XCTAssertLessThanOrEqual((p.g.stage?.people ?? []).filter { $0.name.hasPrefix("ruas/porta/") && distance($0.pos, Vec2(-11.9, 242.6)) < 8 }.count, 1)
        p.check()
    }

    /// Whoever opens the game before the door at that hour finds them there.
    func testTheTownIsThereWhenTheGameOpens() throws {
        let p = try WayPlayer(at: Vec2(-9, 236))
        XCTAssertNil(p.g.rehearseHealing("porta"))
        p.g.life.show(.sunset)
        p.run(0.1)
        XCTAssertEqual(p.road.evenings.count, 3)
        XCTAssertEqual(Set(p.road.evenings.map(\.story.kind)).count, 3)
        for e in p.road.evenings { XCTAssertGreaterThan(distance(e.who.pos, p.g.hero.pos), 0.8) }
        p.check()
    }

    /// The lives are written for the game: each has a name, two things to say and more for later, none too long for the screen, and
    /// the verses they rest on are letter by letter in the source.
    func testStoriesAndVerses() throws {
        let words = try JSONDecoder().decode(Passage.self, from: Repo.data("ios/Dados/missoes/textos/ruas.json"))
        var names = Set<String>()
        for kind in Ailment.allCases {
            let v = kind.verse
            XCTAssertNoThrow(try words.line(v.key, part: v.part), "\(kind)")
            let list = try XCTUnwrap(LifeStory.all[kind])
            XCTAssertGreaterThanOrEqual(list.count, 4)
            for s in list {
                XCTAssertEqual(s.kind, kind)
                XCTAssertTrue(names.insert(s.name).inserted, s.name)
                XCTAssertEqual(s.says.count, 2)
                XCTAssertGreaterThanOrEqual(s.later.count, 2)
                for t in [s.call.text, s.thanks.text] + s.says.map(\.text) + s.later { XCTAssertTrue((8...160).contains(t.count), t) }
                if ([s.call, s.thanks] + s.says).contains(where: \.isKin) { XCTAssertNotNil(s.kin, s.name) }
            }
        }
        for (key, part) in [("Mark.1.32", nil), ("Mark.1.33", nil), ("Mark.1.34", "Ele curou muitos que se achavam mal de diversas enfermidades, e expulsou muitos demônios.")] as [(String, String?)] {
            XCTAssertNoThrow(try words.line(key, part: part))
        }
        // Two of the same never follow each other, however long one plays.
        for n in 1..<400 { XCTAssertNotEqual(LifeStory.number(n).story.kind, LifeStory.number(n - 1).story.kind) }
    }
}
