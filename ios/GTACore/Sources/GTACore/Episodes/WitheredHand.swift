// Marcos 3:1-6, the scene code of mc-mao: the benches of the synagogue on a sabbath of rain, the man who has to be called to the middle
// and may lose heart on the way, the three who are asked and look away, and the hand. The words are in ios/Dados/missoes/mc-mao.json.
//
// Uncertain: the text names neither the town nor the trade of the man. Cafarnaum follows from "outra vez" and Mark 1:21; that he laid
// stones is a choice of the game, close to an old tradition that Jerome reports. The right hand is told by Luke 6:6.
import Foundation

final class WitheredHand: EpisodeScene {
    /// The wall of the yard that he works on, east of the synagogue: the middle of each two metres, and the end that is not built yet.
    static let wall = [Vec2(-47.5, 174.6), Vec2(-47.5, 176.6), Vec2(-47.5, 178.6)]
    static let silent = ["calado-1", "calado-2", "calado-3"]
    /// Who sits on the other benches, in metres of the hall: across, along, and the row.
    private static let seats: [(u: Double, v: Double, row: Int)] = [
        (-6.15, -4.7, 1), (-5.72, -1.7, 0), (-6.15, 2.2, 1), (-5.72, 4.6, 0), (5.72, -4.9, 0), (6.15, -2.0, 1), (5.72, 1.9, 0), (6.15, 4.3, 1), (3.5, -7.12, 0), (-0.6, -7.12, 0),
    ]
    /// What the three do instead of an answer.
    private static let replies = [
        "calado-1": "Ele abre a boca para responder. Não responde.",
        "calado-2": "Este sabe a Lei de cor. Baixa os olhos para as próprias mãos.",
        "calado-3": "Ele ajeita a franja do manto, uma vez, e outra, e não diz nada.",
    ]

    private lazy var seating = Seating(stage)
    private var hall: Hall? { game.world.physics.halls.first }
    private var man: StagedPerson? { play["homem"] }
    private var isCalled = false, order = 0.0, alone = 0.0
    private var looked: [String] { (play.fact("olhou") ?? "").split(separator: " ").map(String.init) }

