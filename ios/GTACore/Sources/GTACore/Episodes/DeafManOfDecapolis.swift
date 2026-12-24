// Marcos 7:31-37, the scene code of mc-decapolis: a man who does not hear and looks from one mouth to the other, the way apart from
// the crowd that he goes with his eyes on Jesus, and the moment in which the rain has a sound again. The rest is in
// ios/Dados/missoes/mc-decapolis.json.
import Foundation

final class DeafManOfDecapolis: EpisodeScene {
    private var man: StagedPerson? { play["homem"] }
    private var crowd: Gathering? { play.group("povo") }
    private var things: [Int] = []
    /// He has seen the sign, and goes with him.
    private var isCalled = false
    private var turn = 0.0, speaker = 0, think = 0.0, heard = 0.0, trouble: String?
    /// The others were asked to wait.
    private var isWaited: Bool { play.fact("esperam") == "sim" }

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (isCalled, turn, think, heard, trouble) = (false, 0, 0, 0, nil)
        if things.isEmpty { unload() }
        guard let man else { return }
        switch step.id {
        case "chamar": crowd?.watches = .person(man)
        case "volta": for d in game.calling?.present ?? [] { d.errand = nil }
        case "aparte":
            if isSudden { near(man, 1.7) }
            isCalled = true
            if isWaited { crowd?.rest() } else { crowd?.pace = 1.6; crowd?.follow(man) }
        case "ouvidos", "lingua", "ceu", "ouvir":
            if isSudden { near(man, 1.1); stay() }
            man.stop()
            (man.faces, man.watches) = (.hero, .hero)
        case "silencio":
            if let brother = play["irmao"] { man.watches = .nobody; stage.embrace(brother, man) }
        default: break
        }
    }

    /// What the people have brought with them, and their animals.
    private func unload() {
        animals(.donkey, "burros", facing: 0.9)
        animals(.chicken, "galinhas")
        for (kind, name) in [(ObjectKind.sack, "fardo-1"), (.basket, "fardo-2"), (.basket, "fardo-3"), (.jar, "fardo-4")] {
            if let at = play.place(name), let i = game.objects?.bring(kind, to: at, y: game.world.floor(at.x, at.z), but: game.hero.pos) { things.append(i) }
        }
    }
    /// The four wait with the crowd, too.
    private func stay() {
        guard let home = play.place("diante") else { return }
        for (i, d) in (game.calling?.present ?? []).enumerated() { d.errand = Errand(.walk(to: stage.ground.standing(near: Vec2(home.x - 9 - 1.1 * Double(i % 2), home.z + 5 + 1.2 * Double(i))), pace: 1.6, facing: nil)) }
    }
    private func near(_ man: StagedPerson, _ d: Double) {
        let h = game.hero, at = stage.ground.standing(near: Vec2(h.pos.x + sin(h.heading) * d, h.pos.z - cos(h.heading) * d))
        man.place(at: at, heading: heading(from: at, to: h.pos))
    }

    // MARK: Without a word

    /// Only what is before his eyes is there for him.
    private func sees(_ man: StagedPerson) -> Bool {
        let h = game.hero.pos
        return distance(man.pos, h) < 4 && abs(turnBetween(man.heading, heading(from: man.pos, to: h))) < 0.95
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard play.phase == .play, let man else { return }
        switch step.id {
        case "pedido", "chamar":
            // Everybody explains, and he turns to whoever moves his lips.
            turn -= dt
            guard turn <= 0, !isCalled, !game.care.isActive, let all = crowd?.members, !all.isEmpty else { return }
            turn = 4.4
            speaker += 5
            let p = all[speaker % all.count]
            (man.faces, man.watches) = (.person(p), .person(p))
            for q in [p, all[(speaker + 2) % all.count]] { q.speak(3.2) }
        case "aparte": lead(man, dt)
        case "ouvir":
            heard += dt
            if heard > 1.1, heard - dt <= 1.1 { man.hold(.coverEar) }
            if heard > 4.4, heard - dt <= 4.4 { man.faces = .place(Point3(x: man.pos.x - 30, y: man.y + 1.4, z: man.pos.z)); man.watches = .nobody; man.hold(.rest) }
            if heard > 7, heard - dt <= 7 { (man.faces, man.watches) = (.hero, .hero); man.hold(.thanks) }
        default: break
        }
    }

    /// He goes after him for as long as he sees him.
    private func lead(_ man: StagedPerson, _ dt: Double) {
        let hero = game.hero.pos, d = distance(man.pos, hero)
        think -= dt
        guard think <= 0 else { return }
        think = 0.2
        if isCalled {
            if d > 7.5 {
                (isCalled, trouble) = (false, "Ele perdeu você de vista. Volte para diante dele e acene.")
                man.stop()
            } else if d > 1.9 {
                let k = 1.35 / d
                man.go(to: Vec2(hero.x + (man.pos.x - hero.x) * k, hero.z + (man.pos.z - hero.z) * k), pace: clamp(game.pace + (d - 1.8) * 0.5, 0.9, 2.35), within: 0.2)
                man.watches = .hero
            } else if man.isGoing || man.faces != .hero { man.stop(); man.faces = .hero }
        } else {
            // He looks for him, a quarter of a turn at a time.
            turn -= 0.2
            if turn <= 0 { turn = 2.2; man.watches = .nobody; man.turn(to: man.heading + 1.5) }
        }
        if isCalled, !isWaited, let place = play.place("sombra"), distance(hero, place) < 9 { trouble = "A multidão veio atrás. Peça que esperem." }
    }

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard let man else { return [] }
        var out: [SceneOffer] = []
        if step.id == "chamar" && !isCalled || step.id == "aparte" && !isCalled { out.append(SceneOffer("acenar", "Acenar para ele", man, reach: 3.2, symbol: "hand.wave.fill")) }
        if step.id == "aparte", !isWaited, isCalled, let near = nearest, distance(near.pos, game.hero.pos) < 14 { out.append(SceneOffer("esperem", "Pedir que esperem", symbol: "hand.raised.fill")) }
        return out
    }
    private var nearest: StagedPerson? { crowd?.members.min { distance($0.pos, game.hero.pos) < distance($1.pos, game.hero.pos) } }

    override func took(_ offer: String, _ step: EpisodeStep) {
        guard let man else { return }
        if offer == "acenar" {
            let isSeen = sees(man)
            if isSeen { turn = 9; man.stop(); (man.faces, man.watches) = (.hero, .hero) }
            var plan = Care.Plan(.bless, for: man, hold: 0.9)
            plan.isFromAfar = true
            plan.onTouch = { [weak self] in
                guard let self else { return }
                if isSeen { (isCalled, trouble) = (true, nil); man.watches = .hero } else { trouble = "Ele não viu. Dê a volta e fique diante dos olhos dele." }
            }
            _ = game.care(plan)
        } else if let near = nearest, let crowd {
            play.set("esperam", "sim")
            trouble = nil
            stay()
            crowd.rest()
            crowd.watches = .hero
            for p in crowd.members { p.stop() }
            // Those who are already under the tree go back.
            if let place = play.place("sombra"), distance(near.pos, place) < 14, let home = play.place("povo") { crowd.gather(around: home, radius: 2.7) }
            var plan = Care.Plan(.command, for: near, hold: 1.4)
            plan.onTouch = { [weak self] in self?.play.say([.told("A gente para no meio do capim. Ninguém pergunta por quê.", voice: nil)]) }
            _ = game.care(plan)
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        guard let man, let place = play.place("sombra") else { return nil }
        switch step.id {
        case "chamar": return isCalled && !game.care.isActive
        case "aparte": return isCalled && isWaited && !game.care.isActive && distance(game.hero.pos, place) < 3.2 && distance(man.pos, game.hero.pos) < 3 && (nearest.map { distance($0.pos, place) > 9 } ?? true)
        case "ouvir": return heard > 10 && play.isQuiet
        default: return nil
        }
    }
    /// They go in all directions with the news.
    override func ended(_ step: EpisodeStep) {
        guard step.id == "silencio", let crowd else { return }
        let ways = ["sul", "norte", "leste"].compactMap { play.place($0) }
        for (i, p) in crowd.members.enumerated() where !ways.isEmpty {
            crowd.remove(p)
            let to = ways[i % ways.count]
            p.after(0.5 + Double(i) * 0.35) { [weak p] in p?.go(to: Vec2(to.x + Double(i % 5) * 1.1, to.z + Double(i % 4) * 1.2), pace: 1.7) }
        }
    }

    override func goal(_ step: EpisodeStep) -> Vec2? { step.id == "chamar" || step.id == "aparte" && !isCalled ? man?.pos : nil }
    override func hint(_ step: EpisodeStep) -> String? { step.id == "chamar" || step.id == "aparte" ? trouble : nil }

    /// What he hears: nothing but a dull noise, and then everything.
    override var senses: SceneSenses {
        switch play.step.id {
        case "chamar": return SceneSenses(hush: 0.9 * smoothstep(play.clock, 0.2, 1.2) * (1 - smoothstep(play.clock, 6, 8)))
        case "ouvidos", "lingua", "ceu": return SceneSenses(hush: 0.85)
        case "ouvir": return SceneSenses(hush: 0.85 * (1 - smoothstep(heard, 0.6, 3.4)))
        default: return SceneSenses()
        }
    }
    override func closed() {
        for i in things { game.objects?.putAway(i) }
        for d in game.calling?.present ?? [] { d.errand = nil }
        things = []
    }
}
