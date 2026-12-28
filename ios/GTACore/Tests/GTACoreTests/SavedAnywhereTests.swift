// Whatever is stored opens again: from any moment of the game, and from any content of the storage. The game is closed and opened as the app
// does it (GameModel.writeSave, load, begin, visit, play), and everything that a first picture asks for is looked at before the first step.
// In the suite each search looks at a few of its cases; CACADA=1 goes through all of them (`Hunt`).
import Foundation
import XCTest
@testable import GTACore

/// A trap ends the whole process. The name of each case is written down before it runs, so that the next run of the same test names the case
/// that closed the last one and goes on behind it. The file goes away when a run comes to its end. Only the whole hunt does this. The quick tests
/// begin anew each time and write the names into their log: a run that somebody stopped would otherwise be taken for a game that closed.
final class CaseBook {
    private let path: URL
    private(set) var closed: [String] = [], failed: [String] = [], count = 0
    private var known = Set<String>()

    init(_ name: String) {
        path = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("gta-saved-\(name).txt")
        guard Hunt.isWhole else { return }
        var open: String?
        for line in ((try? String(contentsOf: path, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) {
            let rest = String(line.dropFirst(2))
            switch line.prefix(1) {
            case ">": if let was = open { closed.append(was) }; open = rest; known.insert(rest)
            case "=": open = nil; count += 1
            case "!": failed.append(rest)
            default: break
            }
        }
        if let was = open { closed.append(was); write("= closed " + was) }
    }
    private func write(_ line: String) {
        guard Hunt.isWhole else { return FileHandle.standardOutput.write(Data(("SALVOS " + line + "\n").utf8)) }
        if !FileManager.default.fileExists(atPath: path.path) { try? Data().write(to: path) }
        guard let f = try? FileHandle(forWritingTo: path) else { return }
        f.seekToEndOfFile()
        f.write(Data((line + "\n").utf8))
        try? f.close()
    }
    /// `body` gives back what is wrong, nothing when all is well.
    func run(_ name: String, _ body: () throws -> [String]) rethrows {
        guard !known.contains(name) else { return }
        write("> " + name)
        for fault in try body() { failed.append(name + ": " + fault); write("! " + name + ": " + fault) }
        write("= " + name)
        count += 1
    }
    func finish(_ what: String, file: StaticString = #filePath, line: UInt = #line) {
        try? FileManager.default.removeItem(at: path)
        print("SALVOS \(what): \(count) casos, \(closed.count) fecharam o jogo, \(failed.count) com defeito")
        for c in closed { print("SALVOS FECHOU", c); XCTFail("closes the app: " + c, file: file, line: line) }
        for f in failed { print("SALVOS DEFEITO", f); XCTFail(f, file: file, line: line) }
    }
}

/// The phone with the game on it: opened and closed as the app does.
final class SavedPhone {
    let memory: PhoneMemory
    private(set) var g: GameSimulation!
    private var store: LocalSaveStore!
    private var now = 1_800_000_000_000.0, savingWorks = false
    static let book = Result { try MissionPlayer.book() }
    var faults: [String] = []

    init(_ items: [String: String] = [:]) { memory = PhoneMemory(); memory.items = items }

    /// GameModel.load, and the first page.
    func open() throws {
        store = LocalSaveStore(memory)
        let save = store.load(now: now)
        savingWorks = store.ensureProfile(save)
        g = try GameVillageTests.game(village: savingWorks ? memory : nil, region: true, wide: true, begins: false, missions: Self.book.get(), save: save)
    }
    var isWritable: Bool { savingWorks }
    /// GameModel.writeSave.
    func close() {
        now += 5000
        guard savingWorks else { return }
        if g.isVisiting { g.episodes?.play?.keep(); g.keepPlace(); return }
        if !store.write(g.checkpoint(now: now)) { faults.append("the save was not written") }
    }
    /// GameModel.keepLived, at the page of an ending.
    func keepLived() { if savingWorks, !store.write(g.save) { faults.append("the save was not written") } }

    /// Everything that GameModel.frame, the HUD, the map and the renderer ask for.
    func look(_ when: String) {
        func check(_ numbers: [Double], _ what: String) { if !numbers.allSatisfy(\.isFinite) { faults.append("\(when): \(what) \(numbers)") } }
        let boats = g.boats, eye = g.camera(portrait: true, aspect: 0.46)
        if boats.poses.count != Fleet.plans.count { faults.append("\(when): \(boats.poses.count) boats") }
        check(boats.poses.flatMap { [$0.x, $0.y, $0.z, $0.yaw, $0.pitch, $0.roll] }, "boats")
        check(boats.ropes.flatMap { [$0.ax, $0.ay, $0.az, $0.bx, $0.by, $0.bz].map { Double($0) } }, "ropes")
        check([eye.eye.x, eye.eye.y, eye.eye.z, eye.target.x, eye.target.y, eye.target.z], "camera")
        check([g.hero.pos.x, g.hero.pos.z, g.hero.heading, g.motion.y, g.yaw, g.pitch], "hero")
        _ = (g.contacts.rings, g.light.under(g.climate.air), g.world.physics.shelter(at: g.hero.pos), g.world.physics.isRoofed(g.hero.pos, feet: g.motion.y), g.joints, g.folds)
        _ = (g.animals?.figures.pictures, g.calling?.present, g.stage?.picture, g.cargoBoats.count, g.care.glowAt, g.senses.haze, g.cloud, g.draw.rig, g.body?.millLever, g.people?.drawn.count)
        _ = (g.ride?.sail(g.hero, time: g.time, mobile: true), g.calling?.picture(eye: Vec2(eye.eye.x, eye.eye.z), fine: true, net: nil), g.shownEye, g.view, g.target, g.doing, g.lakeHint)
        _ = (g.world.physics.homesNear(g.hero.pos).count, g.breadInHands.count, g.heroSeen, g.jumpLabel, g.missionMarks.count, g.lakeMarks.count, g.canResumeVisit, g.isFinished, g.isBedtime)
        // These become whole numbers in the HUD and on the round map. What does not fit into one would close the app there.
        func whole(_ d: Double?, _ what: String) { if let d, !(abs(d) < 1e9) { faults.append("\(when): \(what) \(d) does not fit the screen") } }
        whole(g.distanceToGoal, "distance"); whole(g.goalBearing, "bearing"); whole(g.hero.heading * 180 / .pi / 5, "heading")
        whole(g.pin.map { distance($0.at, g.hero.pos) }, "mark"); whole(g.market?.destination.map { distance($0.at, g.hero.pos) }, "delivery")
        for p in g.stage?.people ?? [] where !(p.pos.x.isFinite && p.pos.z.isFinite && p.y.isFinite) { faults.append("\(when): \(p.name) is nowhere") }
    }

    func run(_ seconds: Double, x: Double = 0, y: Double = 0, action: Bool = false, jump: Bool = false, until: () -> Bool = { false }) {
        for i in 0..<max(1, Int(seconds * 30)) {
            if until() { return }
            var input = GameInput()
            (input.moveX, input.moveY, input.action, input.jump) = (x, y, action && i == 0, jump && i % 20 == 5)
            g.update(1.0 / 30, input, now: now)
        }
    }
    /// The first page behind which the village lives, for a moment.
    func wait() {
        look("the first picture")
        g.isWaiting = true
        run(0.4)
        look("behind the first page")
        g.isWaiting = false
    }
    @discardableResult
    func use(_ fits: (GameSimulation.Action) -> Bool) -> Bool {
        for _ in 0..<14 {
            if let a = g.target?.action, fits(a) { run(1.0 / 30, action: true); run(0.5); return true }
            g.switchTarget()
            run(1.0 / 30)
        }
        return false
    }
    /// He is somewhere where the game goes on: with the stick in one of eight directions he comes away from there.
    func canGo(_ when: String) {
        if g.ride?.isActive == true || g.motion.swimming || g.bed?.isActive == true || g.care.isActive || g.animals?.trip.isActive == true { return }
        let from = g.hero.pos
        for k in 0..<8 {
            g.yaw = Double(k) * .pi / 4
            run(0.9, y: 1)
            if distance(from, g.hero.pos) > 0.6 { return }
        }
        faults.append("\(when): he cannot leave \(from)")
    }
    /// "Continuar" or "Começar" of the first page.
    func begin() { if g.isFinished { g.explore() } else { g.begin() } }
}

/// (a) From every moment.
final class SavedAnywhereTests: XCTestCase {
    private static let story = "mc-pescadores"

    // MARK: The missions of the open world

    /// Each at each of its steps: closed at once, after a while in the middle of whatever the button did there, and opened again.
    func testEveryStepOfTheMissions() throws {
        let book = CaseBook("missoes"), p = SavedPhone()
        try p.open()
        var n = 0
        for e in try SavedPhone.book.get() {
            for step in 1...e.script.passos.count {
                for (k, seconds) in [0.03, 1.4].enumerated() {
                    n += 1
                    guard Hunt.takes(n, of: 140) else { continue }
                    try book.run("\(e.id) \(step) \(e.script.passos[step - 1].id), after \(seconds) s") {
                        p.faults = []
                        guard p.g.rehearse(e.id, step: step) else { return ["it does not open"] }
                        p.run(seconds)
                        if k == 1 { _ = p.use { if case .scene(let id) = $0 { return id.hasPrefix("m:") } else { return false } } }
                        // Once it is done, while its last words run, the next one is what is kept.
                        let was = p.g.episodes?.play.flatMap { $0.phase == .play ? $0.state : nil }
                        p.close()
                        // The same phone, opened again: the first page, the mission from its card, and on.
                        let next = SavedPhone(p.memory.items)
                        try next.open()
                        next.wait()
                        if next.g.episodes?.open(e.id) == nil, step > 1 { next.faults.append("the open mission is forgotten") }
                        if !next.g.playEpisode(e.id, resumes: true) { next.faults.append("it does not go on") }
                        next.look("resumed")
                        if let was, let state = next.g.episodes?.play?.state, state.step != was.step { next.faults.append("step \(was.step) became \(state.step)") }
                        next.run(1)
                        next.look("a second later")
                        if next.g.ride?.isActive != true, !next.g.canStand(next.g.hero.pos), next.g.motion.standing { next.faults.append("he stands in a wall at \(next.g.hero.pos)") }
                        return p.faults + next.faults
                    }
                }
            }
        }
        book.finish("missões")
    }

    /// The last of several people is still being cared for when the app is closed. Nobody is left then whom he could touch, and the step is over.
    func testTheLastOfThemWasTouchedWhenItClosed() throws {
        var steps = 0
        let p = try MissionPlayer(book: SavedPhone.book.get(), "mc-sogra")
        for e in try SavedPhone.book.get() {
            for (i, step) in e.script.passos.enumerated() where [.cada, .procurar].contains(step.tipo) {
                XCTAssertTrue(p.g.rehearse(e.id, step: i + 1))
                p.run(0.3)
                p.g.leaveEpisode()
                let record = try XCTUnwrap(p.g.episodes?.record)
                var state = try XCTUnwrap(record.open(e.id))
                state.done = step.tipo == .cada ? step.alvos.map(\.quem) : [step.quem!]
                record.keep(state)
                XCTAssertTrue(p.g.playEpisode(e.id, resumes: true))
                XCTAssertEqual(p.stepID, step.id)
                XCTAssertTrue(p.run(20) { !p.isStill(step.id) }, "\(e.id) \(step.id): \(p.where)")
                steps += 1
            }
        }
        XCTAssertEqual(steps, 8)
    }

    /// What is written while a step with several people is lived: from each of these moments the step can still be finished.
    func testNobodyIsLeftWithoutTheLastOfThem() throws {
        guard Hunt.isWhole else { throw XCTSkip("only on request: the moment after the last of them is in the test above") }
        let book = CaseBook("cada")
        for e in try SavedPhone.book.get() {
            for (i, step) in e.script.passos.enumerated() where [.cada, .procurar].contains(step.tipo) || !step.opcoes.isEmpty {
                let p = try MissionPlayer(e.id, step: i + 1)
                var seen: [String: [String: String]] = [:], order: [String] = [], frames: [String: Int] = [:]
                p.each = {
                    guard let play = p.g.episodes?.play, play.phase == .play, play.step.id == step.id, !play.state.done.isEmpty else { return }
                    // The app goes to the background in this very moment.
                    play.keep()
                    let key = play.state.done.joined(separator: "+")
                    if seen[key] == nil { order.append(key) }
                    frames[key, default: 0] += 1
                    seen[key] = p.memory.items
                }
                let isLived = p.fumble(seconds: 200)
                p.each = nil
                print("CADA \(e.id) \(step.id): vivido \(isLived), momentos \(order.map { "\($0) \(frames[$0]!) quadros" })")
                for key in order {
                    try book.run("\(e.id) \(step.id) closed with \(key)") {
                        let memory = PhoneMemory()
                        memory.items = seen[key]!
                        let next = try MissionPlayer(e.id, memory: memory, resumes: true)
                        guard next.play.step.id == step.id else { return [] }
                        return next.fumble(seconds: 150) ? [] : ["for \(frames[key]!) frames of 1/30 s, whoever closes the app opens a step without an end: \(next.where)"]
                    }
                }
            }
        }
        book.finish("cada")
    }

    // MARK: Everywhere else

    /// The first story at each of its passages, and its end.
    func testTheFirstStory() throws {
        let book = CaseBook("historia")
        let known = SavedPhone()
        try known.open()
        let goals = known.g.world.goals
        var n = 0
        for done in 0...3 {
            for (where_, at) in [("the start", nil), ("its goal", goals[min(done, goals.count - 1)].at), ("a pier", known.g.world.ports[0].point(0))] as [(String, Vec2?)] {
                n += 1
                guard Hunt.takes(n, of: 12) else { continue }
                try book.run("first story, \(done) passages, \(where_)") {
                    var s = Save(now: 5, id: "teste")
                    if done > 0 { s.episodes[Self.story] = EpisodeProgress(missionsDone: done, completions: done / 3, firstCompletedAt: done == 3 ? 9 : nil, lastCompletedAt: done == 3 ? 9 : nil) }
                    if let at { s.current = SavedPlace(episode: Self.story, mission: min(done, 2), pos: known.g.stage!.ground.standing(near: at), heading: 2) }
                    let p = SavedPhone([saveKey: try s.text()])
                    try p.open()
                    p.wait()
                    p.begin()
                    p.look("begun")
                    // The words of the passage run while he stands there, and it closes in the middle of them.
                    for round in 0..<(Hunt.isWhole ? 4 : 2) {
                        p.run(round == 0 ? 0.1 : 3)
                        p.look("round \(round)")
                        p.close()
                        let next = SavedPhone(p.memory.items)
                        try next.open()
                        next.wait()
                        next.begin()
                        next.run(1)
                        next.look("opened again, \(round)")
                        if next.g.isFinished != (p.g.isFinished) { next.faults.append("finished \(p.g.isFinished) became \(next.g.isFinished)") }
                        p.faults += next.faults
                    }
                    p.canGo("first story")
                    return p.faults
                }
            }
        }
        book.finish("história")
    }

    /// In the boat, in the water, in the saddle, with full hands, on his bed, at night, in each town and with a mark far away, visiting and in the first story.
    func testEveryPlaceAndPosture() throws {
        let book = CaseBook("lugares")
        typealias Way = (name: String, go: (SavedPhone) throws -> Bool)
        var ways: [Way] = [
            ("in the boat", { p in p.g.put(at: Vec2(24.3, 356.4), heading: 1.5); p.run(0.4); return p.use { if case .ride = $0 { return true } else { return false } } }),
            ("rowing", { p in
                p.g.put(at: Vec2(24.3, 356.4), heading: 1.5); p.run(0.4)
                guard p.use({ if case .ride = $0 { return true } else { return false } }) else { return false }
                p.run(14) { p.g.ride?.pilot.phase == .free }
                p.run(9, y: 1)
                return p.g.ride?.isActive == true }),
            ("in deep water", { p in
                guard let deep = stride(from: 60.0, to: 400, by: 2).map({ Vec2(-60, $0) }).first(where: { p.g.world.floor($0.x, $0.z) < -2 }) else { return false }
                p.g.hero.pos = deep
                p.g.motion.reset(deep, floor: p.g.world.floor(deep.x, deep.z))
                p.run(3)
                return p.g.motion.swimming }),
            ("with a stone in his hands", { p in
                let at = p.g.hero.pos, h = p.g.hero.heading
                _ = p.g.objects!.bring(.stone, to: Vec2(at.x + 0.6 * sin(h), at.z - 0.6 * cos(h)), y: p.g.motion.y, but: at)
                p.run(0.6)
                return p.use { if case .object(.take) = $0 { return true } else { return false } } }),
            ("at night", { p in p.g.home.set(23.4); p.run(1); return true }),
            ("a moment before midnight", { p in p.g.home.set(23.9999); p.run(1); return true }),
            ("on his bed", { p in
                guard let plan = p.g.world.home?.plan else { return false }
                p.g.home.set(22)
                let at = buildingPoint(plan, 1.7, -1.1)
                p.g.put(at: at, heading: heading(from: at, to: buildingPoint(plan, HomeHouse.Bed.feet.x, HomeHouse.Bed.z)))
                p.run(0.3)
                for _ in 0..<16 where p.g.target?.label != "Deitar-se" { p.g.switchTarget(); p.run(1.0 / 30) }
                p.run(1.0 / 30, action: true)
                p.run(6)
                return p.g.bed?.isActive == true }),
            ("in the air", { p in p.run(0.5, y: 1, jump: true); return true }),
            ("in a storm", { p in p.g.climate.held = .squall; p.g.climate.jump(to: .squall); p.run(1); return true })
        ]
        for site in GalileeSite.everywhere { ways.append(("in " + site.name, { p in p.g.put(at: p.g.stage!.ground.standing(near: site.square), heading: 1); p.run(1); return true })) }
        let known = SavedPhone()
        try known.open()
        for (i, port) in known.g.world.ports.enumerated() { ways.append(("at the harbour \(i + 1)", { p in p.g.put(at: p.g.stage!.ground.standing(near: port.point(0)), heading: 1); p.run(1); return true })) }
        var reached = 0, n = 0, tried = 0
        for way in ways {
            for isVisit in [false, true] {
                n += 1
                guard Hunt.takes(n, of: 48) else { continue }
                tried += 1
                try book.run("\(way.name), \(isVisit ? "visiting" : "in the first story")") {
                    let p = SavedPhone()
                    try p.open()
                    if isVisit { p.g.visit(resume: false, now: 1) } else { p.begin() }
                    p.run(0.5)
                    let isThere = try way.go(p)
                    if isThere { reached += 1 } else { print("SALVOS não chegou:", way.name, isVisit) }
                    p.look("there")
                    p.close()
                    for isResumed in [true, false] {
                        let next = SavedPhone(p.memory.items)
                        try next.open()
                        next.wait()
                        if isResumed, next.g.canResumeVisit { next.g.visit(resume: true, now: 2) } else { next.begin() }
                        next.look("opened again")
                        next.run(1)
                        next.look("a second later")
                        next.canGo("opened again, \(isResumed)")
                        next.close()
                        p.faults += next.faults
                    }
                    return p.faults
                }
            }
        }
        XCTAssertEqual(reached, tried, "places that he did not come to")
        book.finish("lugares")
    }

    /// Closed at the page of an ending: the mission is lived, and everything opens.
    func testAtAnEnding() throws {
        let book = CaseBook("finais")
        for (n, e) in try SavedPhone.book.get().enumerated() where Hunt.takes(n, of: 16) {
            try book.run("the end of \(e.id)") {
                let p = try MissionPlayer(e.id, step: e.script.passos.count)
                _ = p.fumble(seconds: 200)
                guard p.finish(seconds: 90) else { return ["it does not end: \(p.where)"] }
                // The save of these games is called "teste".
                p.memory.items[saveKey] = try p.g.save.text()
                let next = SavedPhone(p.memory.items)
                try next.open()
                next.wait()
                if next.g.episodes?.isLived(e.id) != true { next.faults.append("it was not lived") }
                if next.g.canResumeVisit { next.g.visit(resume: true, now: 2) } else { next.begin() }
                next.run(1)
                next.look("a second later")
                next.canGo("after the end")
                return next.faults
            }
        }
        book.finish("finais")
    }
}

/// (b) From any content.
final class DamagedStoreTests: XCTestCase {
    /// A phone on which much was done: missions lived and open, healings, a jar to deliver, a day at home.
    static let known = Result { try rich() }
    private static func rich() throws -> [String: String] {
        let p = SavedPhone([saveKey: try Save(now: 5, id: "rico").text()])
        try p.open()
        p.begin()
        p.run(1)
        p.close()
        let id = p.g.save.id
        p.g.visit(resume: false, now: 1)
        p.run(20)
        _ = p.g.market?.use(p.g.market!.stations.first { $0.kind == .potter }!.id)
        _ = p.g.market?.use(p.g.market!.stations.first { $0.kind == .grains }!.id)
        p.g.pin = MapPin(at: Vec2(-40, 60), label: "Uma casa")
        p.run(1)
        p.close()
        XCTAssertTrue(p.g.rehearse("mc-sogra", step: 4))
        p.run(1)
        p.close()
        p.g.leaveEpisode()
        _ = p.g.checkpoint(now: 3)
        p.run(5)
        p.close()
        let record = EpisodeRecord(p.memory, save: id)
        record.live("mc-leproso")
        var items = p.memory.items
        // The streets remember somebody whom he healed and somebody who waits.
        let key = "gta:missoes:v1:" + id
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data((items[key] ?? "{}").utf8)) as? [String: Any], items[key] ?? "-")
        var streets = root["ruas"] as? [String: Any] ?? [:]
        streets["RoadOfMercy"] = #"{"v":1,"next":9,"pending":[7,8],"count":3,"evening":1,"healed":[{"n":1,"at":{"x":-20,"z":60},"talks":1,"gave":false}],"waiting":[{"n":2,"isHeard":true,"isKnown":true,"spot":{"at":{"x":-24,"z":70},"heading":1,"lane":{"x":-25,"z":70}}}]}"#
        root["ruas"] = streets
        items[key] = String(decoding: try JSONSerialization.data(withJSONObject: root, options: .sortedKeys), as: UTF8.self)
        return items
    }

