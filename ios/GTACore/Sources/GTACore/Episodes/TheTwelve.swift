// Marcos 3:13-19, the scene code of mc-monte: the camp at the foot of the hill, where he calls one after the other out of what he is
// doing, the climb against the wind, the one who falls behind without saying it, and the ring at the top, where each of them gets
// his hand and his name. The Gospel names no hill. Everything else is in ios/Dados/missoes/mc-monte.json.
import Foundation

final class TheTwelve: EpisodeScene {
    private struct Call { let id, name, answer: String }
    /// Those at the camp, and those whom he meets on the way up.
    private static let camp = [
        Call(id: "filipe", name: "Filipe", answer: "Eu? Espere, deixe eu acabar este nó. Pronto. Vamos."),
        Call(id: "bartolomeu", name: "Bartolomeu", answer: "Eu estava só descansando a perna. Já estou de pé."),
        Call(id: "mateus", name: "Mateus", answer: "Eu estava contando o pão de amanhã. Nunca dá. Vou assim mesmo."),
        Call(id: "tome", name: "Tomé", answer: "Lá em cima? Com esse vento? E o que é que tem lá? Está bem. Eu quero ver."),
        Call(id: "tiago-de-alfeu", name: "Tiago, filho de Alfeu", answer: "Já vou. Só me deixe levar esta lenha até o fogo. A noite deles vai ser fria."),
    ]
    private static let slope = [
        Call(id: "tadeu", name: "Tadeu", answer: "Já vou! Pastor, depois o senhor me conta o resto."),
        Call(id: "zelote", name: "Simão, o zelote", answer: "Eu já segui outros homens monte acima. Nenhum deles sabia o meu nome."),
        Call(id: "judas", name: "Judas Iscariotes", answer: "Eu trouxe água e o que sobrou do pão. Alguém tem de pensar nisso."),
    ]
    /// The Gospel names them in this order. Two brothers get one name together.
    private struct Naming { let id: String; let verse: String; let part: String?; let label: String; let after: Bearings }
    private static let names = [
        Naming(id: "simao", verse: "Mark.3.16", part: nil, label: "Dar o nome a Simão", after: .rest),
        Naming(id: "tiago", verse: "Mark.3.17", part: nil, label: "Dar o nome aos filhos de Zebedeu", after: .rest),
        Naming(id: "andre", verse: "Mark.3.18", part: "e André,", label: "Abençoar André", after: .rest),
        Naming(id: "filipe", verse: "Mark.3.18", part: "Filipe,", label: "Pôr a mão em Filipe", after: .thanks),
        Naming(id: "bartolomeu", verse: "Mark.3.18", part: "Bartolomeu,", label: "Pôr a mão em Bartolomeu", after: .rest),
        Naming(id: "mateus", verse: "Mark.3.18", part: "Mateus,", label: "Pôr a mão em Mateus", after: .coverFace),
        Naming(id: "tome", verse: "Mark.3.18", part: "Tomé;", label: "Pôr a mão em Tomé", after: .thanks),
        Naming(id: "tiago-de-alfeu", verse: "Mark.3.18", part: "Tiago filho de Alfeu;", label: "Pôr a mão em Tiago, filho de Alfeu", after: .rest),
        Naming(id: "tadeu", verse: "Mark.3.18", part: "Tadeu;", label: "Pôr a mão em Tadeu", after: .praise),
        Naming(id: "zelote", verse: "Mark.3.18", part: "Simão o zelote;", label: "Pôr a mão em Simão, o zelote", after: .thanks),
        Naming(id: "judas", verse: "Mark.3.19", part: nil, label: "Pôr a mão em Judas Iscariotes", after: .rest),
    ]

    private var walkers: Gathering?
    private var hasFallen = false, isLoaded = false, shown = false
    /// The wood that lies beside James, is under his arm, or lies at the fire.
    private enum Wood { case ground, arm, fire }
    private var wood = Wood.ground

