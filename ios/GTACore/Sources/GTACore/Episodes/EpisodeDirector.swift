// Which mission is open, who stays in the world after one, and the people of the streets. The game asks it once a frame.
import Foundation

public final class EpisodeDirector {
    /// Which class plays which mission. Each group has a list of its own.
    static let scenes: [String: EpisodeScene.Type] = GrupoA.scenes.merging(GrupoB.scenes) { a, _ in a }.merging(GrupoC.scenes) { a, _ in a }
    /// So near a start that he can begin there.
    static let start = 3.2

    unowned let game: GameSimulation
    /// Every mission that the app has, in the order of the Gospel.
    public let book: [Episode]
    let record: EpisodeRecord
    /// The mission that is open, also while its end page is shown.
    public private(set) var play: EpisodePlay?
    private(set) var streets: [StreetScene] = []
    private var keepers: [String: EpisodePlay] = [:], looked = 0.0
    /// Missions that ended just now, and on which day: their people stay late, until he goes.
    private var fresh: [String: Int] = [:]
    /// What somebody of a finished mission answered.
    public private(set) var said: SpokenLine?
    private var saidLeft = 0.0
    private weak var speaker: StagedPerson?
    private var skyBefore: Weather?
    /// The four are with him from the first mission of a visit on.
    private(set) var isTogether = false
    /// The verses on which the healings of the streets rest: ios/Dados/missoes/textos/ruas.json. Without them the streets quote nothing.
    public var words: Passage?

    init(_ game: GameSimulation, book: [Episode], _ record: EpisodeRecord) { (self.game, self.book, self.record) = (game, book, record) }
    func openStreets() { streets = (Ruas.scenes + GrupoB.streets).map { $0.init(game) } }
    /// The one of a kind.
    func street<S: StreetScene>(_ kind: S.Type) -> S? { streets.firstResult { $0 as? S } }

    /// So many missions in which somebody was healed have been lived.
    var healings: Int { book.filter { $0.script.cura && isLived($0.id) }.count }
    public subscript(_ id: String) -> Episode? { book.first { $0.id == id } }
    /// It was lived to the end at least once.
    public func isLived(_ id: String) -> Bool { record.lived.contains(id) || game.save.progress(id).completions > 0 }
    /// The mission that he left in the middle last: its id, the step and how many there are.
    public var open: (id: String, step: Int, steps: Int)? { record.open.flatMap { s in open(s.id).map { (s.id, $0.step, $0.steps) } } }
    /// How far he came in this one before he left it.
    public func open(_ id: String) -> (step: Int, steps: Int)? {
        guard let s = record.open(id), let e = self[id], s.isBegun, e.script.passos.indices.contains(s.step) else { return nil }
        return (s.step + 1, e.script.passos.count)
    }
    /// It is being lived now, and its end page is not shown yet.
    public var isRunning: Bool { play != nil && play?.phase != .done }

    // MARK: Opening and closing

    /// `resumes` goes on where he left it. `moves` puts him at its beginning; without it he is already there.
    @discardableResult
    func begin(_ id: String, resumes: Bool, moves: Bool) -> Bool {
        guard let e = self[id], let stage = game.stage else { return false }
        leave()
        game.care.reset()
        game.market?.giveBack()
        dismiss(id)
        var state = EpisodeState(id: id)
        if resumes, let old = record.open(id), e.script.passos.indices.contains(old.step) { state = old }
        let isNew = state == EpisodeState(id: id)
        isTogether = true
        skyBefore = game.climate.held
        if moves {
            let last = state.place.count == 3 ? Vec2(state.place[0], state.place[1]) : nil
            if !isNew, let last, game.canStand(last) { game.put(at: last, heading: withoutTurns(state.place[2])) } else {
                game.put(at: stage.ground.standing(near: e.script.inicio.at), heading: e.script.inicio.rumo * .pi / 180)
            }
            game.calling?.regroup()
        }
        let p = EpisodePlay(game, e, stage, state, scene: Self.scenes[id] ?? EpisodeScene.self)
        play = p
        p.open(isNew: isNew, moves: moves)
        return true
    }

