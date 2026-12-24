// One of those who suffer, on his way through the world: he is seen, he is heard, the hands of Jesus are on him, and he is changed
// before the eyes of all. The button does it, and it has to be held: a hand that is taken away too soon is asked to come back.
import Foundation

final class Encounter {
    enum Phase { case waiting, caring, changed, over }
    /// Everything of the streets has a name that begins with this. See ios/MISSOES.md.
    static let prefix = "ruas/"
    /// From here on he is noticed, and he notices.
    static let notice = 13.0

    unowned let road: RoadOfMercy
    private var game: GameSimulation { road.game }
    let n: Int, story: LifeStory, name: String, spot: MercySpot
    let who: StagedPerson
    private(set) var kin: StagedPerson?
    private(set) var phase = Phase.waiting
    /// Seconds since he was changed.
    private(set) var clock = 0.0
    private var mat: Mat?
    private let key: String
    private var kind: Ailment { story.kind }
    private var age = 0.0, hasCalled = false, said = 0

    static func look(_ n: Int, _ s: LifeStory) -> StageLook { s.isOld ? .old(n, woman: s.isWoman) : s.isWoman ? .woman(n) : .man(n) }
    private static func look(_ n: Int, _ k: LifeStory.Kin) -> StageLook {
        k.label.hasPrefix("Mãe") ? .old(n + 5, woman: true) : k.isWoman ? .woman(n + 4) : .man(n + 4)
    }

    /// nil when the app has no body for him: then he is not there.
    init?(_ road: RoadOfMercy, _ n: Int, _ spot: MercySpot, isHeard: Bool) {
        guard let stage = road.stage else { return nil }
        (self.road, self.n, self.spot, key) = (road, n, spot, Self.prefix + String(n))
        (story, name) = LifeStory.number(n)
        let (posture, bearings) = Self.pose(story)
        guard let who = stage.enter(key, Self.look(n, story), at: spot.at, heading: spot.heading, posture, bearings) else { return nil }
        self.who = who
        who.marks = story.kind.marks
        if isHeard { (said, hasCalled) = (1, true) }
        switch kind {
        case .blind: who.hasStaff = true
        case .bent: who.hasStaff = story.isOld
        case .lame:
            if story.isDown { lay(spot.at, spot.heading) } else { stage.put(key + "/muleta") { [weak who, ground = stage.ground] in who.map { HandThings.crutch(of: $0, ground) } ?? [] } }
        case .fever:
            lay(spot.at, spot.heading)
            who.tremble = 0.22
        case .skin: who.berth = min(2, max(0.7, distance(spot.at, spot.lane) - 0.5))
        case .tormented:
            who.berth = min(2.2, max(0.8, distance(spot.at, spot.lane) - 0.5))
            who.tremble = 0.45
        default: break
        }
        if let k = story.kin {
            let home = spot.house.flatMap { game.world.physics.home(at: spot.at)?.id == $0 ? game.world.physics.home(at: spot.at) : nil }
            if let p = home.flatMap(road.places.gatepost) ?? (home == nil ? spot.beside : nil) {
                kin = stage.enter(key + "/kin", Self.look(n, k), at: p, heading: heading(from: p, to: home == nil ? spot.at : spot.lane))
                kin?.watches = home == nil ? .person(who) : .hero
            }
        }
        if spot.house != nil { game.world.physics.set(spot.house!, open: true) }
        light()
    }

    private func lay(_ p: Vec2, _ h: Double) {
        let m = Mat(at: p, y: game.world.floor(p.x, p.z), heading: h)
        road.stage?.lay(m)
        mat = m
    }
    private static func pose(_ s: LifeStory) -> (Posture, Bearings) {
        let up = s.isOld ? Posture.stooped : .standing
        switch s.kind {
        case .blind: return (up, .grope)
        case .lame: return s.isDown ? (.sitting, .rest) : (up, .crutch)
        case .fever: return (.lying, .rest)
        case .withered: return (up, .sickArm)
        case .bent: return (.bent, s.isOld ? .staff : .rest)
        case .skin: return (.stooped, .coverMouth)
        case .deaf: return (up, .rest)
        case .tormented: return (.stooped, .clutchHead)
        }
    }
    /// In the evening a lamp stands near him who is tormented, and its flame has no rest either.
    private func light() {
        guard kind == .tormented, game.life.period != .morning, let kin, let stage = road.stage else { return }
        let h = heading(from: kin.pos, to: who.pos), p = Vec2(kin.pos.x + sin(h + 0.7) * 0.8, kin.pos.z - cos(h + 0.7) * 0.8)
        guard stage.ground.isFree(p), distance(p, who.pos) > 2.2 else { return }
        stage.lamp(key + "/lamparina", at: p, heading: h)
        stage.disturb(key + "/lamparina", 1)
    }

