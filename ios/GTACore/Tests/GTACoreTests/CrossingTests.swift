// Marcos 4:35-41 lived from the beach to the calm: the jar, the crew over the plank, the oars, the sleep in the stern, the water in the
// boat, and his word; also without the four, and left in the middle and taken up again.
import Foundation
import XCTest
@testable import GTACore

final class CrossingTests: XCTestCase {
    private func start(_ p: MissionPlayer) throws {
        try must(p.run(20) { p.offers("Chamar para a outra margem") }, p.where)
        p.press("Chamar para a outra margem")
        try must(p.reach("jarro", seconds: 40), p.where)
        try must(p.go(to: p.place("jarro"), within: 1.1, seconds: 60) { p.offers("Pegar jarro de barro") }, p.where)
        p.press("Pegar jarro de barro")
        try must(p.go(to: p.place("tabuas"), within: 1.4, seconds: 90), p.where)
        p.press("Pousar")
        try must(p.reach("embarcar", seconds: 40), p.where)
    }
    private func embark(_ p: MissionPlayer) throws {
        try must(p.go(to: CrossingAtEvening.pier, within: 0.9, seconds: 120), p.where)
        p.press("Embarcar")
        try must(p.run(60) { p.g.ride?.pilot.phase == .free }, p.where)
    }
    private func row(_ p: MissionPlayer) throws {
        try must(p.reach("largo", seconds: 40), p.where)
        let ride = p.g.ride!, to = p.place("largo")
        for _ in 0..<(30 * 120) where p.play.step.id == "largo" {
            let left = turnBetween(ride.pilot.heading, heading(from: ride.pilot.pos, to: to))
            p.run(1.0 / 30, stick: Vec2(max(-1, min(1, left * 1.6)), abs(left) < 0.9 ? 1 : 0.15))
        }
        try must(p.play.step.id == "popa", "\(p.where) \(ride.pilot.pos)")
    }
    private func rest(_ p: MissionPlayer) throws {
        try must(p.run(20) { p.offers("Entregar os remos") }, p.where)
        p.press("Entregar os remos")
        try must(p.run(30) { p.g.ride?.berth?.sleeps == true }, p.where)
        try must(p.reach("temporal", seconds: 30), p.where)
    }
    /// The bow against the waves, and the jar whenever there is something to throw out.
    private func hold(_ p: MissionPlayer, until: () -> Bool) {
        let ride = p.g.ride!
        for _ in 0..<(30 * 100) where !until() {
            let left = turnBetween(ride.pilot.heading, CrossingAtEvening.windward)
            p.run(1.0 / 30, stick: Vec2(max(-1, min(1, left * 1.6)), 0.5))
            if p.offers("Tirar água"), !p.play.hint.contains("Água no barco: 1") { p.press("Tirar água") }
        }
    }
    private func calm(_ p: MissionPlayer) throws {
        try must(p.reach("acordar", seconds: 30), p.where)
        try must(p.run(30) { p.offers("Acordar o Mestre") }, p.where)
        p.press("Acordar o Mestre")
        try must(p.reach("ordem", seconds: 50), p.where)
        try must(p.run(20) { p.offers("Repreender o vento e o mar") }, p.where)
        XCTAssertGreaterThan(p.g.climate.air.chop, 5, "the storm is over before his word")
        p.press("Repreender o vento e o mar")
        try must(p.reach("palavra", seconds: 40), p.where)
        XCTAssertLessThan(p.g.climate.air.chop, 0.8)
        XCTAssertEqual(p.g.climate.weather, .fair)
        try must(p.run(20) { p.offers("Falar aos seus") }, p.where)
        p.press("Falar aos seus")
        try must(p.finish(seconds: 80), p.where)
    }

