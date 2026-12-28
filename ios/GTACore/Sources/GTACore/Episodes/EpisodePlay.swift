// One mission being lived: its steps, its words, and the people that it brings into the world. A step ends when what it asks has
// happened in the world, never because a text was read, and nothing of it holds him: he may walk away and come back.
import Foundation

public final class EpisodePlay {
    public enum Phase: Equatable, Sendable {
        /// The words of the beginning; the first step is already open.
        case play
        /// The step is done, and its last words are on the screen.
        case after
        /// The mission was lived to the end.
        case done
    }
    unowned let game: GameSimulation
    public let episode: Episode
    public let stage: Stage
    public private(set) var state: EpisodeState
    public private(set) var phase = Phase.play
    /// The words on the screen now.
    public private(set) var line: SpokenWords?
    private var lines: [SpokenWords] = [], lineLeft = 0.0, lineAge = 0.0
    private(set) var scene: EpisodeScene!
    /// Seconds of this step, and those that he listened or waited.
    public private(set) var clock = 0.0
    private var heard = 0.0, isWaiting = false, isMet = false, isPassing = 0.0
    /// What his hands do now for this step: the name, and whether the touch has happened.
    private var caring: (name: String, isTouched: Bool)?
    /// The thing of `levar`.
    private var thing: Int?
    var groups: [String: Gathering] = [:], litters: [String: Litter] = [:]
    /// Somebody of the four who has an errand of the mission.
    private var pinned: MapPin?
    /// Seconds for which the title of the passage is still on the screen.
    private var title = 0.0
    public var isOpening: Bool { title > 0 }

    init(_ game: GameSimulation, _ episode: Episode, _ stage: Stage, _ state: EpisodeState, scene: EpisodeScene.Type) {
        (self.game, self.episode, self.stage, self.state) = (game, episode, stage, state)
        self.scene = scene.init(game, self)
    }

    public var step: EpisodeStep { episode.script.passos[min(state.step, episode.script.passos.count - 1)] }
    public var number: Int { min(state.step, episode.script.passos.count - 1) + 1 }
    public var count: Int { episode.script.passos.count }

    // MARK: For the scene code

    /// Somebody of this mission.
    public subscript(_ name: String) -> StagedPerson? { stage[full(name)] }
    public func group(_ name: String) -> Gathering? { groups[name] }
    public func litter(_ name: String) -> Litter? { litters[name] }
    func full(_ name: String) -> String { episode.id + "/" + name }
    public func place(_ name: String) -> Vec2? { episode.at(name) }
    /// Remembers something that the scene has to know when it begins again.
    public func set(_ fact: String, _ value: String?) { state.facts[fact] = value; keep() }
    public func fact(_ name: String) -> String? { state.facts[name] }
    /// The option that he took in a step.
    public func choice(_ step: String) -> String? { state.facts["escolha:" + step] }
    /// Puts lines after those that are waiting.
    public func say(_ more: [EpisodeLine]) { lines += more.compactMap { try? episode.words($0) } }
    /// For some seconds the picture shows something else than him, seen from there. Whoever turns the camera has it back at once.
    public func show(from eye: Point3, to target: Point3, fov: Double = 46, seconds: Double) { shot = (CameraPose(eye: eye, target: target, fov: fov), seconds, 0) }
    public func endShot() { shot = nil }
    private var shot: (pose: CameraPose, left: Double, age: Double)?
    /// What the scene shows now. In an upright picture the same width is seen.
    func sight(aspect: Double) -> CameraPose? {
        guard var pose = shot?.pose else { return nil }
        if aspect < 1 { pose.fov = min(84, 2 * atan(tan(pose.fov * .pi / 360) * 1.75) * 180 / .pi) }
        return pose
    }
    private func watch(_ dt: Double) {
        guard var s = shot else { return }
        s.age += dt
        s.left -= dt
        shot = s.left <= 0 || s.age > 0.35 && game.lookIdle < 0.05 ? nil : s
    }
    /// Everything has been said.
    public var isQuiet: Bool { line == nil && lines.isEmpty }
    /// The time of day in which this step is lived. He may sleep in between: the scene keeps it for him.
    private(set) var hour: SunPeriod?
    /// From now on the scene is lived at this time of day.
    func ask(_ hour: SunPeriod, isCut: Bool = false) {
        self.hour = hour
        game.turn(to: hour, isCut: isCut)
    }
    /// The step is done now.
    public func finishStep() { if phase == .play { complete() } }

