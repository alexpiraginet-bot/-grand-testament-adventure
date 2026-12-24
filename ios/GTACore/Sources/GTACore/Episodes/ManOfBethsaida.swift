// Marcos 8:22-26, the scene code of mc-betsaida: the way out of the village hand in hand with a man who does not see what lies in
// the street, and the two moments in which the player sees with his eyes. The rest is in ios/Dados/missoes/mc-betsaida.json.
import Foundation

final class ManOfBethsaida: EpisodeScene {
    /// What stands in the street, and where. He does not see it, and whoever leads him has to.
    private static let litter: [(ObjectKind, String)] = [(.jar, "jarro"), (.basket, "cesto"), (.stone, "pedra"), (.sack, "saco"), (.coil, "corda")]
    private var man: StagedPerson? { play["cego"] }
    private var things: [Int] = []
    private var isHeld = false, think = 0.0, hurry = 0.0, away = 0.0, sore: Int?, words = 0, trouble: String?
    /// Seconds with his eyes, and the direction of the camera before that.
    private var seen = 0.0, before: Double?, isApart = false

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (isHeld, think, hurry, sore, words, trouble, seen, isApart) = (false, 0, 0, nil, 0, nil, 0, false)
        guard let man else { return }
        man.isSolid = true
        switch step.id {
        case "fora":
            things = Self.litter.compactMap { kind, name in
                play.place(name).flatMap { game.objects?.bring(kind, to: $0, y: game.world.floor($0.x, $0.z), but: game.hero.pos) }
            }
            // Who comes back finds him standing in the street, and takes his hand again.
            if isSudden { man.place(at: stage.ground.standing(near: beside(0.62, -0.2)), heading: game.hero.heading); release("Ele espera a sua mão.") } else { hold() }
            play.group("vizinhos")?.pace = 1.2
        case "primeira", "arvores", "segunda", "clareza":
            if isSudden { apart(man) }
            // The four stand on the other side, so that the people of the village are seen.
            for (i, d) in (game.calling?.present ?? []).enumerated() {
                let a = aside - 1.75 - 0.22 * Double(i), r = 3.4 + 0.5 * Double(i % 2)
                d.errand = Errand(.walk(to: stage.ground.standing(near: Vec2(man.pos.x + sin(a) * r, man.pos.z - cos(a) * r)), pace: 1.3, facing: nil))
            }
            if step.id == "arvores" || step.id == "clareza" { look(man) }
            if step.id == "arvores" { wander() }
        case "casa":
            for d in game.calling?.present ?? [] { d.errand = nil }
            man.hasStaff = false
            man.hold(.rest)
        default: break
        }
    }

    // MARK: Hand in hand

    private func beside(_ side: Double, _ ahead: Double) -> Vec2 {
        let h = game.hero, f = Vec2(sin(h.heading), -cos(h.heading)), r = Vec2(cos(h.heading), sin(h.heading))
        return Vec2(h.pos.x + r.x * side + f.x * ahead, h.pos.z + r.z * side + f.z * ahead)
    }
    private func hold() {
        guard let man else { return }
        (isHeld, hurry, away, trouble) = (true, 0, 0, nil)
        man.isSolid = false
        man.watches = .nobody
        man.hasStaff = true
        man.hold(.staff)
        game.care.led = man
        play.group("vizinhos")?.follow()
    }
    private func release(_ why: String) {
        guard let man else { return }
        (isHeld, trouble) = (false, why)
        man.isSolid = true
        man.stop()
        man.letGo()
        game.care.led = nil
        play.group("vizinhos")?.rest()
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard let man else { return }
        switch step.id {
        case "fora" where play.phase == .play: lead(man, dt)
        case "arvores", "clareza":
            seen += dt
            // From Jesus to the others, unless the player looks around himself.
            if seen > (step.id == "arvores" ? 3.4 : 6.2), game.lookIdle > 0.8 { game.yaw += clamp(turnBetween(game.yaw, aside), -0.42 * dt, 0.42 * dt) }
        case "primeira" where !isApart && !game.care.isActive: if man.isUp { apart(man) }
        default: break
        }
        if step.id != "arvores", step.id != "clareza", let yaw = before { game.yaw = yaw; before = nil }
    }

    private func lead(_ man: StagedPerson, _ dt: Double) {
        guard isHeld else { return }
        let hero = game.hero
        man.reach(true, to: Care.hands(of: hero, y: game.motion.y), fingers: SIMD3(sin(hero.heading), -0.5, -cos(hero.heading)), palm: SIMD3(0, -1, 0), elbow: SIMD3(0, -1, 0))
        think -= dt
        if think <= 0 {
            think = 0.12
            let at = beside(0.64, -0.24), d = distance(man.pos, at)
            if d > 0.12 { man.go(to: beside(0.64, -0.24 + 0.5 * game.pace), pace: clamp(game.pace + (d - 0.1) * 1.6, 0.4, 2), within: 0.1) } else { man.stop(); man.turn(to: hero.heading) }
        }
        // Too fast for somebody who feels his way.
        hurry = game.pace > 1.95 ? hurry + dt : max(0, hurry - dt * 2)
        // When he turns round, the man needs a moment to come to his side again.
        away = distance(man.pos, hero.pos) > 1.5 ? away + dt : 0
        if hurry > 0.55 || away > 1.6 {
            release("Depressa demais: a mão dele escapou.")
            play.say([.told("Espere… perdi a sua mão.", voice: "cego")])
            return
        }
        // What lies there, and he does not know of it.
        for i in things where i != sore {
            guard let o = game.objects?.items[i], !o.carried, distance(man.pos, o.ground) < 0.44, man.speed > 0.25 else { continue }
            sore = i
            release("Ele tropeçou. Dê a ele a sua mão.")
            man.take(.oneKnee, .rest)
            play.say([.told("Havia alguma coisa no chão. Não foi nada. Só me dê a mão outra vez.", voice: "cego")])
            return
        }
        if let i = sore, let o = game.objects?.items[i], distance(man.pos, o.ground) > 1.4 { sore = nil }
        // He knows the street by what he hears and smells.
        let done = 1 - distance(hero.pos, play.place("fora")!) / 62
        for (n, (when, text)) in [(0.12, "Aqui é a casa do oleiro. Cheira a barro molhado."), (0.42, "Ouço galinhas. Então já passamos do poço."), (0.72, "O chão mudou. É terra solta: estamos saindo da aldeia.")].enumerated() where n == words && done > when && play.isQuiet {
            words += 1
            play.say([.told(text, voice: "cego")])
        }
        // The others stay at the last house.
        if hero.pos.z > play.place("ultima-casa")!.z, let g = play.group("vizinhos"), case .following = g.order { g.gather(around: play.place("beira")!, radius: 2.4, open: .pi) }
    }

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard step.id == "fora", !isHeld, let man, man.isSettled else { return [] }
        return [SceneOffer("mao", "Tomar pela mão", man, reach: 1.9)]
    }
    override func took(_ offer: String, _ step: EpisodeStep) {
        guard let man else { return }
        var plan = Care.Plan(man.posture.isLow ? .raise : .lay(.leftHand), for: man, hold: 0.7)
        if man.posture.isLow { plan.becomes = (.standing, .rest) }
        plan.onEnd = { [weak self] in self?.hold() }
        _ = game.care(plan)
    }

    // MARK: Apart, and with his eyes

    /// He stands with his face to the village, and Jesus before him.
    private func apart(_ man: StagedPerson) {
        isApart = true
        let h = game.hero.pos
        man.hasStaff = false
        man.hold(.rest)
        if distance(man.pos, h) > 6 { man.place(at: stage.ground.standing(near: Vec2(h.x, h.z + 1.3)), heading: 0); return }
        man.faces = .hero
        if man.pos.z < h.z + 0.5 { man.go(to: stage.ground.standing(near: Vec2(h.x + 0.1, h.z + 1.25)), pace: 0.8, within: 0.2, facing: 0) }
    }
    private func look(_ man: StagedPerson) {
        if before == nil { before = game.yaw }
        game.yaw = heading(from: man.pos, to: game.hero.pos)
        game.pitch = 0
        // A step back, with his head up.
        let h = game.hero.pos, d = max(0.1, distance(man.pos, h)), k = 1.75 / d
        man.go(to: stage.ground.standing(near: Vec2(h.x + (man.pos.x - h.x) * k, h.z + (man.pos.z - h.z) * k)), pace: 0.5, within: 0.2, facing: heading(from: man.pos, to: h))
    }
    /// The neighbours have come nearer and go up and down on one side.
    private func wander() {
        guard let g = play.group("vizinhos"), let man else { return }
        g.rest()
        for (i, p) in g.members.enumerated() {
            let far = 5.4 + Double(i % 4) * 1.3, turn = aside + (Double(i % 7) - 3) * 0.13, back = aside + (3 - Double(i % 7)) * 0.13
            func at(_ a: Double, _ d: Double) -> Vec2 { stage.ground.standing(near: Vec2(man.pos.x + sin(a) * d, man.pos.z - cos(a) * d)) }
            p.watches = .nobody
            p.go(to: at(turn, far), pace: 1.6)
            p.after(6) { [weak p] in p?.go(to: at(back, far + 0.4), pace: 0.8) }
            p.after(11.5) { [weak p] in p?.go(to: at(turn, far + 0.2), pace: 0.8) }
        }
    }
    /// Where the others are, seen by him: to the right of Jesus.
    private var aside: Double { man.map { heading(from: $0.pos, to: game.hero.pos) + 0.85 } ?? 0 }

    override var senses: SceneSenses {
        guard play.step.id == "arvores" || play.step.id == "clareza", play.phase == .play, let man else { return SceneSenses() }
        let isClear = play.step.id == "clareza"
        // The usual picture runs into the light, and then it is his.
        let into = 0.7
        if seen < into { return SceneSenses(haze: smoothstep(seen, 0, into)) }
        let e = man.point(.eyes), yaw = game.yaw, tilt = -game.pitch * 0.8
        let way = Point3(x: sin(yaw) * cos(tilt), y: sin(tilt), z: -cos(yaw) * cos(tilt)), eye = Point3(x: e.x + way.x * 0.1, y: e.y + 0.02, z: e.z + way.z * 0.1)
        let haze = isClear ? 1 - smoothstep(seen, into + 0.8, into + 4.2) : 0.92 + 0.08 * sin(seen * 1.3)
        return SceneSenses(eye: CameraPose(eye: eye, target: eye + way * 4, fov: 58), haze: haze)
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "fora": return isHeld && distance(game.hero.pos, play.place("fora")!) < 3
        case "arvores": return seen > 9 && play.isQuiet
        case "clareza": return seen > 10 && play.isQuiet
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) {
        if step.id == "fora", let man { game.care.led = nil; man.letGo(); man.stop(); isHeld = false }
    }
    override func hint(_ step: EpisodeStep) -> String? { step.id == "fora" ? trouble : nil }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        guard step.id == "fora" else { return nil }
        return isHeld ? play.place("fora") : man?.pos
    }
    override func closed() {
        game.care.led = nil
        for i in things { game.objects?.putAway(i) }
        things = []
        for d in game.calling?.present ?? [] { d.errand = nil }
        if let yaw = before { game.yaw = yaw; before = nil }
    }
}
