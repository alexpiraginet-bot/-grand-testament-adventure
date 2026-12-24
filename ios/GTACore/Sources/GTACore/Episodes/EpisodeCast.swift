// Puts the people of a mission where its marks say. The same marks open a scene at once, when it begins or is taken up again, and
// change it while he watches, when a step begins.
import Foundation

extension EpisodeMark {
    /// Somebody at a place, for the end of a walk.
    init(_ name: String, em: String) { self.init(nome: name, em: em) }
    private init(nome: String, em: String) {
        (self.nome, grupo, maca, lampada, doente, figura, cor, altura, quantos, elenco, self.em, de) = (nome, nil, nil, nil, nil, nil, nil, nil, nil, nil, em, nil)
        (rumo, olha, postura, bracos, tremor, cajado, passo, ordem, raio, aberto, sai, fala, rotulo, noite) = (nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil)
    }
    /// The same for a person whose name the step says.
    func named(_ name: String) -> EpisodeMark { nome != nil || grupo != nil || maca != nil ? self : EpisodeMark(self, name) }
    private init(_ m: EpisodeMark, _ name: String) {
        (nome, grupo, maca, lampada, doente, figura, cor, altura, quantos, elenco, em, de) = (name, nil, nil, nil, nil, m.figura, m.cor, m.altura, nil, m.elenco, m.em, m.de)
        (rumo, olha, postura, bracos, tremor, cajado, passo, ordem, raio, aberto, sai, fala, rotulo, noite) = (m.rumo, m.olha, m.postura, m.bracos, m.tremor, m.cajado, m.passo, nil, nil, nil, m.sai, m.fala, m.rotulo, m.noite)
    }

    /// The body: the figures that the script names, or somebody of the crowd by his number.
    func look(_ n: Int = 0) -> StageLook {
        var look: StageLook
        if let figura { look = StageLook(palette: cor ?? -1, height: altura); look.figures = figura } else {
            let k = (elenco ?? 0) + n
            look = k % 7 == 5 ? .old(k, woman: k % 2 == 0) : k % 2 == 0 ? .man(k) : .woman(k)
            if let cor { look.palette = cor }
            if let altura { look.height = altura }
        }
        return look
    }
}

extension EpisodePlay {
    /// `afterCare`: his posture changes under the hands of Jesus, so only the rest is set.
    func set(_ m: EpisodeMark, isSudden: Bool, afterCare: Bool = false) {
        if let name = m.grupo { crowd(name, m, isSudden); return }
        if let name = m.maca { stretcher(name, m, isSudden); return }
        if let name = m.lampada {
            let to = m.sai == true ? nil : m.em
            stage.lamp(full(name), at: to.flatMap(place), y: to.flatMap(episode.height), heading: (m.rumo ?? 0) * .pi / 180)
            return
        }
        guard let name = m.nome else { return }
        if let four = Disciple.Name(rawValue: name) { if let d = game.calling?[four] { friend(d, m, isSudden) }; return }
        guard let who = self[name] ?? newcomer(name, m, isSudden) else { return }
        dress(who, m, isSudden, afterCare: afterCare)
    }

    private func newcomer(_ name: String, _ m: EpisodeMark, _ isSudden: Bool) -> StagedPerson? {
        guard let to = (isSudden ? m.em ?? m.de : m.de ?? m.em), let at = place(to) else { return nil }
        let posture = m.poses ?? .standing, facing = m.rumo.map { $0 * .pi / 180 }
        // Somebody lies exactly where he was put; whoever stands finds a free place beside a wall.
        let p = posture.isLow ? at : stage.ground.standing(near: at)
        return stage.enter(full(name), m.look(), at: p, y: episode.height(to), heading: facing ?? heading(from: p, to: game.hero.pos), posture, m.arms ?? .rest, isSudden: isSudden)
    }