    /// Every place in a JSON text where a value stands, and the text with something else there. A text inside of it that is JSON itself is opened as well.
    static func changed(_ text: String, _ others: (Any) -> [(String, Any)]) -> [(String, String)] {
        guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) else { return [] }
        func write(_ v: Any) -> String { String(decoding: (try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed, .sortedKeys])) ?? Data(), as: UTF8.self) }
        func walk(_ v: Any, _ path: String) -> [(String, Any)] {
            var out = others(v).map { ("\(path) = \($0.0)", $0.1) }
            if let o = v as? [String: Any] {
                for k in o.keys.sorted() {
                    out += walk(o[k]!, path + "." + k).map { change in var c = o; c[k] = change.1; return (change.0, c) }
                    var c = o
                    c[k] = nil
                    out.append((path + "." + k + " missing", c))
                }
            } else if let list = v as? [Any] {
                for i in list.indices.prefix(3) { out += walk(list[i], path + "[\(i)]").map { change in var c = list; c[i] = change.1; return (change.0, c) } }
                if let first = list.first { out.append((path + " doubled", list + [first])); out.append((path + " empty", [Any]())) }
            } else if let s = v as? String, s.hasPrefix("{"), let inner = try? JSONSerialization.jsonObject(with: Data(s.utf8)) {
                out += walk(inner, path + "{}").map { ($0.0, write($0.1)) }
            }
            return out
        }
        return walk(root, "").map { ($0.0, write($0.1)) }
    }
    private static func others(_ v: Any) -> [(String, Any)] {
        if let n = v as? NSNumber {
            if CFBooleanLike.isBool(v) { return [("2", 2), ("\"true\"", "true")] }
            _ = n
            return [("text", "7"), ("-1", -1), ("0.5", 0.5), ("99", 99), ("1e12", 1e12), ("9e18", 9.2e18), ("-1e300", -1e300)]
        }
        if v is String { return [("\"\"", ""), ("unknown", "nada"), ("a number", 5)] }
        if v is [Any] { return [("{}", [String: Any]()), ("null", NSNull())] }
        if v is [String: Any] { return [("[]", [Any]()), ("null", NSNull())] }
        return [("3", 3)]
    }

    /// In, whatever is there: the first page, on, a visit, the mission that was open.
    static func enter(_ items: [String: String], twice: Bool = false) throws -> [String] {
        let p = SavedPhone(items)
        try p.open()
        p.wait()
        if !Terrain.holds(p.g.hero.pos) { p.faults.append("he stands outside of the land at \(p.g.hero.pos)") }
        p.begin()
        p.run(0.5)
        p.look("begun")
        p.canGo("begun")
        p.close()
        if p.g.canResumeVisit {
            p.g.visit(resume: true, now: 5)
            p.look("the visit")
            p.run(0.5)
            if !Terrain.holds(p.g.hero.pos) { p.faults.append("the visit is outside of the land at \(p.g.hero.pos)") }
            p.canGo("the visit")
            p.look("in the visit")
        }
        if let open = p.g.episodes?.open {
            if !p.g.playEpisode(open.id, resumes: true) { p.faults.append("the open mission does not open") }
            p.look("the mission")
            p.run(0.7)
            p.look("in the mission")
        }
        p.close()
        guard twice else { return p.faults }
        // And once more, from what was written now.
        let next = SavedPhone(p.memory.items)
        try next.open()
        next.wait()
        return p.faults + next.faults
    }

    /// The numbers that closed the game at every start: a place or a turn that is none on any land.
    private static func isKnown(_ name: String) -> Bool {
        (name.contains("9e18") || name.contains("-1e300")) && [".current.pos", ".current.heading", "aberta.place"].contains { name.contains($0) }
    }
    func testDamagedRecords() throws {
        let book = CaseBook("estragos"), whole = try Self.known.get()
        if Hunt.isWhole { XCTAssertEqual(try Self.enter(whole), []) }
        // The records do not know each other: one damage in each of them at the same time. The save itself has the others behind it, so it goes alone.
        var lists: [String: [(String, String)]] = [:]
        for (key, text) in whole {
            var cases: [(String, String)] = [("empty", ""), ("a space", " "), ("{", "{"), ("{}", "{}"), ("[]", "[]"), ("null", "null"), ("7", "7"), ("NaN", "NaN"), ("a word", "\"nada\""), ("half", String(text.prefix(text.count / 2))),
                                             ("all but the last sign", String(text.dropLast())), ("twice", text + text), ("with NaN", text.replacingOccurrences(of: ":1,", with: ":NaN,")), ("strange letters", "\u{0}\u{FFFF}é")]
            cases += Self.changed(text, Self.others)
            lists[key] = cases.filter { $0.1 != text }
        }
        var runs: [(String, [String: String])] = lists[saveKey]!.map { ("save \($0.0)", [saveKey: $0.1]) }
        let others = lists.keys.filter { $0 != saveKey }.sorted()
        for i in 0..<(others.map { lists[$0]!.count }.max() ?? 0) {
            var items: [String: String] = [:], names: [String] = []
            for key in others where i < lists[key]!.count { items[key] = lists[key]![i].1; names.append(key.replacingOccurrences(of: "rico", with: "") + " " + lists[key]![i].0) }
            runs.append((names.joined(separator: " | "), items))
        }
        XCTAssertGreaterThan(runs.filter { Self.isKnown($0.0) }.count, 8)
        let always = [".current.heading = 9e18", ".current.pos.x = 9e18", ".aberta.place[0] = 9e18"]
        for (i, r) in runs.enumerated() where Hunt.takes(i, of: 240) || always.contains(where: { r.0.contains($0) }) { try book.run(r.0) { try Self.enter(whole.merging(r.1) { $1 }, twice: i % 5 == 0) } }
        let n = lists.values.reduce(0) { $0 + $1.count }
        book.finish("estragos, \(n) textos em \(runs.count) aberturas")
    }

    /// Places where nobody can stand: in walls, in the water, on the roofs, far outside.
    func testStrangePlaces() throws {
        let book = CaseBook("estranhos"), whole = try Self.known.get(), known = SavedPhone()
        try known.open()
        let w = known.g.world, home = w.homes[3].plan, wall = w.homes[3].walls[0]
        let hall = w.physics.halls.first?.plan
        var places = [("a wall", buildingPoint(home, wall.x, wall.z)), ("a house", Vec2(home.x, home.z)), ("the lake", Vec2(-60, 420)), ("the middle of the lake", Vec2(3000, 9000)), ("the edge", Vec2(15_359, 15_359)),
                      ("outside", Vec2(-16_000, 200)), ("far outside", Vec2(60_000, -80_000)), ("very far", Vec2(3e6, 3e6)), ("a well", Vec2(w.stalls[0].x, w.stalls[0].z))]
        if let hall { places.append(("the hall", Vec2(hall.x, hall.z))) }
        places.append(("no place at all", Vec2(9.2e18, -1e300)))
        for port in w.ports { places.append(("the water at a harbour", Vec2(port.point(0).x + 6, port.point(0).z + 6))) }
        var n = 0
        for (name, at) in places {
            for turn in [-900, 1e12] {
                n += 1
                guard Hunt.isWhole || name == "the middle of the lake" && turn > 0 else { continue }
                if Hunt.isWhole { try book.run("the first story in \(name), turned \(turn)") {
                    var s = Save(now: 1, id: "teste")
                    s.current = SavedPlace(episode: "mc-pescadores", mission: 1, pos: at, heading: turn)
                    s.episodes["mc-pescadores"] = EpisodeProgress(missionsDone: 1)
                    return try Self.enter([saveKey: s.text()])
                } }
                try book.run("the visit in \(name), turned \(turn)") {
                    var items = whole
                    let key = items.keys.first { $0.hasPrefix("gta.visit.") }!
                    items[key] = "{\"v\":1,\"pos\":{\"x\":\(at.x),\"z\":\(at.z)},\"heading\":\(turn),\"yaw\":\(turn),\"pitch\":9,\"port\":\"magdala\",\"mark\":{\"x\":\(at.x),\"z\":\(at.z),\"label\":\"Aqui\"}}"
                    return try Self.enter(items)
                }
            }
        }
        guard Hunt.isWhole else { return book.finish("lugares estranhos") }
        // Of an older game: the names of the keys of before, a mission beyond the last, and a first story of another episode.
        for (name, mission, done) in [("beyond the last", 7, 9), ("before the first done", 2, 0), ("a mission ahead", 0, 2)] {
            try book.run("the first story \(name)") {
                var s = Save(now: 1, id: "teste")
                s.current = SavedPlace(episode: "mc-pescadores", mission: mission, pos: Vec2(7, 285), heading: 1)
                s.episodes["mc-pescadores"] = EpisodeProgress(missionsDone: done)
                return try Self.enter([saveKey: s.text()])
            }
        }
        try book.run("a place in another episode") {
            var s = Save(now: 1, id: "teste")
            s.current = SavedPlace(episode: "mc-que-nao-ha", mission: 1, pos: Vec2(7, 285), heading: 1)
            s.episodes["mc-que-nao-ha"] = EpisodeProgress(missionsDone: 4)
            return try Self.enter([saveKey: s.text()])
        }
        try book.run("the village of an older version") {
            var items = whole
            for (k, v) in whole where k.hasPrefix("gta.village.r17.") { items[k] = nil; items[k.replacingOccurrences(of: "r17", with: "r16")] = v }
            return try Self.enter(items)
        }
        try book.run("nothing but the save") { try Self.enter(whole.filter { $0.key == saveKey }) }
        try book.run("everything but the save") { try Self.enter(whole.filter { $0.key != saveKey }) }
        book.finish("lugares estranhos")
    }

    /// A record that cannot be read stays as it is: it may belong to a newer game. What it holds is lost for this one, and nothing of the others.
    func testOneDamagedRecordCostsNothingOfTheOthers() throws {
        let whole = try Self.known.get()
        let id = try XCTUnwrap(whole.keys.first { $0.hasPrefix("gta.village.") }).split(separator: ".").last.map(String.init) ?? ""
        for damage in Hunt.isWhole ? ["{", "", "null", "{\"v\":1}", "{\"v\":99}"] : ["null"] {
            for key in whole.keys.sorted() where key.hasSuffix(id) && (Hunt.isWhole || key.hasPrefix("gta:missoes")) {
                var items = whole
                items[key] = damage
                let p = SavedPhone(items)
                try p.open()
                p.begin()
                p.g.visit(resume: true, now: 1)
                p.run(0.5)
                // Something for each of the records.
                let coins = p.g.life.trade.coins
                p.g.life.trade.coins = coins + 5
                p.g.life.persist()
                p.g.home.set(15)
                p.g.episodes?.record.live("mc-paes")
                p.run(1)
                p.close()
                _ = p.g.checkpoint(now: 4)
                let next = SavedPhone(p.memory.items)
                try next.open()
                next.begin()
                next.run(0.3)
                let what = "\(damage) in \(key)"
                if !key.hasPrefix("gta.village.") { XCTAssertEqual(next.g.life.trade.coins, coins + 5, what) }
                if !key.hasPrefix("gta:missoes") { XCTAssertEqual(next.g.episodes?.isLived("mc-paes"), true, what) }
                XCTAssertEqual(next.g.home.clock.hour, 15, accuracy: 0.5, what)
            }
        }
    }
}