    /// He goes out of the world with all that is his. Only what nobody sees should go like this.
    func leave() {
        guard let stage = road.stage else { return }
        for p in [who, kin] { if let p, stage[p.name] === p { stage.leave(p, isSudden: true) } }
        if let mat { stage.lift(mat) }
        for t in ["/muleta", "/bastao", "/esteira"] { stage.put(key + t, nil) }
        stage.lamp(key + "/lamparina", at: nil)
        if let h = spot.house { game.world.physics.set(h, open: false) }
        phase = .over
    }

    /// Far enough, or out of his sight: he can come and go.
    var isUnseen: Bool { road.places.isUnseen(who.pos) && (kin.map { road.places.isUnseen($0.pos) } ?? true) }
    /// How he is called before and after one knows him.
    var title: String { said > 0 ? name : story.seen.prefix(1).uppercased() + story.seen.dropFirst() }

    // MARK: Every frame

    func update(_ dt: Double, mayBegin: Bool) {
        age += dt
        let d = distance(game.hero.pos, who.pos)
        switch phase {
        case .waiting:
            who.watches = d < Self.notice && kind != .blind ? .hero : kind == .deaf ? kin.map { .person($0) } ?? .nobody : .nobody
            if kind == .tormented { roam(dt, d) }
            attend(d)
            if mayBegin, !hasCalled, d < Self.notice, d > 1.5, road.isQuiet, isSeen { call() }
            progress = max(0, progress - dt / 14)
            still = spot.house != nil && d < 2.5 && game.pace < 0.15 ? still + dt : 0
            hush = road.isQuiet ? hush + dt : 0
            lastStep -= dt
            if hush > 1.4 || game.pace > 0.35 && lastStep <= 0 { talk = nil }
        case .caring: hold(dt)
        case .changed:
            clock += dt
            if game.lookIdle < 0.3 || game.pace > 0.35 { isShown = false }
            change(dt)
        case .over: break
        }
    }
    private var isSeen: Bool {
        let speaker = story.call.isKin ? kin ?? who : who
        return game.world.physics.clearLine(game.hero.pos, speaker.pos) || speaker.isVisible
    }

    private func voice(_ w: LifeStory.Words) -> (words: SpokenWords, by: StagedPerson) {
        if w.isKin, let k = story.kin, let kin { return (SpokenWords(text: w.text, ref: nil, speaker: k.label, voice: nil), kin) }
        return (SpokenWords(text: w.text, ref: nil, speaker: title, voice: nil), who)
    }
    private func call() {
        hasCalled = true
        let v = voice(story.call)
        road.say(v.words, by: v.by)
        guard v.by === kin else { return }
        v.by.faces = .hero
        v.by.hold(.hail)
        v.by.after(2.2) { [weak self] in if self?.phase == .waiting { self?.kin?.hold(self?.kind == .tormented ? .folded : .rest) } }
    }

    private var isInside = false
    /// She who stands at the gate goes in before him and kneels down beside the bed.
    private func attend(_ d: Double) {
        guard spot.house != nil, let kin, let beside = spot.beside else { return }
        if !isInside, hasCalled && distance(kin.pos, game.hero.pos) < 5.5 || d < 5 {
            isInside = true
            kin.hold(.rest)
            kin.go(to: beside, pace: 1.35, within: 0.1, facing: heading(from: beside, to: who.pos))
        } else if isInside, !kin.isGoing, kin.isUp, distance(kin.pos, beside) < 0.5 {
            kin.take(.onHeels, .rest)
            kin.watches = .hero
        }
    }

