// Plays a mission as somebody with the phone in his hand would: the stick, the button and nothing else. For the tests of missions.
//   let p = try MissionPlayer("mc-sogra")
//   XCTAssertTrue(p.go(to: p.place("porta")))
//   p.press("Tomar pela mão")
//   XCTAssertTrue(p.reach("mesa"), p.where)
import Foundation
import XCTest
@testable import GTACore

/// Remembers like the storage of the phone. The same one in two games is the same phone opened twice.
final class PhoneMemory: KeyValueStore {
    var items: [String: String] = [:]
    func getItem(_ key: String) throws -> String? { items[key] }
    func setItem(_ key: String, _ value: String) throws { items[key] = value }
    func removeItem(_ key: String) throws { items[key] = nil }
}

final class MissionPlayer {
    let g: GameSimulation
    let memory: PhoneMemory
    /// Every line that was on the screen, in order.
    private(set) var heard: [SpokenWords] = []
    private(set) var faults: [String] = []
    /// Called after each step of the game.
    var each: (() -> Void)?
    /// The way around something that lies between him and where he swims to: the nearest he has come, how often he was held, and how he goes until when.
    var detour = (nearest: Double.infinity, tries: 0, turn: 0.0, until: 0.0)
    private var clock = 0.0

    static let folder = Repo.root.appendingPathComponent("ios/Dados/missoes")
    /// Every mission of the folder. A file that breaks a rule is an error of the test, not a hole in the list.
    static func book() throws -> [Episode] {
        var wrong: [String] = []
        let all = Episode.all(in: folder) { wrong.append("\($0)") }
        XCTAssertEqual(wrong, [], "ios/Dados/missoes")
        return all
    }

    /// Opens the world and the mission, as the page of the missions does. `step` begins at a later one, everything before it done.
    /// The land is the wide one of the app; `region: false` is the first village alone.
    /// The four are with him when this machine has their private bodies, and never when `isAlone`: a mission has to work without them.
    convenience init(_ id: String, step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, region: Bool = true, isAlone: Bool = false) throws {
        try self.init(book: Self.book(), id, step: step, memory: memory, resumes: resumes, region: region, isAlone: isAlone)
    }
    init(book: [Episode], _ id: String, step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, region: Bool = true, isAlone: Bool = false) throws {
        self.memory = memory
        g = try GameVillageTests.game(village: memory, region: region, wide: region, missions: book)
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        if !isAlone { g.gather(Dictionary(uniqueKeysWithValues: Disciple.Name.allCases.compactMap { n in (try? DiscipleTests.model(n.rawValue)).map { (n, $0) } })) }
        if let glb = try? Repo.data("ios/oficina-privada/molde/heroi.glb") { XCTAssertTrue(g.wear(try SkinnedModel(glb: glb))) }
        if step > 1 { XCTAssertTrue(g.rehearse(id, step: step), id) } else { XCTAssertTrue(g.playEpisode(id, resumes: resumes), id) }
    }

    var play: EpisodePlay { g.episodes!.play! }
    /// Which step is open, for messages.
    var `where`: String {
        guard let p = g.episodes?.play else { return "no mission" }
        return "\(p.step.id) \(p.phase) at \((g.hero.pos.x * 10).rounded() / 10), \((g.hero.pos.z * 10).rounded() / 10), button \(g.target?.label ?? "-"), “\(p.line?.text ?? "")”"
    }
    func place(_ name: String) -> Vec2 { play.place(name)! }
    func who(_ name: String) -> StagedPerson { play[name]! }

