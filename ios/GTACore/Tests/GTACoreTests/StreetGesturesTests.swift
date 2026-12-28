// Teaching, sharing bread and calling somebody, in the open street: who comes, that they come on their own feet, and that everybody
// finds back to what he did before.
import Foundation
import XCTest
@testable import GTACore

/// Looks at everybody who is with the hero, in every frame.
private final class CircleWatch {
    let p: WayPlayer
    private var last: [Int: Vec2] = [:]
    private(set) var faults: [String] = [], most = 0, came: Set<Int> = [], starts: [Double] = []
    /// The verses that he said and the words of the others, in order.
    private(set) var verses: [Fala] = [], words: [String] = []
    var each: (() -> Void)?
    var circle: StreetCircle { p.g.people!.circle }
    var crowd: StreetCrowd { p.g.people!.crowd }

    init(_ p: WayPlayer) {
        self.p = p
        p.each = { [unowned self] in look() }
    }
    private func fault(_ s: String) { if faults.count < 8 { faults.append("\((p.clock * 10).rounded() / 10) s: \(s)") } }
    private func look() {
        let g = p.g, physics = g.world.physics, guests = circle.guests
        each?()
        most = max(most, guests.count)
        if let v = g.gestures.verse, verses.last != v { verses.append(v) }
        if let t = g.talk.current?.text, words.last != t { words.append(t) }
        for a in guests {
            let r = a.r, at = r.pos
            came.insert(r.id)
            if a.phase == .coming, a.age < 0.5 / 30 { starts.append(p.clock) }
            if let old = last[r.id], distance(old, at) > 2.6 / 30 + 0.03 { fault("\(r.id) jumps \(distance(old, at)) m, \(a.phase)") }
            // A basket that somebody kicked may roll against him, as `InsideTheStoneTests` allows it to all. A wall may not touch him at all.
            let isInside = physics.walkSolids(at.x, at.z).contains { o in contact(at.x, at.z, o, bodyRadius).map { hypot($0.x, $0.z) > (o.isLoose ? 0.45 : 0) } ?? false }
            if isInside { fault("\(r.id) is in a wall at \(at), \(a.phase)") }
            if physics.home(at: at) != nil { fault("\(r.id) is in a house") }
            if abs(r.y - crowd.ground(at)) > 0.02 { fault("\(r.id) is \(r.y - crowd.ground(at)) m off the ground") }
            if distance(at, g.hero.pos) < 0.42 { fault("\(r.id) stands in him, \(a.phase), \(distance(at, g.hero.pos))") }
            for b in guests where b.r.id > r.id && distance(b.r.pos, at) < 0.36 { fault("\(r.id) and \(b.r.id) stand in each other, \(a.phase) \(b.phase)") }
            if a.phase == .staying, a.why == .lesson, r.speed < 0.05, a.age > 0.5, !circle.isRoom(at) { fault("\(r.id) waits in the way at \(at)") }
        }
        for (id, old) in last where circle[id] == nil {
            let now = crowd.people[id].pos
            if distance(old, now) > 0.2, !(g.isUnseen(old) && g.isUnseen(now)) { fault("\(id) is put back \(distance(old, now)) m in sight") }
            if crowd.people[id].seat != 0 { fault("\(id) walks on sitting") }
        }
        last = Dictionary(uniqueKeysWithValues: guests.map { ($0.r.id, $0.r.pos) })
    }
    /// Nobody may be put back in sight. After a night or a leap the watch begins anew.
    func forget() { last.removeAll() }
    var state: String { circle.guests.map { "\($0.r.id):\($0.why):\($0.phase):\((distance($0.r.pos, p.g.hero.pos) * 10).rounded() / 10)" }.joined(separator: " ") }
}

final class StreetGesturesTests: XCTestCase {
    /// An open place by the houses, with people round about, and three others.
    private static let square = Vec2(-3.6, 77), places = [square, Vec2(-3.6, 60), Vec2(10, 55), Vec2(-20, 30)]