    // MARK: The torment

    private var stops: [Vec2]?, stop = 0, pause = 2.0, scared = 0.0
    /// Up and down, his hands at his head, and never far. Whoever comes running drives him back.
    private func roam(_ dt: Double, _ d: Double) {
        let hero = game.hero.pos, stops = self.stops ?? [spot.at] + road.places.paces(around: spot.at, lane: spot.lane, 2.4)
        self.stops = stops
        scared -= dt
        if d < 7, d > 1, game.pace > 2.1, scared <= 0 {
            // Away from him, but not farther than where he always is.
            let far = stops.max { distance($0, hero) < distance($1, hero) } ?? spot.at
            scared = 5
            who.go(to: far, pace: 1.9, within: 0.3)
            who.hold(.wrapped)
            who.tremble = 0.9
            if mayAsk { mayAsk = false; road.say(SpokenWords(text: "Devagar, senhor. Quem corre para ele só o assusta.".genderedFor(story.isWoman), ref: nil, speaker: story.kin?.label, voice: nil), by: kin) }
            pause = 2.5
            return
        }
        if d < 5.2, scared <= 3 {
            // He cannot flee from this one, and he cannot look at him.
            if who.isGoing { who.stop() }
            who.faces = .hero
            who.tremble.approach(0.75, 1.5, dt)
            if who.bearings != .clutchHead { who.hold(.clutchHead) }
            pause = 1.2
            return
        }
        who.tremble.approach(0.42 + 0.2 * sin(age * 0.9), 1.2, dt)
        who.faces = .nobody
        guard !who.isGoing else { return }
        pause -= dt
        if pause > 0 { return }
        if who.posture == .crouching { who.take(.stooped, .clutchHead); pause = 1.1; return }
        stop += 1
        if stop % 5 == 4 { who.take(.crouching, .wrapped); pause = 3.4; return }
        if who.bearings != .clutchHead { who.hold(.clutchHead) }
        if stops.count > 1 { who.go(to: stops[stop % stops.count], pace: stop % 3 == 0 ? 1.45 : 1.0, within: 0.2) }
        pause = 0.5 + 0.9 * abs(sin(Double(stop) * 2.1))
    }
    private var mayAsk = true

    /// The picture stays with him while the hands are on him and until everybody has seen the change, unless the player goes on.
    private var isShown = true
    /// Seconds that he has stood still before the bed in a court. There the walls press the usual picture against his neck, and
    /// whoever lies at his feet would not be in it.
    private var still = 0.0
    /// He to whom Jesus listens, close enough for both to be in the picture. Otherwise the back of Jesus would hide him.
    private weak var talk: StagedPerson?
    /// Seconds since nobody speaks any more, and seconds that he may still take his last step.
    private var hush = 0.0, lastStep = 0.0
    var beheld: [StagedPerson] {
        switch phase {
        case .waiting where talk != nil && still == 0: return talk.map { [$0] } ?? []
        case .waiting where still > 0.5: return [who] + (kin.map { distance($0.pos, who.pos) < 1.6 ? [$0] : [] } ?? [])
        case .caring: return [who]
        case .changed where isShown && clock < lasts - 1.6: return [who] + (kin.map { distance($0.pos, who.pos) < 1.6 ? [$0] : [] } ?? [])
        default: return []
        }
    }

    // MARK: The button

    /// What he can do here, the most fitting first.
    func offers() -> [SceneOffer] {
        guard phase == .waiting else { return [] }
        var list: [SceneOffer] = []
        if kind != .fever || who.posture == .lying || step > 0 {
            let s = steps[step]
            list.append(SceneOffer("\(n)/cura", s.label, who, reach: s.act == .command ? 3.4 : 2.15, symbol: s.symbol))
        }
        if said < story.says.count, road.isQuiet {
            let w = story.says[said], by = w.isKin ? kin ?? who : who, own = w.isKin && kin != nil ? story.kin!.label : title
            if !by.isGoing || by === who { list.insert(SceneOffer("\(n)/ouvir", "Ouvir · \(own)", by, reach: kind == .tormented || kind == .skin ? 3.4 : 2.5, symbol: "bubble.left.fill"), at: said == 0 ? 0 : list.count) }
        }
        return list
    }

