// Marcos 1:35-39, the scene code of mc-deserto: those who sleep where he has to pass, the men who go down to the boats in the
// dark, the day that breaks while he prays, and the four who look for him on the wrong side of the hill.
// Everything else is in ios/Dados/missoes/mc-deserto.json.
import Foundation

final class BeforeDawn: EpisodeScene {
    /// What each of them murmurs when he is woken.
    private static let murmurs = ["sogra": "Simão? É você? Ainda é noite, filho.", "dorme-1": "Quem está aí?", "dorme-2": "Já amanheceu? Não... ainda não.",
                                  "dorme-3": "Cuidado com o meu pé...", "dorme-4": "Hã? Pensei que era o galo.", "dorme-5": "Fale baixo. Tem gente dormindo."]
    /// 0 sleeps deeply, over 0.5 turns over, 1 is awake.
    private(set) var unrest: [String: Double] = [:]
    private var awake: String?, stillness = 0.0, last: Vec2?
    private var mats: [Mat] = []
    /// Seconds since he raised his hand, or since they saw him.
    private var seen: Double?
    /// Seconds of the prayer. The night stays while the verse is read, because it was still dark.
    private var prayed: Double?
    private static let darkness = 7.0

    private var sleepers: [StagedPerson] { Self.murmurs.keys.sorted().compactMap { play[$0] } }
    private var four: [Performer] { ["simao", "andre", "tiago", "joao"].compactMap { play.performer($0) } }

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        if play.state.step < 3 { layMats() } else { roll() }
        if isSudden, game.life.period == .night { game.goToTheEndOfTheNight() }
        // Until he is alone on the hill the street sleeps too. There the crowd of the day is too far away to be seen when it is back.
        game.people?.crowd.isAsleep = ["sair", "padeira", "cesto", "subir"].contains(step.id)
        game.dayPace = step.id == "orar" || step.id == "procuram" ? 0.2 : 1
        prayed = nil
        switch step.id {
        case "sair": (unrest, awake, stillness, last) = ([:], nil, 0, nil)
        case "padeira": if !isSudden { fishermen() }
        case "procuram": seen = nil
        case "acharam", "resposta": gather(isSudden)
        default: break
        }
    }
    override var darkHour: Double? { play.hour == .night ? DayClock.dark : nil }
    override func closed() {
        game.dayPace = 1
        game.people?.crowd.isAsleep = false
        roll()
    }

    /// Each sleeps on a mat of reeds. She of the house has her own.
    private func layMats() {
        guard mats.isEmpty else { return }
        for p in sleepers where p.name != play.full("sogra") {
            let mat = Mat(at: p.pos, y: game.world.floor(p.pos.x, p.pos.z), heading: p.heading)
            mats.append(mat)
            stage.lay(mat)
        }
    }
    private func roll() {
        for m in mats { stage.lift(m) }
        mats = []
    }

    // MARK: Out of the house

    override func update(_ dt: Double, _ step: EpisodeStep) {
        switch step.id {
        case "sair": listen(dt, step)
        case "padeira": greet()
        case "orar": pray(dt)
        case "procuram": search(dt)
        default: break
        }
    }

    /// Quick steps near somebody who sleeps disturb him. Slow ones do not, and in the silence he sleeps on.
    private func listen(_ dt: Double, _ step: EpisodeStep) {
        guard dt > 0 else { return }
        let hero = game.hero.pos, speed = last.map { distance($0, hero) / dt } ?? 0
        last = hero
        let noise = pow(max(0, speed - 0.9) / 1.6, 2)
        for p in sleepers {
            let id = String(p.name.dropFirst(play.full("").count)), near = max(0, 1 - distance(p.pos, hero) / 2.7)
            let was = unrest[id] ?? 0, now = clamp(was + dt * (near > 0 && noise > 0 ? 0.55 * noise * near : -0.13))
            unrest[id] = now
            if awake == nil, was < 0.5, now >= 0.5 {
                p.tremble = 0.12
                p.after(0.9) { [weak p] in p?.calm() }
                game.did(.init(id: "mat:stir", at: p.pos))
            }
            if awake == nil, now >= 1 { wake(id, p) }
        }
        guard let id = awake, let p = play[id] else { return }
        // He stands still, or he has gone on, and the other sleeps again.
        stillness = speed < 0.35 || distance(p.pos, hero) > 5 ? stillness + dt : 0
        if stillness > 2.6 {
            awake = nil
            unrest[id] = 0.1
            p.watches = .nobody
            p.take(.lying, .rest)
        }
    }
    private func wake(_ id: String, _ p: StagedPerson) {
        (awake, stillness) = (id, 0)
        p.take(.propped, .rest)
        p.watches = .hero
        play.say([.told(Self.murmurs[id]!, voice: id)])
        game.did(.init(id: "mat:stir", at: p.pos))
    }
    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "sair":
            if awake != nil { return "Alguém acordou. Fique parado até que volte a dormir." }
            return (unrest.values.max() ?? 0) > 0.5 ? "Mais devagar. Alguém se mexeu na esteira." : nil
        case "procuram": return seen == nil ? nil : "Eles viram você. Estão chegando."
        case "caminho": return ["corazim": "Corazim fica para o norte, por cima do monte.", "betsaida": "Betsaida fica para o leste, depois do rio.", "magdala": "Magdala fica para o oeste, na beira do lago."][play.choice("resposta") ?? "corazim"]
        default: return nil
        }
    }

    // MARK: The street in the dark

    /// Two men with their baskets go down to the boats.
    private func fishermen() {
        guard let from = play.place("rua-dos-pescadores"), let to = play.place("praia") else { return }
        for i in 0..<2 {
            let at = stage.ground.standing(near: Vec2(from.x + 1.1 * Double(i), from.z - 0.9 * Double(i)))
            let p = stage.enter(play.full("pescador#\(i + 1)"), StageLook("estivador", "pescador", palette: 3 + 2 * i), at: at, heading: heading(from: at, to: to))
            p?.cargo = i == 0 ? .bread : nil
            p?.after(0.4 * Double(i)) { [weak p] in p?.go(to: Vec2(to.x + 0.8 * Double(i), to.z), pace: 1.25, within: 0.8); p?.leavesAtGoal = true }
        }
    }
    private func greet() {
        guard play.fact("saudou") == nil, let p = play["pescador#1"], distance(p.pos, game.hero.pos) < 5 else { return }
        play.set("saudou", "sim")
        for q in [p, play["pescador#2"]] { q?.watches = .hero }
        play.say([.told("Dois pescadores descem para os barcos e o cumprimentam em voz baixa, para não acordar a rua.", voice: nil)])
    }

    // MARK: The prayer

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard step.id == "orar" else { return }
        play.say([.verse("Mark.1.35", part: nil)])
        prayed = 0
    }
    private func pray(_ dt: Double) {
        guard let t = prayed else { return }
        prayed = t + dt
        if t < Self.darkness, t + dt >= Self.darkness { play.ask(.morning) }
    }

    // MARK: They look for him

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard step.id == "procuram", seen == nil, play.clock > 4, !four.isEmpty else { return [] }
        return [SceneOffer("acenar", "Erguer a mão", symbol: "hand.raised.fill")]
    }
    override func took(_ offer: String, _ step: EpisodeStep) {
        guard offer == "acenar", let who = four.first else { return }
        var plan = Care.Plan(.bless, hold: 2.6)
        plan.gaze = Point3(who.pos, y: game.world.floor(who.pos.x, who.pos.z) + 1.6)
        game.hero.heading = heading(from: game.hero.pos, to: who.pos)
        plan.onTouch = { [weak self] in self?.notice() }
        _ = game.care(plan)
    }
    private func notice() {
        guard seen == nil else { return }
        seen = 0
        play.say([.told("Ali! Lá em cima, perto das pedras! É ele!", voice: "joao")])
        gather(false, pace: 3.1)
    }
    private func search(_ dt: Double) {
        if let s = seen { seen = s + dt; return }
        // They also find him when he comes near them, and in the end without his help.
        if play.clock > 45 || four.contains(where: { distance($0.pos, game.hero.pos) < 13 }) { notice() }
    }
    /// Around him, wherever he is.
    private func gather(_ isSudden: Bool, pace: Double = 1.5) {
        let hero = game.hero.pos
        for (i, name) in ["simao", "andre", "tiago", "joao"].enumerated() {
            let a = [0.9, 2.1, 0.1, 3.0][i], r = [1.7, 2.1, 2.4, 2.6][i], at = stage.ground.standing(near: Vec2(hero.x + sin(a) * r, hero.z - cos(a) * r), beside: hero)
            if isSudden, let four = Disciple.Name(rawValue: name), let d = game.calling?[four] { game.calling?.put(d, at: at, facing: nil); d.isAway = false }
            play.performer(name)?.send(to: at, pace: pace, facing: nil)
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "sair":
            guard let at = play.place("esquina") else { return true }
            return awake == nil && distance(game.hero.pos, at) < step.raio ?? 2.6
        case "procuram":
            if four.isEmpty { return play.isQuiet && play.clock > 4 }
            guard let s = seen else { return false }
            return !game.care.isActive && (four.contains { distance($0.pos, game.hero.pos) < 3.4 } || s > 40)
        case "caminho": return play.place(way).map { distance(game.hero.pos, $0) < step.raio ?? 6 }
        default: return nil
        }
    }
    private var way: String { "para-" + (play.choice("resposta") ?? "corazim") }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "caminho": return play.place(way)
        case "procuram": return seen == nil ? four.first?.pos : game.hero.pos
        default: return nil
        }
    }
}