    private func dress(_ who: StagedPerson, _ m: EpisodeMark, _ isSudden: Bool, afterCare: Bool) {
        if let t = m.tremor { if t < who.tremble && !isSudden { who.calm() } else { who.tremble = t } }
        if let s = m.cajado { who.hasStaff = s; if s && m.arms == nil { who.hold(.staff) } }
        look(who, m)
        if !afterCare {
            if let p = m.poses { who.take(p, m.arms); if !p.isLow { who.upright = p } } else if let b = m.arms { who.hold(b) }
        } else if let p = m.poses { if !p.isLow { who.upright = p } } else if let b = m.arms { who.hold(b) }
        let facing = m.rumo.map { $0 * .pi / 180 }
        if m.sai == true {
            if isSudden { stage.leave(who, isSudden: true); return }
            guard let to = m.em.flatMap(place) else { stage.leave(who); return }
            who.go(to: to, pace: m.passo ?? 1.15, within: 0.5)
            who.leavesAtGoal = true
            return
        }
        guard let name = m.em, let to = place(name) else {
            if let facing, isSudden { who.heading = facing } else if let facing { who.turn(to: facing) }
            if isSudden { who.settle() }
            return
        }
        if isSudden {
            let isLow = who.posture.isLow, p = isLow ? to : stage.ground.standing(near: to)
            who.place(at: p, y: episode.height(name) ?? game.world.floor(p.x, p.z), heading: facing ?? (isLow ? nil : heading(from: p, to: game.hero.pos)))
            if let y = episode.height(name) { who.rests(on: y, over: game.world.floor(p.x, p.z)) }
            who.settle()
        } else if distance(who.pos, to) > 0.2, m.poses?.isLow != true || m.de != nil {
            if let g = who.gathering { g.remove(who) }
            if let low = m.poses, low.isLow {
                // He walks there first and sits or lies down then.
                who.take(who.upright)
                who.go(to: to, pace: m.passo ?? 1.15, facing: facing)
                rest(who, low, m.arms, at: to)
            } else { who.go(to: to, pace: m.passo ?? 1.15, facing: facing) }
        }
    }
    /// Whom he looks at may have come later than he.
    func look(_ who: StagedPerson, _ m: EpisodeMark) {
        guard let o = m.olha else { return }
        who.watches = aim(o)
        if !who.posture.isLow || m.poses != nil { who.faces = aim(o) }
    }
    private func rest(_ who: StagedPerson, _ low: Posture, _ arms: Bearings?, at: Vec2, tries: Int = 40) {
        who.after(0.5) { [weak self, weak who] in
            guard let self, let who, tries > 0 else { return }
            if who.isGoing { self.rest(who, low, arms, at: at, tries: tries - 1) } else if distance(who.pos, at) < 1.2 { who.take(low, arms) }
        }
    }

    func aim(_ name: String) -> StageAim {
        if name == "ele" { return .hero }
        if let p = self[name] { return .person(p) }
        if let at = place(name) { return .place(Point3(at, y: (episode.height(name) ?? game.world.floor(at.x, at.z)) + 1.5)) }
        return .nobody
    }

    // MARK: Groups

