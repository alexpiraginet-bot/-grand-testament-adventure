// Marcos 6:45-52: the shore of Tabgha at dusk, the hill, and the lake at night, played with the stick and the button.
import Foundation
import XCTest
@testable import GTACore

final class WalkingOnTheLakeTests: XCTestCase {
    private func player(step: Int = 1, memory: PhoneMemory = PhoneMemory(), resumes: Bool = false, isAlone: Bool = true) throws -> MissionPlayer {
        let p = try MissionPlayer("mc-sobre-o-mar", step: step, memory: memory, resumes: resumes, region: true, isAlone: isAlone)
        // Where the prayer left him.
        if step > 1 { p.g.put(at: p.place("monte"), heading: .pi) }
        return p
    }

    func testTheWholeNight() throws {
        let p = try player(isAlone: false), g = p.g
        let four = g.calling?.present.count ?? 0
        p.press("Mandar que subam no barco")
        XCTAssertTrue(p.arrives("despedir", seconds: 70), p.where)
        // Whoever has a body stands on the boards now, and not on the bed of the lake.
        for d in g.calling?.present ?? [] { XCTAssertLessThan(distance(d.pos, boat(p)), 4.2, "\(d.name)"); XCTAssertGreaterThan(d.y, -0.35, "\(d.name)") }
        XCTAssertGreaterThanOrEqual(g.crewGear.filter { $0.shape == .oar }.count, 4, "\(four)")
        dismiss(p)
        XCTAssertTrue(p.arrives("monte"), p.where)
        climb(p)
        look(p)
        XCTAssertLessThan(distance(boat(p), p.place("barco-no-mar")), 3)
        cross(p)
        speak(p)
        aboard(p)
        land(p)
        try end(p)
        XCTAssertEqual(g.calling?.present.count ?? 0, four)
        for d in g.calling?.present ?? [] { XCTAssertLessThan(distance(d.pos, g.hero.pos), 14, "\(d.name)"); XCTAssertNil(d.errand) }
    }

    /// Without the bodies of the four, two others row. The night goes the same way from the saved place.
    func testTheNightGoesOnFromTheHill() throws {
        let memory = PhoneMemory(), first = try player(step: 6, memory: memory)
        XCTAssertEqual(first.play.step.id, "andar")
        XCTAssertEqual(first.play.stage.people.filter { $0.name.contains("remador") }.count, 2)
        shore(first)
        XCTAssertTrue(steer(first, seconds: 14, runs: true) { distance(first.g.hero.pos, self.boat(first)) < 60 }, first.where)
        XCTAssertTrue(first.g.motion.onLake, first.where)
        // The phone is put away in the middle of the lake: he begins again on land, not in the water.
        let p = try player(memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "andar")
        XCTAssertEqual(p.g.life.period, .night)
        XCTAssertGreaterThan(p.g.world.floor(p.g.hero.pos.x, p.g.hero.pos.z), -0.05, p.where)
        cross(p)
        speak(p)
        aboard(p)
        land(p)
        try end(p)
    }

    /// Whoever comes running over the dark water frightens them. They row away and wait, and calm steps put it right.
    func testRunningFrightensThem() throws {
        let p = try player(step: 6)
        shore(p)
        let before = boat(p)
        XCTAssertTrue(steer(p, seconds: 40, runs: true) { p.play.scene.hint(p.play.step) != nil }, p.where)
        XCTAssertTrue(try XCTUnwrap(p.play.scene.hint(p.play.step)).contains("devagar"))
        p.run(14)
        XCTAssertGreaterThan(distance(before, boat(p)), 12)
        XCTAssertEqual(p.play.step.id, "andar")
        XCTAssertTrue(steer(p, seconds: 60) { !p.isAt("andar") || p.play.phase != .play }, p.where)
        XCTAssertTrue(p.arrives("falar"), p.where)
    }