    private func seat(_ place: String, _ degrees: Double) -> SeatPlace? { play.place(place).map { SeatPlace($0, degrees, height: 0.42, reach: 0.72) } }
    private var hisSeat: SeatPlace? { seat("lugar-homem", 275.7) }

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        let isInside = step.id != "agua", healed = ["calados", "noite", "agua"].contains(step.id)
        if isSudden, isInside { fillBenches() }
        if isSudden, isInside, !["pergunta", "mao", "calados", "noite"].contains(step.id), let at = hisSeat { seating.seat(man, at, .hiddenHand, isSudden: true) }
        if isSudden, ["homem", "meio", "pergunta", "mao"].contains(step.id), let at = seat("lugar-mestre", 95.7) { seating.seat(play["construtor"], at, isSudden: true) }
        if isSudden, isInside, step.id != "noite" { for (name, degrees) in zip(Self.silent, [95.7, 185.7, 275.7]) { if let at = seat("lugar-\(name.suffix(1))", degrees) { seating.seat(play[name], at, isSudden: true) } } }
        switch step.id {
        case "meio":
            (isCalled, alone) = (false, 0)
        case "pergunta", "mao":
            if isSudden { stand(.hiddenHand) }
            for name in looked { bow(play[name]) }
            for p in listeners { p.watches = man.map { .person($0) } ?? .hero }
        case "calados":
            if isSudden { stand(.bothHands) }
            leave()
            approach(isSudden: isSudden)
        case "noite":
            for p in [man, play["construtor"]] { p?.letGo() }
            if isSudden { goHome(Self.silent) }
            // They were together the whole afternoon: the sun is low when he comes out.
            if !isSudden || game.life.period == .morning { game.life.show(.sunset) }
        case "agua":
            seating.clear()
            clearBenches()
            goHome(Self.silent + ["tecelao", "velho", "chefe"])
        default: break
        }
        if healed { man?.tremble = 0 }
    }

    private var listeners: [StagedPerson] { stage.people.filter { $0.name.hasPrefix(play.full("banco#")) } + ["tecelao", "velho", "chefe", "construtor"].compactMap { play[$0] } }

    private func fillBenches() {
        guard let hall else { return }
        for (i, s) in Self.seats.enumerated() {
            let p = hall.at(s.u, s.v), local: Double = s.v < -6.5 ? .pi : s.u < 0 ? .pi / 2 : -.pi / 2
            // The upper row has its feet on the lower bench.
            let y = game.world.floor(p.x, p.z) + (s.row == 1 ? Hall.seats[0].top : 0)
            let who = stage.enter(play.full("banco#\(i + 1)"), i % 4 == 2 ? .old(i + 3) : i % 3 == 1 ? .woman(i + 4) : .man(i + 5), at: p, y: y, heading: local - hall.plan.rot, .seated(Hall.seats[0].top), .rest)
            who?.watches = .hero
        }
    }
    private func clearBenches() { for p in stage.people where p.name.hasPrefix(play.full("banco#")) { stage.leave(p, isSudden: true) } }

    private func goHome(_ names: [String]) { for name in names { play[name].map { stage.leave($0, isSudden: true) } } }

    /// He stands in the middle, before everybody.
    private func stand(_ arms: Bearings) {
        guard let man, let at = middle else { return }
        man.isCarried = false
        man.place(at: at, heading: .pi)
        man.take(.standing, arms)
        man.settle()
        man.faces = .hero
    }

    // MARK: To the middle

    /// Where he stands before everybody: the middle of the room, or before Jesus when he is there himself.
    private var middle: Vec2? {
        guard let at = play.place("meio") else { return nil }
        let hero = game.hero.pos, d = distance(at, hero)
        guard d < 1.25 else { return at }
        let from = man?.pos ?? at, away = distance(from, hero) > 0.1 ? heading(from: hero, to: from) : 0
        return Vec2(hero.x + sin(away) * 1.3, hero.z - cos(away) * 1.3)
    }

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "meio":
            guard !isCalled, let man, man.posture.isLow else { return [] }
            return [SceneOffer("chamar", "Chamar para o meio", man, reach: 3, symbol: "hand.wave.fill")]
        case "pergunta":
            if play.fact("perguntou") == nil {
                guard let at = play.place("meio"), distance(at, game.hero.pos) < 3 else { return [] }
                return [SceneOffer("perguntar", "Perguntar a todos", symbol: "text.bubble.fill")]
            }
            return Self.silent.filter { !looked.contains($0) }.compactMap { name in play[name].map { SceneOffer("olhar:" + name, "Olhar nos olhos dele", $0, reach: 2.7, symbol: "eye.fill") } }
        default: return []
        }
    }

    override func took(_ offer: String, _ step: EpisodeStep) {
        if offer == "chamar", let man {
            var plan = Care.Plan(.invite, for: man, hold: 2.2)
            plan.onTouch = { [weak self] in
                guard let self else { return }
                self.play.say([.verse("Mark.3.3", part: nil)])
                (self.isCalled, self.alone, self.order) = (true, 0, 0)
                self.seating.rise(self.man, .hiddenHand)
                for p in self.listeners { p.watches = self.man.map { .person($0) } ?? .hero }
            }
            game.care(plan)
        }
        if offer == "perguntar" {
            var plan = Care.Plan(.teach, hold: 5)
            plan.gaze = play["calado-2"]?.point(.eyes)
            plan.onTouch = { [weak self] in self?.play.say([.verse("Mark.3.4", part: "E disse-lhes: É lícito no sábado fazer o bem, ou o mal? Salvar uma pessoa, ou matá-la?")]) }
            plan.onEnd = { [weak self] in self?.play.set("perguntou", "sim") }
            game.care(plan)
        }
        guard offer.hasPrefix("olhar:") else { return }
        let name = String(offer.dropFirst(6))
        guard let who = play[name], !looked.contains(name) else { return }
        who.watches = .hero
        var plan = Care.Plan(.look, for: who, hold: 2.6)
        plan.onTouch = { [weak self, weak who] in
            guard let self, !self.looked.contains(name) else { return }
            self.play.set("olhou", (self.looked + [name]).joined(separator: " "))
            who?.after(0.9) { [weak self, weak who] in self?.bow(who) }
            self.play.say([.told(Self.replies[name]!, voice: nil)])
        }
        game.care(plan)
    }
    private func bow(_ who: StagedPerson?) { who?.watches = .nobody; who?.hold(.ashamed) }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        seating.update(dt)
        if step.id == "banco", play.phase == .after, let at = seat("lugar-mestre", 95.7) {
            if let old = play["construtor"] { old.gathering?.remove(old); seating.seat(old, at, pace: 0.8) }
        }
        if step.id == "meio", play.phase == .play { lead(dt) }
    }

    /// He comes along as long as Jesus is near him. Alone before all those eyes he turns back, and can be called again.
    private func lead(_ dt: Double) {
        guard isCalled, let man, let at = play.place("meio"), let middle, man.isUp, !man.posture.isLow, !man.isCarried else { return }
        order -= dt
        let hero = game.hero.pos, d = distance(man.pos, hero)
        alone = d > 4.4 ? alone + dt : 0
        if alone > 1.2 {
            isCalled = false
            man.stop()
            if let at = hisSeat { seating.seat(man, at, .hiddenHand, pace: 1.2) }
            play.say([.told("Sozinho no meio da sala ele perde a coragem e volta para a coluna. Ele não está bravo. Está com vergonha.", voice: nil)])
            return
        }
        guard order <= 0 else { return }
        order = 0.4
        if distance(hero, at) < 2.4 {
            if distance(man.pos, middle) > 0.35 { man.go(to: middle, pace: 0.85, within: 0.2) } else { man.faces = .hero }
        } else if d > 1.7 {
            let k = 1.3 / d
            man.go(to: Vec2(mix(hero.x, man.pos.x, k), mix(hero.z, man.pos.z, k)), pace: 0.95, within: 0.3)
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "meio":
            guard let man, let at = play.place("meio") else { return true }
            return isCalled && !man.isGoing && distance(man.pos, at) < 2.7 && distance(game.hero.pos, at) < 2.6 && play.isQuiet
        case "pergunta": return looked.count == Self.silent.count && !game.care.isActive && play.isQuiet
        default: return nil
        }
    }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "meio": return isCalled ? play.place("meio") : man?.pos
        case "pergunta":
            if play.fact("perguntou") == nil { return play.place("meio") }
            return Self.silent.filter { !looked.contains($0) }.compactMap { play[$0]?.pos }.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "meio": return isCalled ? "Vá com ele até o meio da sala, devagar." : nil
        case "pergunta": return play.fact("perguntou") == nil ? nil : "Olhe nos olhos dos três que observam. \(looked.count) de 3."
        default: return nil
        }
    }

    // MARK: The hand

    override func touched(_ name: String, _ step: EpisodeStep) {
        if name == "construtor" { play["construtor"]?.watches = .hero }
        guard step.id == "mao", name == "homem", let man else { return }
        (man.faces, man.watches, man.tremble) = (.hero, .hero, 0.25)
        man.after(1.3) { [weak man] in man?.take(.standing, .stretch) }
        man.after(3.2) { [weak self, weak man] in
            man?.tremble = 0
            man?.watches = .nobody
            for p in self?.listeners ?? [] { p.watches = man.map { .person($0) } ?? .hero }
        }
        man.after(4.4) { [weak man] in man?.hold(.bothHands) }
        for (i, p) in listeners.enumerated() where p !== play["construtor"] && i % 3 == 0 { p.after(3.4 + 0.3 * Double(i % 4)) { [weak p] in p?.hold(i % 2 == 0 ? .folded : .thanks) } }
    }

    /// The three rise and go out, and look at nobody.
    private func leave() {
        for (i, name) in Self.silent.enumerated() {
            guard let who = play[name] else { continue }
            (who.watches, who.faces) = (.nobody, .nobody)
            who.after(0.4 + 0.9 * Double(i)) { [weak self, weak who] in
                guard let self, let who, let out = self.play.place(i == 1 ? "rua-oeste" : "rua-leste") else { return }
                who.hold(.rest)
                self.seating.rise(who)
                who.after(2.4) { [weak who] in who?.go(to: out, pace: 1.25, within: 0.8); who?.leavesAtGoal = true }
            }
        }
    }
    /// The old builder comes to him and takes him in his arms.
    private func approach(isSudden: Bool) {
        guard let old = play["construtor"], let man else { return }
        man.hold(.bothHands)
        if isSudden {
            let at = Vec2(man.pos.x - 0.85, man.pos.z + 0.1)
            old.isCarried = false
            old.place(at: at, heading: .pi / 2)
            old.take(.standing, .rest)
            old.settle()
        } else {
            seating.rise(old)
        }
        old.hasStaff = false
        old.after(isSudden ? 0.2 : 3.6) { [weak self, weak old, weak man] in
            guard let self, let old, let man else { return }
            man.faces = .person(old)
            old.go(to: Vec2(man.pos.x - 0.8, man.pos.z + 0.1), pace: 0.85, within: 0.25)
        }
    }

    override func ended(_ step: EpisodeStep) {
        if step.id == "calados", let old = play["construtor"], let man { stage.embrace(old, man) }
    }

    /// From the upper benches nobody finds a way out.
    override func closed() {
        seating.clear()
        clearBenches()
    }
}

