// People who play without knowing the game: they push the stick, turn the picture, press what is offered and jump. Nothing tells them the way.
// In the suite two of them play for a short time. For a long hunt: JOGADORES=<first seed>,<players>,<seconds of play each>.
// JOGADORES_EM=<x>,<z> begins each of them within five metres of a place.
import Foundation
import XCTest
@testable import GTACore

final class RoamingPlayer {
    enum Habit: Int, CaseIterable { case sticks, runs, touches, travels }

    let g: GameSimulation, habit: Habit
    /// What went wrong, with its place. The same thing at the same place is written once.
    private(set) var found: [String] = []
    private(set) var walked = 0.0, places: Set<String> = [], worst = 0.0
    private var known: Set<String> = [], random: PlayerDice, clock = 0.0
    private var isSuspect = false
    private var last: Vec2, eye: Point3?, idle = 0.0, unseen = 0.0, shut = 0.0, tried: [(at: Vec2, time: Double)] = [], mission: Int, pressed = "-", pressedAt = -9.0

    init(_ g: GameSimulation, _ habit: Habit, seed: UInt64) {
        (self.g, self.habit, random, last, mission) = (g, habit, PlayerDice(seed), g.hero.pos, g.missions.mission)
    }

    private var isLed: Bool {
        g.rest.isActive || g.bed?.isActive == true || g.care.isActive || g.animals?.trip.isActive == true || g.ride?.isActive == true || g.roofs.isActive
            || g.isAboveStreet || g.motion.climbing || g.missions.phase == .line || g.isHolding
    }

    private func note(_ kind: String, _ text: @autoclosure () -> String) {
        let p = g.hero.pos
        guard known.insert("\(kind) \(Int(p.x / 3)) \(Int(p.z / 3))").inserted else { return }
        found.append("\(kind) | \(habit) | " + String(format: "%.1f s em (%.2f, %.2f) y %.2f rumo %.0f", clock, p.x, p.z, g.motion.y, g.yaw * 180 / .pi) + " | \(text()) | botão \(pressed) há \(String(format: "%.1f", clock - pressedAt)) s")
        if ProcessInfo.processInfo.environment["JOGADORES_VER"] != nil { print("ESTADO", found.last ?? ""); describe() }
    }

    /// What is around him, for whoever looks into a finding.
    private func describe() {
        let m = g.motion, p = g.hero.pos, y = m.y
        print("ESTADO", "pé", m.standing, "nada", m.swimming, "molhado", m.wet, "sobe", m.climbing, String(format: "y %.3f chão %.3f terreno %.3f", y, g.world.floor(p.x, p.z), g.world.terrain.heightAt(p)), g.missions.phase, "mãos", g.hasFreeHands, "conduzido", isLed, "casa", g.world.physics.home(at: p)?.id ?? -1, String(format: "braço %.2f lado %.2f idle %.1f, olho (%.2f %.2f %.2f)", g.boom.x, g.detour.aside.x, g.lookIdle, eye?.x ?? 0, eye?.y ?? 0, eye?.z ?? 0))
        for o in g.world.physics.solids(at: p.x, p.z) { if let c = contact(p.x, p.z, o, bodyRadius + 0.05), o.top > y - 0.1, o.bottom < y + bodyHeight + 0.2 { print("ESTADO    sólido", String(format: "de %.2f a %.2f, centro (%.2f %.2f) meio (%.2f %.2f) giro %.2f, toca (%.3f %.3f)", o.bottom - y, o.top - y, o.x, o.z, o.hx, o.hz, o.rot, c.x, c.z), "solto", o.isLoose) } }
        for r in g.people?.crowd.people ?? [] where distance(r.pos, p) < 1.2 { print("ESTADO    gente a", distance(r.pos, p)) }
        for a in g.animals?.animals ?? [] where distance(a.pos, p) < 2.6 { print("ESTADO    bicho", a.kind, String(format: "a %.2f m em (%.2f %.2f)", distance(a.pos, p), a.pos.x, a.pos.z)) }
        for o in g.objects?.current ?? [] where hypot(o.position.x - p.x, o.position.z - p.z) < 1.4 {
            print("ESTADO    coisa", o.kind, "presa", o.anchored, "na mão", o.carried, String(format: "a %.2f m, y %.2f, meio (%.2f %.2f %.2f)", hypot(o.position.x - p.x, o.position.z - p.z), o.position.y - y, o.half.x, o.half.y, o.half.z))
        }
        print("ESTADO    passos", (0..<8).map { k in
            let a = Double(k) * .pi / 4, q = g.world.physics.moveBody(p, dx: sin(a) * 0.15, dz: -cos(a) * 0.15, feetY: y, grounded: true)
            return String(format: "%d: %.2f/%.2f", k * 45, distance(q, p), g.world.physics.supportAt(p.x + sin(a) * 0.15, p.z - cos(a) * 0.15, feetY: y, grounded: true) - y)
        }.joined(separator: "  "))
    }