    func took(_ what: String) {
        switch what {
        case "ouvir" where said < story.says.count && phase == .waiting:
            let v = voice(story.says[said])
            said += 1
            hasCalled = true
            road.heard(n)
            v.by.watches = .hero
            (talk, hush, lastStep) = (distance(v.by.pos, game.hero.pos) < 2.2 ? v.by : nil, 0, 0.6)
            if !v.by.posture.isLow, kind != .tormented || v.by !== who { v.by.faces = .hero }
            // Now one knows how he is called.
            road.say(SpokenWords(text: v.words.text, ref: nil, speaker: v.by === who ? name : v.words.speaker, voice: nil), by: v.by)
        case "cura" where phase == .waiting: begin()
        case "mao": grace = max(grace, 1.35)
        default: break
        }
    }

    // MARK: His hands

    private lazy var steps = kind.steps(isDown: story.isDown)
    private var step = 0
    /// The act that he needs now.
    var next: Ailment.Step? { step < steps.count ? steps[step] : nil }
    /// Of the act that is under way, 0...1.
    private(set) var progress = 0.0
    /// A tap instead of a finger that stays counts for a moment. `idle`: how long nobody has held it.
    private var grace = 0.0, idle = 0.0, hasAsked = false, isTouched = false, isDone = false
    /// When the torment rears up, in seconds of the word.
    private static let surges = [1.25, 3.15, 5.0], surge = 1.05

    private func begin() {
        if game.carrying { game.life.say("Deixe antes o que leva nas mãos.", 2.6); return }
        let s = steps[step]
        if s.act == .command, game.pace > 1.9 { game.life.say("Chegue com calma. Pare diante dele.".genderedFor(story.isWoman), 2.8); return }
        who.stop()
        who.watches = kind == .blind ? .nobody : .hero
        if !who.posture.isLow { who.faces = .hero }
        if who.posture == .crouching { who.take(.stooped, .clutchHead) }
        // Room for him to come close.
        if who.hasStaff { who.hold(.staffBeside) }
        var plan = Care.Plan(s.act, for: who, hold: s.hold > 0 ? .infinity : 0)
        plan.isBoth = s.isBoth
        if s.act == .raise { plan.becomes = (.standing, .rest) }
        plan.onTouch = { [weak self] in self?.touch() }
        plan.onEnd = { [weak self] in self?.ended() }
        (isTouched, isDone, hasAsked, idle, grace) = (false, false, false, 0, 0)
        phase = .caring
        if !game.care(plan) { phase = .waiting }
    }

    private func touch() {
        isTouched = true
        grace = max(grace, 0.7)
        road.stage?.people.first { $0 === kin }?.watches = .person(who)
        switch kind {
        case .skin: who.hold(.rest); who.watches = .hero
        case .deaf: who.hold(.rest)
        case .tormented: road.say(.told("Uma palavra, dita sem erguer a voz."), by: nil)
        default: break
        }
        if steps[step].act == .raise { isDone = true; step += 1; if step >= steps.count { heal() } }
    }

    private func hold(_ dt: Double) {
        // A mission has begun, or somebody else needs his hands.
        if !game.care.isActive || game.care.plan?.who !== who { ended(); return }
        guard game.care.isHolding, !isDone, step < steps.count, steps[step].hold > 0 else { return }
        let whole = steps[step].hold, isHeld = game.isHolding || grace > 0
        grace = max(0, grace - dt)
        if isHeld { (progress, idle) = (min(1, progress + dt / whole), 0) } else { idle += dt; if idle > 0.4 { progress = max(0, progress - dt / whole * 0.5) } }
        if kind == .tormented { resist(dt, whole, isHeld) } else {
            // The change begins under his hand.
            who.marks = kind.marks.mixed(with: .none, ease(progress) * 0.35)
            if kind == .fever { who.tremble = 0.22 * (1 - 0.8 * ease(progress)) }
            if !hasAsked, idle > 0.45 { hasAsked = true; game.life.say("Com calma. Mantenha o dedo no botão enquanto a mão repousa.", 3.4) }
        }
        if idle > 4 { game.care.finish(); return }
        if progress >= 1 {
            (isDone, progress) = (true, 0)
            step += 1
            game.care.finish()
            if step >= steps.count { heal() }
        }
    }