    // MARK: Beginning

    /// `isNew` begins at the first step; otherwise the step that was open begins again.
    func open(isNew: Bool, moves: Bool) {
        let s = episode.script
        if let t = s.tempo, let w = Weather(rawValue: t) { game.climate.held = w; game.climate.jump(to: w) }
        var hour = s.hora
        for i in 0...min(state.step, s.passos.count - 1) { hour = s.passos[i].hora ?? hour }
        if let hour { ask(hour, isCut: moves || !isNew) }
        // Everything that was done before has already happened.
        for i in 0..<state.step { replay(s.passos[i], done: s.passos[i].alvos.map(\.quem), isPast: true) }
        if isNew { say(s.abertura); title = 4.6 }
        begin(isSudden: true, moves: moves)
        // The scene code may have asked for another one.
        if moves || !isNew, game.bed?.isAsleep != true { game.settleLight() }
    }

    private func replay(_ p: EpisodeStep, done: [String], isPast: Bool) {
        for m in p.quadro { set(m, isSudden: true) }
        guard isPast || !done.isEmpty else { return }
        if isPast {
            if let t = p.tempo, let w = Weather(rawValue: t) { game.climate.jump(to: w); game.climate.held = w }
            if let who = p.quem, let to = p.ate, let at = place(to) {
                switch p.tipo {
                case .acompanhar, .conduzir:
                    if let g = groups[who] { g.gather(around: at, radius: 1.8); g.settle() } else { set(EpisodeMark(who, em: to), isSudden: true) }
                default: break
                }
            }
            // What he carried stands where he put it.
            if p.tipo == .levar, p.quem == nil, let to = p.ate { bring(p, to: to) }
            if let who = p.quem, let m = p.fica { set(m.named(who), isSudden: true) }
        }
        for t in p.alvos where done.contains(t.quem) { if let m = t.fica { set(m.named(t.quem), isSudden: true) } }
    }

    private func begin(isSudden: Bool, moves: Bool = true) {
        let p = step
        (phase, clock, heard, isWaiting, isMet, isPassing, caring, thing) = (.play, 0, 0, false, false, 0, nil, nil)
        if isSudden { replay(p, done: state.done, isPast: false) } else {
            for m in p.quadro { set(m, isSudden: false) }
            if let t = p.tempo, let w = Weather(rawValue: t) { game.climate.held = w }
        }
        if let hour = p.hora, p.tipo != .esperar { ask(hour) }
        // Closed while the last of them was still being cared for: nobody is left whom he could touch, and the step is over.
        isMet = hasEverybody(p)
        if let names = p.discipulos { game.calling?.keep(names, isSudden: isSudden) }
        say(p.falas)
        switch p.tipo {
        case .acompanhar: if let at = place(p.ate!) { performer(p.quem!)?.send(to: at, pace: p.passo ?? 1.15, facing: nil) }
        case .conduzir: lead(p.quem!)
        case .levar: bring(p, to: p.de!)
        default: break
        }
        scene.began(p, isSudden: isSudden)
        point()
        keep()
    }

    /// Everybody of a step with several people is done, or the one whom he looks for is found.
    private func hasEverybody(_ p: EpisodeStep) -> Bool {
        switch p.tipo {
        case .cada: return p.alvos.allSatisfy { state.done.contains($0.quem) }
        case .procurar: return state.done.contains(p.quem!)
        default: return false
        }
    }

