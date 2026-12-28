// Somebody who knows nothing of a mission: he reads the button, goes to the mark and presses what is offered. With him every step can
// be tried after somebody walked off, slept, closed the game or picked something up in the middle of it.
import Foundation
import XCTest
@testable import GTACore

/// What happens to him in the middle of a step.
enum Trouble: String, CaseIterable {
    case none, leave, reopen, faraway, night, storm, loaded, impatient, asleep, overboard, roof, donkey
}

extension MissionPlayer {
    /// The mission is still at this step.
    func isStill(_ id: String) -> Bool { stepID == id && g.episodes?.play?.phase == .play }

    /// Presses whatever the mission offers here, each time the next one. False when it offers nothing but its words.
    private func takeAnOffer(_ turn: Int) -> Bool {
        func own() -> GameSimulation.Action? { if case .scene(let id)? = g.target?.action, id.hasPrefix("m:"), id != "m:seguir" { return g.target?.action } else { return nil } }
        stand()
        var seen: [GameSimulation.Action] = []
        for _ in 0..<10 {
            if let a = own(), !seen.contains(a) { seen.append(a) }
            g.switchTarget()
            run(1.0 / 30)
        }
        guard !seen.isEmpty else { return false }
        let wish = seen[turn % seen.count]
        for _ in 0..<12 where own() != wish { g.switchTarget(); run(1.0 / 30) }
        guard own() == wish else { return false }
        run(1.0 / 30, action: true)
        run(0.5)
        run(14) { self.g.care.isActive == false }
        return true
    }
    /// Turns the button until it does this.
    func use(_ fits: (GameSimulation.Action) -> Bool) -> Bool {
        for _ in 0..<12 {
            if let a = g.target?.action, fits(a) { run(1.0 / 30, action: true); run(0.6); return true }
            g.switchTarget()
            run(1.0 / 30)
        }
        return false
    }