    /// The shade does not let go at once. Whoever turns away while it rears up begins that part again.
    private func resist(_ dt: Double, _ whole: Double, _ isHeld: Bool) {
        let t = progress * whole, i = Self.surges.lastIndex { t >= $0 }, isUp = i.map { t < Self.surges[$0] + Self.surge } ?? false
        who.tremble.approach(isUp ? 1 : 0.55 - 0.25 * progress, isUp ? 6 : 2.5, dt)
        who.marks.gloom.approach(isUp ? 1 : 0.8 - 0.25 * progress, isUp ? 5 : 1.5, dt)
        if isUp, let i {
            if i > shown { shown = i; if i == 0 { road.say(.told(story.isWoman ? "A sombra resiste. Ela se encolhe, e o pó gira aos seus pés." : "A sombra resiste. Ele se encolhe, e o pó gira aos seus pés."), by: nil) } }
            if who.bearings != .wrapped { who.hold(.wrapped) }
            // At last his knees give way.
            if i == 2, !who.posture.isLow { who.take(.kneeling, .wrapped) }
            if !isHeld, idle > 0.25 {
                progress = max(0, Self.surges[i] - 0.45) / whole
                if !hasAsked { hasAsked = true; game.life.say("Ainda não. Permaneça firme, sem pressa.", 3.2) }
            }
        } else if who.bearings != .clutchHead { who.hold(.clutchHead) }
        if !hasAsked, idle > 0.6 { hasAsked = true; game.life.say("Permaneça firme diante dele. Mantenha o dedo no botão.".genderedFor(story.isWoman), 3.4) }
    }
    private var shown = -1

    /// His hand is at his side again.
    private func ended() {
        guard phase == .caring else { return }
        phase = .waiting
        (grace, idle) = (0, 0)
        if isDone { return }
        progress *= 0.5
        shown = -1
        who.marks = kind.marks
        let (posture, bearings) = Self.pose(story)
        if step == 0, who.posture != posture, !isTouched || steps[0].act != .raise { who.take(posture, bearings) } else if who.bearings != bearings { who.hold(bearings) }
    }

    /// What the button says while his hands are at work.
    var grip: SceneOffer? {
        guard phase == .caring, step < steps.count, !isDone, steps[step].hold > 0 else { return nil }
        return SceneOffer("\(n)/mao", kind == .tormented ? "Permaneça firme" : "Mantenha a mão", symbol: steps[step].symbol)
    }

    // MARK: The change

    private var before = BodyMarks()
    private func heal() {
        before = who.marks
        (phase, clock) = (.changed, 0)
        who.upright = .standing
        who.berth = nil
        who.calm()
        road.healed(self)
        switch kind {
        case .blind: seeing()
        case .lame: walking()
        case .fever: rising()
        case .withered: grasping()
        case .bent: straight()
        case .skin: clean()
        case .deaf: hearing()
        case .tormented: free()
        }
    }

    private func change(_ dt: Double) {
        // The shade goes first, then the skin, and the dust of the years last.
        let clean = ease(clock / 5.5), quick = ease(clock / 2.6), skin = ease(clock / 4)
        who.marks = BodyMarks(gloom: before.gloom * (1 - quick), dirt: before.dirt * (1 - clean), sores: before.sores * (1 - skin), torn: before.torn * (1 - clean))
        road.stage?.disturb(key + "/lamparina", 1 - quick)
        if clock > lasts, road.isQuiet || clock > 28, !who.isGoing, who.isSettled { phase = .over; settleDown() }
    }
    private var lasts: Double {
        switch kind {
        case .lame: return story.isDown ? 15.6 : 10.8
        case .tormented: return 14.4
        case .fever, .deaf: return 11.6
        default: return 10.8
        }
    }
    /// Seconds after the change.
    private func at(_ t: Double, _ act: @escaping (Encounter) -> Void) { who.after(t) { [weak self] in if let self { act(self) } } }
    private func at(_ t: Double, _ b: Bearings, _ posture: Posture = .standing) { at(t) { $0.who.take(posture, b) } }