    func play(_ seconds: Double) {
        let dt = 1.0 / 30, end = clock + seconds
        var stick = Vec2(0, 1), left = 0.0, turn = 0.0, stood = 0.0
        while clock < end {
            left -= dt
            if left <= 0 {
                left = habit == .sticks ? 4.2 : random.next(in: 0.8...5)
                turn = 0
                switch habit {
                case .sticks:
                    let a = Double(Int(random.next(in: 0...7.99))) * .pi / 4
                    stick = random.next(in: 0...1) < 0.55 ? Vec2(random.next(in: -0.1...0.1), 0.99) : Vec2(sin(a), cos(a))
                default:
                    stick = random.next(in: 0...1) < 0.12 ? Vec2(0, 0) : Vec2(random.next(in: -0.35...0.35), 0.92)
                    if random.next(in: 0...1) < 0.6 { turn = random.next(in: -1.6...1.6) }
                }
            }
            // Against something for a while: like anybody he turns another way.
            if stood > 1.6 { stood = 0; left = random.next(in: 1...3); turn = random.next(in: 1...2.6) * (random.next(in: 0...1) < 0.5 ? -1 : 1); if habit == .sticks { let a = random.next(in: 0...6.28); stick = Vec2(sin(a), cos(a)); turn = 0 } }
            var i = GameInput()
            (i.moveX, i.moveY, i.run) = (stick.x, stick.z, hypot(stick.x, stick.z) > 0.95 || habit == .runs)
            if turn != 0 { let step = max(-2.6 * dt, min(2.6 * dt, turn)); turn -= step; i.lookX = step / (1.6 * g.sensitivity / 100 * 0.0042); if abs(turn) < 0.01 { turn = 0 } }
            if habit == .touches || habit == .travels {
                if random.next(in: 0...1) < 0.006 { i.jump = true }
                if random.next(in: 0...1) < 0.02 { g.switchTarget() }
                if let t = g.target, random.next(in: 0...1) < 0.03 { i.action = true; (pressed, pressedAt) = (t.label, clock) }
                i.actionHeld = clock - pressedAt < 4 && random.next(in: 0...1) < 0.98
            }
            let t0 = uptime()
            _ = g.update(dt, i, now: 1)
            let pose = g.camera(portrait: true, aspect: 0.46)
            worst = max(worst, (uptime() - t0))
            clock += dt
            let moved = distance(last, g.hero.pos)
            stood = hypot(stick.x, stick.z) > 0.5 && moved < 0.3 * dt ? stood + dt : 0
            watch(pose, i, moved, dt)
            if isSuspect { isSuspect = false; probe() }
        }
    }

    /// Whether he is held for good. As people try it: the stick to each of eight sides, then the picture turned with a finger to each of twelve and
    /// straight on, two and a half seconds each, and all of it again with a jump. In a corner the camera stands on the open side, and straight on is
    /// always the wall: nobody is held there who can pull the stick back.
    private func probe() {
        let from = g.hero.pos
        var best = 0.0
        for k in 0..<40 where best < 1 {
            let way = k % 20, a = Double(way) * .pi / 4
            var left = way < 8 ? 0 : Double(way - 8) * .pi / 6 - .pi
            for f in 0..<75 where best < 1 {
                var i = GameInput()
                (i.moveX, i.moveY) = way < 8 ? (sin(a), cos(a)) : (0, 1)
                (i.run, i.jump) = (true, k >= 20 && f == 3)
                if abs(left) > 0.01 { let step = clamp(left, -0.09, 0.09); left -= step; i.lookX = step / (1.6 * g.sensitivity / 100 * 0.0042) }
                _ = g.update(1.0 / 30, i, now: 1)
                _ = g.camera(portrait: true, aspect: 0.46)
                best = max(best, distance(from, g.hero.pos))
            }
            clock += 2.5
        }
        if best < 1 { note("PRESO", String(format: "nem o direcional nem o dedo, andando ou pulando, sai de %.1f m", best)) }
        (last, eye, tried) = (g.hero.pos, nil, [])
    }

