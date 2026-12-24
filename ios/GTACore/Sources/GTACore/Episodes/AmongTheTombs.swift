// Marcos 5:1-20, the scene code of mc-sepulcros: the three traces on the way up, the man who runs from whoever runs at him and comes to
// the one who stands still, the command, the shade that leaves him, the water, the tunic and his sister. The words are in
// ios/Dados/missoes/mc-sepulcros.json, the tombs in TombsOfTheEast.swift.
//
// The unclean spirit is never seen. What is seen is what the man suffers: he shakes, he breathes hoarsely, he keeps apart, his cloth is
// torn, and a cold shade with dust clings to him until it goes. He speaks only what the verses say until he is free. The herd is told.
//
// Uncertain: the Gospel gives him no sister and no tunic, only that he was seen "vestido" and was sent "aos teus". Both are of the game.
import Foundation

final class AmongTheTombs: EpisodeScene {
    static let bound = BodyMarks(gloom: 0.85, dirt: 0.6, torn: 0.75), freed = BodyMarks(dirt: 0.38, torn: 0.75), washed = BodyMarks(dirt: 0.12, torn: 0.75), clothed = BodyMarks(dirt: 0.06)
    /// He runs when somebody comes nearer than `near` or runs at him within `far`, and sees who stands still within `sight`.
    static let near = 8.0, far = 27.0, sight = 23.0, patience = 3.2
    /// The dye of the tunic that his sister folded for him.
    static let newTunic = 0
    private static let traces = ["ferros", "jarro", "pano"]

    private var man: StagedPerson? { play["homem"] }
    private var seen: [String] { (play.fact("viu") ?? "").split(separator: " ").map(String.init) }
    /// How many of the three words have been spoken.
    private var words: Int { play.fact("ordem").flatMap(Int.init) ?? 0 }
    private var isFree: Bool { words >= 3 || ["levanta", "agua", "tunica", "povo", "barco", "casa", "irma"].contains(play.step.id) }

    private var tomb = 1, still = 0.0, rest = 0.0, breath = 2.0, isComing = false, order = 0.0, quiet = 0.0, held = 0.0, since = 0.0, goal = AmongTheTombs.bound
    private var gone: (from: Vec2, age: Double)?

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        // The iron, the rag and the bundle are there from the beginning of the way.
        stage.put(play.full("ferros"), TombThings.iron(game.world.terrain))
        stage.put(play.full("pano"), TombThings.rag(game.world.terrain))
        let name = play.full("trouxa")
        stage.place(name) { [weak self] in (self?.bundle.map { [TombThings.sack($0.at, $0.yaw)] } ?? []) + (self?.jar ?? []) }
        stage.put(name) { [weak self] in self?.bundle.map { TombThings.cord($0.at, $0.yaw) } ?? [] }
        stage.place(play.full("tira"), TombThings.strip(game.world.terrain))
        if ["povo", "barco", "casa", "irma"].contains(step.id) { man?.look.palette = Self.newTunic }
        goal = marks(at: step.id)
        if isSudden { man?.marks = goal }