/// What a record may hold, and what an older game wrote.
final class RecordLimitTests: XCTestCase {
    /// With every lamp lit, each record is still read.
    func testTheFullestVillageIsRead() throws {
        let p = SavedPhone()
        try p.open()
        p.begin()
        p.run(1)
        let doors = p.g.world.physics.doors.count
        XCTAssertGreaterThan(doors, 2000)
        for h in p.g.world.physics.doors.keys { p.g.life.light(h, true) }
        p.g.life.persist()
        p.close()
        let next = SavedPhone(p.memory.items)
        try next.open()
        XCTAssertEqual(next.g.life.lamps.count, doors)
    }

    /// He took a jar from the potter, and then begins a mission in which his hands are needed: the jar waits for him at the potter's, and the step ends.
    func testAMissionWithTheJarOfAnOrder() throws {
        let p = try MissionPlayer(book: SavedPhone.book.get(), "mc-leproso"), market = try XCTUnwrap(p.g.market), potter = try XCTUnwrap(market.stations.first { $0.kind == .potter }).id
        for (id, step) in [("mc-leproso", 1), ("mc-leproso", 4)].prefix(Hunt.isWhole ? 2 : 1) {
            p.g.leaveEpisode()
            p.run(0.5)
            XCTAssertTrue(market.use(potter))
            XCTAssertTrue(p.g.carrying)
            XCTAssertNotNil(market.destination)
            XCTAssertTrue(p.g.rehearse(id, step: step))
            XCTAssertFalse(p.g.carrying, "\(id) \(step)")
            XCTAssertNil(market.destination)
            XCTAssertEqual(p.g.life.notice, "O jarro da encomenda voltou para a oficina e espera por você lá.")
            // And no other one while the mission runs.
            XCTAssertFalse(market.use(potter))
            XCTAssertFalse(p.g.carrying)
            XCTAssertTrue(p.fumble(seconds: 200), "\(id): \(p.where)")
        }
        p.g.leaveEpisode()
        p.run(0.5)
        XCTAssertTrue(market.use(potter), p.g.life.notice)
        let to = try XCTUnwrap(market.destination), coins = p.g.life.trade.coins
        XCTAssertTrue(market.use(try XCTUnwrap(market.stations.firstIndex { $0 === to })))
        XCTAssertEqual(p.g.life.trade.coins, coins + 2)
        XCTAssertFalse(p.g.carrying)
    }