    func testTheWholeCrossing() throws {
        let p = try MissionPlayer("mc-tempestade")
        var clock = 0.0, slept = 0.0, fullest = 0.0, wet = "", apart = 0.0
        p.each = {
            clock += 1.0 / 30
            if p.g.ride?.berth?.sleeps == true { slept += 1.0 / 30 }
            if let s = p.g.episodes?.play?.scene as? CrossingAtEvening { fullest = max(fullest, s.water) }
            // Whoever is aboard stays above the water that he floats on, and inside the boat.
            guard let ride = p.g.ride, ride.pilot.phase == .free, let crew = p.g.episodes?.street(BoatCrew.self) else { return }
            for m in crew.all {
                let q = m.pos
                if q.y < p.g.waterHeight(q.x, q.z) - 0.45 { wet = "\(m.at) \(q.y)" }
                if let f = m.friend { apart = max(apart, distance(f.pos, Vec2(q.x, q.z))) }
            }
        }
        try start(p)
        try embark(p)
        // Without the private bodies of the four, those who come along are fewer.
        if p.g.calling?[.simao] != nil { XCTAssertEqual(p.g.episodes?.street(BoatCrew.self)?.all.count, 4) }
        try row(p)
        try rest(p)
        // First across the waves, so that it fills: nothing is lost by that.
        try must(p.run(60) { p.heard.contains { $0.text.hasPrefix("O barco afunda de lado") } }, "\(p.where) \(p.play.hint)")
        XCTAssertEqual(p.play.phase, .play)
        hold(p) { p.play.step.id == "acordar" || p.play.phase == .after }
        try calm(p)
        print("RASTRO tempestade \(Int(clock)) s de jogo, dormiu \(Int(slept)) s, água \(fullest)")
        XCTAssertEqual(wet, "")
        XCTAssertLessThan(apart, 0.6)
        XCTAssertGreaterThan(slept, 30)
        XCTAssertGreaterThan(clock, 180)
        XCTAssertLessThan(clock, 480)
        for v in ["Passemos para o outro lado", "outros barquinhos", "grande tempestade de vento", "dormindo sobre uma almofada", "Cala-te, aquieta-te!", "Por que sois tão covardes", "Quem é este"] {
            XCTAssertTrue(p.heard.contains { $0.text.contains(v) }, v)
        }
        p.check()
        // He is at the oars again, the four are with him, and they leave the boat behind him.
        p.g.episodes?.closeEnd()
        XCTAssertNil(p.g.ride?.berth)
        p.run(2)
        p.press(p.g.ride!.homeward)
        try must(p.run(240) { p.g.ride?.pilot.phase == .moored }, "\(p.g.ride!.pilot.phase)")
        p.press("Desembarcar")
        try must(p.run(20) { p.g.ride?.pilot.phase == .tied }, "\(p.g.ride!.pilot.phase)")
        try must(p.go(to: Vec2(24.4, 348), within: 1, seconds: 30), "\(p.g.hero.pos)")
        try must(p.run(40) { p.g.episodes?.street(BoatCrew.self)?.all.isEmpty == true }, "nobody leaves the boat")
        for d in p.g.calling!.friends { XCTAssertNil(d.errand); XCTAssertGreaterThan(d.y, 0.3) }
    }

    /// Two fishermen of the pier go with him, and go home afterwards.
    func testItGoesOnWhereItWasLeftAndWithoutTheFour() throws {
        let memory = PhoneMemory(), first = try MissionPlayer("mc-tempestade", step: 3, memory: memory)
        try embark(first)
        try row(first)
        try rest(first)
        first.run(6)
        first.g.leaveEpisode()
        XCTAssertNil(first.g.ride?.berth)
        first.run(12)
        XCTAssertLessThan(first.g.climate.air.chop, 6)

        let p = try MissionPlayer("mc-tempestade", memory: memory, resumes: true, isAlone: true)
        XCTAssertEqual(p.play.step.id, "temporal")
        XCTAssertTrue(p.g.canStand(p.g.hero.pos), "\(p.g.hero.pos)")
        XCTAssertEqual(p.play.hint, "Embarque outra vez no segundo cais.")
        try embark(p)
        XCTAssertEqual(p.g.episodes?.street(BoatCrew.self)?.all.count, 2)
        try must(p.run(30) { p.g.ride?.berth?.sleeps == true }, p.where)
        hold(p) { p.play.step.id == "acordar" || p.play.phase == .after }
        try calm(p)
        p.check()
    }

    /// Who stopped after the word finds the lake as it was left: calm.
    func testAfterTheWordTheLakeStaysCalm() throws {
        let p = try MissionPlayer("mc-tempestade", step: 9)
        try embark(p)
        XCTAssertEqual(p.g.climate.weather, .fair)
        XCTAssertLessThan(p.g.climate.air.chop, 1.5)
        try must(p.run(20) { p.offers("Falar aos seus") }, p.where)
        XCTAssertTrue(p.run(12) { p.g.climate.swell < 0.45 }, "\(p.g.climate.swell)")
        p.press("Falar aos seus")
        try must(p.finish(seconds: 80), p.where)
    }
}