    /// A night went by with a mission open, and every thing of the village is back in its place. The scene is laid again from what is
    /// remembered of it, as when the game opens: nothing of it is lost, and nobody of it was near his bed.
    func sleptOver() {
        guard let id = play?.episode.id, isRunning else { return }
        play?.keep()
        begin(id, resumes: true, moves: false)
    }

    /// He does something else. How far he came is kept.
    func leave() {
        guard let p = play else { return }
        if p.phase == .done { closeEnd(); return }
        p.leave()
        clear(p.episode.id)
        play = nil
        rest()
    }
    private func rest() {
        game.climate.held = skyBefore
        for d in game.calling?.friends ?? [] {
            if d.errand?.isAboard != true { d.errand = nil }
            if d.isAway { game.calling?.join(d, game.hero.pos) }
        }
    }
    private func clear(_ id: String) {
        for p in game.stage?.people ?? [] where p.name.hasPrefix(id + "/") { game.stage?.leave(p, isSudden: true) }
        darken(id)
    }
    /// The lamps and the small things of its scene go with it.
    private func darken(_ id: String) {
        for name in game.stage?.lamps.keys.filter({ $0.hasPrefix(id + "/") }) ?? [] { game.stage?.lamp(name, at: nil) }
        for name in game.stage?.props.keys.filter({ $0.hasPrefix(id + "/") }) ?? [] { game.stage?.prop(name, nil) }
    }

    func finished(_ p: EpisodePlay) {
        let id = p.episode.id
        game.lived(id, steps: p.count)
        record.close(id)
        record.live(id)
        rest()
        let stay = Set(p.episode.script.permanece.compactMap(\.nome).map { id + "/" + $0 })
        p.scatter(but: stay)
        darken(id)
        fresh[id] = game.home.clock.day
        remain(p.episode, isSudden: false)
        game.keepPlace()
    }
    /// The end page goes away, and he stays where he is.
    public func closeEnd() { if play?.phase == .done { play = nil } }

    // MARK: What stays

    private func remain(_ e: Episode, isSudden: Bool) {
        guard let stage = game.stage, keepers[e.id] == nil else { return }
        let k = EpisodePlay(game, e, stage, EpisodeState(id: e.id), scene: EpisodeScene.self)
        keepers[e.id] = k
        for m in e.script.permanece where isOut(m, e) { k.set(m, isSudden: isSudden); welcome(m, k) }
        (Self.scenes[e.id] ?? EpisodeScene.self).remains(game)
    }
    /// The people of a mission go home when the residents do, and come back in the morning. After the mission itself they stay late.
    private func isOut(_ m: EpisodeMark, _ e: Episode) -> Bool {
        m.nome == nil || m.noite == true || fresh[e.id] != nil || StreetHours.isOut(Int(e.script.ordem.rounded()), game.home.clock.hour)
    }
    private func welcome(_ m: EpisodeMark, _ k: EpisodePlay) {
        if let who = m.nome.flatMap({ k[$0] }) { (Self.scenes[k.episode.id] ?? EpisodeScene.self).welcome(who) }
    }
    private func keepHours(_ e: Episode, _ k: EpisodePlay, away: Double) {
        if let day = fresh[e.id], away > 40 || day != game.home.clock.day { fresh[e.id] = nil }
        var isNew = false
        for m in e.script.permanece {
            guard let name = m.nome else { continue }
            if let who = k[name] {
                if !isOut(m, e), said == nil || who !== speaker { game.sendHome(who) }
            } else if isOut(m, e), let at = m.em.flatMap(k.place), game.isUnseen(at) {
                k.set(m, isSudden: true)
                welcome(m, k)
                isNew = true
            }
        }
        if isNew { for m in e.script.permanece { if let who = m.nome.flatMap({ k[$0] }), !who.goesHome { k.look(who, m) } } }
    }
    private func dismiss(_ id: String) {
        guard let k = keepers[id] else { return }
        for g in k.groups.values { game.stage?.dismiss(g) }
        (keepers[id], fresh[id]) = (nil, nil)
        clear(id)
    }
    /// How far he is from the nearest place where something of this mission has stayed: some have people in two villages or on a hill.
    private func away(_ e: Episode) -> Double {
        e.script.permanece.compactMap { $0.em.flatMap(e.at) }.map { distance($0, game.hero.pos) }.min() ?? distance(e.script.inicio.at, game.hero.pos)
    }