    /// The storage of the phone was full for a moment. What he does afterwards is written again.
    func testAWriteThatFailsIsTriedAgain() throws {
        final class FullPhone: KeyValueStore {
            var items: [String: String] = [:], isFull = false
            struct Full: Error {}
            func getItem(_ key: String) throws -> String? { items[key] }
            func setItem(_ key: String, _ value: String) throws { if isFull { throw Full() }; items[key] = value }
            func removeItem(_ key: String) throws { items[key] = nil }
        }
        let phone = FullPhone(), store = LocalSaveStore(phone)
        var save = store.load(now: 1)
        XCTAssertTrue(store.ensureProfile(save))
        phone.isFull = true
        XCTAssertFalse(store.write(save))
        phone.isFull = false
        save.episodes["mc-pescadores"] = EpisodeProgress(missionsDone: 2)
        XCTAssertTrue(store.write(save))
        XCTAssertEqual(LocalSaveStore(phone).load(now: 9).episodes["mc-pescadores"]?.missionsDone, 2)
    }

    /// An order for a table that this version of the game does not have: his hands are free, and the potter has another one for him.
    func testAnOrderForATableThatIsNotThere() throws {
        let whole = try DamagedStoreTests.known.get()
        let village = try XCTUnwrap(whole.keys.first { $0.hasPrefix("gta.village.") })
        for n in Hunt.isWhole ? [4321, 9_999_999] : [4321] {
            var items = whole
            var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(whole[village]!.utf8)) as? [String: Any]), trade = try XCTUnwrap(root["trade"] as? [String: Any])
            trade["destination"] = n
            trade["coins"] = 7
            root["trade"] = trade
            items[village] = String(decoding: try JSONSerialization.data(withJSONObject: root, options: .sortedKeys), as: UTF8.self)
            let p = SavedPhone(items)
            try p.open()
            p.begin()
            p.run(1)
            XCTAssertFalse(p.g.carrying)
            XCTAssertEqual(p.g.life.trade.coins, 7, "the rest of the village is still known")
            let market = try XCTUnwrap(p.g.market)
            XCTAssertTrue(market.use(try XCTUnwrap(market.stations.first { $0.kind == .potter }).id), p.g.life.notice)
            XCTAssertNotNil(market.destination)
        }
    }
}

/// JSONSerialization gives numbers and truth values in one class.
enum CFBooleanLike {
    static func isBool(_ v: Any) -> Bool {
        guard let n = v as? NSNumber else { return false }
        return String(cString: n.objCType) == "c" || String(cString: n.objCType) == "B"
    }
}