    /// The mark on the ground and on the map goes to where the step leads.
    private func point() {
        if let pinned, game.pin == pinned { game.pin = nil }
        pinned = nil
        guard let at = goal, distance(at, game.hero.pos) > 9, ![.acompanhar, .navegar, .procurar].contains(step.tipo) else { return }
        pinned = MapPin(at: at, label: episode.title)
        game.pin = pinned
    }
    /// The pin of the mission is not one that he chose.
    public func owns(_ pin: MapPin?) -> Bool { pin != nil && pin == pinned }

    // MARK: Where it goes on

    /// Where he has to go now.
    public var goal: Vec2? {
        guard phase == .play else { return nil }
        let p = step
        if let at = scene.goal(p) { return at }
        switch p.tipo {
        case .acompanhar: return performer(p.quem!)?.pos ?? place(p.ate!)
        case .cuidar, .levantar: return self[p.quem!]?.pos ?? p.ate.flatMap(place)
        case .cada:
            let left = p.alvos.filter { !state.done.contains($0.quem) }.compactMap { self[$0.quem]?.pos }
            return left.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        case .levar:
            if let thing, game.objects?.hands.carried != thing { return game.objects.map { $0[thing] }.map { Vec2($0.position.x, $0.position.z) } }
            return p.quem.flatMap { self[$0]?.pos } ?? p.ate.flatMap(place)
        default: return p.ate.flatMap(place) ?? p.quem.flatMap { performer($0)?.pos }
        }
    }
    private var radius: Double { step.raio ?? (step.tipo == .procurar ? 9 : 2.4) }
    /// The circle on the map in which somebody has to be found.
    public var zone: (at: Vec2, radius: Double)? { phase == .play && step.tipo == .procurar ? place(step.ate!).map { ($0, radius) } : nil }

    /// He reached it on his own feet.
    private func isAt(_ name: String?, within d: Double? = nil) -> Bool {
        guard let name, let at = place(name) else { return true }
        let y = episode.height(name)
        return distance(game.hero.pos, at) <= d ?? radius && (y == nil || abs(game.motion.y - y!) < 1.2)
    }

    /// 0...1 of this step, for the line of the panel.
    public var progress: Double {
        if phase != .play { return 1 }
        let p = step
        switch p.tipo {
        case .cada: return Double(state.done.count) / Double(max(1, p.alvos.count))
        case .escutar: return listenGoal > 0 ? min(1, heard / listenGoal) : 1
        case .esperar: return isWaiting ? min(1, clock / waitGoal) : 0
        default: return 0
        }
    }
    /// How many of `cada` are done, as "2 de 5".
    public var tally: (done: Int, all: Int)? { step.tipo == .cada ? (state.done.count, step.alvos.count) : nil }
    /// Seconds that are left to reach the place.
    public var timeLeft: Double? { phase == .play ? step.limite.map { max(0, $0 - clock) } : nil }
    /// What he can choose now.
    public var choices: [(id: String, label: String)] {
        guard phase == .play, step.tipo == .escolher, isAt(step.ate, within: step.raio ?? 6) else { return [] }
        return step.opcoes.filter { !state.done.contains($0.id) }.map { ($0.id, $0.botao) }
    }

    private var listenGoal: Double { step.segundos ?? step.falas.reduce(0) { $0 + ((try? episode.words($1))?.seconds ?? 0) } }
    private var waitGoal: Double { step.segundos ?? 5 }
    /// Near enough to hear what is said.
    var isListening: Bool { step.tipo != .escutar || isAt(step.ate, within: step.raio ?? 7) }