    private func player(_ memory: PhoneMemory = PhoneMemory(), at: Vec2 = square, resume: Bool = false) throws -> (WayPlayer, CircleWatch) {
        let p = try WayPlayer(memory: memory, at: at, heading: 3, resume: resume, missions: MissionPlayer.book())
        XCTAssertTrue(p.g.canStand(at), "\(at) is no place to stand")
        p.run(1)
        return (p, CircleWatch(p))
    }
    /// Turns him to somebody free who is near enough to be called, and waits for one if there is nobody.
    private func inFront(_ p: WayPlayer, _ w: CircleWatch, file: StaticString = #filePath, line: UInt = #line) throws -> Resident {
        for _ in 0..<240 {
            for r in w.crowd.near.prefix(30) where w.circle.isFree(r, hour: p.g.people?.hour) && distance(r.pos, p.g.hero.pos) < 6 && Manner.fitting(r).fastest > 1.5 && !Wardrobe.all[r.model].senior {
                p.g.hero.heading = heading(from: p.g.hero.pos, to: r.pos)
                if p.g.gestures.refusal(.call) == nil { return r }
            }
            p.run(0.5)
        }
        throw XCTSkip("nobody comes by here")
    }

    // MARK: Ensinar

    /// One after the other they leave their way, come on their own feet, stand or sit before him, and all find back.
    func testPassersByGatherOnTheirOwnFeet() throws {
        for at in Self.places {
            let (p, w) = try player(at: at), g = p.g, circle = w.circle
            var counts: [Int] = []
            p.run(0.1, gesture: .teach)
            for _ in 0..<5 { p.run(8); counts.append(circle.of(.lesson).filter { $0.phase == .staying }.count) }
            XCTAssertEqual(counts, counts.sorted(), "\(at): the number grows while he goes on")
            XCTAssertGreaterThanOrEqual(counts.last ?? 0, 4, "\(at) \(w.state)")
            XCTAssertLessThan(counts[0], counts[4], "\(at): not all at once")
            for (a, b) in zip(w.starts, w.starts.dropFirst()) { XCTAssertGreaterThan(b - a, 0.5, "\(at): two set out in the same moment") }
            let there = circle.of(.lesson).filter { $0.phase == .staying }
            for a in there {
                XCTAssertGreaterThan(distance(a.r.pos, g.hero.pos), 1.8, "\(at)")
                XCTAssertLessThan(distance(a.r.pos, g.hero.pos), 6, "\(at)")
                XCTAssertLessThan(abs(turnBetween(g.hero.heading, heading(from: g.hero.pos, to: a.r.pos))), 1.75, "\(at): half a circle, before him")
                XCTAssertLessThan(abs(turnBetween(a.r.heading, heading(from: a.r.pos, to: g.hero.pos))), 0.35, "\(at): they look at him")
                for b in there where b.r.id != a.r.id { XCTAssertGreaterThan(distance(a.r.pos, b.r.pos), 0.6, "\(at)") }
                XCTAssertEqual(a.r.seat, a.sits ? 1 : 0, accuracy: 0.01)
            }
            g.gestures.use(.finish)
            XCTAssertTrue(p.run(4) { !g.gestures.isActive })
            XCTAssertLessThanOrEqual(circle.guests.filter { $0.phase == .following }.count, 2)
            XCTAssertTrue(p.run(60) { circle.of(.lesson).isEmpty && circle.guests.allSatisfy { $0.why == .road } }, "\(at) \(w.state)")
            XCTAssertTrue(p.run(StreetCircle.longest + 60) { circle.guests.isEmpty }, "\(at) \(w.state)")
            XCTAssertEqual(w.crowd.guests, [])
            XCTAssertEqual(w.faults, [], "\(at)")
        }
    }