    /// He leaves the mission out on the lake: the water holds him until he is on land again, and then never more.
    func testNobodySinksWhenTheMissionIsLeft() throws {
        let p = try player(step: 6, isAlone: false), g = p.g
        shore(p)
        steer(p, seconds: 12) { false }
        XCTAssertTrue(g.motion.onLake)
        g.leaveEpisode()
        p.run(2)
        XCTAssertTrue(g.motion.onLake)
        XCTAssertFalse(g.motion.swimming)
        for _ in 0..<900 where g.world.floor(g.hero.pos.x, g.hero.pos.z) < 0.1 { g.yaw = heading(from: g.hero.pos, to: Vec2(-2196, 1200)); p.run(1.0 / 30, stick: Vec2(0, 1)) }
        p.run(4)
        XCTAssertEqual(g.lakeHold, .no)
        XCTAssertFalse(g.calling?.friends.contains(where: \.isAway) ?? false)
        for _ in 0..<900 where !g.motion.swimming { g.yaw = .pi; p.run(1.0 / 30, stick: Vec2(0, 1)) }
        XCTAssertTrue(g.motion.swimming, "o lago volta a ser água")
    }

    // MARK: The parts

    private func boat(_ p: MissionPlayer) -> Vec2 { let b = p.g.fleet[WalkingOnTheLake.boat]; return Vec2(b.x, b.z) }

    /// Straight over the water, where no map knows a way.
    @discardableResult
    private func steer(_ p: MissionPlayer, to goal: (() -> Vec2)? = nil, seconds: Double, runs: Bool = false, until: () -> Bool) -> Bool {
        for _ in 0..<Int(seconds * 30) {
            if until() { return true }
            p.g.yaw = heading(from: p.g.hero.pos, to: goal?() ?? boat(p))
            p.run(1.0 / 30, stick: Vec2(0, 1), runs: runs)
        }
        return until()
    }