    /// The line under what he has to do.
    public var hint: String {
        let p = step
        if let own = scene.hint(p) { return own }
        if let left = timeLeft { return "\(p.detalhe) Faltam \(Int(left.rounded(.up))) s.".trimmingCharacters(in: .whitespaces) }
        switch p.tipo {
        case .acompanhar where isLeftBehind: return "Quem vai com você está esperando. Volte para perto."
        case .cada: return "\(p.detalhe) \(state.done.count) de \(p.alvos.count).".trimmingCharacters(in: .whitespaces)
        case .escutar where !isListening: return "Volte para perto para ouvir."
        default: return p.detalhe
        }
    }
    private var isLeftBehind = false

    // MARK: Every frame

    func update(_ dt: Double) {
        title = max(0, title - dt)
        watch(dt)
        speak(dt)
        let p = step
        scene.update(dt, p)
        switch phase {
        case .play:
            if title < 2.4 { clock += p.tipo == .esperar && !isWaiting ? 0 : dt }
            act(p, dt)
            if phase == .play, scene.isDone(p) ?? isDone(p) { complete() }
            else if phase == .play, let left = p.limite, clock > left { fail(p) }
        case .after: if isQuiet, !game.care.isActive { advance() }
        case .done: break
        }
    }

    private func speak(_ dt: Double) {
        lineAge += dt
        if title > 1.4 { return }
        if line != nil {
            if isListening || phase != .play { lineLeft -= dt; if step.tipo == .escutar, phase == .play { heard += dt } }
            if lineLeft > 0 { return }
            line = nil
        }
        guard isListening || phase != .play else { return }
        // Nothing more is said, and he stays as long as the step wants.
        guard !lines.isEmpty else { if step.tipo == .escutar, phase == .play { heard += dt }; return }
        let next = lines.removeFirst()
        (line, lineLeft, lineAge) = (next, next.seconds, 0)
        if let voice = next.voice { self[voice]?.speak(next.seconds * 0.8) }
    }

    /// What goes on by itself in a step.
    private func act(_ p: EpisodeStep, _ dt: Double) {
        let hero = game.hero.pos
        switch p.tipo {
        case .acompanhar:
            guard let who = performer(p.quem!) else { break }
            let away = distance(who.pos, hero)
            if away > (p.raio ?? 3) + 5 { isLeftBehind = true; who.wait(for: hero) } else if away < (p.raio ?? 3) + 1.6 { isLeftBehind = false; who.carryOn() }
        case .abrir:
            isPassing = max(0, isPassing - dt)
            if isPassing == 0, let g = groups[p.quem!], g.lane != nil { g.close() }
        case .levar: recover(p)
        case .conduzir: drag(p.quem!, dt)
        default: break
        }
        if let caring, !game.care.isActive {
            // The touch happened and his hand is at his side again, or he walked away before it.
            self.caring = nil
            if caring.isTouched { isMet = p.tipo != .cada || hasEverybody(p) }
        }
    }

    private func isDone(_ p: EpisodeStep) -> Bool {
        let hero = game.hero.pos
        switch p.tipo {
        case .ir:
            if let name = p.quem, p.ate == nil { return performer(name).map { distance($0.pos, hero) <= radius } ?? true }
            return isAt(p.ate)
        case .acompanhar:
            guard let who = performer(p.quem!), let at = place(p.ate!) else { return isAt(p.ate) }
            return distance(who.pos, at) < 0.9 && distance(hero, at) <= (p.raio ?? 3) + 1
        case .conduzir:
            guard isAt(p.ate), let at = place(p.ate!) else { return false }
            return arrived(p.quem!, at)
        case .abrir: return isAt(p.ate)
        case .navegar:
            guard let at = p.ate.flatMap(place) else { return true }
            let here = game.ride.flatMap { $0.isActive ? Vec2($0.seat.x, $0.seat.z) : nil } ?? hero
            return distance(here, at) <= p.raio ?? 14
        case .subir: return isAt(p.ate, within: p.raio ?? 4) && game.isAboveStreet
        case .escutar: return isQuiet && heard >= listenGoal * 0.98
        case .esperar: return isWaiting && clock >= waitGoal
        case .levar:
            guard p.quem == nil else { return isMet }
            guard let thing, let o = game.objects?[thing], let at = place(p.ate!) else { return isAt(p.ate) }
            return !o.carried && !o.isBroken && distance(Vec2(o.position.x, o.position.z), at) <= p.raio ?? 1.8
        case .procurar, .cuidar, .levantar, .gesto, .cada, .escolher: return isMet
        case .cena: return false
        }
    }