    /// He turns to them, and the picture follows him once. Whoever turns the camera himself keeps it.
    func testThePictureShowsThoseWhoCome() throws {
        for (from, touches) in [(0.0, false), (1.6, false), (.pi, false), (1.6, true)] {
            let (p, w) = try player(), g = p.g
            g.yaw = g.hero.heading + from
            p.run(1.2, gesture: .teach)
            var input = GameInput()
            input.lookX = touches ? 4 : 0
            g.update(1.0 / 30, input, now: 1)
            let yaw = g.yaw
            p.run(5)
            if touches { XCTAssertEqual(g.yaw, yaw, accuracy: 1e-9) } else { XCTAssertLessThan(abs(abs(turnBetween(g.hero.heading, g.yaw)) - 0.62), 0.36, "\(from)") }
            XCTAssertEqual(w.faults, [])
        }
    }

    func testTheNumberFollowsTheQuality() throws {
        let levels: [StreetActivity] = [.light, .high, .ultra, .max]
        XCTAssertEqual(levels.map(\.listeners), levels.map(\.listeners).sorted())
        for (activity, least) in [(StreetActivity.light, 4), (.max, 8)] {
            let (p, w) = try player(at: Vec2(10, 55))
            w.crowd.activity = activity
            p.run(1)
            p.run(56, gesture: .teach)
            XCTAssertLessThanOrEqual(w.most, activity.listeners)
            XCTAssertGreaterThanOrEqual(w.most, least, "\(activity) \(w.state)")
            XCTAssertEqual(w.faults, [], "\(activity)")
        }
    }

    /// Where the market leaves no room nobody blocks it: those who come by stop for some words and go on.
    func testInANarrowStreetPassersByOnlyStop() throws {
        let (p, w) = try player(at: Vec2(8, 128)), g = p.g
        var stopped: Set<Int> = [], most = 0
        w.each = {
            let now = w.crowd.near.filter { $0.heed > 0 && $0.heedsHim && $0.speed < 0.05 }
            stopped.formUnion(now.map(\.id))
            most = max(most, now.count)
        }
        p.run(0.1, gesture: .teach)
        XCTAssertLessThan(g.gestures.lesson.places.count, 3)
        XCTAssertFalse(g.life.notice.isEmpty, "he is told where more of them would come")
        p.run(40)
        XCTAssertGreaterThan(stopped.count, 1)
        XCTAssertLessThanOrEqual(most, w.crowd.activity.witnesses + 3)
        g.gestures.use(.finish)
        p.run(16)
        XCTAssertTrue(w.crowd.near.allSatisfy { $0.heed == 0 }, "they go on")
        XCTAssertEqual(w.faults, [])
    }

    /// Only what is written, with its place in the Gospel. The player goes on, stops or walks away as he likes.
    func testHeSaysTheGospelWordForWord() throws {
        let (p, w) = try player(), g = p.g
        let book = try JSONDecoder().decode(Passage.self, from: Repo.data("ios/Dados/missoes/textos/mc-semeador.json")).versiculos
        func isWritten(_ v: Fala) -> Bool { book.contains { $0.value.contains(v.texto) && v.ref.contains($0.key.replacingOccurrences(of: "Mark.4.", with: "4.")) || $0.value.contains(v.texto) && v.ref.contains(":" + $0.key.split(separator: ".")[2]) } }
        XCTAssertEqual(FreeGestures.lessons.joined().filter { g.gestures.words(of: $0) == nil }, [], "every verse is in the repository")
        XCTAssertEqual(g.gestures.words(of: "Mark.4.9")?.texto, "Quem tem ouvidos para ouvir, ouça.", "only what he says himself")
        p.run(3, gesture: .teach)
        XCTAssertEqual(w.verses.count, 1)
        XCTAssertTrue(p.offers("Próximo versículo"))
        XCTAssertTrue(p.press("Próximo versículo"))
        p.run(0.2)
        XCTAssertEqual(w.verses.count, 2, "at once")
        // Of itself it goes on as well.
        p.run(16)
        XCTAssertGreaterThanOrEqual(w.verses.count, 3)
        XCTAssertTrue(p.press("Encerrar o ensino"))
        XCTAssertTrue(p.run(2) { !g.gestures.isActive })
        XCTAssertNil(g.gestures.verse)
        let first = w.verses
        // The next time he explains it, and it ends of itself after the last verse.
        p.run(2)
        p.run(0.1, gesture: .teach)
        XCTAssertTrue(p.run(90) { !g.gestures.isActive })
        XCTAssertEqual(w.verses.count - first.count, FreeGestures.lessons[1].count)
        XCTAssertEqual(Set(w.verses.map(\.texto)).count, w.verses.count, "nothing twice")
        for v in w.verses { XCTAssertTrue(isWritten(v), "\(v)") }
        // Walking away ends it at once.
        p.run(3, gesture: .teach)
        p.run(1.2, stick: Vec2(0, 1))
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertNil(g.gestures.verse)
        XCTAssertEqual(w.faults, [])
    }

