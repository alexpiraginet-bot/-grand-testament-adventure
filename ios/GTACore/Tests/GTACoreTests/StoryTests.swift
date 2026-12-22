// The story after the boat, the Bible and the six crafts, against what the original answered (gerar-referencias-historia.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct StoryReference: Decodable {
    enum Cell: Decodable {
        case text(String), number(Double), list([String])
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .number(v) } else if let v = try? c.decode(String.self) { self = .text(v) } else { self = .list(try c.decode([String].self)) }
        }
        var text: String { if case .text(let v) = self { return v } else { return "" } }
        var number: Double { if case .number(let v) = self { return v } else { return .nan } }
    }
    struct Teach: Decodable {
        let p: [Double], action: Bool, dt: Double, events: [String], phase, objective, narrative, guidance, scene: String
        let goal: [Double]?, dist: Double?, line, announce: String?, route: [[Double]]
    }
    struct Book: Decodable { let steps: [[String]], teaching: Int, entries: [[String]], after, gospel: String?, verses: [String], states: [[String]] }
    struct Craft: Decodable {
        let at: [Double], use: String, ok: Bool, extra: [Cell]?, carrying: Bool, wait: Double, said, after: String, cards: [[Cell]]?
    }
    let places: [[Cell]], found: String, epilogue: Fala, walk: [[Cell]], lines: [Fala], onward: String, teach: [Teach], long, short: Book, now: [[Cell]], crafts: [Craft], record: String
    static let shared = try! JSONDecoder().decode(StoryReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/story.json"))
}

private func json<T: Decodable>(_ type: T.Type, _ path: String) throws -> T { try JSONDecoder().decode(type, from: Repo.data(path)) }

final class StoryTests: XCTestCase {
    private let r = StoryReference.shared
    private var ep: EpisodeData { Shared.episode }

    func testTheWayBackAndThePlacesAreTheOriginalOnes() throws {
        let terrain = Shared.terrain
        var region = Region(terrain, ep, margin: 60), roam = FreeRoam()
        XCTAssertEqual(region.places.map { [$0.id, $0.name, $0.origin.rawValue, $0.ref ?? ""] }, r.places.map { [$0[0].text, $0[1].text, $0[5].text, $0[6].text] })
        for (p, e) in zip(region.places, r.places) { near(p.at.x, e[2].number, 1e-4); near(p.at.z, e[3].number, 1e-4); XCTAssertEqual(p.origin.radius, e[4].number) }
        let line = FreeRoam.epilogue(ep)
        XCTAssertEqual(line, r.epilogue)
        roam.start(line)
        let home = WorldMeta.point(terrain.meta.points.start)
        for (i, w) in r.walk.enumerated() {
            let p = Vec2(w[0].number, w[1].number)
            let events = roam.step(line, home: home, pos: p, dt: 0.4).map { $0 == .done ? "epilogue-done" : "line" }
            let fresh = region.discover(p).map(\.id), next = region.nearestUnfound(p)
            XCTAssertEqual([roam.phase.rawValue, events.joined(separator: ","), fresh.joined(separator: ","), next?.place.id ?? ""], (2...5).map { w[$0].text }, "\(i)")
            near(next?.distance ?? 0, w[6].number, 1e-4, "\(i)")
            XCTAssertEqual(next.map { Region.wind($0.place.at.x - p.x, $0.place.at.z - p.z) } ?? "", w[7].text, "\(i)")
        }
        XCTAssertEqual(region.record, r.found)
        var again = Region(terrain, ep, margin: 60)
        for bad in [nil, "{", "{\"v\":2,\"ids\":[\"redes\"]}"] { again.restore(bad); XCTAssertTrue(again.found.isEmpty) }
        again.restore(r.found)
        XCTAssertEqual(again.found, region.found)
    }