    private func dismiss(_ p: MissionPlayer) {
        for (name, label) in [("avo", "Despedir-se dela"), ("pai", "Abençoar esta casa"), ("tecela", "Tomar a mão dela")] {
            p.press(label, on: p.who(name))
            XCTAssertTrue(p.run(20) { p.play.state.done.contains(name) || p.play.step.id != "despedir" }, p.where)
        }
    }
    private func climb(_ p: MissionPlayer) {
        XCTAssertTrue(p.go(to: p.place("monte"), within: 3, seconds: 120, runs: true), p.where)
        XCTAssertGreaterThan(p.g.motion.y, 9, "lá de cima se vê o lago")
        XCTAssertTrue(p.arrives("orar"), p.where)
        XCTAssertEqual(p.g.life.period, .sunset)
        p.press("Orar")
        XCTAssertTrue(p.arrives("ver"), p.where)
        XCTAssertEqual(p.g.life.period, .night)
    }
    private func look(_ p: MissionPlayer) {
        p.press("Olhar para o lago")
        var nearest = 1e9
        let was = p.each
        p.each = { if let e = p.play.scene.senses.eye { nearest = min(nearest, distance(Vec2(e.eye.x, e.eye.z), self.boat(p))) } }
        XCTAssertTrue(p.arrives("andar", seconds: 40), p.where)
        p.each = was
        XCTAssertLessThan(nearest, 14)
        XCTAssertGreaterThan(p.g.crewGear.filter { $0.shape == .oar }.count, 1)
    }
    private func shore(_ p: MissionPlayer) { XCTAssertTrue(p.go(to: Vec2(-2196, 1212), within: 3, seconds: 120, runs: true), p.where) }
    private func cross(_ p: MissionPlayer) {
        let g = p.g
        shore(p)
        XCTAssertTrue(steer(p, seconds: 40, runs: true) { distance(g.hero.pos, self.boat(p)) < 40 }, p.where)
        XCTAssertTrue(g.motion.onLake)
        XCTAssertFalse(g.motion.swimming || g.motion.wet)
        XCTAssertLessThan(g.world.floor(g.hero.pos.x, g.hero.pos.z), -2, "fundo")
        XCTAssertEqual(g.motion.y, g.waterHeight(g.hero.pos.x, g.hero.pos.z), accuracy: 0.05)
        XCTAssertTrue(steer(p, seconds: 40) { p.play.phase == .after || p.play.step.id != "andar" }, p.where)
        XCTAssertTrue(p.arrives("falar"), p.where)
    }
    private func speak(_ p: MissionPlayer) {
        p.run(13)
        p.press("Falar com eles")
        XCTAssertTrue(p.arrives("subir"), p.where)
        XCTAssertTrue(p.has("Marcos 6:50"))
    }
    private func aboard(_ p: MissionPlayer) {
        let g = p.g
        for _ in 0..<1800 where g.ride?.isActive != true {
            var input = GameInput()
            if !g.motion.climbing {
                g.yaw = heading(from: g.hero.pos, to: boat(p))
                (input.moveY, input.jump) = (1, g.jumpLabel == "Subir")
            }
            g.update(1.0 / 30, input, now: 1)
        }
        XCTAssertEqual(g.ride?.others.active?.id, WalkingOnTheLake.boat, p.where)
        XCTAssertTrue(p.arrives("margem"), p.where)
        XCTAssertEqual(g.climate.held, .fair, "o vento se aquietou")
        for m in g.calling?.present ?? [] { XCTAssertLessThan(distance(m.pos, boat(p)), 4.2) }
    }
    private func land(_ p: MissionPlayer) {
        let g = p.g, to = p.place("praia-do-oeste")
        for _ in 0..<5400 where p.isAt("margem") {
            guard let b = g.ride?.others.active else { break }
            let turn = turnBetween(b.heading, heading(from: Vec2(b.x, b.z), to: to))
            p.run(1.0 / 30, stick: Vec2(clamp(turn * 2, -1, 1), abs(turn) < 1 ? 1 : 0.2))
        }
        XCTAssertTrue(p.arrives("terra"), p.where)
        XCTAssertEqual(g.life.period, .morning)
        // A few more strokes, and over the side.
        for _ in 0..<600 where g.ride?.isActive == true {
            guard let b = g.ride?.others.active else { break }
            let turn = turnBetween(b.heading, heading(from: Vec2(b.x, b.z), to: to))
            if p.offers("Desembarcar") { p.press("Desembarcar"); p.run(2) } else { p.run(1.0 / 30, stick: Vec2(clamp(turn * 2, -1, 1), 0.7)) }
        }
        if g.ride?.isActive == true { p.press("Saltar na água"); p.run(2) }
        XCTAssertFalse(g.ride?.isActive ?? false, p.where)
        for _ in 0..<900 where p.isAt("terra") && distance(g.hero.pos, p.place("areia")) > 1.5 { g.yaw = heading(from: g.hero.pos, to: p.place("areia")); p.run(1.0 / 30, stick: Vec2(0, 1)) }
    }
    private func end(_ p: MissionPlayer) throws {
        let g = p.g
        XCTAssertTrue(p.finish(seconds: 70), p.where)
        p.check()
        for v in 45...52 where p.has("Marcos 6:45") || v > 47 { XCTAssertTrue(p.has("Marcos 6:\(v)"), "6:\(v)") }
        p.note("mc-sobre-o-mar")
        g.episodes?.closeEnd()
        p.run(20)
        XCTAssertTrue(g.episodes?.isLived("mc-sobre-o-mar") ?? false)
        XCTAssertTrue(g.stage?.people.contains { $0.name.hasSuffix("pescador-do-oeste") } ?? false)
        XCTAssertLessThan(distance(boat(p), p.g.episodes!["mc-sobre-o-mar"]!.at("praia-do-oeste")!), 30, "o barco fica na praia")
        XCTAssertTrue(g.crewGear.isEmpty)
        XCTAssertEqual(g.lakeHold, .no)
    }
}