    func testTheyTellWhatTheyHeardAndRememberIt() throws {
        let memory = PhoneMemory(), (p, w) = try player(memory, at: Vec2(10, 55)), g = p.g
        p.run(48, gesture: .teach)
        let there = Set(w.circle.of(.lesson).filter { $0.phase == .staying }.map(\.r.id)), before = w.words.count
        g.gestures.use(.finish)
        p.run(20)
        XCTAssertGreaterThanOrEqual(w.words.count - before, 2, "\(w.words)")
        for id in there { XCTAssertNotNil(g.gestures.memory.friends.first { $0.id == id }?.deed) }
        // Of the good ground he has not spoken yet.
        XCTAssertFalse(w.words.contains("Quero que a minha terra seja boa."))
        _ = g.checkpoint(now: 2)
        let (q, _) = try player(memory, at: Vec2(10, 55), resume: true)
        XCTAssertEqual(q.g.gestures.memory.friends.count, g.gestures.memory.friends.count)
        XCTAssertEqual(q.g.people?.crowd.guests, [], "whoever closes the game leaves nobody standing there")
        XCTAssertFalse(q.g.gestures.isActive)
    }

    /// Whoever has work or a stall lifts his head and goes on with it.
    func testWhoWorksLiftsHisHead() throws {
        var heads: Set<Int> = []
        for at in Self.places {
            let (p, w) = try player(at: at)
            w.each = { heads.formUnion(p.g.gestures.lesson.heads) }
            p.run(30, gesture: .teach)
            for id in p.g.gestures.lesson.heads { XCTAssertNil(w.circle[id]) }
        }
        XCTAssertFalse(heads.isEmpty)
    }

    // MARK: Repartir o pão

    func testTheLoafOfHisBagIsShared() throws {
        var shared = 0
        for at in Self.places {
            let (p, w) = try player(at: at), g = p.g
            g.life.bag.bread = 2
            guard p.run(40, until: { g.gestures.refusal(.breakBread) == nil }) else { continue }
            shared += 1
            var order: [Int] = [], pieces = 0
            w.each = { [unowned p] in
                for id in p.g.gestures.loaf.served where !order.contains(id) { order.append(id) }
                pieces = max(pieces, p.g.people!.drawn.filter { $0.bread != nil }.count)
            }
            p.run(0.2, gesture: .breakBread)
            let takers = g.gestures.loaf.takers
            XCTAssertTrue((1...4).contains(takers.count))
            XCTAssertEqual(g.life.bag.bread, 2, "still whole")
            XCTAssertTrue(p.run(30) { !g.gestures.isActive }, "\(at) \(w.state)")
            XCTAssertEqual(g.life.bag.bread, 1, "one loaf, whoever ate of it")
            XCTAssertFalse(order.isEmpty, "\(at) \(w.state)")
            XCTAssertEqual(order.first, takers.first, "\(at): the weary first")
            // Whoever is served is near him.
            XCTAssertFalse(w.words.isEmpty, "somebody thanks him")
            for id in order { XCTAssertEqual(g.gestures.memory.friends.first { $0.id == id }?.deed, .bread) }
            if g.body != nil { XCTAssertGreaterThan(pieces, 0, "\(at): the bread is in their hands") }
            XCTAssertTrue(p.run(60) { w.circle.guests.isEmpty }, "\(at) \(w.state)")
            XCTAssertEqual(w.faults, [], "\(at)")
        }
        XCTAssertGreaterThanOrEqual(shared, 2)
    }

