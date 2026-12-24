// What players do that no mission asks for: they walk away while somebody speaks, press too early, carry things about, and come back
// in the night. Nothing of that may leave a mission without an end.
import Foundation
import XCTest
@testable import GTACore

final class InterruptedMissionTests: XCTestCase {
    /// Steps in which he only listens. He goes away in the middle of the first words, comes back much later and passes them over.
    func testWhoeverComesBackToTheWordsCanGoOn() throws {
        var checked = 0
        for e in try MissionPlayer.book() {
            for (i, s) in e.script.passos.enumerated() where s.tipo == .escutar && s.ate != nil {
                let p = try MissionPlayer(e.id, step: i + 1), g = p.g, at = p.place(s.ate!)
                guard g.ride?.isActive != true, p.run(20, until: { p.play.line != nil && p.play.clock > 1 }) else { continue }
                let back = (g.hero.pos, g.hero.heading)
                g.put(at: g.stage!.ground.standing(near: Vec2(at.x + 40, at.z)), heading: 0)
                p.run(30)
                g.put(at: back.0, heading: back.1)
                for _ in 0..<40 where p.play.phase == .play && p.play.step.id == s.id { if p.offers("Continuar") { p.run(1.0 / 30, action: true) }; p.run(1.5) }
                XCTAssertFalse(p.play.phase == .play && p.play.step.id == s.id, "\(e.id)/\(s.id) never ends: \(p.where)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 6)
    }

    /// The phone is opened again in a step in which somebody leads the way or goes after him: wherever the scene lays him, he sets out.
    func testWhoeverLeadsSetsOutAgain() throws {
        let p = try MissionPlayer("mc-levi"), g = p.g
        var led = 0
        for e in g.episodes!.book {
            for (i, s) in e.script.passos.enumerated() where s.tipo == .acompanhar {
                XCTAssertTrue(g.rehearse(e.id, step: i + 1))
                guard let who = p.play.performer(s.quem!), let to = p.play.place(s.ate!), distance(who.pos, to) > 4 else { continue }
                let from = who.pos, side = g.stage!.ground.standing(near: Vec2(from.x + 1.2 * sin(heading(from: from, to: to) + 1.6), from.z - 1.2 * cos(heading(from: from, to: to) + 1.6)))
                g.put(at: side, heading: 0)
                XCTAssertTrue(p.run(25) { !p.isStill(s.id) || distance(p.play.performer(s.quem!)!.pos, from) > 2.5 }, "\(e.id)/\(s.id): \(s.quem!) stays at \(who.pos)")
                led += 1
            }
        }
        XCTAssertGreaterThan(led, 6)
    }

    /// Every step of one mission, each after the trouble. For the search of faults only: MISSAO=mc-sogra PERTURBA=leave
    func testOneMissionWithTrouble() throws {
        let env = ProcessInfo.processInfo.environment
        guard let id = env["MISSAO"], let t = env["PERTURBA"].flatMap(Trouble.init) else { throw XCTSkip("only on request") }
        let all = try MissionPlayer.book().first { $0.id == id }!.script.passos
        for (i, s) in all.enumerated() where env["PASSO"].map({ $0 == s.id }) ?? true {
            let p = try MissionPlayer(id, step: i + 1, region: true, isAlone: env["SOZINHO"] != nil)
            guard let q = try p.meet(t) else { print("RASTRO \(id)/\(s.id) \(s.tipo) \(t) nao cabe"); continue }
            let from = q.g.time, was = q.stepID, isOn = q.isStill(s.id)
            let ok = !isOn || q.fumble(seconds: Double(env["TEMPO"] ?? "") ?? 120)
            print("RASTRO \(id)/\(s.id) \(s.tipo) \(t) \(ok ? "passa" : "PRESO") \(Int(q.g.time - from)) s \(isOn ? "" : "ja em \(was)") \(ok ? "" : q.where) \(q.faults.prefix(2))")
            if !ok || !q.faults.isEmpty { for w in (q.g.stage?.people ?? []).filter({ $0.name.hasPrefix(id) && ($0.goal != nil || distance($0.pos, q.g.hero.pos) < 3) }).prefix(8) { print("  RASTRO \(w.name) \(w.pos) \(w.posture) vai \(w.goal.map { "\($0)" } ?? "-") preso \(w.isStuck) halted \(w.isHalted) livre \(q.g.stage!.ground.isFree(w.pos)) perto \(q.g.stage!.ground.standing(near: w.pos)) caminho \(w.goal.map { FootpathSearch(q.g.stage!.ground.mesh, from: q.g.stage!.ground.standing(near: w.pos), to: $0).finish().points.count } ?? -1) aberto \(w.goal.flatMap { q.g.stage!.ground.open(from: w.pos, toward: $0) } as Any)") } }
        }
    }
}
