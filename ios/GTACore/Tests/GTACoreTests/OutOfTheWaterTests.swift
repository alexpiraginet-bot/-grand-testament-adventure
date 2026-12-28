// Whoever is in the water comes out of it again: into the boat of the mission from every side of it, and ashore from beside every place of a
// step. He swims as a person does: towards what he wants to reach, and when he comes to stand against something, along it.
import Foundation
import XCTest
@testable import GTACore

extension MissionPlayer {
    /// Swims or wades to a point, and aside for a while where something holds him. `presses` pulls himself up wherever the button says so.
    @discardableResult
    func strike(out goal: () -> Vec2, seconds: Double, presses: Bool, until: () -> Bool) -> Bool {
        var from = g.hero.pos, turn = 0.0, tries = 0, aside = 0.0, clock = 0.0, mark = 0.0
        while clock < seconds {
            if until() { return true }
            if clock - mark > 0.8 {
                if aside <= 0, distance(from, g.hero.pos) < 0.35 { tries += 1; turn = (tries % 2 == 0 ? -1.45 : 1.45); aside = 1.2 + 0.8 * Double((tries + 1) / 2) }
                (from, mark) = (g.hero.pos, clock)
            }
            aside -= 1.0 / 30
            if aside <= 0 { turn = 0 }
            g.yaw = heading(from: g.hero.pos, to: goal()) + turn
            var i = GameInput()
            (i.moveY, i.jump) = (1, presses && g.jumpLabel == "Subir")
            g.update(1.0 / 30, i, now: 1)
            clock += 1.0 / 30
        }
        return until()
    }
}

final class OutOfTheWaterTests: XCTestCase {
    /// Points beside a hull, at this distance from its side, with the name of the side.
    private func around(_ f: BoatPose, _ scale: Double, _ d: Double) -> [(at: Vec2, name: String)] {
        let half = Fleet.length / 2 * scale, beam = Fleet.beam / 2 * scale, c = cos(f.yaw), s = sin(f.yaw)
        func out(_ t: Double, _ side: Double) -> (Double, Double) { (t * half, side * beam * pow(max(0, 1 - t * t), 0.66)) }
        func world(_ u: Double, _ v: Double) -> Vec2 { Vec2(f.x + u * c + v * s, f.z - u * s + v * c) }
        var list = [(world(half + d, 0), "proa"), (world(-half - d, 0), "popa")]
        for t in [-0.95, -0.8, -0.5, -0.2, 0.1, 0.4, 0.7, 0.92] {
            for side in [-1.0, 1] {
                let p = out(t, side), a = out(t - 0.02, side), b = out(t + 0.02, side), l = hypot(b.0 - a.0, b.1 - a.1), n = (-(b.1 - a.1) / l * side, (b.0 - a.0) / l * side)
                list.append((world(p.0 + n.0 * d, p.1 + n.1 * d), String(format: "%.1f %@", t, side > 0 ? "boreste" : "bombordo")))
            }
        }
        return list
    }

    func testIntoTheBoatFromEverySide() throws {
        let p = try MissionPlayer("mc-sobre-o-mar", step: 9, region: true, isAlone: true), g = p.g
        XCTAssertEqual(p.play.step.id, "margem")
        func boat() -> BoatPose { g.fleet[WalkingOnTheLake.boat] }
        func middle() -> Vec2 { Vec2(boat().x, boat().z) }
        XCTAssertTrue(p.strike(out: middle, seconds: 30, presses: true) { g.ride?.isActive == true }, p.where)
        var seen = 0, turned = 0, lost: [String] = []
        for d in [0.5, 1, 2, 3.0] {
            for (at, name) in around(boat(), Fleet.plans[WalkingOnTheLake.boat].scale, d) {
                if g.ride?.isActive == true { XCTAssertTrue(p.plunge(), name) }
                p.run(0.3)
                g.put(at: at, heading: 0)
                p.run(0.2)
                XCTAssertTrue(g.motion.swimming, name)
                // Straight at the boat, and what the button says when he touches it.
                let straight = p.strike(out: middle, seconds: 0.75 + d / 1.4, presses: false) { g.jumpLabel == "Subir" }
                if straight { seen += 1 } else { print("SEM BOTAO", d, name, String(format: "a %.2f m do meio", distance(g.hero.pos, middle())), g.jumpLabel ?? "-", p.play.hint) }
                if p.strike(out: middle, seconds: 25, presses: true, until: { g.ride?.isActive == true }) { turned += 1 } else { lost.append("\(d) \(name) \(p.where) \(g.jumpLabel ?? "-")") }
            }
        }
        print("BARCO botão ao tocar", seen, "a bordo", turned, "não", lost)
        XCTAssertEqual(lost, [])
        XCTAssertEqual(seen, turned, "the button comes wherever he touches the hull, as the hint says")
    }