    /// Lets the game run, with the stick where it is told. True as soon as `until` holds.
    @discardableResult
    func run(_ seconds: Double, stick: Vec2 = Vec2(0, 0), runs: Bool = false, action: Bool = false, until: () -> Bool = { false }) -> Bool {
        for i in 0..<max(1, Int(seconds * 30)) {
            if until() { return true }
            var input = GameInput()
            (input.moveX, input.moveY, input.run, input.action) = (stick.x, stick.z, runs, action && i == 0)
            g.update(1.0 / 30, input, now: 1)
            _ = g.camera(portrait: true)
            clock += 1.0 / 30
            if let l = g.episodes?.play?.line, heard.last?.text != l.text { heard.append(l) }
            for p in g.stage?.people ?? [] where !(p.pos.x.isFinite && p.pos.z.isFinite && p.y.isFinite) { faults.append("\(p.name) is nowhere") }
            each?()
        }
        return until()
    }

    /// Walks there by the way that the map would show, stick forward and eyes ahead, around whoever stands in the way.
    @discardableResult
    func go(to goal: @autoclosure () -> Vec2, within d: Double = 0.6, seconds: Double = 90, runs: Bool = false, until: () -> Bool = { false }) -> Bool {
        let mesh = g.stage!.ground.mesh
        var way: [Vec2] = [], next = 0, search = 0.0, stuck = 0.0, aside = 0.0, last = g.hero.pos
        let end = clock + seconds
        while clock < end {
            if until() || distance(g.hero.pos, goal()) < d { return true }
            search -= 1.0 / 30
            if search <= 0 || next >= way.count {
                way = FootpathSearch(mesh, from: g.hero.pos, to: goal()).finish().points
                if way.count < 2 { way = [g.hero.pos, goal()] }
                (next, search) = (1, 2.5)
            }
            while next < way.count - 1, distance(g.hero.pos, way[next]) < 0.45 { next += 1 }
            g.yaw = heading(from: g.hero.pos, to: way[min(next, way.count - 1)]) + aside
            run(1.0 / 30, stick: Vec2(0, 1), runs: runs)
            // Somebody in the way: a little to one side, then to the other, with time to turn that way.
            stuck = distance(last, g.hero.pos) < 0.012 ? stuck + 1.0 / 30 : max(0, stuck - 0.1)
            last = g.hero.pos
            aside = stuck > 0.35 ? (Int(clock * 0.6) % 2 == 0 ? 1.1 : -1.1) : aside * 0.9
        }
        return until() || distance(g.hero.pos, goal()) < d
    }

    /// Lets go of the stick until he stands. What the button offers changes while he still walks out his last step.
    func stand() {
        var last = Vec2(.infinity, 0)
        run(1.5) { defer { last = self.g.hero.pos }; return distance(last, self.g.hero.pos) < 0.002 }
    }

    /// Turns the choice beside the button until it shows this, and presses it.
    @discardableResult
    func press(_ label: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        stand()
        run(6) { self.offers(label) }
        for _ in 0..<12 where g.target?.label != label { g.switchTarget(); run(1.0 / 30) }
        XCTAssertEqual(g.target?.label, label, self.where, file: file, line: line)
        guard g.target?.label == label else { return false }
        run(1.0 / 30, action: true)
        return true
    }
    func offers(_ label: String) -> Bool {
        for _ in 0..<10 { if g.target?.label == label { return true }; g.switchTarget(); g.update(0, GameInput(), now: 1) }
        return g.target?.label == label
    }

    /// Until this step is open. It reads the words at the pace of the game.
    func reach(_ step: String, seconds: Double = 60) -> Bool { run(seconds) { self.play.step.id == step && self.play.phase == .play } }
    /// Until the mission is over.
    func finish(seconds: Double = 60) -> Bool { run(seconds) { self.play.phase == .done } }

    /// What every mission must keep, checked at the end of its test.
    func check(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(faults, [], file: file, line: line)
        XCTAssertTrue(g.canStand(g.hero.pos) || g.ride?.isActive == true, self.where, file: file, line: line)
        // Every verse that was shown is the text of the Bible, whole or an unbroken part of it.
        let known = play.episode.passage.versiculos
        for l in heard where l.ref != nil { XCTAssertTrue(known.values.contains { $0.contains(l.text) }, l.text, file: file, line: line) }
        XCTAssertTrue(heard.contains { $0.ref != nil }, "a mission without its passage", file: file, line: line)
    }
}