    // MARK: Steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        game.dayPace = 1
        if isSudden { settleCamp(step) }
        guard isSudden else {
            switch step.id {
            case "falta": walkers.map { g in play.place("ombro").map { g.gather(around: $0, radius: 1.8) } }
            case "nomes": open(step)
            default: break
            }
            return
        }
        switch step.id {
        case "chamar", "fica", "subida":
            let all = Self.camp.map(\.id)
            follow(step.id == "chamar" ? all.filter(called.contains) : all + (step.id == "subida" ? Self.slope.map(\.id).filter(called.contains) : []))
        case "falta":
            follow((Self.camp + Self.slope).map(\.id).filter { $0 != "tadeu" })
            if let at = play.place("ombro"), let g = walkers { g.gather(around: at, radius: 1.8); g.settle() }
            if let who = play["tadeu"], let at = play.place("pedra") { who.place(at: at, heading: 5.2); who.take(.sitting, .rest); who.settle(); hasFallen = true }
        case "junto":
            if let who = play["tadeu"], let at = play.place("pedra"), let top = play.place("alto") {
                who.place(at: at)
                who.take(.standing, .rest)
                who.settle()
                who.send(to: top, pace: step.passo ?? 0.92, facing: nil)
            }
        case "nomes":
            for n in Self.names where named.contains(n.id) { if let who = play[n.id] { who.hold(n.after == .praise ? .thanks : n.after); who.settle() } }
            open(step)
        default: break
        }
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard dt > 0 else { return }
        carry()
        if step.id == "subida" || step.id == "falta" { lag(step) }
        if step.id == "nomes", play.phase == .play, named.count >= present.count - 4, game.life.period != .night {
            // The light goes while he comes to the last of them.
            game.dayPace = 0.045
            play.ask(.night)
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "chamar": return play.isQuiet && Self.camp.allSatisfy { called.contains($0.id) } && !isLoaded
        case "subida":
            guard let at = play.place("ombro") else { return true }
            return play.isQuiet && Self.slope.allSatisfy { called.contains($0.id) } && hasFallen && distance(game.hero.pos, at) < 5
        case "nomes": return play.isQuiet && !game.care.isActive && present.allSatisfy { named.contains($0.id) }
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) {
        if step.id == "falta", let g = walkers { stage.dismiss(g); walkers = nil }
    }
    override func closed() { game.dayPace = 1; for name in ["trouxa", "lenha"] { stage.put(name, nil) } }

    // MARK: Calling