    /// Both ways over the side, and the way back.
    func testTheStepEndsForWhoeverFellIn() throws {
        for side in [-1.0, 1, 0] {
            let memory = PhoneMemory(), p = try MissionPlayer("mc-sobre-o-mar", step: 9, memory: memory, region: true, isAlone: true), g = p.g
            func middle() -> Vec2 { Vec2(g.fleet[WalkingOnTheLake.boat].x, g.fleet[WalkingOnTheLake.boat].z) }
            XCTAssertTrue(p.strike(out: middle, seconds: 30, presses: true) { g.ride?.isActive == true }, p.where)
            p.run(1)
            if side == 0 { XCTAssertTrue(p.offers("Saltar na água"), p.where); p.press("Saltar na água") } else {
                var i = GameInput()
                i.moveX = side
                g.update(1.0 / 30, i, now: 1)
                print("DE LADO", side, g.jumpLabel ?? "-")
                i.jump = true
                g.update(1.0 / 30, i, now: 1)
            }
            XCTAssertTrue(p.run(5) { g.motion.swimming }, p.where)
            print("NA AGUA", side, p.play.hint, g.jumpLabel ?? "-", distance(g.hero.pos, middle()))
            // Away from it, and back.
            let out = g.hero.pos
            p.strike(out: { Vec2(out.x - 40, out.z - 40) }, seconds: 8, presses: false) { false }
            XCTAssertTrue(p.strike(out: middle, seconds: 40, presses: true) { g.ride?.isActive == true }, p.where)
            let to = p.place("praia-do-oeste")
            for _ in 0..<9000 where p.isStill("margem") {
                guard let b = g.ride?.others.active else { break }
                let turn = turnBetween(b.heading, heading(from: Vec2(b.x, b.z), to: to))
                p.run(1.0 / 30, stick: Vec2(clamp(turn * 2, -1, 1), abs(turn) < 1 ? 1 : 0.2))
            }
            XCTAssertFalse(p.isStill("margem"), p.where)
            print("CUMPRIDO", side, p.where)
        }
    }

    private func tell(_ words: Any...) { FileHandle.standardOutput.write(Data((words.map { "\($0)" }.joined(separator: " ") + "\n").utf8)) }

    /// The nearest dry ground with room to stand.
    private func shore(_ g: GameSimulation, _ p: Vec2) -> Vec2? {
        let mesh = g.stage!.ground.mesh
        for r in Swift.stride(from: 1.0, through: 260, by: 1.5) {
            let n = max(12, Int(r * 1.5))
            for i in 0..<n {
                let a = 2 * .pi * Double(i) / Double(n), q = Vec2(p.x + sin(a) * r, p.z - cos(a) * r)
                if g.world.terrain.heightAt(q) > 0.25, g.world.deck(q.x, q.z) == nil, g.canStand(q), !mesh.blocked(q.x, q.z) { return q }
            }
        }
        return nil
    }
    /// Where the random player swam in the search for falls.
    private static let known = Vec2(15.26, 363.75)

    /// Points on the water around the places of a step, not two within six metres.
    private func water(_ g: GameSimulation, _ e: Episode, _ s: EpisodeStep) -> [Vec2] {
        var centers: [Vec2] = [g.hero.pos]
        if let c = g.episodes?.play?.goal { centers.append(c) }
        for name in [s.ate, s.quem] { if let name, let c = e.at(name) { centers.append(c) } }
        var list: [Vec2] = e.id == "mc-telhado" && s.id == "chegar" ? [Self.known] : []
        for r in [3.0, 6, 11, 18, 28, 45, 60] {
            for i in 0..<12 {
                let c = centers[i % centers.count], a = Double(i) * .pi / 6 + r, q = Vec2(c.x + sin(a) * r, c.z - cos(a) * r)
                if g.world.floor(q.x, q.z) < -1, g.canStand(q), !list.contains(where: { distance($0, q) < 6 }) { list.append(q) }
            }
        }
        return list
    }