    private func watch(_ pose: CameraPose, _ i: GameInput, _ moved: Double, _ dt: Double) {
        let p = g.hero.pos, floor = g.world.floor(p.x, p.z)
        guard p.x.isFinite, p.z.isFinite, g.motion.y.isFinite, pose.eye.x.isFinite, pose.eye.y.isFinite, pose.eye.z.isFinite else { note("NUMERO", "posição ou câmera sem valor"); return }
        walked += min(moved, 1)
        places.insert("\(Int(p.x / 20)) \(Int(p.z / 20))")
        if moved > 0.6 { note("SALTO", String(format: "%.1f m num quadro, de (%.2f, %.2f), conduzido %@", moved, last.x, last.z, isLed ? "sim" : "não")) }
        if g.missions.mission != mission {
            let goal = g.world.goals[mission].at
            if distance(goal, p) > 30, !g.isShore(p) || g.world.terrain.heightAt(p) > 0.6 { note("MISSAO", String(format: "missão %d cumprida a %.0f m do lugar", mission + 1, distance(goal, p))) }
            mission = g.missions.mission
        }
        if !isLed, g.motion.standing, !g.motion.swimming, g.motion.y < floor - 0.4 { note("AFUNDOU", String(format: "pés em %.2f, chão em %.2f", g.motion.y, floor)) }
        // The body itself in a wall, not only its shoulder on something low.
        let y = g.motion.y, deep = isLed || g.motion.swimming ? 0 : g.world.physics.solids(at: p.x, p.z).filter { $0.top > y + bodyStep + 0.02 && $0.bottom < y + bodyHeight - 0.05 }
            // A tray that he pushes may lie between his feet.
            .compactMap { o in contact(p.x, p.z, o, bodyRadius).map { hypot($0.x, $0.z) - (o.isLoose ? 0.45 : 0) } }.max() ?? 0
        shut = deep > 0.05 ? shut + dt : 0
        if shut > 1 { note("DENTRO", String(format: "%.2f m dentro de algo sólido há 1 s", deep)) }
        // In the picture.
        idle = i.lookX == 0 ? idle + dt : 0
        unseen = !isLed && g.heroSeen < 0.5 && idle > 1 && moved < 0.6 * dt ? unseen + dt : 0
        if unseen > 1.5 { note("SUMIU", String(format: "fora da imagem há 1,5 s, braço da câmera %.2f m", g.boom.x)) }
        let below = g.world.floor(pose.eye.x, pose.eye.z)
        if !g.motion.swimming, !g.motion.onLake, pose.eye.y < below - 0.05 { note("CAMERA", String(format: "olho %.2f m abaixo do chão", below - pose.eye.y)) }
        if let eye, moved < 0.6, !isLed, (pose.eye - eye).size > 2.6, clock - pressedAt > 0.2 { note("CORTE", String(format: "a câmera pulou %.1f m num quadro", (pose.eye - eye).size)) }
        eye = pose.eye
        // Held: many ways tried in fifteen seconds, and never a metre away.
        if hypot(i.moveX, i.moveY) > 0.5, !isLed { tried.append((p, clock)) } else if isLed { tried = [] }
        tried.removeAll { clock - $0.time > 15 }
        if let from = tried.first, clock - from.time > 14.5, tried.count > 330, !tried.contains(where: { distance($0.at, from.at) > 1 }) { isSuspect = true; tried = [] }
        last = p
    }
}

/// The same seed is the same player, so that whatever he finds can be found again.
struct PlayerDice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next(in r: ClosedRange<Double>) -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return r.lowerBound + (r.upperBound - r.lowerBound) * Double(state >> 11) / Double(1 << 53)
    }
}

final class RoamingPlayersTests: XCTestCase {
    func testNobodyIsHeldLostOrMovedByAccident() throws {
        let words = (ProcessInfo.processInfo.environment["JOGADORES"] ?? "").split(separator: ",").compactMap { Int($0) }
        let isHunt = words.count == 3, first = isHunt ? words[0] : 1, count = isHunt ? words[1] : 2, seconds = isHunt ? Double(words[2]) : 40
        let g = try GameVillageTests.game(region: true, wide: true)
        g.bring([(AnimalKind.chicken, "galinha"), (.donkey, "jumento")].compactMap { kind, name in
            (try? Repo.data("ios/PrivateAssets/\(name)-512.glb")).flatMap { try? AnimalModel(kind, glb: $0) }
        })
        var all: [String] = []
        for seed in first..<(first + count) {
            var random = PlayerDice(UInt64(seed) + 7_000)
            let habit = RoamingPlayer.Habit(rawValue: seed % 4)!
            g.restart(now: 1)
            var from = "início"
            let near = (ProcessInfo.processInfo.environment["JOGADORES_EM"] ?? "").split(separator: ",").compactMap { Double($0) }
            if near.count == 2, let ground = g.stage?.ground {
                let a = random.next(in: 0...6.28), r = random.next(in: 0.5...5)
                g.put(at: ground.standing(near: Vec2(near[0] + sin(a) * r, near[1] + cos(a) * r)), heading: random.next(in: 0...6.28)); from = "perto"
            } else if habit == .travels, let towns = g.world.galilee?.towns, !towns.isEmpty {
                // Somewhere in one of the towns, or on the way between two of them.
                let a = towns[Int(random.next(in: 0...(Double(towns.count) - 0.01)))]
                let p = Vec2(a.center.x + random.next(in: -90...90), a.center.z + random.next(in: -90...90))
                if let ground = g.stage?.ground { g.put(at: ground.standing(near: p), heading: random.next(in: 0...6.28)); from = a.site.name }
            }
            let p = RoamingPlayer(g, habit, seed: UInt64(seed))
            p.play(seconds)
            all += p.found
            if isHunt {
                for f in p.found { print("ACHADO", seed, from, "|", f) }
                print("JOGOU", seed, habit, from, String(format: "%.0f s, andou %.0f m, %d lugares, pior quadro %.0f ms, fim (%.1f, %.1f)", seconds, p.walked, p.places.count, p.worst * 1000, g.hero.pos.x, g.hero.pos.z))
            }
        }
        if !isHunt { XCTAssertEqual(all, []) }
    }
}