    /// Lives the open step as a stranger would. False when it is still open after that time.
    func fumble(seconds: Double = 120) -> Bool {
        let id = stepID, end = g.time + seconds
        var turn = 0, stuck = 0
        while isStill(id), g.time < end {
            turn += 1
            let p = play
            if g.care.isActive { run(0.3); continue }
            if g.bed?.isActive == true || g.rest.isActive && !g.rest.isOwn { run(0.5, stick: Vec2(0, 1)); continue }
            if g.animals?.trip.isActive == true { _ = use { if case .animal = $0 { return true } else { return false } }; run(1); continue }
            if g.isAboveStreet || g.roofs.isActive, p.step.tipo != .subir { _ = use { if case .roof = $0 { return true } else { return false } }; run(2); continue }
            if !p.choices.isEmpty { g.choose(p.choices[turn % p.choices.count].id); run(0.8); continue }
            // In somebody else's boat he rows to his own, and goes over the side there.
            if let ride = g.ride, ride.others.active != nil, let far = ride.strayed?.at, distance(far, g.hero.pos) < 9 { plunge(); swim(to: far, seconds: 6); continue }
            // The boat that he left on the lake: he swims to it, from the beach as well.
            if g.ride?.isActive != true, let at = p.goal, let far = g.ride?.strayed?.at, distance(at, far) < 3 { swim(to: at, seconds: 3); continue }
            if g.motion.swimming, let at = p.goal { swim(to: at, seconds: 3); continue }
            if takeAnOffer(turn) { continue }
            if let ride = g.ride, ride.isActive || p.step.tipo == .navegar || p.step.tipo == .cena && g.target.map({ $0.label == "Embarcar" }) == true {
                if !ride.isActive { if use({ if case .ride = $0 { return true } else { return false } }) { run(12) { ride.pilot.phase == .free }; continue } }
                else if let at = p.goal {
                    for _ in 0..<90 where isStill(id) {
                        let left = turnBetween(ride.pilot.heading, heading(from: ride.pilot.pos, to: at))
                        run(1.0 / 30, stick: Vec2(max(-1, min(1, left * 1.6)), abs(left) < 0.9 ? 1 : 0.15))
                    }
                    continue
                }
            }
            let hand = g.objects?.hands
            if p.step.tipo == .levar {
                if hand?.carrying != true, let at = p.goal, distance(at, g.hero.pos) < 1.45 {
                    stand()
                    g.hero.heading = heading(from: g.hero.pos, to: at)
                    if use({ if case .object(.take) = $0 { return true } else { return false } }) { continue }
                } else if hand?.carrying == true, p.step.quem == nil, let at = p.goal, distance(at, g.hero.pos) < 1.3 {
                    if use({ $0 == .object(.place) }) { run(1.5); continue }
                }
            } else if p.step.tipo == .cena, hand?.carrying != true, use({ if case .object(.take(let i)) = $0 { return self.g.objects![i].kind != .stone } else { return false } }) {
                continue
            } else if hand?.carrying == true, turn % 3 == 0, use({ $0 == .object(.place) }) { run(1); continue }
            let before = g.hero.pos
            // Whom he looks for he sees, and asks one after the other.
            let sought = p.step.tipo != .procurar ? [] : ([p.step.quem!] + p.step.alvos.map(\.quem)).compactMap { p[$0] }.filter { !p.state.done.contains(String($0.name.dropFirst(p.episode.id.count + 1))) }
            if !sought.isEmpty { let who = sought[turn % sought.count]; go(to: who.pos, within: 1.3, seconds: 25) { !self.isStill(id) }; stand(); g.hero.heading = heading(from: g.hero.pos, to: who.pos); run(0.3); _ = takeAnOffer(0) }
            else if let at = p.goal, distance(at, before) > 0.9 { go(to: self.g.episodes?.play?.goal ?? at, within: 0.9, seconds: 3) { !self.isStill(id) } } else { run(1) { !self.isStill(id) } }
            stuck = distance(before, g.hero.pos) < 0.4 ? stuck + 1 : 0
            // Perhaps he stands in the way himself. Between somebody's shoulders the way that was looked up is none: he tries the stick all around.
            if stuck % 6 == 5 { let k = Double(turn) * 2.4; for i in 0..<5 { g.yaw = k + 1.26 * Double(i); run(1.2, stick: Vec2(0, 1)) { distance(before, self.g.hero.pos) > 1.5 } }; go(to: g.stage!.ground.standing(near: Vec2(before.x + 4 * sin(k), before.z - 4 * cos(k))), within: 0.8, seconds: 4) { !self.isStill(id) }; run(5) { !self.isStill(id) } }
            if stuck % 4 == 3 { _ = use { if case .openDoor = $0 { return true } else { return false } } }
        }
        return !isStill(id)
    }

    /// Over the side of the boat. False where nobody can jump.
    @discardableResult
    func plunge() -> Bool {
        if use({ if case .ride(.off) = $0 { return true } else { return false } }) { run(4) { self.g.motion.swimming } }
        var input = GameInput()
        input.moveX = 1
        for i in 0..<400 where !g.motion.swimming { input.jump = i % 20 == 5 && g.jumpLabel == "Nadar"; g.update(1.0 / 30, input, now: 1) }
        return g.motion.swimming
    }
    /// Straight on in the water, and over the rail of a boat where he can. What lies across his way he swims around, left and right in turn and
    /// farther each time: a boat of eight metres that he moored there himself is not passed in one second.
    func swim(to at: Vec2, seconds: Double) {
        var before = g.hero.pos
        for i in 0..<Int(seconds * 30) where g.ride?.isActive != true {
            var input = GameInput()
            let left = distance(g.hero.pos, at)
            if left < detour.nearest - 1 || left > detour.nearest + 40 { detour = (left, 0, 0, 0) }
            if i % 30 == 29 {
                if distance(before, g.hero.pos) < 0.3 { detour.tries += 1; (detour.turn, detour.until) = (detour.tries % 2 == 1 ? 1.4 : -1.4, g.time + min(12, 3 * Double(detour.tries)) - 2) }
                before = g.hero.pos
            }
            g.yaw = heading(from: g.hero.pos, to: at) + (g.time < detour.until ? detour.turn : 0)
            (input.moveY, input.jump) = (1, i % 15 == 0 && (g.jumpLabel == "Subir" && distance(at, g.hero.pos) < 2.4 || g.jumpLabel == "Nadar"))
            g.update(1.0 / 30, input, now: 1)
        }
        run(0.5)
    }