    func testTheTeachingShowsWhatTheOriginalShows() throws {
        let data = try json(TeachingData.self, "src/data/mc-ensino.json"), place = try XCTUnwrap(Street.complete.teaching), lines = data.lines
        XCTAssertEqual(lines, r.lines)
        XCTAssertEqual(data.onward, r.onward)
        var t = Teaching(saved: nil)
        XCTAssertNil(t.view(place, data, Vec2(0, 0)))
        XCTAssertEqual(t.open(), [.begin])
        for (i, e) in r.teach.enumerated() {
            let p = Vec2(e.p[0], e.p[1]), events = t.step(place.at, lines, pos: p, action: e.action, dt: e.dt).map { event -> String in
                switch event {
                case .begin: return "begin"
                case .arrived: return "arrived"
                case .left: return "left"
                case .line: return "line"
                case .interrupted: return "interrupted"
                case .done: return "done"
                }
            }
            XCTAssertEqual(events, e.events, "\(i)")
            XCTAssertEqual(t.phase.rawValue, e.phase, "\(i)")
            let v = try XCTUnwrap(t.view(place, data, p))
            XCTAssertEqual([v.objective, v.narrative, v.guidance, v.scene], [e.objective, e.narrative, e.guidance, e.scene], "\(i)")
            XCTAssertEqual(v.line?.texto, e.line, "\(i)")
            XCTAssertEqual(v.announce?.texto, e.announce, "\(i)")
            XCTAssertEqual(v.goal == nil, e.goal == nil, "\(i)")
            if let d = e.dist { near(v.distance ?? .nan, d, 1e-4, "\(i)") } else { XCTAssertNil(v.distance, "\(i)") }
            XCTAssertEqual(v.route.count, e.route.count, "\(i)")
            for (a, b) in zip(v.route, e.route) { near(a.x, b[0], 1e-4, "\(i)"); near(a.z, b[1], 1e-4, "\(i)") }
        }
        XCTAssertEqual(t.stage, "completed")
        XCTAssertEqual(Teaching(saved: "completed").phase, .done)
    }

    func testTheReadingIsInTheOriginalOrder() throws {
        let bible = try json(BibleData.self, "src/data/biblia-cronologica.json"), lesson = try json(TeachingData.self, "src/data/mc-ensino.json"), goals = Street.village.goals
        for (book, expected) in [(BibleReading(ep, goals: goals, home: "Cafarnaum", data: bible, teaching: lesson), r.long), (BibleReading(ep, goals: goals, home: "Cafarnaum", data: bible, teaching: nil), r.short)] {
            XCTAssertEqual(book.steps.map { [$0.isEpilogue ? "epilogo" : "missao", $0.verses.joined(separator: ","), $0.ref, $0.objective] }, expected.steps)
            XCTAssertEqual(book.teachingIndex, expected.teaching)
            XCTAssertEqual(book.after, expected.after)
            XCTAssertEqual(book.gospel, expected.gospel)
            XCTAssertEqual(book.verses.map(\.key), expected.verses)
            let entries = book.entries.map { e -> [String] in
                switch e {
                case .moment(let m, let before): return ["momento", m.ref, before ? "antes" : "depois"]
                case .episode(_, _, let ref): return ["episodio", ref, ""]
                }
            }
            XCTAssertEqual(entries, expected.entries)
            for (k, states) in expected.states.enumerated() { XCTAssertEqual(Set(book.states(k).map { $0.key + "=" + $0.value.rawValue }), Set(states), "\(k)") }
        }
        let short = BibleReading(ep, goals: goals, home: "Cafarnaum", data: bible, teaching: nil)
        for n in r.now {
            var s = n[0].text == "done" ? MissionState(finished: ep, goals: goals) : MissionState(restoring: ep, goals: goals, missionsDone: Int(n[1].number))
            if n[0].text == "play" { XCTAssertEqual(s.phase, .play) }
            if s.phase == .play && n[1].number == 0 { s = MissionState(); _ = s.start() }
            XCTAssertEqual(short.current(s, FreeRoam.Phase(rawValue: n[2].text)!, nil), Int(n[3].number), "\(n[0].text) \(n[1].number) \(n[2].text)")
        }
        XCTAssertEqual(verseRef("Marcos 1:16–20", "Mark.1.21"), "Marcos 1:21")
        for bad in ["Mark.1", "Mark.x.2", ".1.2", ""] { XCTAssertNil(verseRef("Marcos 1:16–20", bad)) }
        XCTAssertNil(verseRef("Marcos", "Mark.1.21"))
    }