    func testWithoutBreadHeIsToldWhereItIs() throws {
        let (p, w) = try player(), g = p.g
        XCTAssertEqual(g.life.bag.bread, 0)
        XCTAssertEqual(g.gestures.refusal(.breakBread)?.contains("forno"), true)
        XCTAssertEqual(g.gestures.refusal(.breakBread)?.contains("compre"), true)
        p.run(3, gesture: .breakBread)
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertEqual(g.life.bag.bread, 0)
        XCTAssertEqual(w.most, 0)
        g.life.bag.bread = 1
        p.run(3, gesture: .sit)
        XCTAssertEqual(g.gestures.refusal(.breakBread), "Levante-se para repartir o pão.")
    }

    func testTheBreadStaysInTheBagWhenHeWalksAway() throws {
        let (p, w) = try player(), g = p.g
        g.life.bag.bread = 1
        XCTAssertTrue(p.run(60) { g.gestures.refusal(.breakBread) == nil })
        p.run(2, gesture: .breakBread)
        XCTAssertEqual(g.gestures.act, .breakBread)
        p.run(1.5, stick: Vec2(0, 1))
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertEqual(g.life.bag.bread, 1)
        XCTAssertTrue(p.run(60) { w.circle.guests.isEmpty }, w.state)
        XCTAssertEqual(w.faults, [])
    }

    // MARK: Chamar

    func testSomebodyWalksWithHimWaitsAndGoesBack() throws {
        let (p, w) = try player(), g = p.g, r = try inFront(p, w)
        p.run(4.2, gesture: .call)
        let guest = try XCTUnwrap(w.circle[r.id])
        XCTAssertEqual(guest.phase, .following)
        // Beside him before the camera, he is as sharp as he is.
        XCTAssertTrue(p.g.goingAlong?.contains { distance(Vec2($0.at.x, $0.at.z), guest.r.pos) < 0.01 } == true)
        XCTAssertTrue(p.run(3) { !w.words.isEmpty })
        var near = 9.0, onWay = 0, tall = 0, wide = 0, last = g.hero.pos
        w.each = {
            near = min(near, distance(r.pos, g.hero.pos))
            defer { last = g.hero.pos }
            guard distance(g.hero.pos, last) > 0.8 / 30 else { return }
            onWay += 1
            if self.isSeen(r, g, 0.46) { tall += 1 }
            if self.isSeen(r, g, 2.17) { wide += 1 }
        }
        for goal in [Vec2(-3.6, 62), Vec2(-3.6, 76), Vec2(-3.6, 60)] {
            XCTAssertTrue(p.go(to: goal, seconds: 40), p.where)
            XCTAssertEqual(guest.phase, .following, w.state)
            XCTAssertLessThan(distance(r.pos, g.hero.pos), 7, "he keeps up")
            // He waits, and does not walk in place.
            p.run(5)
            let at = r.pos
            p.run(2)
            XCTAssertLessThan(distance(at, r.pos), 0.05)
            XCTAssertLessThan(distance(at, g.hero.pos), 5)
            XCTAssertLessThan(abs(turnBetween(r.heading, heading(from: at, to: g.hero.pos))), 0.6, "he looks at him")
        }
        print("MEDIDA acompanhante: \(wide) de \(onWay) quadros deitado, \(tall) em pé, o mais perto \(near) m")
        XCTAssertGreaterThan(near, 0.55, "he does not push")
        XCTAssertGreaterThan(Double(wide), Double(onWay) * 0.7, "the player sees who walks with him")
        XCTAssertTrue(p.press("Seguir seu caminho"))
        let before = w.words.count
        XCTAssertTrue(p.run(4) { guest.phase == .leaving })
        XCTAssertTrue(p.run(4) { w.words.count > before }, "he says goodbye")
        XCTAssertTrue(p.run(90) { w.circle.guests.isEmpty }, w.state)
        XCTAssertEqual(w.faults, [])
    }