    /// Puts him somewhere else for a while. Nobody is moved but him.
    private func away(_ seconds: Double, dx: Double = 170, dz: Double = -90) {
        let at = g.hero.pos, ground = g.stage!.ground
        // In the open: nobody walks into a house and shuts himself in there.
        var there: Vec2?
        for k in 0..<40 where there == nil {
            let across = 4 * Double(k % 8), along = 4 * Double(k / 8)
            let q = ground.standing(near: Vec2(at.x + dx + across, at.z + dz + along))
            if ground.mesh.home(at: q) == nil, ground.isFree(q) { there = q }
        }
        g.put(at: there!, heading: 0)
        run(seconds)
    }

    /// The same phone, opened again. Without the trouble that cannot happen here, false.
    func meet(_ t: Trouble) throws -> MissionPlayer? {
        let id = play.episode.id
        let onFoot = g.ride?.isActive != true && g.motion.standing && !g.motion.onLake
        switch t {
        case .none: break
        case .leave:
            run(1.2)
            g.leaveEpisode()
            if onFoot { away(3, dx: 30, dz: 25) } else { run(3) }
            XCTAssertTrue(g.playEpisode(id, resumes: true))
        case .reopen:
            run(1.2)
            g.checkpoint(now: 2)
            return try MissionPlayer(id, memory: memory, resumes: true, region: true, isAlone: true)
        case .faraway: run(1.2); if onFoot { away(20) } else { return nil }
        case .night: run(1.2); g.home.set(23.2)
        case .storm: run(1.2); g.climate.held = .squall; g.climate.jump(to: .squall)
        case .impatient:
            for _ in 0..<60 where g.episodes?.play?.phase == .play { if case .scene("m:seguir")? = g.target?.action { run(1.0 / 30, action: true) }; g.switchTarget(); run(0.1) }
        case .loaded:
            guard onFoot, play.step.tipo != .levar, let objects = g.objects else { return nil }
            let at = g.hero.pos, h = g.hero.heading
            _ = objects.bring(.stone, to: Vec2(at.x + 0.6 * sin(h), at.z - 0.6 * cos(h)), y: g.motion.y, but: at)
            run(0.6)
            guard use({ if case .object(.take) = $0 { return true } else { return false } }) else { return nil }
        case .asleep:
            guard onFoot else { return nil }
            run(1.2)
            g.episodes?.sleptOver()
        case .overboard:
            // Over the side in the middle of the lake, and away from the boat.
            let step = play.step
            guard let ride = g.ride, step.tipo == .navegar || step.tipo == .cena else { return nil }
            for _ in 0..<12 where !ride.isActive && isStill(step.id) {
                if let at = play.goal, distance(at, g.hero.pos) > 0.9 { go(to: at, within: 0.9, seconds: 4) }
                _ = use { if case .ride = $0 { return true } else { return false } }
            }
            guard ride.isActive, isStill(step.id), run(20, until: { ride.pilot.phase == .free || ride.others.active != nil }) else { return nil }
            run(1.2)
            guard plunge() else { return nil }
            let from = g.hero.pos
            swim(to: Vec2(from.x - 60, from.z - 60), seconds: 12)
        case .roof, .donkey: return nil
        }
        return self
    }
}
