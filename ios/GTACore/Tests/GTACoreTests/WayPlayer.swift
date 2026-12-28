// Walks through the open world as somebody with the phone in his hand would: the stick, and a finger that stays on the button. For the
// tests of what happens in the streets beside the missions.
import Foundation
import XCTest
@testable import GTACore

final class WayPlayer {
    let g: GameSimulation
    let memory: PhoneMemory
    /// Every line and every short notice that was on the screen, in order.
    private(set) var heard: [SpokenWords] = [], notices: [String] = []
    private(set) var faults: [String] = []
    var each: (() -> Void)?
    private(set) var clock = 0.0
    /// The finger is on the button.
    var isDown = false

    /// The world is open and he stands at `at`.
    init(memory: PhoneMemory = PhoneMemory(), at: Vec2? = nil, heading: Double = 0, region: Bool = false, resume: Bool = false, missions: [Episode] = []) throws {
        self.memory = memory
        g = try GameVillageTests.game(village: memory, region: region, wide: region, missions: missions)
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        if let glb = try? Repo.data("ios/oficina-privada/molde/heroi.glb") { XCTAssertTrue(g.wear(try SkinnedModel(glb: glb))) }
        g.episodes?.words = try JSONDecoder().decode(Passage.self, from: Repo.data("ios/Dados/missoes/textos/ruas.json"))
        g.visit(resume: resume, now: 1)
        if let at { g.put(at: at, heading: heading) }
    }

    var road: RoadOfMercy { g.mercy! }
    var `where`: String {
        "at \((g.hero.pos.x * 10).rounded() / 10), \((g.hero.pos.z * 10).rounded() / 10), button \(g.target?.label ?? "-"), “\(g.episodes?.line?.text ?? "")”, notice “\(g.notice)”, care \(g.care.phase)"
    }

    @discardableResult
    func run(_ seconds: Double, stick: Vec2 = Vec2(0, 0), runs: Bool = false, action: Bool = false, gesture: FreeGesture? = nil, until: () -> Bool = { false }) -> Bool {
        for i in 0..<max(1, Int(seconds * 30)) {
            if until() { return true }
            var input = GameInput()
            (input.moveX, input.moveY, input.run, input.action, input.actionHeld) = (stick.x, stick.z, runs, action && i == 0, isDown)
            if i == 0 { input.gesture = gesture }
            g.update(1.0 / 30, input, now: 1)
            _ = g.camera(portrait: true)
            clock += 1.0 / 30
            if let l = g.episodes?.line, heard.last != l { heard.append(l) }
            if !g.notice.isEmpty, notices.last != g.notice { notices.append(g.notice) }
            for p in g.stage?.people ?? [] where !(p.pos.x.isFinite && p.pos.z.isFinite && p.y.isFinite) { faults.append("\(p.name) is nowhere") }
            each?()
        }
        return until()
    }

    /// Walks there by the way that the map would show, around whoever stands in the way.
    @discardableResult
    func go(to goal: @autoclosure () -> Vec2, within d: Double = 0.6, seconds: Double = 90, runs: Bool = false, until: () -> Bool = { false }) -> Bool {
        let mesh = g.stage!.ground.mesh, end = clock + seconds
        var way: [Vec2] = [], next = 0, search = 0.0, stuck = 0.0, aside = 0.0, last = g.hero.pos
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
            stuck = distance(last, g.hero.pos) < 0.012 ? stuck + 1.0 / 30 : max(0, stuck - 0.1)
            last = g.hero.pos
            aside = stuck > 0.35 ? (Int(clock * 1.4) % 2 == 0 ? 1.1 : -1.1) : aside * 0.9
        }
        return until() || distance(g.hero.pos, goal()) < d
    }

    func offers(_ label: String) -> Bool {
        for _ in 0..<12 { if g.target?.label == label { return true }; g.switchTarget(); g.update(0, GameInput(), now: 1) }
        return g.target?.label == label
    }
    /// Turns the choice beside the button until it shows this, and presses it. With `holds` the finger stays on it.
    @discardableResult
    func press(_ label: String, holds: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        run(9) { self.offers(label) }
        XCTAssertEqual(g.target?.label, label, self.where, file: file, line: line)
        guard g.target?.label == label else { return false }
        isDown = holds
        run(1.0 / 30, action: true)
        return true
    }

    /// Everything that is needed for one of them, by the button alone: listen, then hold until it is done.
    func heal(_ e: Encounter, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(go(to: e.who.pos, within: e.story.kind == .tormented ? 2.6 : 1.5, seconds: 60), "\(e.story.kind) \(self.where)", file: file, line: line)
        run(1)
        let healed = { e.phase == .changed || e.phase == .over }
        // Among many people he may have to try from another side, like anybody.
        for turn in 0..<5 where !healed() {
            guard let s = e.next else { break }
            if turn > 1 { go(to: Vec2(e.who.pos.x + sin(Double(turn) * 2) * 1.1, e.who.pos.z - cos(Double(turn) * 2) * 1.1), within: 0.4, seconds: 6) }
            guard press(s.label, holds: true, file: file, line: line) else { return }
            XCTAssertTrue(run(26) { !self.g.care.isActive }, "\(e.story.kind) \(self.where)", file: file, line: line)
            isDown = false
        }
        XCTAssertEqual(e.phase == .changed || e.phase == .over, true, "\(e.story.kind) \(self.where)", file: file, line: line)
    }

    /// What has to hold wherever he has been.
    func check(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(faults, [], file: file, line: line)
        XCTAssertTrue(g.canStand(g.hero.pos), self.where, file: file, line: line)
        let known = g.episodes?.words?.versiculos ?? [:]
        for l in heard where l.ref != nil { XCTAssertTrue(known.values.contains { $0.contains(l.text) }, l.text, file: file, line: line) }
    }
}
