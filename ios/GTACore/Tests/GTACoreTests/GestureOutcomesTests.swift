// What becomes of a gesture that something comes into: a line of the mission, a closed game, a thumb on the stick, a pier, a post in the way.
import Foundation
import XCTest
@testable import GTACore

final class GestureOutcomesTests: XCTestCase {
    private static let square = Vec2(-3.6, 77)

    private func player(_ memory: PhoneMemory = PhoneMemory(), at: Vec2 = square, heading: Double = 3, region: Bool = false, resume: Bool = false) throws -> WayPlayer {
        let p = try WayPlayer(memory: memory, at: at, heading: heading, region: region, resume: resume, missions: MissionPlayer.book())
        p.run(1)
        return p
    }
    /// The verses that were on the screen, in order.
    private final class Verses {
        private(set) var said: [Fala] = []
        func look(_ g: GameSimulation) { if let v = g.gestures.verse, said.last != v { said.append(v) } }
    }
    /// Turns him to somebody free, calls him, and waits until he goes with him.
    private func callSomebody(_ p: WayPlayer) throws -> StreetCircle.Guest {
        let g = p.g, people = try XCTUnwrap(g.people)
        for _ in 0..<240 {
            for r in people.crowd.near.prefix(30) where people.circle.isFree(r, hour: people.hour) && distance(r.pos, g.hero.pos) < 6 && Manner.fitting(r).fastest > 1.5 && !Wardrobe.all[r.model].senior {
                g.hero.heading = heading(from: g.hero.pos, to: r.pos)
                guard g.gestures.refusal(.call) == nil else { continue }
                p.run(4.2, gesture: .call)
                if let guest = people.circle[r.id], guest.phase == .following { return guest }
            }
            p.run(0.5)
        }
        throw XCTSkip("nobody comes by here")
    }

    // MARK: Somebody else speaks

    /// On the way of a mission he may teach. While a line of the mission is on the screen the lesson waits, and no verse is lost.
    func testTheLessonWaitsWhileTheMissionSpeaks() throws {
        let p = try MissionPlayer("mc-sogra"), g = p.g, verses = Verses()
        XCTAssertTrue(p.run(20) { g.gestures.refusal(.teach) == nil }, p.where)
        var isOver = 0.0
        p.each = {
            verses.look(g)
            if g.gestures.verse != nil, g.episodes?.line != nil || g.episodes?.said != nil { isOver += 1.0 / 30 }
        }
        var input = GameInput()
        input.gesture = .teach
        g.update(1.0 / 30, input, now: 1)
        XCTAssertTrue(p.run(150) { !g.gestures.isActive }, p.where)
        XCTAssertEqual(Set(verses.said.map(\.texto)).count, FreeGestures.lessons[0].count, "\(verses.said.map(\.ref))")
        XCTAssertEqual(isOver, 0, "both speak at once")
    }

    func testThePrayerWaitsWhileTheMissionSpeaks() throws {
        let p = try MissionPlayer("mc-sogra"), g = p.g, verses = Verses()
        XCTAssertTrue(p.run(20) { g.gestures.refusal(.pray) == nil }, p.where)
        p.each = { verses.look(g) }
        var input = GameInput()
        input.gesture = .pray
        g.update(1.0 / 30, input, now: 1)
        XCTAssertTrue(p.run(60) { !verses.said.isEmpty }, p.where)
        XCTAssertEqual(verses.said.first?.ref.contains("1:35"), true, "\(verses.said)")
    }

    // MARK: What he had not finished

    /// The explanation belongs to a parable that was heard.
    func testAParableThatNobodyHeardIsToldAgain() throws {
        for seconds in [0.1, 3, 9] {
            let p = try player(), g = p.g, verses = Verses()
            p.run(seconds, gesture: .teach)
            p.run(1.5, stick: Vec2(0, 1))
            XCTAssertFalse(g.gestures.isActive)
            p.each = { verses.look(g) }
            XCTAssertTrue(p.run(12, gesture: .teach) { !verses.said.isEmpty })
            XCTAssertTrue(verses.said[0].ref.contains("4:3"), "after \(seconds) s: \(verses.said[0].ref)")
        }
        // Told to its end it is explained the next time.
        let p = try player(), g = p.g, verses = Verses()
        XCTAssertTrue(p.run(120, gesture: .teach) { p.clock > 5 && !g.gestures.isActive })
        p.each = { verses.look(g) }
        XCTAssertTrue(p.run(12, gesture: .teach) { !verses.said.isEmpty })
        XCTAssertTrue(verses.said[0].ref.contains("4:14"), verses.said[0].ref)
    }