    // MARK: Every frame

    func update(_ dt: Double) {
        if let (id, left) = after {
            after = left > dt ? (id, left - dt) : nil
            // His hands are free now, and it is still offered.
            if !game.carrying { after = nil; let all = targets(); if (all.first + all.last).contains(where: { $0.action == .scene(id) }) { use(id) } }
        }
        play?.update(dt)
        let isFree = play == nil && game.hasFreeHands
        for s in streets { s.update(dt, isFree: isFree) }
        saidLeft = max(0, saidLeft - dt)
        if saidLeft == 0 { said = nil }
        looked -= dt
        if looked > 0 { return }
        looked = 0.6
        for e in book where isLived(e.id) && play?.episode.id != e.id {
            let away = self.away(e)
            if let k = keepers[e.id] { if away > 105 { dismiss(e.id) } else { keepHours(e, k, away: away) } } else if away < 78 { remain(e, isSudden: away > 20) }
        }
    }

    // MARK: The button

    private func here(_ o: SceneOffer, _ prefix: String) -> ActionTarget? {
        let hero = game.hero, feet = game.motion.y
        func target(_ at: Vec2, _ y: Double) -> ActionTarget {
            var t = ActionTarget(action: .scene(prefix + o.id), kind: .act, label: o.label, anchor: at, height: y, reached: true)
            t.symbol = o.symbol
            return t
        }
        if o.isHere { return target(hero.pos, feet) }
        let d = distance(hero.pos, o.at)
        guard d <= o.reach, abs(feet - o.height) < 1.4, d < 0.9 || game.world.physics.clearLine(hero.pos, o.at) else { return nil }
        let t = target(o.at, o.height)
        return d < 0.7 || t.off(hero) < 1.9 ? t : nil
    }

    /// What scenes offer here: first those of the mission, then those of the streets. The words that can be passed over come last of all.
    func targets() -> (first: [ActionTarget], last: [ActionTarget]) {
        guard !game.care.isActive else { return ([], []) }
        let hero = game.hero
        func ranked(_ list: [ActionTarget]) -> [ActionTarget] { list.enumerated().sorted { a, b in
            let p = distance(a.element.anchor, hero.pos) + 0.6 * a.element.off(hero), q = distance(b.element.anchor, hero.pos) + 0.6 * b.element.off(hero)
            return p != q ? p < q : a.offset < b.offset
        }.map(\.element) }
        var first: [ActionTarget] = [], last: [ActionTarget] = []
        for o in play?.offers() ?? [] { if let t = here(o, "m:") { if o.id == "seguir" { last.append(t) } else { first.append(t) } } }
        first = ranked(first)
        for (i, s) in streets.enumerated() { first += ranked(s.offers().compactMap { here($0, "r\(i):") }) }
        for (id, k) in keepers.sorted(by: { $0.key < $1.key }) {
            for m in k.episode.script.permanece {
                guard m.fala != nil, let name = m.nome, let who = k[name], who.isUp || who.posture.isLow, said == nil,
                      let t = here(SceneOffer("\(id)/\(name)", "Conversar", who, reach: 2.2, symbol: "bubble.left.fill"), "c:") else { continue }
                last.append(t)
            }
        }
        if play == nil, game.isFree, game.motion.standing {
            for e in book where !isLived(e.id) && distance(e.script.inicio.at, hero.pos) < Self.start {
                if let t = here(SceneOffer(e.id, open(e.id) != nil ? "Continuar: \(e.title)" : "Começar: \(e.title)", symbol: "book.fill"), "i:") { first.append(t) }
            }
        }
        return (first, last)
    }