    private func fail(_ p: EpisodeStep) {
        clock = 0
        state.done = []
        lines = []
        line = nil
        if let text = p.falhou { say([.told(text, voice: nil)]) }
        if p.tipo == .acompanhar, let at = place(p.ate!) { performer(p.quem!)?.send(to: at, pace: p.passo ?? 1.15, facing: nil) }
        scene.failed(p)
    }

    private func complete() {
        let p = step
        phase = .after
        if let g = p.quem.flatMap({ groups[$0] }), p.tipo == .abrir { g.close() }
        if let g = p.quem.flatMap({ groups[$0] }), p.tipo == .conduzir, let at = p.ate.flatMap(place) { g.gather(around: at, radius: 2.1, open: nil) }
        if p.tipo != .cuidar && p.tipo != .levantar { say(p.depois) }
        if ![.cuidar, .levantar, .cada].contains(p.tipo), let who = p.quem, let m = p.fica { set(m.named(who), isSudden: false) }
        scene.ended(p)
        if let pinned, game.pin == pinned { game.pin = nil }
        keep()
    }

    private func advance() {
        if state.step + 1 >= count { finish(); return }
        state.step += 1
        state.done = []
        begin(isSudden: false)
    }

    private func finish() {
        phase = .done
        line = nil
        scene.closed()
        game.episodes?.finished(self)
    }

    /// He leaves it open and does something else.
    func leave() {
        keep()
        scene.closed()
        close()
    }
    private func close() {
        shot = nil
        if let pinned, game.pin == pinned { game.pin = nil }
        if caring != nil { game.care.reset() }
        for l in litters.values { stage.remove(l) }
        for g in groups.values { stage.dismiss(g) }
        (groups, litters) = ([:], [:])
    }

    /// After the end those who do not stay go their ways.
    func scatter(but stay: Set<String>) {
        close()
        let own = episode.id + "/"
        for (i, p) in stage.people.filter({ $0.name.hasPrefix(own) && !stay.contains($0.name) }).enumerated() {
            let away = heading(from: game.hero.pos, to: p.pos) + 0.5 * sin(Double(i) * 2.4), far = 16 + 5 * abs(sin(Double(i) * 1.7))
            let to = stage.ground.standing(near: Vec2(p.pos.x + sin(away) * far, p.pos.z - cos(away) * far))
            p.tremble = 0
            p.hold(.rest)
            (p.watches, p.faces, p.upright) = (.nobody, .nobody, .standing)
            // Not all at once.
            p.after(0.6 * Double(i % 7) + 0.4) { [weak p] in p?.go(to: to, pace: 1.05 + 0.03 * Double(i % 9), within: 0.6); p?.leavesAtGoal = true }
        }
    }

    /// Writes how far he is.
    public func keep() {
        guard phase != .done else { return }
        if game.canStand(game.hero.pos), game.motion.standing, !game.motion.onLake, game.ride?.isActive != true, !game.isAboveStreet { state.place = [game.hero.pos.x, game.hero.pos.z, game.hero.heading] }
        // What is done stays done, also while they still speak of it: nobody whom he healed is ill again when the game opens.
        var kept = state
        if phase == .after, state.step + 1 < count { (kept.step, kept.done) = (state.step + 1, []) }
        game.episodes?.record.keep(kept)
    }

    // MARK: The button