    private var called: [String] { list("chamados") }
    private func list(_ fact: String) -> [String] { (play.fact(fact) ?? "").split(separator: " ").map(String.init) }
    private func calls(_ step: EpisodeStep) -> [Call] {
        (step.id == "chamar" ? Self.camp : step.id == "subida" ? Self.slope : []).filter { !called.contains($0.id) }
    }

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        if step.id == "nomes" { return play.isQuiet || play.clock > 9 ? blessings() : [] }
        return calls(step).compactMap { c in play[c.id].map { SceneOffer(c.id, "Chamar " + c.name, $0, reach: 3.4, symbol: "hand.wave.fill") } }
    }
    override func took(_ offer: String, _ step: EpisodeStep) {
        if step.id == "nomes" { name(offer); return }
        guard let c = calls(step).first(where: { $0.id == offer }), let who = play[c.id] else { return }
        var plan = Care.Plan(.teach, for: who, hold: 1.2)
        plan.onTouch = { [weak self] in self?.answered(c, who) }
        _ = game.care(plan)
    }
    private func answered(_ c: Call, _ who: StagedPerson) {
        guard !called.contains(c.id) else { return }
        play.set("chamados", (called + [c.id]).joined(separator: " "))
        (who.watches, who.faces) = (.hero, .hero)
        play.say([.told(c.answer, voice: c.id)])
        if c.id == "tiago-de-alfeu" { load(who); return }
        who.after(c.id == "filipe" ? 2.6 : 1.5) { [weak self, weak who] in if let who { self?.join(who) } }
    }
    private func join(_ who: StagedPerson) {
        who.upright = .standing
        who.hold(who.hasStaff ? .staff : .rest)
        if let walkers { walkers.add(who) } else { walkers = stage.gather([who]); walkers?.pace = 1.4; walkers?.follow() }
    }
    /// They are behind him already, for a mission that opens here.
    private func follow(_ ids: [String]) {
        let hero = game.hero.pos, back = game.hero.heading + .pi
        for (i, who) in ids.compactMap({ play[$0] }).enumerated() {
            let side = back + (Double(i % 3) - 1) * 0.55, far = 1.9 + 1.1 * Double(i / 3)
            who.place(at: stage.ground.standing(near: Vec2(hero.x + sin(side) * far, hero.z - cos(side) * far), beside: hero), heading: game.hero.heading)
            who.take(.standing, .rest)
            who.settle()
            join(who)
        }
        if called.contains("tiago-de-alfeu") || ids.contains("tiago-de-alfeu") { wood = .fire }
    }

    override func goal(_ step: EpisodeStep) -> Vec2? {
        let hero = game.hero.pos
        switch step.id {
        case "chamar": return calls(step).compactMap { play[$0.id]?.pos }.min { distance($0, hero) < distance($1, hero) }
        // On the way up the next one is the one who is nearest to the camp.
        case "subida": return calls(step).first.flatMap { play[$0.id]?.pos }
        case "nomes": return present.first { !named.contains($0.id) }.flatMap { place(of: $0.id)?.0 }
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "chamar":
            let left = calls(step).map(\.name)
            return left.isEmpty ? nil : "Falta chamar \(Self.row(left))."
        case "subida":
            guard let top = play.place("ombro"), distance(game.hero.pos, top) < 26 else { return nil }
            let left = calls(step).map(\.name)
            return left.isEmpty ? nil : "Você passou sem chamar \(Self.row(left)). Volte até lá."
        case "nomes": return "\(named.count) de \(present.count). O seu olhar para em cada rosto."
        default: return nil
        }
    }
    private static func row(_ n: [String]) -> String { n.count < 2 ? n.joined() : n.dropLast().joined(separator: ", ") + " e " + n[n.count - 1] }

    // MARK: The camp

    private func settleCamp(_ step: EpisodeStep) {
        animals(.donkey, "burros", radius: 2.4, facing: 1.2)
        animals(.chicken, "galinhas", radius: 2.6)
        for name in ["roda-do-fogo", "familia"] {
            for (i, p) in (play.group(name)?.members ?? []).enumerated() where i % 4 != 3 { p.take(i % 3 == 1 ? .onHeels : .sitting, .rest); p.settle() }
        }
        wood = step.id == "chamar" && !called.contains("tiago-de-alfeu") ? .ground : .fire
        // The bundle whose knot Philip ties for the old woman, and the wood.
        if let a = play.place("f-1"), let b = play.place("velha") {
            let at = Vec2(mix(a.x, b.x, 0.42), mix(a.z, b.z, 0.42)), y = game.world.floor(at.x, at.z)
            func p(_ x: Double, _ up: Double, _ z: Double) -> Point3 { Point3(x: at.x + x, y: y + up, z: at.z + z) }
            let cloth = colorBytes(0x8a5a41), cord = colorBytes(0xc2a468)
            let bundle = [CordSegment(p(-0.1, 0.15, 0.02), p(0.1, 0.16, -0.02), 0.15, color: cloth), CordSegment(p(0, 0.2, 0), p(0.02, 0.33, 0), 0.07, color: cloth), CordSegment(p(-0.24, 0.17, 0.03), p(0.24, 0.18, -0.03), 0.016, color: cord),
                          CordSegment(p(0.03, 0.32, 0), p(0.13, 0.4, 0.04), 0.03, color: cloth), CordSegment(p(0.01, 0.32, 0), p(-0.09, 0.4, -0.04), 0.03, color: cloth)]
            stage.put("trouxa") { bundle }
        }
        stage.put("lenha") { [weak self] in self?.sticks() ?? [] }
    }
    /// James takes the wood under his arm, brings it to the fire and comes back to him.
    private func load(_ who: StagedPerson) {
        isLoaded = true
        who.after(1) { [weak self, weak who] in
            guard let self, let who else { return }
            self.wood = .arm
            who.hold(.armful)
            if let fire = self.play.place("fogo") { who.go(to: Vec2(fire.x - 0.9, fire.z - 1.1), pace: 1.35, within: 0.5) }
        }
    }
    private func carry() {
        guard isLoaded, wood == .arm, let who = play["tiago-de-alfeu"], !who.isGoing, who.isUp else { return }
        (wood, isLoaded) = (.fire, false)
        join(who)
    }
    private func sticks() -> [CordSegment] {
        let c: Point3, along: Vec2, tilt: Double
        switch wood {
        case .arm:
            guard let who = play["tiago-de-alfeu"], who.isVisible else { return [] }
            let hand = who.point(.leftHand)
            (c, along, tilt) = (Point3(x: hand.x, y: hand.y + 0.05, z: hand.z), Vec2(sin(who.heading), -cos(who.heading)), 0.1)
        case .ground, .fire:
            guard var at = play.place(wood == .fire ? "fogo" : "lenha") else { return [] }
            if wood == .fire { at = Vec2(at.x - 0.75, at.z - 0.55) }
            (c, along, tilt) = (Point3(at, y: game.world.floor(at.x, at.z) + 0.07), Vec2(0.8, 0.6), 0)
        }
        let tones: [UInt32] = [0x5b4636, 0x6d543f, 0x4a392d]
        return (0..<9).map { i in
            let a = Double(i) * 2.4, r = 0.03 * Double(i).squareRoot(), side = sin(a) * r, up = abs(cos(a)) * r * 1.4, half = 0.31 + 0.05 * sin(Double(i) * 1.9)
            let m = Vec2(c.x - along.z * side, c.z + along.x * side)
            return CordSegment(Point3(x: m.x - along.x * half, y: c.y + up - tilt * half, z: m.z - along.z * half), Point3(x: m.x + along.x * half, y: c.y + up + tilt * half, z: m.z + along.z * half), 0.015 + 0.004 * Double(i % 3), color: colorBytes(tones[i % 3]))
        }
    }

    // MARK: The one who falls behind

    /// The strap of his sandal breaks at the stone. He says nothing, and only who looks back sees that one is missing.
    private func lag(_ step: EpisodeStep) {
        guard let who = play["tadeu"], let stone = play.place("pedra"), let top = play.place("ombro") else { return }
        if !hasFallen {
            guard step.id == "subida", called.contains("tadeu"), who.gathering === walkers else { return }
            if distance(who.pos, stone) < 7 || distance(game.hero.pos, top) < 9 {
                hasFallen = true
                walkers?.remove(who)
                (who.faces, who.watches) = (.nobody, .nobody)
                who.go(to: stone, pace: 0.7, within: 0.4)
            }
            return
        }
        if step.id == "subida" || play.phase == .play, who.posture == .standing, !who.isGoing, who.isUp, distance(who.pos, stone) < 1.6, !game.care.isActive { who.take(.sitting, .rest) }
    }

    // MARK: The names

    private var named: [String] { list("nomeados") }
    /// The four are only there where their bodies are.
    private var present: [Naming] { Self.names.filter { place(of: $0.id) != nil } }
    private func place(of id: String) -> (Vec2, Double)? {
        if let who = play[id] { return (who.pos, who.y) }
        guard let four = Disciple.Name(rawValue: id), let d = game.calling?[four], !d.isAway else { return nil }
        return (d.pos, d.y)
    }

    private func open(_ step: EpisodeStep) {
        // Without the bodies of the four their names are still said.
        if game.calling?[.simao] == nil, named.isEmpty { play.say([.verse("Mark.3.16", part: nil), .verse("Mark.3.17", part: nil), .verse("Mark.3.18", part: "e André,")]) }
        guard !shown, let c = play.place("alto"), let lake = play.place("lago") else { return }
        shown = true
        let a = heading(from: lake, to: c), side = a + 0.42, eye = Vec2(c.x + sin(side) * 8.2, c.z - cos(side) * 8.2), y = game.world.floor(c.x, c.z)
        play.show(from: Point3(eye, y: max(y, game.world.floor(eye.x, eye.z)) + 2.9), to: Point3(x: c.x - sin(a) * 6, y: y - 0.2, z: c.z + cos(a) * 6), fov: 50, seconds: 6)
    }

    private func blessings() -> [SceneOffer] {
        present.filter { !named.contains($0.id) }.compactMap { n in
            if let who = play[n.id] { return who.isGoing ? nil : SceneOffer(n.id, n.label, who) }
            return place(of: n.id).map { SceneOffer(n.id, n.label, at: $0.0, height: $0.1, reach: 2.3, symbol: "text.bubble.fill") }
        }
    }
    private func name(_ id: String) {
        guard let n = present.first(where: { $0.id == id }), !named.contains(id), let at = place(of: id) else { return }
        // His hand stays longest on the last one.
        var plan = play[id].map { Care.Plan(.lay(.shoulder), for: $0, hold: id == "judas" ? 3.4 : 1.4) } ?? Care.Plan(.bless, hold: 2)
        if play[id] == nil { plan.gaze = Point3(at.0, y: at.1 + 1.6) }
        plan.onTouch = { [weak self] in
            guard let self, !self.named.contains(id) else { return }
            self.play.set("nomeados", (self.named + [id]).joined(separator: " "))
            self.play.say([.verse(n.verse, part: n.part)])
            guard let who = self.play[id] else { return }
            if id == "judas" {
                // He bears the hand, and looks away to the lake.
                if let lake = self.play.place("lago") { who.after(1.3) { [weak who] in who?.watches = .place(Point3(lake, y: 2)) } }
            } else {
                who.after(1.1) { [weak who] in who?.hold(n.after) }
                if n.after == .praise { who.after(5) { [weak who] in who?.hold(.thanks) } }
            }
        }
        _ = game.care(plan)
    }

    // MARK: Bread

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard step.id == "pao", name == "gesto" else { return }
        // From hand to hand around the ring.
        for (i, who) in Self.names.compactMap({ play[$0.id] }).enumerated() {
            who.after(2.2 + 0.9 * Double(i)) { [weak who] in who?.hold(.offer); who?.cargo = .bread }
            who.after(3.1 + 0.9 * Double(i)) { [weak who] in who?.cargo = nil; who?.hold(.rest) }
        }
    }

    override class func remains(_ game: GameSimulation) {
        // The people of the camp have gone home. The donkey of the man who keeps the fire is still there.
        game.animals?.settle(.donkey, at: Vec2(-244, -128), radius: 2.4, facing: 1.2)
    }
}