    private func crowd(_ name: String, _ m: EpisodeMark, _ isSudden: Bool) {
        let g = groups[name] ?? {
            var people: [StagedPerson] = []
            let from = (isSudden ? m.em ?? m.de : m.de ?? m.em).flatMap(place) ?? game.hero.pos
            for i in 0..<(m.quantos ?? 6) {
                // They come one after the other, not as one.
                let a = Double(i) * 2.4, r = 0.75 * Double(i).squareRoot() + (m.de == nil ? 0.8 : 0), at = stage.ground.standing(near: Vec2(from.x + sin(a) * r, from.z - cos(a) * r), beside: from)
                if let p = stage.enter(full("\(name)#\(i + 1)"), m.look(i), at: at, heading: heading(from: at, to: game.hero.pos), m.poses ?? .standing, m.arms ?? .rest, isSudden: isSudden) { people.append(p) }
            }
            let g = stage.gather(people)
            groups[name] = g
            return g
        }()
        if let v = m.passo { g.pace = v }
        if let o = m.olha { g.watches = aim(o); for p in g.members { p.watches = aim(o) } }
        for p in g.members {
            if let t = m.poses { p.take(t, m.arms) } else if let b = m.arms { p.hold(b) }
            if let t = m.tremor { p.tremble = t }
            if isSudden { p.settle() }
        }
        if m.sai == true {
            let to = m.em.flatMap(place)
            for (i, p) in g.members.enumerated() {
                g.remove(p)
                guard !isSudden, let to else { stage.leave(p, isSudden: isSudden); continue }
                p.after(0.5 * Double(i)) { [weak p] in p?.go(to: Vec2(to.x + 0.9 * sin(Double(i) * 2.4), to.z + 0.9 * cos(Double(i) * 2.4)), pace: m.passo ?? 1.15, within: 0.8); p?.leavesAtGoal = true }
            }
            stage.dismiss(g)
            groups[name] = nil
            return
        }
        switch m.ordem {
        case "segue": g.follow(m.olha.flatMap { self[$0] })
        case "livre": g.rest()
        case "fila":
            if let a = m.em.flatMap(place) {
                let way = (m.rumo ?? 0) * .pi / 180, gap = m.raio ?? 0.95
                g.line((0..<g.members.count).map { Vec2(a.x + sin(way) * gap * Double($0), a.z - cos(way) * gap * Double($0)) })
                if isSudden { g.settle() }
            }
        default:
            if let at = m.em.flatMap(place) {
                g.gather(around: at, radius: m.raio ?? 1.9, open: m.aberto.map { $0 * .pi / 180 })
                if isSudden { g.settle() }
            }
        }
    }

    // MARK: The stretcher

    private func stretcher(_ name: String, _ m: EpisodeMark, _ isSudden: Bool) {
        if let l = litters[name] {
            if m.sai == true {
                litters[name] = nil
                if !isSudden, let to = m.em.flatMap(place) { stage.takeAway(l, to: to, pace: m.passo ?? 1.0); return }
                let men = l.bearers
                stage.remove(l)
                for p in men { stage.leave(p, isSudden: isSudden) }
                return
            }
            if m.ordem == "livre" {
                if let at = m.em.flatMap(place) {
                    if isSudden { l.place(at: at, heading: m.rumo.map { $0 * .pi / 180 }) } else { l.lower(at: at, pace: m.passo ?? 0.95); return }
                }
                l.lower()
                if isSudden { l.settle() }
            } else if let at = m.em.flatMap(place) { if !isSudden { l.raise(); l.go(to: at, pace: m.passo ?? 0.95) } else { l.place(at: at, heading: m.rumo.map { $0 * .pi / 180 }) } }
            return
        }
        guard let at = m.em.flatMap(place) else { return }
        let bearers = (0..<4).compactMap { i -> StagedPerson? in
            var look = StageLook.man((m.elenco ?? 0) + i)
            look.height = 1.71 + 0.02 * Double(i % 2)
            return stage.enter(full("\(name)#\(i + 1)"), look, at: at, isSudden: isSudden)
        }
        guard bearers.count == 4 else { return }
        litters[name] = stage.litter(bearers, with: m.doente.flatMap { self[$0] }, at: at, heading: (m.rumo ?? 0) * .pi / 180, isUp: m.ordem != "livre")
    }

    // MARK: The four

    private func friend(_ d: Disciple, _ m: EpisodeMark, _ isSudden: Bool) {
        if m.sai == true { d.errand = nil; d.isAway = true; return }
        guard let to = m.em.flatMap(place) else { if m.ordem == "segue" { d.errand = nil; if d.isAway { game.calling?.join(d, game.hero.pos) } }; return }
        let facing = m.rumo.map { $0 * .pi / 180 }
        if isSudden || d.isAway { game.calling?.put(d, at: isSudden ? to : m.de.flatMap(place) ?? to, facing: facing) }
        d.isAway = false
        d.errand = Errand(.walk(to: to, pace: m.passo ?? 1.3, facing: facing))
    }
}