    /// While a mission runs, with its people and its boats: from the water beside the place of every step he comes ashore or aboard, and there is a
    /// way on to that place. `CACADA` looks at more starts, `MISSAO` at one mission.
    func testAshoreFromBesideEveryStep() throws {
        let book = try MissionPlayer.book(), p = try MissionPlayer(book: book, "mc-telhado", region: true, isAlone: true), g = p.g
        let only = ProcessInfo.processInfo.environment["MISSAO"], mesh = g.stage!.ground.mesh, most = Hunt.isWhole ? 12 : 1
        var failed: [String] = []
        for e in book.sorted(by: { $0.script.ordem < $1.script.ordem }) where only == nil || only == e.id {
            var dry = 0, ashore = 0, aboard = 0, onward = 0, onFoot = 0, held: [String] = [], longest = 0.0, tried = 0, wet: [String] = []
            for (k, s) in e.script.passos.enumerated() where Hunt.takes(k, of: 3) {
                guard g.rehearse(e.id, step: k + 1) else { failed.append("\(e.id) \(s.id) não abre"); continue }
                p.run(0.4)
                if g.ride?.isActive == true { held.append(s.id); continue }
                let all = water(g, e, s)
                if all.isEmpty { dry += 1; continue }
                wet.append(s.id)
                let every = max(1, all.count / most)
                for (n, from) in all.enumerated() where n % every == 0 {
                    guard g.rehearse(e.id, step: k + 1), let to = shore(g, from) else { failed.append("\(e.id) \(s.id): sem praia"); continue }
                    p.run(0.2)
                    g.put(at: from, heading: 0)
                    p.run(0.1)
                    tried += 1
                    let t = g.time, name = String(format: "%@ %@: de (%.1f, %.1f)", e.id, s.id, from.x, from.z)
                    func isOut() -> Bool {
                        if g.ride?.isActive == true { return true }
                        return g.motion.standing && !g.motion.wet && !g.motion.onLake && g.world.floor(g.hero.pos.x, g.hero.pos.z) > -0.03
                    }
                    guard p.strike(out: { to }, seconds: 25 + distance(from, to) / 1.1, presses: true, until: isOut) else {
                        let at = String(format: " para (%.1f, %.1f) fica em (%.2f, %.2f) y %.2f ", to.x, to.z, g.hero.pos.x, g.hero.pos.z, g.motion.y)
                        failed.append(name + at + "\(g.jumpLabel ?? "-"), sobre a água \(g.motion.onLake)")
                        continue
                    }
                    longest = max(longest, g.time - t)
                    if g.ride?.isActive == true { aboard += 1; g.ride?.secure(); continue }
                    ashore += 1
                    guard let goal = g.episodes?.play?.goal, g.world.floor(goal.x, goal.z) > -0.05 else { onward += 1; continue }
                    let way = FootpathSearch(mesh, from: g.stage!.ground.standing(near: g.hero.pos), to: g.stage!.ground.standing(near: goal)).finish()
                    if distance(g.hero.pos, goal) < 3 || way.points.count > 1 && (way.gate != nil || distance(way.points.last!, goal) < 4) { onward += 1; continue }
                    // Close beside a wall the wide steps of the search do not fit. His legs do.
                    let landed = g.hero.pos
                    if p.go(to: g.stage!.ground.standing(near: goal), within: 4, seconds: 90) { onward += 1; onFoot += 1; continue }
                    failed.append(name + String(format: " em terra em (%.2f, %.2f), sem caminho até (%.1f, %.1f), acaba em (%.1f, %.1f), %d pontos, %d buscas", landed.x, landed.z, goal.x, goal.z, way.points.last?.x ?? 0, way.points.last?.z ?? 0, way.points.count, way.visits))
                }
            }
            tell("AGUA", e.id, "com água", wet, "sem água", dry, "a bordo", held, "partidas", tried, "em terra", ashore, "num barco", aboard, "com caminho", onward, "dos quais a pé", onFoot, String(format: "a mais demorada %.0f s", longest))
        }
        for f in failed { tell("AGUA FALHA", f) }
        XCTAssertEqual(failed, [])
    }
}