    /// His head is in the picture of a screen of that shape.
    private func isSeen(_ r: Resident, _ g: GameSimulation, _ aspect: Double) -> Bool {
        let c = g.camera(portrait: aspect < 1, aspect: aspect), way = atan2(c.target.x - c.eye.x, -(c.target.z - c.eye.z)), x = r.pos.x - c.eye.x, z = r.pos.z - c.eye.z
        let ahead = x * sin(way) - z * cos(way), side = x * cos(way) + z * sin(way)
        return ahead > 0.6 && abs(side) < ahead * tan(c.fov * .pi / 360) * aspect
    }

    /// He need not go and fetch whom he called.
    func testWhoeverIsCalledFromAfarComesToHim() throws {
        let (p, w) = try player(), g = p.g
        var asked: Resident?
        for _ in 0..<60 where asked == nil {
            search: for r in w.crowd.near where w.circle.isFree(r, hour: g.people?.hour) && Manner.fitting(r).fastest > 1.5 && !Wardrobe.all[r.model].senior {
                for k in 0..<8 {
                    let a = Double(k) * .pi / 4, at = Vec2(r.pos.x + sin(a) * 5.5, r.pos.z - cos(a) * 5.5)
                    guard g.canStand(at), !g.world.physics.blocked(at.x, at.z), g.world.physics.home(at: at) == nil,
                          !w.crowd.near.contains(where: { $0 !== r && distance($0.pos, at) < 7 }) else { continue }
                    g.put(at: at, heading: heading(from: at, to: r.pos))
                    if g.gestures.refusal(.call) == nil { asked = r; break search }
                }
            }
            if asked == nil { p.run(0.5) }
        }
        let r = try XCTUnwrap(asked)
        p.run(4.2, gesture: .call)
        XCTAssertEqual(w.circle[r.id]?.phase, .following, w.state)
        p.run(9)
        XCTAssertLessThan(distance(r.pos, p.g.hero.pos), 2.6, w.state)
        let at = r.pos
        p.run(2)
        XCTAssertLessThan(distance(at, r.pos), 0.05, "and then he waits")
        XCTAssertEqual(w.faults, [])
    }

    func testAfterSomeStreetsHeTakesHisLeave() throws {
        let (p, w) = try player(), r = try inFront(p, w)
        p.run(4.2, gesture: .call)
        let guest = try XCTUnwrap(w.circle[r.id])
        for k in 0..<12 where guest.phase == .following { p.go(to: k % 2 == 0 ? Vec2(-3.6, 60) : Vec2(-3.6, 78), seconds: 30) { guest.phase != .following } }
        XCTAssertEqual(guest.phase, .leaving)
        XCTAssertLessThanOrEqual(guest.walked, StreetCircle.longest + 1)
        XCTAssertTrue(p.run(120) { w.circle.guests.isEmpty }, w.state)
        XCTAssertEqual(w.faults, [])
    }