    func offers() -> [SceneOffer] {
        guard !game.care.isActive else { return [] }
        let p = step
        var out: [SceneOffer] = []
        if phase == .play {
            out = scene.offers(p)
            // What his hands have done is not asked of him again while the scene still shows what comes of it.
            if !isMet { switch p.tipo {
            case .cuidar: if let who = within(p.quem!) { out.append(offer(p.quem!, p.botao ?? Self.verb(p.gesto, p.parte), who, p.gesto)) }
            case .levantar: if let who = within(p.quem!) { out.append(offer(p.quem!, p.botao ?? "Tomar pela mão", who, .mao)) }
            case .cada:
                for t in p.alvos where !state.done.contains(t.quem) { if let who = within(t.quem) { out.append(offer(t.quem, t.botao ?? p.botao ?? Self.verb(t.gesto ?? p.gesto, t.parte), who, t.gesto ?? p.gesto)) } }
            case .procurar:
                for name in [p.quem!] + p.alvos.map(\.quem) where !state.done.contains(name) {
                    if let who = self[name] { out.append(SceneOffer("alvo:" + name, name == p.quem ? p.botao ?? "Falar com esta pessoa" : p.alvos.first { $0.quem == name }?.botao ?? p.botao ?? "Falar com esta pessoa", who, reach: 2.2, symbol: "bubble.left.fill")) }
                }
            case .gesto: if isAt(p.ate) { out.append(SceneOffer("gesto", p.botao ?? Self.verb(p.gesto, nil), symbol: Self.symbol(p.gesto))) }
            case .esperar: if !isWaiting, let label = p.botao, isAt(p.ate) { out.append(SceneOffer("esperar", label, symbol: "hourglass")) } else if p.botao == nil, !isWaiting, isAt(p.ate) { wait(p) }
            case .abrir:
                if !isAt(p.ate), let g = groups[p.quem!], g.lane == nil, let m = g.members.min(by: { distance($0.pos, game.hero.pos) < distance($1.pos, game.hero.pos) }), distance(m.pos, game.hero.pos) < 2.3 {
                    out.append(SceneOffer("passagem", p.botao ?? "Pedir passagem", symbol: "hand.wave.fill"))
                }
            case .levar: if let name = p.quem, let who = self[name], let thing, game.objects?.hands.carried == thing { out.append(SceneOffer("entregar", p.botao ?? "Entregar", who, reach: 1.8, symbol: "gift.fill")) }
            default: break
            } }
        }
        if out.isEmpty, line != nil, lineAge > 1.1 { out.append(SceneOffer("seguir", "Continuar", symbol: "forward.fill")) }
        return out
    }
    /// Somebody whom his hands can reach. Whoever is being carried is set down first.
    private func within(_ name: String) -> StagedPerson? {
        guard let who = self[name], !litters.values.contains(where: { $0.patient === who && !$0.isResting }) else { return nil }
        return who
    }
    private func offer(_ name: String, _ label: String, _ who: StagedPerson, _ g: EpisodeStep.Gesture?) -> SceneOffer {
        SceneOffer("alvo:" + name, label, who, reach: g == .ordem ? 3.3 : g == .convite ? 3.2 : 1.9, symbol: Self.symbol(g))
    }
    private static func verb(_ g: EpisodeStep.Gesture?, _ part: String?) -> String {
        switch g {
        case .ordem: return "Ordenar que saia"
        case .convite: return "Chamar"
        case .bencao: return "Abençoar"
        case .partir: return "Partir o pão"
        case .orar: return "Orar"
        case .ensinar: return "Ensinar"
        case .erguer: return "Tomar pela mão"
        case .mao, .maos, nil: return part == "mao-direita" || part == "mao-esquerda" ? "Tomar pela mão" : "Impor as mãos"
        }
    }
    private static func symbol(_ g: EpisodeStep.Gesture?) -> String {
        switch g {
        case .ordem: return "hand.raised.fill"
        case .convite: return "hand.wave.fill"
        case .orar: return "hands.sparkles.fill"
        case .ensinar: return "text.bubble.fill"
        case .partir: return "takeoutbag.and.cup.and.straw.fill"
        default: return "hand.point.up.braille.fill"
        }
    }