    /// While his hands are at work: the scene of the streets that they serve may keep the button.
    func grips() -> [ActionTarget] {
        streets.enumerated().compactMap { i, s in s.grip.flatMap { here($0, "r\(i):") } }
    }

    /// What the button does now, and what it does again as soon as he has set down what he carried, with the seconds that are left for it.
    private var using: String?, after: (id: String, left: Double)?
    func again() { if let using { after = (using, 2.5) } }

    func use(_ id: String) {
        guard let cut = id.firstIndex(of: ":") else { return }
        using = id
        defer { using = nil }
        let kind = id[..<cut], rest = String(id[id.index(after: cut)...])
        switch kind {
        case "m": play?.use(rest)
        case "i": game.playEpisode(rest, resumes: open(rest) != nil, moves: false)
        case "c":
            let bits = rest.split(separator: "/", maxSplits: 1).map(String.init)
            guard bits.count == 2, let k = keepers[bits[0]], let who = k[bits[1]], let m = k.episode.script.permanece.first(where: { $0.nome == bits[1] }), let words = m.fala else { return }
            said = SpokenLine(speaker: m.rotulo ?? "Alguém", text: words)
            saidLeft = readingTime(words)
            speaker = who
            if who.goesHome { who.stop() }
            who.watches = .hero
            who.faces = .hero
            who.speak(saidLeft * 0.8)
        default: if kind.hasPrefix("r"), let i = Int(kind.dropFirst()), streets.indices.contains(i) { streets[i].took(rest) }
        }
    }

    /// Those of the streets whom the picture shows now.
    var beheld: [StagedPerson] { play == nil ? streets.lazy.map(\.beheld).first { !$0.isEmpty } ?? [] : [] }
    /// The words of the moment, of the mission or of the streets.
    public var line: SpokenWords? { play?.line ?? streets.firstResult(\.line) }
    /// What somebody of the streets has heard, for him who greets him.
    func hearsay(_ r: Resident) -> String? { streets.firstResult { $0.hearsay(r) } }
    /// Where missions begin, for the map.
    public var starts: [(episode: Episode, isLived: Bool)] { book.map { ($0, isLived($0.id)) } }
    /// Marks of the people of the streets.
    public var streetPins: [MapPin] { streets.flatMap(\.pins) }
}

extension GameSimulation {
    /// Opens a mission. What he had begun of the first passage waits, as in a visit. Nothing has to be done before.
    @discardableResult
    public func playEpisode(_ id: String, resumes: Bool = false, moves: Bool = true) -> Bool {
        guard let episodes, episodes[id] != nil, stage != nil else { return false }
        arrival.stop()
        if !isVisiting {
            shelved = missions
            isVisiting = true
            missions = MissionState(finished: world.episode, goals: world.goals)
            story?.openRegion()
        }
        if moves, ride?.isActive == true || ride?.isAnchored == true { ride?.secure() }
        talk.clear()
        pin = nil
        return episodes.begin(id, resumes: resumes, moves: moves)
    }

    /// Leaves the mission open and walks on freely.
    public func leaveEpisode() {
        care.reset()
        episodes?.leave()
        keepPlace()
    }

    /// Back from the open world to the first passage, where it was left.
    public func returnToMissions(now: Double) {
        guard isVisiting, let was = shelved else { return }
        leaveEpisode()
        episodes?.closeEnd()
        (isVisiting, shelved, missions) = (false, nil, was)
        pin = nil
        ride?.secure()
        let place = save.current.flatMap { $0.episode == world.episode.id && canStand($0.pos) ? $0 : nil }
        let start = WorldMeta.point(world.terrain.meta.points.start)
        put(at: place?.pos ?? start, heading: place?.heading ?? Self.firstLook(world, from: start))
        if missions.phase == .intro { _ = missions.start() }
        calling?.regroup()
    }

