// Marcos 1:21-28, the scene code of mc-sinagoga: the full benches, the three parts of the room to which he speaks, the man in the
// corner who cannot bear it, the two who want him out of the door, and what happens when he is told to be silent. What the man
// suffers shows only in his own body. Everything else is in ios/Dados/missoes/mc-sinagoga.json.
import Foundation

final class SabbathInTheHall: EpisodeScene {
    /// Those to whom he speaks, where he stands for it and what comes of it. Whoever hears badly sits beside a column.
    private static let parts: [(id: String, label: String, stand: String, voice: String, reply: String)] = [
        ("frente", "Ensinar os da frente", "diante-da-mesa", "escriba-1", "Os mestres que eu conheço repetem outros mestres. Este fala de outro jeito."),
        ("anciao", "Ensinar perto do ancião", "coluna-do-anciao", "anciao", "Ouvi cada palavra. Faz anos que eu venho aqui e só finjo que ouço."),
        ("fundo", "Ensinar os que estão de pé", "perto-da-porta", "pai", "Meu filho está pior hoje. Fique longe dele, por favor. Ele não faz por mal."),
    ]
    /// Along the benches of the walls, in metres of the hall: across, along, and the row.
    private static let seats: [(u: Double, v: Double, row: Int)] = [
        (-5.72, -4.6, 0), (-5.72, -3.5, 0), (-6.15, -2.5, 1), (-5.72, 2.4, 0), (5.72, -5.0, 0), (5.72, -3.9, 0), (6.15, -2.9, 1), (5.72, 0.9, 0), (5.72, 2.1, 0), (6.15, 3.1, 1), (-2.6, -7.12, 0), (3.6, -7.12, 0),
    ]
    /// Who came later stands on both sides of the way in.
    private static let rows = [Vec2(-1.9, 2.6), Vec2(1.9, 2.9), Vec2(-2.2, 3.7), Vec2(2.3, 4.0), Vec2(-1.8, 4.8), Vec2(2.0, 5.2), Vec2(-2.6, 5.9), Vec2(2.7, 6.3), Vec2(-1.7, 6.4)]