    func use(_ id: String) {
        let p = step
        // What he passes over counts as heard, however long he was away from it.
        if id == "seguir" { if step.tipo == .escutar { heard += max(0, lineLeft) }; lineLeft = 0; return }
        guard phase == .play else { return }
        if id == "gesto" { gesture(p); return }
        if id == "esperar" { wait(p); return }
        if id == "passagem" { pass(p); return }
        if id == "entregar" { give(p); return }
        if id.hasPrefix("alvo:") {
            let name = String(id.dropFirst(5))
            if p.tipo == .procurar { meet(name, p) } else { tend(name, p) }
            return
        }
        scene.took(id, p)
    }

    /// He takes one of the options.
    func choose(_ id: String) {
        guard choices.contains(where: { $0.id == id }), let o = step.opcoes.first(where: { $0.id == id }) else { return }
        say(o.falas ?? [])
        state.facts["escolha:" + step.id] = id
        scene.chose(id, step)
        if o.segue == false { state.done.append(id) } else { isMet = true }
        keep()
    }

    private func meet(_ name: String, _ p: EpisodeStep) {
        guard let who = self[name] else { return }
        who.watches = .hero
        who.faces = .hero
        state.done.append(name)
        if name == p.quem { isMet = true; scene.touched(name, p) } else { say(p.alvos.first { $0.quem == name }?.depois ?? []) }
        keep()
    }

    /// His hands go to somebody.
    private func tend(_ name: String, _ p: EpisodeStep) {
        guard let who = self[name] else { return }
        let t = p.alvos.first { $0.quem == name }, g = t?.gesto ?? p.gesto ?? .mao
        let isRaised = p.tipo == .levantar || g == .erguer
        var plan = Care.Plan(isRaised ? .raise : Self.act(g, t?.parte ?? p.parte), for: who, hold: t?.segundos ?? p.segundos ?? 2.4)
        plan.isBoth = g == .maos
        let mark = (t?.fica ?? p.fica)?.named(name)
        if isRaised { plan.becomes = (mark?.poses ?? .standing, mark?.arms ?? .rest) } else if let to = mark?.poses { plan.becomes = (to, mark?.arms ?? .rest) }
        plan.onTouch = { [weak self] in
            guard let self, self.caring?.name == name else { return }
            self.caring?.isTouched = true
            if p.tipo == .cada, !self.state.done.contains(name) { self.state.done.append(name) }
            if let mark { self.set(mark, isSudden: false, afterCare: true) }
            who.calm()
            self.say(t?.depois ?? (p.tipo == .cada ? [] : p.depois))
            self.game.did(.init(id: "care:\(name)", at: who.pos))
            self.scene.touched(name, p)
            self.keep()
        }
        if game.care(plan) { caring = (name, false) }
    }
    static func act(_ g: EpisodeStep.Gesture, _ part: String?) -> Care.Act {
        switch g {
        case .erguer: return .raise
        case .mao, .maos: return .lay(part.flatMap(StagedPerson.Part.init(named:)) ?? .head)
        case .ordem: return .command
        case .convite: return .invite
        case .bencao: return .bless
        case .partir: return .breakBread
        case .orar: return .pray
        case .ensinar: return .teach
        }
    }
    private func gesture(_ p: EpisodeStep) {
        var plan = Care.Plan(Self.act(p.gesto ?? .bencao, nil), for: p.quem.flatMap { self[$0] }, hold: p.segundos ?? 3.2)
        plan.onTouch = { [weak self] in
            self?.caring?.isTouched = true
            self?.scene.touched("gesto", p)
        }
        if game.care(plan) { caring = ("gesto", false) }
    }
    private func wait(_ p: EpisodeStep) {
        (isWaiting, clock) = (true, 0)
        if let hour = p.hora { ask(hour) }
        // Resting for a while is not the way to stand in the street.
        scene.touched("esperar", p)
    }