    func testNeverMoreThanAFew() throws {
        let (p, w) = try player(at: Vec2(-3.6, 60)), g = p.g
        for _ in 0..<StreetCircle.companions {
            let r = try inFront(p, w)
            p.run(4.4, gesture: .call)
            XCTAssertEqual(w.circle[r.id]?.phase, .following, w.state)
        }
        XCTAssertEqual(w.circle.followers.count, StreetCircle.companions)
        XCTAssertEqual(g.gestures.refusal(.call), "Já há gente bastante caminhando com você.")
        p.go(to: Vec2(10, 52), seconds: 20)
        p.run(4)
        XCTAssertEqual(w.circle.followers.count, StreetCircle.companions)
        XCTAssertEqual(w.faults, [])
    }

    // MARK: What is stronger than a gesture

    func testAtNightTheyGoHome() throws {
        let (p, w) = try player(at: Vec2(10, 55)), g = p.g, circle = w.circle
        p.run(20, gesture: .teach)
        XCTAssertFalse(circle.guests.isEmpty)
        g.home.clock.skip(to: 21.5)
        let ids = circle.guests.map(\.r.id)
        XCTAssertTrue(p.run(90) { circle.guests.isEmpty }, w.state)
        XCTAssertTrue(p.run(120) { ids.allSatisfy { w.crowd.isHome($0) || StreetHours.isOut(w.crowd.people[$0], g.people?.hour ?? 0) } })
        XCTAssertEqual(w.faults, [])
    }

    func testAMissionTakesHimFromTheCircle() throws {
        let (p, w) = try player(at: Vec2(10, 55)), g = p.g
        p.run(25, gesture: .teach)
        XCTAssertGreaterThan(w.circle.guests.count, 1)
        let there = w.circle.guests.map(\.r)
        XCTAssertTrue(g.playEpisode("mc-sogra"))
        p.run(3)
        XCTAssertNil(g.gestures.verse)
        XCTAssertTrue(p.run(120) { w.circle.guests.isEmpty }, w.state)
        for r in there { XCTAssertEqual(r.seat, 0) }
        XCTAssertEqual(w.crowd.guests, [])
        XCTAssertEqual(w.faults, [])
    }

    /// He wakes up somewhere else or is put somewhere: nobody is left standing round an empty place.
    func testNobodyIsLeftWaiting() throws {
        let (p, w) = try player(at: Vec2(10, 55)), g = p.g
        p.run(30, gesture: .teach)
        XCTAssertGreaterThan(w.circle.guests.count, 1)
        // Where he can still see them they walk.
        g.gestures.reset()
        XCTAssertFalse(g.gestures.isActive)
        XCTAssertFalse(w.circle.guests.isEmpty)
        XCTAssertTrue(p.run(90) { w.circle.guests.isEmpty }, w.state)
        XCTAssertEqual(w.crowd.guests, [])
        XCTAssertEqual(w.faults, [])
        // From far away nobody sees it, and after a night they have long been at home.
        p.run(20, gesture: .teach)
        let there = w.circle.guests.map { ($0.r, $0.post) }
        XCTAssertFalse(there.isEmpty)
        w.circle.settle()
        for (r, post) in there { XCTAssertEqual(distance(r.pos, post), 0, accuracy: 1e-9); XCTAssertEqual(r.seat, 0) }
        XCTAssertEqual(w.crowd.guests, [])
        w.forget()
        p.run(3, stick: Vec2(0, 1))
        // Who walks with him does not come into a house, and goes when he stays there.
        g.put(at: Self.square, heading: 0)
        _ = try inFront(p, w)
        p.run(4.4, gesture: .call)
        XCTAssertEqual(w.circle.followers.count, 1)
        let home = try XCTUnwrap(g.world.physics.homes.min { distance($0.doorstep, g.hero.pos) < distance($1.doorstep, g.hero.pos) })
        g.put(at: Vec2(home.plan.x, home.plan.z), heading: 0)
        XCTAssertTrue(p.run(40) { w.circle.followers.isEmpty }, w.state)
        XCTAssertTrue(p.run(120) { w.circle.guests.isEmpty }, w.state)
        XCTAssertEqual(w.faults.filter { !$0.contains("jumps") }, [])
    }
}