    private var hall: Hall? { game.world.physics.halls.first }
    private var man: StagedPerson? { play["homem"] }
    private var taught: [String] { (play.fact("ouviram") ?? "").split(separator: " ").map(String.init) }
    /// Seconds of the fit that are left, and the time since the two men came.
    private var fit = 0.0, pulling = 0.0, order = 0.0

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        if isSudden { fillBenches() }
        let n = play.state.step
        if step.id == "rua" { street() } else if isSudden, n < 3 { stand(isSudden: true) }
        guard let man else { return }
        if isSudden || step.id == "rua" { man.marks = isFreed ? Self.freed : Self.bound }
        switch step.id {
        case "ensinar": suffer(taught.count)
        case "grito":
            man.take(.standing, .pain)
            (man.tremble, man.faces, man.watches) = (0.8, .hero, .hero)
            man.speak(8)
            for p in others { p.watches = .person(man) }
            recoil(isSudden)
        case "alcancar":
            pulling = 0
            if isSudden { man.take(.standing, .pain); man.tremble = 0.8; man.settle(); recoil(true) }
            for p in guards { p.faces = .person(man) }
        case "ordem":
            if isSudden { man.take(.standing, .pain); man.tremble = 0.9; man.settle(); recoil(true) }
            (man.faces, man.watches) = (.hero, .hero)
        case "levantar":
            if isSudden { recoil(true); if let at = bed { man.place(at: at.pos, heading: at.heading) }; man.take(.lying, .rest); man.settle() }
            (man.tremble, man.faces) = (0, .nobody)
        case "pergunta":
            if isSudden { reunite() }
            for p in others { p.watches = .hero }
        default: break
        }
    }

    /// Dust, torn cloth and a shade that the lamps do not lift. The shade leaves him with the word; the cloth is still the same.
    private static let bound = BodyMarks(gloom: 0.8, dirt: 0.6, torn: 0.7), freed = BodyMarks(dirt: 0.35, torn: 0.7)
    private var isFreed: Bool { ["levantar", "pai", "pergunta", "fama"].contains(play.step.id) }

    private var guards: [StagedPerson] { ["guarda-1", "guarda-2"].compactMap { play[$0] } }
    private var others: [StagedPerson] { stage.people.filter { $0.name.hasPrefix(play.full("banco#")) } + (play.group("povo")?.members ?? []) + ["chefe", "escriba-1", "escriba-2", "anciao"].compactMap { play[$0] } }

    // MARK: Who is there

    private func fillBenches() {
        guard let hall else { return }
        func sit(_ name: String, _ look: StageLook, _ u: Double, _ v: Double, row: Int) {
            let p = hall.at(u, v), local: Double = v < -6.5 ? .pi : u < 0 ? .pi / 2 : -.pi / 2
            // The upper row has its feet on the lower bench.
            let y = game.world.floor(p.x, p.z) + (row == 1 ? Hall.seats[0].top : 0)
            let who = stage.enter(play.full(name), look, at: p, y: y, heading: local - hall.plan.rot, .seated(Hall.seats[0].top), .rest)
            who?.watches = .hero
        }
        for (i, s) in Self.seats.enumerated() { sit("banco#\(i + 1)", i % 5 == 3 ? .old(i) : i % 3 == 1 ? .woman(i + 2) : .man(i + 1), s.u, s.v, row: s.row) }
    }

    /// The last families walk up the street in front of him.
    private func street() {
        guard let g = play.group("povo") else { return }
        for (i, p) in g.members.enumerated() {
            let at = stage.ground.standing(near: Vec2(-35.5 - 2.7 * Double(i), 189.2 + 1.1 * sin(Double(i) * 2.2)), beside: Vec2(-35.5, 189.2))
            p.place(at: at, heading: 1.5 * .pi)
        }
        stand(isSudden: false)
    }
    private func stand(isSudden: Bool) {
        guard let hall, let g = play.group("povo") else { return }
        g.pace = 1.2
        g.line(Self.rows.map { hall.at($0.x, $0.z) })
        if isSudden { g.settle() }
        for p in g.members { p.faces = .hero }
    }
    /// They draw back from him, and so they stand in the way of who wants to reach him.
    private func recoil(_ isSudden: Bool) {
        guard let g = play.group("povo"), let hall else { return }
        g.pace = 1.7
        g.line([Vec2(-2.2, 5.3), Vec2(-2.6, 4.2), Vec2(-3.6, 3.4), Vec2(-1.3, 4.6), Vec2(-1.6, 3.4), Vec2(-2.6, 2.7), Vec2(-0.6, 5.6), Vec2(-4.6, 2.6), Vec2(-0.5, 3.7)].map { hall.at($0.x, $0.z) })
        if isSudden { g.settle() }
        for p in g.members { if let man { (p.faces, p.watches) = (.person(man), .person(man)) } }
    }

    // MARK: Teaching

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard step.id == "ensinar" else { return [] }
        let hero = game.hero.pos
        return Self.parts.filter { !taught.contains($0.id) }.compactMap { p in
            play.place(p.stand).flatMap { distance($0, hero) < 1.7 ? SceneOffer(p.id, p.label, symbol: "text.bubble.fill") : nil }
        }
    }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        if step.id == "alcancar" { return man?.pos }
        guard step.id == "ensinar" else { return nil }
        let left = Self.parts.filter { !taught.contains($0.id) }.compactMap { play.place($0.stand) }
        return left.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        guard step.id == "ensinar" else { return nil }
        let left = Self.parts.filter { !taught.contains($0.id) }.map { ["frente": "os da frente, junto da mesa", "anciao": "o ancião ao lado da coluna", "fundo": "os que ficaram de pé, perto da porta"][$0.id]! }
        return left.isEmpty ? step.detalhe : "Ainda não ouviram: " + left.joined(separator: "; ") + "."
    }
    override func took(_ offer: String, _ step: EpisodeStep) {
        guard step.id == "ensinar", let part = Self.parts.first(where: { $0.id == offer }) else { return }
        let to = offer == "frente" ? play["chefe"] : offer == "anciao" ? play["anciao"] : play.group("povo")?.members.min { distance($0.pos, game.hero.pos) < distance($1.pos, game.hero.pos) }
        var plan = Care.Plan(.teach, for: to, hold: 5.2)
        plan.onEnd = { [weak self] in
            guard let self, self.play.step.id == "ensinar", !self.taught.contains(part.id) else { return }
            self.play.set("ouviram", (self.taught + [part.id]).joined(separator: " "))
            self.play.say([.told(part.reply, voice: part.voice)])
            self.suffer(self.taught.count)
        }
        _ = game.care(plan)
    }
    /// With every word it is harder for him to stay.
    private func suffer(_ n: Int) {
        guard let man, n > 0 else { return }
        man.tremble = 0.45 + 0.14 * Double(n)
        man.hold(n > 1 ? .coverEar : .wrapped)
    }

    // MARK: The man

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "ensinar": return taught.count == Self.parts.count && !game.care.isActive && play.isQuiet
        case "alcancar": return man.map { distance($0.pos, game.hero.pos) < step.raio ?? 2 && play.clock > 1.5 }
        case "levantar": return nil
        default: return nil
        }
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard let man else { return }
        meet(dt, step)
        if isFreed || fit > 0 || man.posture == .lying { man.marks = man.marks.mixed(with: Self.freed, 1 - exp(-dt * 0.9)) }
        if fit > 0 { fit -= dt; man.tremble = 1 }
        guard step.id == "alcancar", play.phase == .play else { return }
        pulling += dt
        order -= dt
        guard order <= 0, let hall else { return }
        order = 0.5
        // One on each side of him. As soon as both are there they pull, and he sets himself against it.
        let door = hall.at(0, 7.3), way = heading(from: man.pos, to: door)
        for (i, p) in guards.enumerated() {
            let a = way + (i == 0 ? 0.35 : 2.6), at = Vec2(man.pos.x + sin(a) * 0.62, man.pos.z - cos(a) * 0.62)
            p.go(to: at, pace: 1.25, within: 0.16)
            if distance(p.pos, man.pos) < 0.95 { p.reach(true, to: man.point(.shoulder)); p.reach(false, to: man.point(i == 0 ? .rightHand : .leftHand)) } else { p.letGo() }
        }
        if pulling > 5, guards.contains(where: { distance($0.pos, man.pos) < 1 }), distance(man.pos, door) > 0.8 { man.go(to: door, pace: 0.2) }
    }

    /// He tears himself away and runs back into his corner. Nobody has lost anything.
    override func failed(_ step: EpisodeStep) {
        guard step.id == "alcancar", let man, let corner = play.place("canto") else { return }
        pulling = -3
        order = 3
        for p in guards { p.letGo(); p.stop() }
        man.go(to: corner, pace: 1.7)
    }

    override func ended(_ step: EpisodeStep) {
        switch step.id {
        case "alcancar":
            man?.stop()
            guard let man, let hall else { return }
            (man.faces, man.watches) = (.hero, .hero)
            // They let him go when they see who is coming.
            for (p, at) in zip(guards, [Vec2(-1.4, 6.9), Vec2(-3.0, 7.1)]) { p.letGo(); p.go(to: hall.at(at.x, at.z), pace: 1.1); p.faces = .person(man) }
        case "pai": reunite()
        default: break
        }
    }

    /// Where he falls: along the room, clear of the bench and of the wall.
    private var bed: (pos: Vec2, heading: Double)? {
        guard let hall, let man else { return nil }
        let q = localPoint(hall.plan, man.pos.x, man.pos.z)
        return (hall.at(clamp(q.x, -4.2, 3), clamp(q.z, 4.5, 6.7)), .pi / 2 - hall.plan.rot)
    }

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard step.id == "ordem", let man, let bed else { return }
        fit = 2.6
        man.faces = .nobody
        man.hold(.pain)
        man.speak(2.4)
        man.go(to: bed.pos, pace: 0.8)
        man.after(1.5) { [weak man] in man?.stop(); man?.turn(to: bed.heading) }
        man.after(2.3) { [weak man] in man?.take(.kneeling, .coverFace) }
        man.after(3.6) { [weak man] in man?.take(.lying, .rest); man?.calm() }
    }

    /// He is out in the light, and those who are still inside are no longer needed there: from the upper benches nobody finds a way.
    override func closed() { for p in stage.people where p.name.hasPrefix(play.full("banco#")) && p.posture.isLow { stage.leave(p) } }

    private var again = 0.0
    /// Somebody stood between the two: the son tries once more.
    private func meet(_ dt: Double, _ step: EpisodeStep) {
        again -= dt
        guard step.id == "pergunta", again <= 0, let son = man, let father = play["pai"], distance(son.pos, father.pos) > 0.5 else { return }
        again = 1.5
        reunite()
    }
    /// The son is back with his father.
    private func reunite() {
        guard let son = man, let father = play["pai"] else { return }
        if let g = play.groups["homem"] { stage.dismiss(g); play.groups["homem"] = nil }
        stage.embrace(father, son)
    }
}
