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

    /// He heals somebody and closes the game while they still speak of it. When it opens again the healing is done.
    func testWhatIsDoneStaysDoneWhenTheGameCloses() throws {
        for (id, name) in [("mc-leproso", "homem"), ("mc-sogra", "sogra"), ("mc-mao", "homem")] {
            let all = try MissionPlayer.book().first { $0.id == id }!.script.passos
            let i = try XCTUnwrap(all.firstIndex { [.cuidar, .levantar].contains($0.tipo) && $0.quem == name }, id)
            let p = try MissionPlayer(id, step: i + 1)
            XCTAssertTrue(p.fumble(seconds: 120), p.where)
            XCTAssertTrue(p.play.phase == .after && p.play.step.id == all[i].id, p.where)
            p.g.checkpoint(now: 2)
            let q = try MissionPlayer(id, memory: p.memory, resumes: true)
            XCTAssertEqual(q.play.step.id, all[i + 1].id, id)
        }
    }

    /// He leaves one mission in the middle, begins another and leaves that one too. Neither forgets how far he came, and the end of
    /// one does not close the other.
    func testHeLeavesTwoMissionsInTheMiddle() throws {
        let p = try MissionPlayer("mc-sogra", step: 5), g = p.g
        p.run(1)
        g.leaveEpisode()
        XCTAssertTrue(g.playEpisode("mc-mao", resumes: false))
        XCTAssertTrue(g.rehearse("mc-mao", step: 4))
        g.leaveEpisode()
        for (id, step) in [("mc-sogra", 5), ("mc-mao", 4)] {
            XCTAssertEqual(g.episodes?.open(id)?.step, step, id)
            XCTAssertEqual(g.missionCards(temple: nil).first { $0.id == id }?.step, step, id)
        }
        // The same after the phone was closed, and he goes on with the first.
        g.checkpoint(now: 2)
        let q = try MissionPlayer("mc-sogra", memory: p.memory, resumes: true)
        XCTAssertEqual(q.play.number, 5)
        q.g.leaveEpisode()
        let last = q.g.episodes!["mc-mao"]!.script.passos.count
        XCTAssertTrue(q.g.rehearse("mc-mao", step: last))
        XCTAssertTrue(q.fumble(seconds: 200), q.where)
        XCTAssertTrue(q.run(40) { q.play.phase == .done }, q.where)
        XCTAssertNil(q.g.episodes?.open("mc-mao"))
        XCTAssertEqual(q.g.episodes?.open("mc-sogra")?.step, 5)
    }

    /// What is kept of an open mission can be older than its script, or damaged. The game opens, and the mission can be played.
    func testStrangeRecordsOfAnOpenMission() throws {
        let first = try MissionPlayer("mc-sogra")
        first.g.checkpoint(now: 2)
        let key = try XCTUnwrap(first.memory.items.keys.first { $0.hasPrefix("gta:missoes:v1:") }), kept = try XCTUnwrap(first.memory.items[key])
        var record = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(kept.utf8)) as? [String: Any])
        for (step, place, done) in [(-3, [0.0, 0, 0], []), (99, [], ["ninguem"]), (2, [-16.0, 245.0, 0.0], ["ninguem"]), (1, [1e9, -1e9, 7], []), (0, [3.0], ["sogra", "sogra"])] {
            record["aberta"] = ["id": "mc-sogra", "step": step, "done": done, "facts": ["outro": "x"], "place": place]
            first.memory.items[key] = String(decoding: try JSONSerialization.data(withJSONObject: record), as: UTF8.self)
            _ = first.g.episodes?.open
            let q = try MissionPlayer("mc-sogra", memory: first.memory, resumes: true)
            _ = q.g.episodes?.open
            q.run(1)
            XCTAssertTrue((0..<q.play.count).contains(q.play.state.step), "\(step)")
            XCTAssertTrue(q.g.canStand(q.g.hero.pos), "\(step) \(place) \(q.g.hero.pos)")
        }
    }

    /// Wherever a mission is taken up again, nobody of it stands in a wall, in a house whose door is shut, or on the lake.
    func testNobodyIsPutBehindAShutDoor() throws {
        let p = try MissionPlayer("mc-levi"), g = p.g, mesh = g.stage!.ground.mesh
        var wrong: [String] = []
        func isShut(_ at: Vec2) -> Bool { mesh.home(at: at).map { mesh.gateOpen?($0.id) == false && $0.id != mesh.home(at: g.hero.pos)?.id } ?? false }
        for e in g.episodes!.book {
            for (i, s) in e.script.passos.enumerated() {
                XCTAssertTrue(g.rehearse(e.id, step: i + 1))
                for seconds in [0.3, 6.0] {
                    p.run(seconds)
                    guard p.play.phase == .play, p.play.step.id == s.id else { continue }
                    for w in g.stage!.people where !w.isLeaving && !w.isCarried && w.isSolid {
                        let deep = g.world.floor(w.pos.x, w.pos.z), at = "\(e.id)/\(s.id) \(seconds)s \(w.name) \((w.pos.x * 10).rounded() / 10),\((w.pos.z * 10).rounded() / 10)"
                        // The two who are at home when he comes.
                        if isShut(w.pos), !["mc-sogra/sogra", "mc-sogra/filha"].contains(w.name) { wrong.append(at + " behind a shut door") }
                        // Whoever is laid in a bench has got out of it by then.
                        if seconds > 1, !g.stage!.ground.isFree(w.pos), !w.posture.isLow { wrong.append(at + " in a wall \(w.posture) y \(w.y - deep)") }
                        if deep < -0.6, abs(w.y - deep) < 0.2 { wrong.append(at + " in the lake \(deep)") }
                    }
                    for d in g.calling?.present ?? [] where g.ride?.isActive != true && isShut(d.pos) { wrong.append("\(e.id)/\(s.id) \(seconds)s \(d.name) behind a shut door") }
                }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    /// Every step of one mission, each after the trouble. For the search of faults only: MISSAO=mc-sogra PERTURBA=leave
    func testOneMissionWithTrouble() throws {
        let env = ProcessInfo.processInfo.environment
        guard let id = env["MISSAO"], let t = env["PERTURBA"].flatMap(Trouble.init) else { throw XCTSkip("only on request") }
        let all = try MissionPlayer.book().first { $0.id == id }!.script.passos
        for (i, s) in all.enumerated() where env["PASSO"].map({ $0 == s.id }) ?? true {
            let p = try MissionPlayer(id, step: i + 1, region: true, isAlone: env["SOZINHO"] != nil)
            guard let q = try p.meet(t) else { print("RASTRO \(id)/\(s.id) \(s.tipo) \(t) nao cabe"); continue }
            if let name = env["QUEM"] {
                var last = 0.0
                q.each = { if q.g.time - last > 3, let w = q.g.episodes?.play?[name] { last = q.g.time; print("  RASTRO \(Int(last)) s \(name) \(w.pos) vai \(w.goal.map { "\($0)" } ?? "-") \(w.speed) ele \(q.g.hero.pos) \(q.g.hero.heading) \(q.g.pace) \(q.stepID)") } }
            }
            let from = q.g.time, was = q.stepID, isOn = q.isStill(s.id)
            let ok = !isOn || q.fumble(seconds: Double(env["TEMPO"] ?? "") ?? 120)
            print("RASTRO \(id)/\(s.id) \(s.tipo) \(t) \(ok ? "passa" : "PRESO") \(Int(q.g.time - from)) s \(isOn ? "" : "ja em \(was)") \(ok ? "" : q.where) \(q.faults.prefix(2))")
            if !ok || !q.faults.isEmpty { for w in (q.g.stage?.people ?? []).filter({ $0.name.hasPrefix(id) && ($0.goal != nil || distance($0.pos, q.g.hero.pos) < 3) }).prefix(8) { print("  RASTRO \(w.name) \(w.pos) \(w.posture) vai \(w.goal.map { "\($0)" } ?? "-") preso \(w.isStuck) halted \(w.isHalted) livre \(q.g.stage!.ground.isFree(w.pos)) perto \(q.g.stage!.ground.standing(near: w.pos)) caminho \(w.goal.map { FootpathSearch(q.g.stage!.ground.mesh, from: q.g.stage!.ground.standing(near: w.pos), to: $0).finish().points.count } ?? -1) aberto \(w.goal.flatMap { q.g.stage!.ground.open(from: w.pos, toward: $0) } as Any)") } }
        }
    }
}
