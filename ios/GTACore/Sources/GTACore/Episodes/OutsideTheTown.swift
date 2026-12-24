// Marcos 1:40-45, the scene code of mc-leproso: the man who has to cry out that nobody may come near, how he draws back from
// haste and from many people, how he comes himself as soon as somebody stands still for him, and the crowd that then closes the
// road. His skin heals under the hand and the word; he goes on being the same man.
// Everything else is in ios/Dados/missoes/mc-leproso.json.
import Foundation

final class OutsideTheTown: EpisodeScene {
    static let ill = BodyMarks(dirt: 0.55, sores: 1, torn: 0.8), healed = BodyMarks(dirt: 0.4, torn: 0.8)
    /// What his body goes to, and how fast.
    private var marks = OutsideTheTown.ill
    private var hasCried = false, last: Vec2?, speed = 0.0
    /// 0 is at ease, 1 runs away. How long he has seen somebody stand still for him, and whether he comes.
    private(set) var fear = 0.0
    private var calm = 0.0, away = 0.0
    private(set) var isComing = false, hasKnelt = false
    private var again = 0.0

    private var man: StagedPerson? { play["homem"] }
    private var companions: Gathering? { play.group("caminhantes") }

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (last, speed, again) = (nil, 0, 0)
        let isHealed = ["manto", "aviso", "fama", "deserto"].contains(step.id)
        marks = !isHealed ? Self.ill : step.id == "manto" ? Self.healed : .none
        guard let man else { return }
        if isSudden || step.id == "cesto" { man.marks = marks }
        man.berth = isHealed ? nil : 2.4
        switch step.id {
        case "medo", "perto":
            man.take(.standing, .coverMouth)
            (man.faces, man.watches, man.upright) = (.hero, .hero, .stooped)
            (fear, calm, away, isComing, hasKnelt) = (0, 0, 0, false, false)
            if isSudden { man.settle() }
        case "tocar":
            if isSudden { man.take(.kneeling, .plead); man.settle() }
            (man.faces, man.watches) = (.hero, .hero)
        case "manto":
            man.upright = .standing
            if isSudden { man.take(.standing, .rest); man.settle() } else if man.posture.isLow { man.take(.standing, .offer) }
        case "aviso":
            (man.faces, man.watches, man.upright) = (.hero, .hero, .standing)
            if isSudden { man.take(.standing, .rest); man.settle(); man.cargo = .figs }
        default: break
        }
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard dt > 0 else { return }
        let hero = game.hero.pos
        let now = last.map { distance($0, hero) / dt } ?? 0
        speed += (now - speed) * (1 - exp(-8 * dt))
        last = hero
        if let man { man.marks = man.marks.mixed(with: marks, 1 - exp(-dt * 0.75)) }
        guard play.phase == .play else { return }
        switch step.id {
        case "cesto": listen(hero)
        case "medo": settle(dt)
        case "perto": approach(dt, hero)
        // He asks from where he is, and does not dare to take hold of him.
        case "tocar": if game.care.isActive, let man, man.posture == .kneeling { man.hold(.thanks) }
        case "fama": press(dt, hero)
        default: break
        }
    }

    // MARK: On the road

    /// The law makes him cry out, and those who walk with Jesus go no farther.
    private func listen(_ hero: Vec2) {
        guard let man, let stone = play.place("pedra") else { return }
        if man.posture == .sitting, distance(man.pos, hero) < 48 { man.take(.stooped, .coverMouth); man.watches = .hero; man.faces = .hero }
        if !hasCried, distance(stone, hero) < 13 {
            hasCried = true
            play.say([.told("Impuro! Impuro! Não cheguem perto!", voice: "homem")])
            companions?.rest()
            for p in companions?.members ?? [] { p.watches = .person(man); p.faces = .person(man) }
        }
    }

    // MARK: Many or one

    override func chose(_ option: String, _ step: EpisodeStep) {
        guard step.id == "medo", let man else { return }
        if option == "todos", let far = play.place("abrigo-2"), let g = companions {
            g.gather(around: ahead(of: man, 9), radius: 1.6)
            man.go(to: far, pace: 1.7)
            away = 7
        }
        if option == "chamar" { man.hold(.coverFace); man.after(4) { [weak man] in man?.hold(.coverMouth) } }
    }
    /// A place on the way from the stone to him, that far from him.
    private func ahead(of man: StagedPerson, _ d: Double) -> Vec2 {
        guard let stone = play.place("pedra") else { return man.pos }
        let k = max(0, 1 - d / max(0.1, distance(stone, man.pos)))
        return stage.ground.standing(near: Vec2(mix(stone.x, man.pos.x, k), mix(stone.z, man.pos.z, k)))
    }
    /// They see that he is afraid of so many, and go back to the road.
    private func settle(_ dt: Double) {
        guard away > 0 else { return }
        away -= dt
        if away <= 0, let back = play.place("parada") { companions?.gather(around: back, radius: 1.4, open: 330 * .pi / 180) }
    }

    // MARK: He comes himself

    private func approach(_ dt: Double, _ hero: Vec2) {
        guard let man, !hasKnelt else { return }
        let d = distance(man.pos, hero)
        away = max(0, away - dt)
        again -= dt
        if isComing {
            if speed > 2.8, d < 9 { isComing = false; (fear, calm) = (1, 0) } else {
                if d < 1.6, !man.isGoing || d < 1.25 { kneel(man); return }
                if again <= 0 {
                    again = 0.6
                    let k = min(1, 1.3 / max(0.1, d))
                    man.go(to: Vec2(mix(hero.x, man.pos.x, k), mix(hero.z, man.pos.z, k)), pace: 0.9, within: 0.12)
                }
                return
            }
        }
        fear = clamp(fear + dt * (speed > 2.6 && d < 24 ? 0.8 : -0.3))
        if fear >= 1 {
            fear = 0.3
            retreat(man, from: hero, 11, pace: 2.3)
            if away <= 0 { play.say([.told("Não corra! Por favor! Eu não consigo sair do caminho depressa.", voice: "homem")]) }
            away = 5
            return
        }
        // He keeps the distance that the law asks, as long as somebody walks towards him.
        if d < 4.6, speed > 0.4, !man.isGoing { retreat(man, from: hero, 2.6, pace: 1.25) }
        calm = speed < 0.3 && d < 12 && !man.isGoing ? calm + dt : 0
        if calm > 1.7 {
            isComing = true
            man.upright = .stooped
            man.hold(.wrapped)
        }
    }
    private func retreat(_ man: StagedPerson, from hero: Vec2, _ far: Double, pace: Double) {
        let a = heading(from: hero, to: man.pos)
        for turn in [0, 0.5, -0.5, 1.1, -1.1] {
            let p = Vec2(man.pos.x + sin(a + turn) * far, man.pos.z - cos(a + turn) * far)
            guard stage.ground.isFree(p), stage.ground.floor(p.x, p.z) > 1 else { continue }
            man.go(to: p, pace: pace, within: 0.4)
            return
        }
    }
    private func kneel(_ man: StagedPerson) {
        hasKnelt = true
        man.stop()
        (man.faces, man.watches) = (.hero, .hero)
        man.take(.kneeling, .plead)
        play.say([.verse("Mark.1.40", part: nil)])
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        guard step.id == "perto" else { return nil }
        return man == nil || hasKnelt && play.isQuiet && man?.isSettled == true
    }
    override func goal(_ step: EpisodeStep) -> Vec2? { step.id == "perto" ? man?.pos : nil }
    override func hint(_ step: EpisodeStep) -> String? {
        guard step.id == "perto", let man else { return nil }
        if isComing || hasKnelt { return "Fique onde está. Ele está vindo." }
        if away > 0 { return "Ele se assustou e recuou. Ande devagar." }
        return distance(man.pos, game.hero.pos) < 12 ? "Agora pare. Espere que ele venha." : nil
    }

    // MARK: The hand

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard let man else { return }
        switch step.id {
        case "tocar":
            man.speak(1)
            man.after(2.2) { [weak self] in self?.marks = Self.healed }
            man.berth = nil
            for (i, p) in (companions?.members ?? []).enumerated() { p.after(1.2 + 0.5 * Double(i)) { [weak p] in p?.hold(i % 2 == 0 ? .coverFace : .thanks) } }
            play.say([.told("Ele encostou a mão no homem. Na pele dele! E olhem agora...", voice: "caminhantes#2")])
        case "manto":
            // The dry cloak over the torn one.
            marks = .none
            man.cargo = .figs
            man.hold(.rest)
        default: break
        }
    }

    // MARK: The road is full

    /// They come up to him from all sides, and close around him again wherever he stops.
    private func press(_ dt: Double, _ hero: Vec2) {
        again -= dt
        guard again <= 0, let g = play.group("povo"), g.lane == nil else { return }
        again = 2.4
        g.gather(around: hero, radius: 1.5)
    }

    override class func remains(_ game: GameSimulation) {
        // He works beside his own door.
        game.stage?["mc-leproso/homem"]?.isBusy = true
    }
}