    /// The phone takes the game away without asking: what has happened so far has happened.
    func testClosingTheGameForgetsNobody() throws {
        let memory = PhoneMemory(), p = try player(memory, at: Vec2(10, 55)), g = p.g
        p.run(40, gesture: .teach)
        let there = g.gestures.memory.friends.map(\.id)
        XCTAssertGreaterThan(there.count, 2)
        _ = g.checkpoint(now: 2)
        let q = try player(memory, at: Vec2(10, 55), resume: true)
        XCTAssertEqual(q.g.gestures.memory.friends.map(\.id), there)

        let other = PhoneMemory(), b = try player(other, at: Vec2(10, 55))
        b.g.life.bag.bread = 1
        XCTAssertTrue(b.run(60) { b.g.gestures.refusal(.breakBread) == nil })
        XCTAssertTrue(b.run(30, gesture: .breakBread) { b.g.life.bag.bread == 0 })
        _ = b.g.checkpoint(now: 2)
        let c = try player(other, at: Vec2(10, 55), resume: true)
        XCTAssertEqual(c.g.life.bag.bread, 0)
        XCTAssertEqual(c.g.gestures.memory.friends.map(\.deed), [.bread], "whoever got the piece knows of it")
    }

    // MARK: The thumb on the stick

    /// The other thumb holds the stick: the gesture waits for it, and he is told.
    func testAGestureChosenOnTheWayBeginsWhenHeStops() throws {
        for push in [1.0, 0.1] {
            let p = try player(), g = p.g
            p.run(0.6, stick: Vec2(0, push))
            p.run(0.8, stick: Vec2(0, push), gesture: .pray)
            XCTAssertFalse(g.gestures.isActive)
            XCTAssertFalse(g.notice.isEmpty, "nothing tells him why")
            XCTAssertTrue(p.run(1.5) { g.gestures.isOn(.pray) }, "\(push)")
        }
        // Whoever walks on for long has thought better of it, and so has whoever jumps.
        let p = try player(), g = p.g
        p.run(0.1, stick: Vec2(0, 0.1), gesture: .pray)
        p.run(8, stick: Vec2(0, 0.1))
        p.run(1.5)
        XCTAssertFalse(g.gestures.isActive)
        // One that goes on ends as before and does not begin again.
        p.run(2, gesture: .pray)
        p.run(0.4, stick: Vec2(0, 1), gesture: .pray)
        p.run(2)
        XCTAssertFalse(g.gestures.isActive)
    }

    // MARK: Where they cannot go with him

    func testOnThePierThoseWhoCameStayWhileHeTeaches() throws {
        let p = try player(at: Vec2(-5, 330.5), heading: .pi), g = p.g, circle = try XCTUnwrap(g.people?.circle)
        XCTAssertNotNil(g.world.deck(g.hero.pos.x, g.hero.pos.z))
        XCTAssertNil(g.gestures.refusal(.teach))
        p.run(12, gesture: .teach)
        XCTAssertFalse(circle.of(.lesson).isEmpty)
        p.run(12)
        XCTAssertTrue(g.gestures.isOn(.teach))
        XCTAssertGreaterThan(circle.of(.lesson).filter { $0.phase == .staying }.count, 1, "\(circle.guests.map(\.phase))")
    }

    func testWhoWalksWithHimTakesHisLeaveWhenHeMounts() throws {
        let p = try player(), g = p.g, animals = try XCTUnwrap(g.animals), donkey = try XCTUnwrap(animals.visible.first { $0.kind == .donkey }), side = Vec2(cos(donkey.heading), sin(donkey.heading))
        let beside = try XCTUnwrap([1.0, -1.0].map { Vec2(donkey.pos.x + side.x * 1.15 * $0, donkey.pos.z + side.z * 1.15 * $0) }.first { g.canStand($0) })
        g.put(at: beside, heading: heading(from: beside, to: donkey.pos))
        let guest = try callSomebody(p)
        XCTAssertTrue(p.go(to: beside, within: 0.35, seconds: 20), p.where)
        g.hero.heading = heading(from: g.hero.pos, to: donkey.pos)
        p.run(2)
        var words: [String] = []
        p.each = { if let t = g.talk.current?.text, words.last != t { words.append(t) } }
        XCTAssertTrue(p.press("Montar jumento"))
        XCTAssertTrue(p.run(9) { guest.phase == .leaving })
        p.run(2)
        XCTAssertFalse(words.isEmpty, "he goes without a word")
    }

    // MARK: What they say of it

    func testNobodySpeaksOfItAsLongAgoWhileItGoesOn() throws {
        let p = try player(), g = p.g, crowd = try XCTUnwrap(g.people?.crowd), circle = try XCTUnwrap(g.people?.circle)
        let old = ["naquele dia", "me chame", "Contei em casa", "Desde aquele"]
        func isOld(_ s: String?) -> Bool { s.map { t in old.contains { t.contains($0) } } ?? false }
        let guest = try callSomebody(p)
        for _ in 0..<3 { let s = g.gestures.greeting(guest.r); XCTAssertNotNil(s); XCTAssertFalse(isOld(s), s ?? "") }
        XCTAssertNil(g.gestures.greeting(guest.r, comesFromThem: true), "he walks beside him")
        p.run(30, gesture: .teach)
        for g1 in circle.of(.lesson) { let s = g.gestures.greeting(g1.r); XCTAssertFalse(isOld(s), s ?? "") }
        let heard = circle.of(.lesson).filter { $0.phase == .staying }.map(\.r)
        XCTAssertFalse(heard.isEmpty)
        // On the same day they speak of it as of today, and on another one as of what was.
        g.gestures.reset()
        XCTAssertTrue(p.run(120) { circle.guests.isEmpty }, "\(circle.guests.map { "\($0.r.id) \($0.phase) \($0.r.pos) to \($0.post)" })")
        for r in heard + [guest.r] {
            for _ in 0..<4 { let s = g.gestures.greeting(r); XCTAssertFalse(isOld(s), s ?? "") }
            let s = g.gestures.greeting(r, comesFromThem: true)
            XCTAssertFalse(isOld(s), s ?? "")
        }
        XCTAssertEqual(crowd.guests, [])
        g.home.clock.skip(to: g.home.clock.hour - 0.2)
        let later = Set((heard + [guest.r]).flatMap { r in (0..<4).compactMap { _ in g.gestures.greeting(r) } })
        XCTAssertTrue(later.contains { isOld($0) }, "\(later)")
    }