        switch step.id {
        case "aviso", "rastros", "encontro":
            man?.hold(.clutchHead)
            man?.tremble = 0.55
            (tomb, still, isComing) = (1, 0, false)
        case "ordem":
            if isSudden { lay() }
            man?.tremble = words == 0 ? 0.7 : 0.9
            if words >= 3 { man?.tremble = 0; man?.take(.onHeels, .bothHands); man?.settle() }
        case "levanta":
            if isSudden { lay(); man?.take(.onHeels, .bothHands); man?.settle() }
        case "barco":
            man?.take(.standing, .rest)
            if isSudden { man?.settle() }
        case "casa":
            guard let man else { break }
            man.gathering?.remove(man)
            man.stop()
            (man.faces, man.watches) = (.hero, .hero)
            man.take(.oneKnee, .plead)
            if isSudden { man.settle() }
        case "irma":
            guard let man, let sister = play["irma"] else { break }
            (held, since) = (0, 0)
            sister.hold(.rest)
            sister.watches = .person(man)
            meet(sister, man)
        default: break
        }
        if isFree { man?.calm() }
    }

    private func marks(at step: String) -> BodyMarks {
        switch step {
        case "aviso", "rastros", "encontro": return Self.bound
        case "ordem": return words >= 3 ? Self.freed : Self.bound
        case "levanta", "agua": return Self.freed
        case "tunica": return Self.washed
        default: return Self.clothed
        }
    }

    /// Where he fell down before Jesus.
    private var ground: Vec2 {
        let bits = (play.fact("chao") ?? "").split(separator: " ").compactMap { Double($0) }
        return bits.count == 2 ? Vec2(bits[0], bits[1]) : play.place("chao") ?? game.hero.pos
    }
    private func lay() {
        guard let man else { return }
        let p = ground
        man.place(at: p, heading: heading(from: p, to: game.hero.pos))
        man.take(.bowed, .rest)
        man.settle()
        (man.faces, man.watches) = (.nobody, .nobody)
    }

    /// Tied to the ear of the jar as long as it is on its way, beside him when he drinks, and gone when he wears the tunic.
    private var bundle: (at: Point3, yaw: Double)? {
        let floor: (Double, Double) -> Double = game.world.terrain.heightAt
        switch play.step.id {
        case "aviso", "rastros", "encontro", "ordem", "levanta", "agua":
            if play.step.id == "agua", play.phase != .play { break }
            if play.step.id == "agua", let k = game.objects?.hands.carried, let o = game.objects?[k] {
                return (Point3(x: o.position.x, y: o.position.y - 0.24, z: o.position.z), game.hero.heading)
            }
            guard let at = play.place("jarro") else { return nil }
            return (Point3(x: at.x + 0.3, y: floor(at.x + 0.3, at.z - 0.12), z: at.z - 0.12), 0.5)
        case "tunica":
            if isDressed { return nil }
        default: return nil
        }
        guard let man else { return nil }
        let p = Vec2(man.pos.x + 0.55 * cos(man.heading), man.pos.z + 0.55 * sin(man.heading))
        return (Point3(p, y: floor(p.x, p.z)), 1.1)
    }
    /// The jar on its place until the step in which he can take it: then it is a thing of the world.
    private var jar: [StageGood] {
        guard ["aviso", "rastros", "encontro", "ordem", "levanta"].contains(play.step.id), let at = play.place("jarro") else { return [] }
        return [StageGood("Ofício / jar próximo", at: Point3(at, y: game.world.terrain.heightAt(at) - 0.01), Rotation3(yaw: 0.9))]
    }
    private var isDressed = false

    // MARK: What he can do

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "rastros":
            return Self.traces.filter { !seen.contains($0) }.compactMap { name in
                spot(name).map { SceneOffer("ver:" + name, name == "ferros" ? "Olhar os ferros" : name == "jarro" ? "Olhar o jarro" : "Olhar o pano", at: Vec2($0.x, $0.z), height: $0.y, reach: 2.4, symbol: "eye.fill") }
            }
        case "ordem":
            guard let man, play.isQuiet, words < 3 else { return [] }
            let all = [("sai", "Ordenar que saia", "hand.raised.fill"), ("nome", "Perguntar o nome", "text.bubble.fill"), ("permite", "Permitir", "hand.raised.fill")]
            return [SceneOffer(all[words].0, all[words].1, man, reach: 3.6, symbol: all[words].2)]
        default: return []
        }
    }
    private func spot(_ name: String) -> Point3? {
        let p = name == "ferros" ? EasternTombs.iron : name == "jarro" ? play.place("jarro") : EasternTombs.bush
        return p.map { Point3($0, y: game.world.terrain.heightAt($0) + (name == "pano" ? 0.9 : 0.4)) }
    }

    override func took(_ offer: String, _ step: EpisodeStep) {
        if offer.hasPrefix("ver:") { look(at: String(offer.dropFirst(4))); return }
        guard let man else { return }
        var plan = Care.Plan(.command, for: man, hold: offer == "nome" ? 2.6 : 3.4)
        plan.onTouch = { [weak self, weak man] in
            guard let self, let man else { return }
            self.game.did(.init(id: "tomb:breath", at: man.pos))
            switch offer {
            case "sai":
                self.play.set("ordem", "1")
                self.play.say([.verse("Mark.5.8", part: nil)])
                man.tremble = 1
                man.after(1.2) { [weak man] in man?.take(.kneeling, .clutchHead) }
            case "nome":
                self.play.set("ordem", "2")
                self.play.say([.verse("Mark.5.9", part: "Então perguntou-lhe: Qual é o teu nome?"), .verse("Mark.5.9", part: "E respondeu: Legião é o meu nome, porque somos muitos."),
                               .verse("Mark.5.10", part: nil), .verse("Mark.5.11", part: nil), .verse("Mark.5.12", part: nil)])
                man.after(1.0) { [weak man] in man?.take(.bowed, .rest) }
            default:
                self.play.set("ordem", "3")
                self.play.say([.verse("Mark.5.13", part: nil), .told("De trás do morro vem um barulho que cresce, desce e acaba na água. Depois, nada. Só vento, e depois nem vento.", voice: nil)])
                self.release()
            }
        }
        game.care(plan)
    }

    private func look(at name: String) {
        guard let at = spot(name) else { return }
        var plan = Care.Plan(.look, hold: 2.4)
        plan.gaze = at
        plan.onTouch = { [weak self] in
            guard let self, !self.seen.contains(name) else { return }
            self.play.set("viu", (self.seen + [name]).joined(separator: " "))
            switch name {
            case "ferros":
                self.game.did(.init(id: "tomb:iron", at: Vec2(at.x, at.z)))
                self.play.say([.verse("Mark.5.3", part: nil), .verse("Mark.5.4", part: nil)])
            case "jarro": self.play.say([.told("Água fresca, e uma trouxa amarrada à asa. A roupa dentro está dobrada. Alguém ainda sobe até aqui. Alguém ainda espera.", voice: nil)])
            default: self.play.say([.verse("Mark.5.5", part: nil)])
            }
            self.move()
        }
        game.care(plan)
    }

    // MARK: Every frame

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard let man else { return }
        order -= dt
        rest = max(0, rest - dt)
        man.marks = man.marks.mixed(with: goal, 1 - exp(-0.9 * dt))
        breathe(dt, man)
        switch step.id {
        case "aviso", "rastros": hide(man)
        case "encontro": if play.phase == .play { isComing ? come(man) : wait(dt, man) }
        case "irma": (since, held) = (since + dt, man.bearings == .embrace ? held + dt : 0)
        case "ordem": quiet = words >= 3 && !game.care.isActive && play.isQuiet ? quiet + dt : 0
        default: break
        }
        if let g = gone {
            gone = g.age < 7 ? (g.from, g.age + dt) : nil
            if gone == nil { stage.drift(play.full("po"), nil) }
        }
    }

    /// Hoarse as long as he is bound, and heard before he is seen.
    private func breathe(_ dt: Double, _ man: StagedPerson) {
        guard !isFree, distance(man.pos, game.hero.pos) < 34 else { return }
        breath -= dt
        guard breath <= 0 else { return }
        breath = play.step.id == "ordem" ? 3.1 : 5.6
        game.did(.init(id: "tomb:breath", at: man.pos))
    }

    /// Before the mouth of a tomb he crouches with his back to the world.
    private func hide(_ man: StagedPerson) {
        guard !man.isGoing, man.isSettled else { return }
        if man.posture != .crouching { man.take(.crouching, .clutchHead) }
        man.faces = distance(man.pos, game.hero.pos) < Self.sight ? .hero : .nobody
        if distance(man.pos, game.hero.pos) < Self.near { move() }
    }
    /// To another tomb, the one that is farthest from Jesus.
    private func move() {
        guard let man, !man.isGoing else { return }
        let hero = game.hero.pos
        let next = (0..<3).filter { $0 != tomb }.max { distance(mouth($0), hero) < distance(mouth($1), hero) }!
        tomb = next
        man.faces = .nobody
        man.hold(.wrapped)
        man.go(to: mouth(next), pace: 2.6, within: 0.3)
        still = 0
    }
    private func mouth(_ i: Int) -> Vec2 { play.place("sepulcro-\(i + 1)") ?? EasternTombs.before(i) }

    /// Whoever runs at him or comes too near drives him away. Whoever stands still is seen at last.
    private func wait(_ dt: Double, _ man: StagedPerson) {
        let hero = game.hero.pos, d = distance(man.pos, hero), speed = hypot(game.motion.vx, game.motion.vz)
        if man.isGoing { still = 0; return }
        if (d < Self.near && speed > 0.15) || (speed > 2.6 && d < Self.far) {
            if play.isQuiet, rest <= 0 {
                rest = 9
                play.say([.told("Ele foge para outra sepultura. De gente correndo ele já apanhou bastante. Pare longe dele, e espere.", voice: nil)])
            }
            move()
            return
        }
        guard d < Self.sight, speed < 0.15 else {
            still = max(0, still - 2 * dt)
            hide(man)
            return
        }
        still += dt
        man.faces = .hero
        man.watches = .hero
        if still > 0.9, man.posture == .crouching { man.take(.standing, .wrapped) }
        if still > 2.2, man.bearings == .wrapped { man.hold(.rest) }
        if still > Self.patience, man.isUp {
            isComing = true
            order = 0
            play.say([.verse("Mark.5.6", part: nil)])
        }
    }

    private func come(_ man: StagedPerson) {
        let hero = game.hero.pos, d = distance(man.pos, hero)
        man.tremble = 0.5
        if d < 2.25 {
            guard !man.posture.isLow else { return }
            man.stop()
            man.faces = .hero
            man.take(.bowed, .rest)
            play.set("chao", String(format: "%.2f %.2f", man.pos.x, man.pos.z))
        } else if order <= 0, !man.posture.isLow {
            order = 0.5
            let k = 1.8 / d
            man.go(to: Vec2(mix(hero.x, man.pos.x, k), mix(hero.z, man.pos.z, k)), pace: d > 5 ? 2.7 : 1.9, within: 0.3)
        }
    }

    // MARK: Free

    /// The shade leaves him and runs over the grass to the north, where the herd is behind the hill. The clouds open.
    private func release() {
        guard let man else { return }
        goal = Self.freed
        gone = (man.pos, 0)
        game.climate.held = .fair
        game.did(.init(id: "tomb:gust", at: man.pos))
        let floor: (Double, Double) -> Double = game.world.terrain.heightAt
        stage.drift(play.full("po")) { [weak self] in
            guard let g = self?.gone else { return [] }
            // In three wisps, each a little later than the one before.
            return (0..<3).compactMap { i in
                let t = g.age - 0.35 * Double(i)
                guard t > 0 else { return nil }
                let way = 1.4 * t + 0.75 * t * t, side = 0.7 * sin(t * 2.1 + Double(i) * 2) * min(1, t)
                let p = Vec2(g.from.x - 0.34 * way + 0.94 * side, g.from.z - 0.94 * way - 0.34 * side)
                return Gloom(at: p, strength: 0.8 * (1 - smoothstep(t, 2.2, 5.4)), height: 1.5 - 0.3 * Double(i), seed: 7 + 13 * i, floor)
            }
        }
        man.after(0.4) { [weak man] in man?.calm() }
        man.after(3.2) { [weak man] in man?.take(.onHeels, .rest) }
        man.after(5.4) { [weak man] in man?.hold(.bothHands) }
    }

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard let man, name == "homem" else { return }
        if step.id == "agua" {
            // He drinks, washes his face, and the hands that shook are quiet.
            man.after(2.6) { [weak self, weak man] in self?.goal = Self.washed; man?.hold(.coverFace) }
            man.after(5.2) { [weak man] in man?.hold(.rest) }
        }
        if step.id == "tunica" {
            isDressed = true
            goal = Self.clothed
            man.look.palette = Self.newTunic
            man.after(3) { [weak man] in man?.hold(.thanks) }
        }
        if step.id == "casa" { man.after(4.5) { [weak man] in man?.hold(.thanks) } }
    }

    /// She comes the last steps by herself, and they fall into each other's arms.
    private func meet(_ sister: StagedPerson, _ man: StagedPerson) {
        let way = heading(from: man.pos, to: sister.pos)
        sister.go(to: Vec2(man.pos.x + sin(way) * 0.95, man.pos.z - cos(way) * 0.95), pace: 1.05, within: 0.25)
        man.after(1.2) { [weak man, weak sister] in if let sister { man?.faces = .person(sister); man?.watches = .person(sister) } }
        embrace(sister, man, tries: 40)
    }
    private func embrace(_ sister: StagedPerson, _ man: StagedPerson, tries: Int) {
        sister.after(1) { [weak self, weak sister, weak man] in
            guard let self, let sister, let man, tries > 0 else { return }
            // Near enough is enough: people who stand around may keep her from the exact place.
            guard distance(sister.pos, man.pos) < 1.35, man.isUp else { self.embrace(sister, man, tries: tries - 1); return }
            sister.stop()
            sister.after(1.8) { [weak self] in self?.stage.embrace(sister, man) }
        }
    }

    // MARK: Where it goes on

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "rastros": return seen.count == Self.traces.count && !game.care.isActive && play.isQuiet
        case "encontro": return man.map { isComing && $0.posture == .bowed && $0.isSettled } ?? true && play.isQuiet
        case "ordem": return words >= 3 && quiet > 1.2
        // Not before they hold each other. When somebody stands between them, it goes on all the same.
        case "irma": return play.isQuiet && (held > 2.4 || since > 26)
        default: return nil
        }
    }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "rastros": return Self.traces.filter { !seen.contains($0) }.compactMap { spot($0) }.map { Vec2($0.x, $0.z) }.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        case "encontro": return isComing ? nil : play.place("clareira")
        case "ordem": return man?.pos
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "rastros": return seen.isEmpty ? nil : "\(seen.count) de 3. Alguém se mexe lá em cima, entre as sepulturas."
        case "encontro":
            guard let man, !isComing else { return "Fique onde está. Ele está vindo." }
            let d = distance(man.pos, game.hero.pos)
            return man.isGoing ? "Ele fugiu. Pare, e deixe que ele o veja." : d > Self.sight ? nil : still > 0.6 ? "Não se mexa. Ele está olhando." : "Aqui está bom. Fique parado."
        default: return nil
        }
    }

    override func closed() { for name in ["ferros", "pano"] { stage.put(play.full(name), nil) }; stage.place(play.full("trouxa"), nil); stage.drift(play.full("po"), nil) }

    /// The iron stays on its rock. Nobody needs it any more.
    override class func remains(_ game: GameSimulation) {
        game.stage?.put("mc-sepulcros/ferros", TombThings.iron(game.world.terrain))
        if let man = game.stage?["mc-sepulcros/homem"] { man.marks = .none }
    }
}