    /// Opens a mission at one of its steps, all before it done. Only for tests and pictures.
    @discardableResult
    public func rehearse(_ id: String, step: Int, moves: Bool = true) -> Bool {
        guard let episodes, let e = episodes[id] else { return false }
        var s = EpisodeState(id: id)
        s.step = min(max(0, step - 1), e.script.passos.count - 1)
        episodes.leave()
        if s.step > 0 { episodes.record.keep(s) }
        let here = (hero.pos, hero.heading)
        guard playEpisode(id, resumes: s.step > 0, moves: true) else { return false }
        if !moves { put(at: here.0, heading: here.1) } else if s.step > 0, let to = episodes.play?.goal {
            // Beside whoever is there, on the side from which the hands reach him.
            var best = stage!.ground.standing(near: to)
            search: for r in [0, 1.15, 1.4, 1.8] { for k in 0..<12 {
                let a = Double(k) * .pi / 6, p = Vec2(to.x + sin(a) * r, to.z - cos(a) * r)
                if canStand(p), stage!.ground.isFree(p), !stage!.occupied(p.x, p.z, radius: 0.35), r == 0 || world.physics.clearLine(p, to) { best = p; break search }
            } }
            put(at: best, heading: distance(best, to) > 0.2 ? heading(from: best, to: to) : hero.heading)
        }
        return true
    }

    public func choose(_ option: String) { episodes?.play?.choose(option) }

    /// Puts him somewhere at once, for the beginning of a scene.
    func put(at p: Vec2, heading: Double) {
        (hero.pos, hero.heading, yaw, pitch) = (p, heading, heading, Self.restingPitch)
        settle()
        shown = nil
    }

    func lived(_ id: String, steps: Int) { save = save.recording(id, mission: steps - 1, total: steps, now: now) }

    /// His hands go to somebody. False when he cannot come near enough from where he stands.
    @discardableResult
    public func care(_ plan: Care.Plan) -> Bool {
        if freesHands() { return false }
        // On board only where the scene has given him a place: at the oars his hands are taken.
        guard isIdle || care.isActive || (ride?.isPlaced == true && hasFreeHands), motion.standing || ride?.isActive == true else { return false }
        let who = plan.who
        let isDone = care.begin(plan, hero: hero.pos, .init(free: { [unowned self] p in
            self.canStand(p) && abs(self.world.floor(p.x, p.z) - self.motion.y) < 0.5 && self.stage?.isFixed(p.x, p.z, radius: 0.26, but: who) != true
        }, isTaken: { [unowned self] p in
            // A hand wider than he is: a place that only just touches a neighbour cannot be reached.
            self.people?.crowd.occupied(p.x, p.z, radius: heroRadius + 0.05) == true || self.calling?.present.contains { distance($0.pos, p) < 0.5 } == true
        }, mayYield: { [unowned self] p in self.stage?.occupied(p.x, p.z, radius: 0.26, but: who) == true },
           clear: { [physics = world.physics] in physics.clearLine($0, $1) }))
        let ask = { [unowned self] in self.life.say("Chegue um pouco mais perto.", 2.2) }
        care.onGiveUp = ask
        if !isDone { ask() }
        return isDone
    }

    /// True when his hands are full. He sets down beside him what he carries, and then does what he was asked for.
    func freesHands() -> Bool {
        guard carrying else { return false }
        guard let hands = objects?.hands, hands.carrying else {
            life.say(market?.destination != nil ? "Entregue antes o jarro da encomenda." : "Deixe antes o que leva nas mãos.", 2.6)
            return true
        }
        hands.use(.place, hero, feet: motion.y)
        episodes?.again()
        return true
    }
}