extension Furnisher {
    /// The wall of the yard that is being built beside the synagogue, and what a mason has around him.
    mutating func wallOfTheYard() {
        for (i, p) in WitheredHand.wall.enumerated() {
            let h = terrain.heightAt(p), isEnd = i != 1
            plot.take(Footprint(x: p.x, z: p.z, hx: 0.96, hz: 0.3, rot: -.pi / 2))
            // Its broken side looks at the mason, south.
            dressing.layBoth(isEnd ? "Feira / muro ponta" : "Feira / muro 2", at: Point3(p, y: h), Rotation3(yaw: i == 0 ? .pi / 2 : -.pi / 2), size: Float3(1.01, 0.95, 1), tone: 0xf0e4d4, change: 46, far: 420)
            dressing.stop(Obstacle(x: p.x, z: p.z, hx: 1, hz: 0.27, rot: -.pi / 2, bottom: h - 0.8, top: h + (isEnd ? 0.5 : 0.86)))
        }
        // The stones that wait, the sack of lime and the trough.
        for (i, s) in [(-46.3, 180.2, 0.34), (-46.0, 179.4, 0.28), (-46.6, 181.0, 0.25), (-45.6, 180.4, 0.31), (-46.2, 181.7, 0.22), (-48.4, 181.6, 0.2)].enumerated() {
            let p = Vec2(s.0, s.1), h = terrain.heightAt(p), scale = Float(s.2)
            dressing.layBoth("Feira / rocha \(1 + i % 4)", at: Point3(p, y: h), Rotation3(yaw: Double(i) * 1.9), size: Float3(scale * 1.15, scale, scale), tone: [0xf2e6d4, 0xd9cfc0, 0xe4d8c6][i % 3], change: 40, far: 90)
            dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.5 * s.2, hz: 0.5 * s.2, rot: Double(i) * 1.9, bottom: h - 0.4, top: h + 0.7 * s.2))
        }
        func put(_ kind: ObjectKind, _ x: Double, _ z: Double, _ half: Point3, _ part: Dressing.Part) {
            let p = Vec2(x, z)
            dressing.set(kind, at: Point3(p, y: terrain.heightAt(p)), yaw: x * 3 + z, half: half, [part])
        }
        put(.sack, -45.2, 178.4, Point3(x: 0.26, y: 0.28, z: 0.26), .init(name: "Feira / saco aberto", scale: 1, tone: 0xf4efe6))
        put(.sack, -45.0, 177.5, Point3(x: 0.39, y: 0.175, z: 0.3), .init(name: "Feira / saco", scale: 0.92, tone: 0xeadcc2))
    }
}