/// The small things on the way, drawn with cords.
enum TombThings {
    /// A broken chain over the rock and the ground, and two shackles that were hammered open.
    static func iron(_ terrain: Terrain) -> (() -> [CordSegment]) {
        let c = EasternTombs.iron, tones: [UInt32] = [0x6a5244, 0x5a463c, 0x755a48]
        var out: [CordSegment] = []
        /// A ring of iron: its middle, two directions that span it, and how thick it is.
        func ring(_ m: Point3, _ a: Point3, _ b: Point3, _ thick: Double, _ tone: UInt32, share: Double = 1) {
            let n = 9
            func p(_ i: Int) -> Point3 { let t = Double(i) / Double(n) * 2 * .pi * share; return m + a * cos(t) + b * sin(t) }
            for i in 0..<n { out.append(CordSegment(p(i), p(i + 1), thick, color: colorBytes(tone))) }
        }
        // From the top of the rock down to the ground and along it, with a gap where it broke.
        var way: [Point3] = []
        for i in 0..<34 {
            let t = Double(i) / 33, x = c.x + 0.42 - 1.75 * t, z = c.z - 0.3 + 0.85 * t + 0.16 * sin(t * 9)
            way.append(Point3(x: x, y: terrain.heightAt(x, z) + 0.018 + 0.52 * (1 - smoothstep(t, 0.1, 0.42)), z: z))
        }
        for i in 1..<way.count - 1 where !(20...22).contains(i) {
            let d = way[i + 1] - way[i - 1], l = d * (1 / max(1e-6, d.size)), flat = Point3(x: -l.z, y: 0, z: l.x), up = Point3(x: 0, y: 1, z: 0)
            ring(way[i], l * 0.036, (i % 2 == 0 ? flat : up) * 0.016, 0.0062, tones[i % 3])
        }
        for (k, i) in [(0, 23), (1, 33)] {
            let p = way[i], a = Point3(x: cos(Double(k) * 1.3), y: 0.1, z: sin(Double(k) * 1.3)), b = Point3(x: -a.z, y: 0.12, z: a.x)
            for h in [0.0, 0.017] { ring(Point3(x: p.x, y: p.y + 0.012 + h, z: p.z), a * 0.052, b * 0.044, 0.0105, tones[k], share: 0.8) }
        }
        return { out }
    }