    /// Those who stand between him and the place step aside for the next few metres.
    private func pass(_ p: EpisodeStep) {
        guard let g = groups[p.quem!], let at = place(p.ate!) else { return }
        let from = game.hero.pos, d = distance(from, at), k = min(1, 3.8 / max(0.1, d))
        g.part(from: from, to: Vec2(mix(from.x, at.x, k), mix(from.z, at.z, k)), width: 1.5)
        isPassing = 7.5
        game.did(.init(id: "passage:ask", at: from))
    }

    // MARK: Leading and carrying

    func performer(_ name: String) -> Performer? {
        if let who = self[name] { return who }
        guard let four = Disciple.Name(rawValue: name), let d = game.calling?[four] else { return nil }
        return DisciplePerformer(d)
    }

    private func lead(_ name: String) {
        if let g = groups[name] { g.follow(); return }
        if let l = litters[name] { l.raise(); return }
        guard let who = self[name] else { performer(name)?.dismiss(); return }
        let g = stage.gather([who])
        groups[name] = g
        g.follow()
    }
    private var dragged = 0.0
    /// The four with the stretcher go after him.
    private func drag(_ name: String, _ dt: Double) {
        guard let l = litters[name] else { return }
        dragged -= dt
        let hero = game.hero.pos, away = distance(l.pos, hero)
        if away < 2.6 { l.stop() } else if dragged < 0, !l.isSeeking {
            dragged = 0.8
            let k = 1 - 2.2 / away
            l.go(to: stage.ground.standing(near: Vec2(mix(l.pos.x, hero.x, k), mix(l.pos.z, hero.z, k))), pace: step.passo ?? 0.95)
        }
    }
    private func arrived(_ name: String, _ at: Vec2) -> Bool {
        let room = radius + 4
        if let l = litters[name] { return distance(l.pos, at) < room }
        if let g = groups[name] { return g.members.isEmpty || Double(g.count(within: room, of: at)) >= Double(g.members.count) * 0.7 }
        return performer(name).map { distance($0.pos, at) < room } ?? true
    }

    /// The thing that he has to carry stands where the mission says. One like it leaves its place elsewhere for this.
    private func bring(_ p: EpisodeStep, to name: String) {
        guard let objects = game.objects, let kind = p.coisa.flatMap(ObjectKind.init(named:)), let at = place(name) else { return }
        thing = objects.bring(kind, to: at, y: episode.height(name) ?? game.world.floor(at.x, at.z), but: game.hero.pos, known: 2.5)
    }
    private func recover(_ p: EpisodeStep) {
        if isMet { return }
        // None was free when the step began.
        guard let thing else { bring(p, to: p.de!); return }
        guard let o = game.objects?[thing], !o.carried else { return }
        // Broken, in the lake, also under the boards of a pier, or below the ground: another one waits at the place.
        let ground = game.world.terrain.heightAt(o.position.x, o.position.z), boards = game.world.deck(o.position.x, o.position.z)
        let isInLake = ground < -0.6 && boards.map { o.position.y < $0 - 0.1 } ?? true
        if o.isBroken || isInLake || o.position.y < ground - 0.9 { bring(p, to: p.de!) }
    }
    private func give(_ p: EpisodeStep) {
        guard let who = self[p.quem!], let thing, game.objects?.hands.carried == thing else { return }
        game.objects?.putAway(thing)
        self.thing = nil
        who.watches = .hero
        who.faces = .hero
        who.hold(.offer)
        game.did(.init(id: "gift:\(p.quem!)", at: who.pos))
        isMet = true
        scene.touched(p.quem!, p)
    }
}