    func testTheSixCraftsAdvanceAsInTheOriginal() throws {
        let life = Household(VillagePhysics(Street.village.terrain, homes: Street.village.homes)), market = MarketPlay(Street.complete.market, life), store = MemoryStore()
        let tasks = VillageTasks(life)
        var carrying = false, cards: [[StoryReference.Cell]] = []
        tasks.carrying = { carrying }
        life.bind("teste", store)
        tasks.bind("teste", store)
        for (i, e) in r.crafts.enumerated() {
            let p = Vec2(e.at[0], e.at[1]), parts = e.use.split(separator: ":").map(String.init)
            carrying = e.carrying
            if parts.count == 2, let n = Int(parts[1]) {
                let coins = life.trade.coins, ok: Bool
                switch parts[0] {
                case "station": ok = market.use(n)
                case "door": ok = life.toggleDoor(n, p)
                default: ok = life.use(Fixture.Kind(rawValue: parts[0])!, n)
                }
                XCTAssertEqual(ok, e.ok, "\(i) \(e.use)")
                if ok { tasks.action(e.use, service: parts[0] == "station" ? market.stations[n].kind.rawValue : "", coins: life.trade.coins - coins) }
            }
            if let x = e.extra { tasks.action(x[0].text, service: x[1].text, coins: Int(x[2].number)) }
            XCTAssertEqual(life.notice, e.said, "\(i) \(e.use)")
            life.tick(e.wait, p)
            tasks.tick()
            market.tick(e.wait)
            XCTAssertEqual(life.notice, e.after, "\(i) \(e.use)")
            cards = e.cards ?? cards
            let mine = tasks.cards.map { ["\($0.count)", $0.next?.place?.rawValue ?? "", $0.next?.tip ?? ""] }
            let expected = cards.map { ["\(Int($0[0].number))", $0[1].text, $0[2].text] }
            XCTAssertEqual(mine, expected, "\(i) \(e.use)")
            if mine != expected { return }
        }
        XCTAssertEqual(store.items["gta.oficios.r16.teste"], r.record)
        XCTAssertEqual(VillageTasks.read(r.record)?.count, 14)
        for bad in ["{", "{\"v\":2,\"done\":[]}", "{\"v\":1,\"done\":[\"baked\"]}", "{\"v\":1,\"done\":[\"milled\",\"milled\"]}", "{\"v\":1,\"done\":[\"voo\"]}"] { XCTAssertNil(VillageTasks.read(bad), bad) }
        XCTAssertEqual(VillageTasks.read("{\"v\":1,\"done\":[\"watered\"]}"), [.watered])
    }

    // MARK: Inside the game

    private func game(_ store: MemoryStore, save: Save = Save(now: 1, id: "teste")) throws -> GameSimulation {
        GameSimulation(try Shared.world(), save: save, village: store, bible: try json(BibleData.self, "src/data/biblia-cronologica.json"),
                       lesson: try json(TeachingData.self, "src/data/mc-ensino.json"), place: Street.complete.teaching)
    }