    /// The bundle with the clean tunic: a small sack, and the cord around it both ways with its knot on top.
    static func sack(_ p: Point3, _ yaw: Double) -> StageGood { StageGood("Feira / saco", at: p, Rotation3(yaw: yaw), scale: Float3(0.36, 0.48, 0.4), tone: 0xe6dcc4) }
    static func cord(_ at: Point3, _ yaw: Double) -> [CordSegment] {
        let color = colorBytes(0x7d6242), wide = 0.165, deep = 0.143, high = 0.2
        func p(_ u: Double, _ h: Double, _ v: Double) -> Point3 { Point3(x: at.x + u * cos(yaw) + v * sin(yaw), y: at.y + h, z: at.z - u * sin(yaw) + v * cos(yaw)) }
        var out: [CordSegment] = []
        for isAcross in [true, false] {
            func q(_ i: Int) -> Point3 {
                let t = Double(i) / 12 * .pi, side = cos(t) * (abs(cos(t)) > 0.8 ? 0.97 : 1.02), h = high * sin(t).squareRoot()
                return isAcross ? p(side * wide, h, 0.01) : p(0.01, h, side * deep)
            }
            for i in 0..<12 { out.append(CordSegment(q(i), q(i + 1), 0.0055, color: color)) }
        }
        // The two ears of the knot.
        for k in [-1.0, 1.0] {
            let a = p(0, high, 0), m = p(0.035 * k, high + 0.035, 0.012 * k), b = p(0.062 * k, high + 0.004, 0.02 * k)
            out += [CordSegment(a, m, 0.0065, color: color), CordSegment(m, b, 0.0055, color: color)]
        }
        return out
    }