    // MARK: The fan on the screen

    func testTheWordsKeepClearOfTheOpenFan() {
        // The widths and the heights without the safe areas, upright and on their side.
        let upright = [(320.0, 548.0), (375, 647), (375, 734), (390, 763), (402, 778), (430, 839), (440, 860)], wide = [(667.0, 375.0), (712, 354), (750, 369), (750, 382), (832, 420)]
        for ((w, h), isWide) in upright.map({ ($0, false) }) + wide.map({ ($0, true) }) {
            let l = PanelLayout(width: w, height: h, isWide: isWide), name = "\(w)×\(h)", words = l.captions(isChoosing: true)
            for f in l.fan { XCTAssertFalse(words.meets(f), "\(name) \(words) \(f)") }
            // No phone that runs the game is as narrow as the first one.
            if w > 320 { for c in l.controls { XCTAssertFalse(words.meets(c), "\(name) \(words) \(c)") } }
            // The longest verse of the two lessons at the largest letters takes 229 points on its side, where the lines are shorter than here.
            XCTAssertGreaterThanOrEqual(words.height, isWide ? 229 : w < 375 ? 150 : 229, name)
            XCTAssertGreaterThan(words.width, 280, name)
            // Shut, nothing is where it was not before.
            XCTAssertEqual(l.reserve(isChoosing: false), l.reserve)
        }
    }

    /// The first tap shuts the fan, and the map is back under the finger.
    func testASecondTapInTheFanDoesNotOpenTheMap() {
        for w in [320.0, 375, 390, 402, 430, 440] {
            let l = PanelLayout(width: w, height: w * 1.9, isWide: false)
            XCTAssertTrue(l.fan.contains { $0.meets(l.map) }, "they share the place, so the map must wait")
        }
        var fan = GestureFan()
        XCTAssertTrue(fan.mapListens(at: 10))
        fan.toggle(at: 10)
        XCTAssertTrue(fan.isOpen)
        XCTAssertFalse(fan.mapListens(at: 20))
        fan.close(at: 20)
        for t in [20, 20.1, 20.35, 20.5] { XCTAssertFalse(fan.mapListens(at: t), "\(t)") }
        XCTAssertTrue(fan.mapListens(at: 20.7))
        // Whoever shuts what is shut already does not make the map wait again.
        fan.close(at: 30)
        XCTAssertTrue(fan.mapListens(at: 30))
        fan.toggle(at: 40)
        fan.toggle(at: 41)
        XCTAssertFalse(fan.mapListens(at: 41.2))
    }

    // MARK: Room for his knees

    func testHeDoesNotSitDownWithAPostInHisLap() throws {
        let p = try player(region: true), g = p.g, physics = g.world.physics
        for (at, yaw) in [(Vec2(40, 60), 3.0), (Vec2(-6, 40), 0.6)] {
            g.put(at: at, heading: yaw)
            p.run(0.5)
            XCTAssertNotNil(g.gestures.refusal(.sit), "\(at): \(near(g))")
        }
        // Nothing within his knees, wherever he may sit down.
        var free = 0
        for s in g.world.stalls.prefix(24).map(\.at) {
            for k in 0..<16 {
                let a = Double(k) * .pi / 8, q = Vec2(s.x + sin(a) * 2, s.z - cos(a) * 2)
                guard g.isFirm(q) else { continue }
                g.put(at: q, heading: a)
                guard g.gestures.refusal(.sit) == nil else { continue }
                free += 1
                XCTAssertFalse(physics.blocked(q.x, q.z, radius: 0.55), "\(q): \(near(g))")
            }
        }
        XCTAssertGreaterThan(free, 4)
    }
    private func near(_ g: GameSimulation) -> String {
        g.world.physics.walkSolids(g.hero.pos.x, g.hero.pos.z).filter { distance(Vec2($0.x, $0.z), g.hero.pos) < 3 }.map { o in String(format: "%.2f m %.2fx%.2f %.2f..%.2f", distance(Vec2(o.x, o.z), g.hero.pos), o.hx, o.hz, o.bottom, o.top) }.joined(separator: "; ")
    }
}