    func testAfterTheEpisodeHeWalksBackTeachesAndItIsKept() throws {
        let store = MemoryStore(), done = Save(now: 1, id: "teste").recording(ep.id, mission: 2, total: 3, now: 2)
        let g = try game(store, save: done)
        XCTAssertTrue(g.isFinished)
        XCTAssertNil(g.story?.view(g.hero.pos))
        g.explore()
        XCTAssertEqual(g.missions.phase, .done)
        XCTAssertEqual(g.missions.followers.count, 4)
        g.update(1 / 60, GameInput(), now: 3)
        let story = try XCTUnwrap(g.story), court = try XCTUnwrap(Street.complete.teaching).at
        XCTAssertEqual(story.found?.id, "Capernaum")
        XCTAssertEqual(story.teaching.phase, .walk)
        XCTAssertEqual(try XCTUnwrap(story.view(g.hero.pos)).objective, "Vá ao lugar onde a cidade se reúne")
        g.pin = MapPin(at: court, label: "Pátio")
        g.hero.pos = court
        for _ in 0..<10 { g.update(1 / 60, GameInput(), now: 4) }
        XCTAssertNil(g.pin)
        XCTAssertEqual(g.target?.label, "Ensinar")
        var press = GameInput()
        press.action = true
        g.update(1 / 60, press, now: 5)
        XCTAssertEqual(story.line, r.lines[0])
        XCTAssertNil(g.target)
        for _ in 0..<1500 where story.teaching.phase != .done { g.update(1 / 60, GameInput(), now: 6) }
        XCTAssertEqual(story.view(g.hero.pos)?.announce?.ref, "Marcos 1:29")
        XCTAssertEqual(try game(store, save: done).story?.teaching.phase, .done)
        XCTAssertEqual(try game(store, save: done).story?.region.found, ["Capernaum"])
    }

    func testTheEpisodeEndsAndTheWayBackBegins() throws {
        let g = try game(MemoryStore(), save: Save(now: 1, id: "teste").recording(ep.id, mission: 1, total: 3, now: 2))
        XCTAssertFalse(g.isFinished)
        g.explore()
        XCTAssertEqual(g.story?.roam.phase, .off)
        guard case .call(let at, _, _) = g.world.goals[2] else { return XCTFail() }
        g.hero.pos = at
        var press = GameInput()
        press.action = true
        for _ in 0..<5 { g.update(1 / 60, GameInput(), now: 3) }
        g.update(1 / 60, press, now: 3)
        for _ in 0..<1500 where g.missions.phase != .done { g.update(1 / 60, GameInput(), now: 4) }
        g.explore()
        XCTAssertEqual(g.story?.roam.phase, .back)
        XCTAssertEqual(g.story?.view(g.hero.pos)?.objective, "Volte a Cafarnaum")
        g.hero.pos = WorldMeta.point(g.world.terrain.meta.points.start)
        g.update(1 / 60, GameInput(), now: 5)
        XCTAssertEqual(g.story?.line, r.epilogue)
        g.restart(now: 6)
        XCTAssertEqual(g.story?.roam.phase, .off)
    }

    func testTheMapKeepsThePointUnderTheFingers() {
        var m = MapFrame(width: 380, height: 700, size: 3072)
        m.street(Vec2(-9, 35))
        let before = m.world(300, 200)
        m.zoom(to: m.zoom * 1.4, x: 300, y: 200)
        let after = m.world(300, 200)
        near(before.x, after.x, 1e-9); near(before.z, after.z, 1e-9)
        let s = m.screen(before)
        near(s.x, 300, 1e-9); near(s.y, 200, 1e-9)
        m.zoom(to: 0.1, x: 0, y: 0)
        XCTAssertEqual(m.zoom, 1)
        XCTAssertEqual(m.center, Vec2(0, 0))
    }

    /// The same shapes of screen and the same ways as test/galilee-atlas.test.ts.
    func testTheMapShowsEveryBendOfAWay() {
        let screens: [(Double, Double)] = [(804, 507), (332, 367), (496, 167), (322, 156), (1280, 665)]
        let ways = Lake.galilee.roads.map(\.points) + [
            [Vec2(10, 5), Vec2(11, 16)], [Vec2(0, -1000), Vec2(7100, -2020), Vec2(300, 0)], [Vec2(15340, 15350), Vec2(15310, 15335)],
        ]
        for (width, height) in screens {
            for way in ways {
                var m = MapFrame(width: width, height: height, size: GalileeField.size)
                m.fit(way.first!, way.last!, way)
                XCTAssertTrue(m.zoom >= 1 && m.zoom <= m.size / 117 + 0.0001)
                for p in way.map(m.screen) {
                    XCTAssertTrue(p.x >= 23.999 && p.y >= 23.999 && p.x <= width - 23.999 && p.y <= height - 23.999, "\(p) in \(width) by \(height)")
                }
            }
        }
    }
}