    /// A strip of his tunic on the thorns, as wide as a hand is long, and the threads that came loose at its lower edge.
    static func strip(_ terrain: Terrain) -> (() -> [StageGood]) {
        let cloth = StageGood("Panos tingidos 1", at: caught(terrain), Rotation3(yaw: 1.2), scale: Float3(0.24, 0.34, 0.3), tone: 0xa9b4ba)
        return { [cloth] }
    }
    private static func caught(_ terrain: Terrain) -> Point3 {
        let c = EasternTombs.bush
        return Point3(x: c.x - 0.36, y: terrain.heightAt(c) + 0.86, z: c.z - 0.3)
    }
    static func rag(_ terrain: Terrain) -> (() -> [CordSegment]) {
        let top = caught(terrain)
        var out: [CordSegment] = []
        for i in 0..<11 {
            let u = (Double(i) - 5) * 0.021, long = 0.05 + 0.05 * abs(sin(Double(i) * 2.7))
            let a = Point3(x: top.x + u * cos(1.2), y: top.y - 0.35, z: top.z - u * sin(1.2)), m = Point3(x: a.x + 0.012 * sin(Double(i) * 3.1), y: a.y - long * 0.55, z: a.z + 0.01)
            out.append(CordSegment(a, m, 0.0026, color: colorBytes(0x9aa3a8)))
            out.append(CordSegment(m, Point3(x: m.x + 0.014 * sin(Double(i) * 5.3), y: m.y - long * 0.45, z: m.z), 0.0021, color: colorBytes(0x8b9499)))
        }
        return { out }
    }
}