    /// He looks at his own hands, then up, then at him.
    private func own(_ t: Double, _ seconds: Double) {
        at(t) { e in
            e.who.watches = .nobody
            e.who.hold(.showHand)
        }
        at(t + seconds) { $0.who.watches = .hero }
    }
    /// The sky over the houses, before him.
    private func sky(_ t: Double, side: Double = 0.4) {
        at(t) { e in
            let h = e.who.heading + side
            e.who.watches = .place(Point3(x: e.who.pos.x + sin(h) * 7, y: e.who.y + 6.5, z: e.who.pos.z - cos(h) * 7))
        }
    }
    private func drop(_ t: Double, isCrutch: Bool) {
        at(t) { e in
            guard let stage = e.road.stage else { return }
            // To the side away from the way.
            let out = Vec2(e.who.pos.x - e.spot.lane.x, e.who.pos.z - e.spot.lane.z), side = Vec2(cos(e.who.heading), sin(e.who.heading)), k = out.x * side.x + out.z * side.z >= 0 ? 1.0 : -1.0
            let away = Vec2(side.x * k + out.x * 0.25, side.z * k + out.z * 0.25), game = e.game
            stage.put(e.key + "/bastao", HandThings.dropped(from: e.who, isCrutch: isCrutch, stage.ground, away: away, since: game.time) { [unowned game] in game.time })
            stage.put(e.key + "/muleta", nil)
            e.who.hasStaff = false
        }
    }
    private func seeing() {
        at(0.2) { e in e.who.hold(e.who.hasStaff ? .staffBeside : .rest) }
        drop(1.9, isCrutch: false)
        at(2.0, .coverFace)
        own(3.6, 2.6)
        at(6.4, .rest)
        sky(6.9)
        at(8.6) { $0.who.watches = .hero }
        at(8.8, .thanks)
    }
    private func walking() {
        if !story.isDown {
            drop(1.2, isCrutch: true)
            at(1.4, .rest)
        }
        // Two steps, and back again: he tries whether it is true.
        at(story.isDown ? 4.2 : 3.0) { e in
            let p = e.road.places.paces(around: e.spot.at, lane: e.spot.lane, 1.7).first ?? e.who.pos
            e.who.faces = .nobody
            e.who.watches = .place(Point3(x: p.x, y: e.who.y, z: p.z))
            e.who.go(to: p, pace: 0.75)
        }
        at(7.0) { $0.who.faces = .hero; $0.who.watches = .hero; $0.who.hold(.praise) }
        if story.isDown { roll(9.2) } else { at(9.4, .thanks) }
    }
    /// The mat that carried him is carried by him.
    private func roll(_ t: Double) {
        at(t) { e in
            e.who.hold(.rest)
            e.who.go(to: e.beside(), pace: 1.0, facing: nil)
        }
        at(t + 2.4) { e in
            e.who.faces = .place(Point3(e.spot.at, y: e.who.y))
            e.who.take(.crouching, .rest)
        }
        at(t + 3.9) { e in
            guard let stage = e.road.stage, let mat = e.mat else { return }
            stage.lift(mat)
            e.mat = nil
            stage.put(e.key + "/esteira") { [weak who = e.who] in who.map(HandThings.roll(under:)) ?? [] }
            e.who.take(.standing, .armful)
        }
        at(t + 5.6) { $0.who.faces = .hero }
    }
    /// A place beside his mat.
    private func beside() -> Vec2 {
        for a in [1.0, -1.0] {
            let h = spot.heading + a * .pi / 2, p = Vec2(spot.at.x + sin(h) * 0.68, spot.at.z - cos(h) * 0.68)
            if road.stage?.ground.isFree(p) == true, distance(p, game.hero.pos) > 0.7 { return p }
        }
        return who.pos
    }
    private func rising() {
        at(3.4, .rest)
        at(3.8) { e in
            e.kin?.take(.standing, .rest)
            e.who.watches = e.kin.map { .person($0) } ?? .hero
            if let k = e.kin { e.who.faces = .person(k) }
        }
        meet(5.8)
        at(9.6) { e in e.part(); e.who.faces = .hero; e.who.watches = .hero; e.who.hold(.thanks) }
    }
    private func grasping() {
        own(0.5, 3.4)
        at(4.2, .praise)
        at(7.2, .thanks)
    }
    private func straight() {
        if who.hasStaff { drop(2.4, isCrutch: false) }
        at(0.3) { $0.who.take(.standing, $0.who.hasStaff ? .staffBeside : .rest) }
        at(3.0, .rest)
        sky(3.2)
        at(5.6) { $0.who.watches = .hero }
        at(6.0, .praise)
        at(8.8, .thanks)
    }
    private func clean() {
        own(0.6, 3.2)
        at(4.4) { $0.who.take(.onHeels, .coverFace) }
        at(7.4) { $0.who.take(.standing, .thanks) }
    }
    private func hearing() {
        // First to one side, then to the other: everything makes a sound.
        sky(0.5, side: 1.2)
        at(0.7, .coverEar)
        sky(2.1, side: -1.2)
        at(2.4, .rest)
        at(4.0) { e in
            guard let k = e.kin else { e.who.watches = .hero; return }
            k.speak(1.4)
            (e.who.faces, e.who.watches) = (.person(k), .person(k))
        }
        meet(5.6)
        at(9.4) { e in e.part(); e.who.faces = .hero; e.who.watches = .hero; e.who.hold(.thanks) }
    }
    private func free() {
        at(0.1) { $0.who.take(.onHeels, .rest) }
        at(3.6) { e in e.who.take(.standing, .rest); e.who.watches = .hero }
        own(5.0, 2.2)
        at(7.4, .rest)
        at(6.0) { e in if let k = e.kin { k.hold(.rest); let d = max(0.01, distance(k.pos, e.who.pos)), u = max(0, 1 - 0.75 / d); k.go(to: Vec2(mix(k.pos.x, e.who.pos.x, u), mix(k.pos.z, e.who.pos.z, u)), pace: 1.7, within: 0.15) } }
        meet(8.2)
        at(12.4) { e in e.part(); e.who.faces = .hero; e.who.watches = .hero; e.who.hold(.thanks) }
    }
    /// They fall into each other's arms.
    private func meet(_ t: Double) {
        at(t) { e in
            guard let k = e.kin, let stage = e.road.stage, k.isUp || !k.posture.isLow, distance(k.pos, e.who.pos) < 2.6 else { return }
            stage.embrace(e.who, k)
        }
    }
    private func part() {
        for p in [who, kin] { p?.letGo(); p?.hold(.rest) }
        kin?.faces = .hero
        kin?.watches = .hero
        kin?.hold(.thanks)
    }

    private func settleDown() {
        for p in [who, kin] { p?.faces = .nobody; if let p, p.bearings != .armful { p.hold(.rest) } }
        road.settled(self)
    }
    /// What stays of him in the road when he walks on: the staff on the ground, his bed.
    func gather() {
        guard let stage = road.stage else { return }
        for t in ["/muleta", "/bastao", "/esteira"] { stage.put(key + t, nil) }
        if let mat { stage.lift(mat) }
        mat = nil
        stage.lamp(key + "/lamparina", at: nil)
    }
}

extension SpokenWords {
    /// Words of the game.
    static func told(_ text: String) -> SpokenWords { SpokenWords(text: text, ref: nil, speaker: nil, voice: nil) }
}

private extension String {
    /// Lines that are said of him are said of her with other small words.
    func genderedFor(_ isWoman: Bool) -> String {
        isWoman ? replacingOccurrences(of: "para ele", with: "para ela").replacingOccurrences(of: "só o assusta", with: "só a assusta").replacingOccurrences(of: "diante dele", with: "diante dela") : self
    }
}
