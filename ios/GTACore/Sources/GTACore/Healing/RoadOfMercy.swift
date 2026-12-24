// The sick and the tormented whom he meets on his way, any day and anywhere: Matthew 4:23-24, 8:16-17 and Mark 6:56. A few at a time
// among the many who are well, never two of the same trouble beside each other, and always one within a few minutes of walking.
// Nothing is counted for the player. What he did is seen in the street: those who were healed live there.
import Foundation

public final class RoadOfMercy: StreetScene {
    /// Two who still wait have at least so much between them.
    static let between = 55.0
    private static let ring = (from: 40.0, to: 116.0)
    /// Around him there are no more than these at a time, in a town and on a road.
    private static let most = (town: 2, road: 1)

    private(set) lazy var places = MercyPlaces(game)
    private lazy var life = HealedLife(self)
    private(set) lazy var evening = SunsetCrowd(self)
    var memory = MercyMemory()
    /// What the town has heard of: those whom he healed on his way, and the missions in which somebody was healed.
    var healings: Int { memory.count + (game.episodes?.healings ?? 0) }
    private(set) var open: [Encounter] = []
    /// The three who were brought to the door at sunset.
    var evenings: [Encounter] { evening.sick }
    /// The first frame is over: from now on people come only where he does not see it.
    private(set) var isBegun = false
    private var watch = 0.0, rest = 9.0, before = Vec2(0, 0), way = Vec2(0, 0)
    private var sites: [MercyPlaces.Site] = [], houses: [Dwelling] = [], asked: [Int: Int] = [:]

    // MARK: Memory

    private var isReminded = false
    /// What the save knows, once.
    private func remind() {
        if isReminded { return }
        isReminded = true
        memory = MercyMemory(recall(MercyMemory.key)) ?? MercyMemory()
    }
    func keep() { remember(MercyMemory.key, memory.text) }
    func heard(_ n: Int) { memory.change(n) { $0.isHeard = true }; keep() }
    func isOpen(_ n: Int) -> Bool { open.contains { $0.n == n } || evening.sick.contains { $0.n == n && $0.phase != .over } }

    // MARK: Every frame

    public override func update(_ dt: Double, isFree: Bool) {
        guard let stage, game.people != nil else { return }
        let hero = game.hero.pos
        if !isBegun {
            remind()
            before = hero
            way = Vec2(sin(game.hero.heading), -cos(game.hero.heading))
        }
        let isMission = game.episodes?.play != nil
        tell(dt)
        for e in open { e.update(dt, mayBegin: isFree) }
        open.removeAll { $0.phase == .over }
        life.update(dt, mayCome: isFree)
        evening.update(dt, isFree: isFree)
        watch -= dt
        rest -= dt
        if watch <= 0 {
            watch = 0.45
            let d = distance(hero, before)
            if d > 0.5 { way = Vec2((hero.x - before.x) / d, (hero.z - before.z) / d); before = hero }
            tend(stage, hero, isMission)
        }
        if !isMission, isFree { seek(stage, hero) }
        isBegun = true
    }

    /// Who waits is there when he comes near, and goes when he is far away.
    private func tend(_ stage: Stage, _ hero: Vec2, _ isMission: Bool) {
        for w in memory.waiting where !isOpen(w.n) && !isMission && !life.isHere(w.n) {
            let away = distance(w.spot.at, hero)
            guard away < 108, !isBegun || game.isUnseen(w.spot.at) else { continue }
            if let e = Encounter(self, w.n, w.spot, isHeard: w.isHeard) { open.append(e) }
        }
        for e in open where e.phase == .waiting && e.isUnseen && (isMission || distance(e.spot.at, hero) > 128) { e.leave() }
        open.removeAll { $0.phase == .over }
        // Those of whom he knows nothing wait somewhere else the next time.
        for w in memory.waiting where !w.isHeard && !w.isKnown && !isOpen(w.n) && distance(w.spot.at, hero) > 200 { memory.release(w.n); rest = min(rest, 4) }
        // Of too many whom he left waiting, the farthest is forgotten first.
        while memory.waiting.count > 6, let far = memory.waiting.max(by: { distance($0.spot.at, hero) < distance($1.spot.at, hero) }) { memory.release(far.n) }
    }

    /// Looks for a place where the next one can wait, a little in every frame.
    private func seek(_ stage: Stage, _ hero: Vec2) {
        guard rest <= 0, game.motion.standing || game.animals?.trip.isActive == true else { return }
        let near = memory.waiting.filter { distance($0.spot.at, hero) < 135 }
        guard near.count < (places.isTown(hero) ? Self.most.town : Self.most.road) else { rest = 3; sites = []; return }
        let kinds = Set(near.map { LifeStory.number($0.n).story.kind }), coming = memory.coming().filter { !kinds.contains(LifeStory.number($0).story.kind) }
        guard let n = coming.first else { rest = 5; return }
        if sites.isEmpty && houses.isEmpty {
            sites = places.sites(around: hero, from: Self.ring.from, to: Self.ring.to, ahead: way)
            houses = coming.prefix(2).contains { LifeStory.number($0).story.kind == .fever } ? Array(places.courts(around: hero, from: 30, to: 100, ahead: way).prefix(5)) : []
            if sites.isEmpty && houses.isEmpty { rest = 4; return }
        }
        func isAlone(_ p: Vec2) -> Bool { memory.waiting.allSatisfy { distance($0.spot.at, p) > Self.between } && !stage.people.contains { distance($0.pos, p) < 7 } }
        // A house first, when somebody lies ill in one.
        if let sick = coming.prefix(2).first(where: { LifeStory.number($0).story.kind == .fever }), !houses.isEmpty {
            let h = houses.removeFirst()
            if isAlone(h.doorstep), places.gatepost(h) != nil, game.isUnseen(h.doorstep), let spot = places.court(h) { settle(sick, spot) }
            return
        }
        guard let one = [n, coming.dropFirst().first].compactMap({ $0 }).first(where: { LifeStory.number($0).story.kind != .fever }) else { sites = []; rest = 3; return }
        let story = LifeStory.number(one).story
        for _ in 0..<2 {
            guard !sites.isEmpty else { rest = 2.5; return }
            let site = sites.removeFirst()
            guard var spot = places.spot(site, apart: story.kind.apart, room: story.kind == .tormented ? 2.4 : 0), isAlone(spot.at), distance(spot.at, hero) > 26, game.isUnseen(spot.at) else { continue }
            if story.kin != nil {
                guard let p = places.beside(spot.at, toward: spot.lane, story.kind == .tormented ? 3.6...5.4 : 0.85...1.3) else { continue }
                spot.beside = p
            }
            settle(one, spot)
            return
        }
    }
    private func settle(_ n: Int, _ spot: MercySpot) {
        guard let e = Encounter(self, n, spot, isHeard: false) else { rest = 30; return }
        open.append(e)
        memory.place(n, spot)
        keep()
        (sites, houses, rest) = ([], [], 14)
    }

    // MARK: What the healing changes

    /// The moment of the change: it is remembered at once, whatever happens next.
    func healed(_ e: Encounter) {
        let isFirst = !memory.healed.contains { LifeStory.number($0.n).story.kind == e.story.kind }
        memory.heal(e.n, at: home(of: e))
        rest = 35
        say(.told(e.story.kind.change(isWoman: e.story.isWoman)), by: nil)
        let t = e.story.thanks, isKin = t.isKin && e.kin != nil
        say(SpokenWords(text: t.text, ref: nil, speaker: isKin ? e.story.kin!.label : e.name, voice: nil), by: isKin ? e.kin : e.who)
        let v = e.story.kind.verse
        if isFirst || memory.count % 4 == 0 { quote(v.key, part: v.part) } else { react(e) }
        // Whoever passes by stops and looks.
        for r in game.people?.crowd.near ?? [] where distance(r.pos, e.who.pos) < 9 && r.station == nil { r.attention = max(r.attention, 5.5) }
        keep()
    }
    private static let wonder = ["Vocês viram? Eu vi, com estes olhos.", "Passo por aqui todo dia. Nunca vi uma coisa dessas.", "Corra, vá contar em casa!", "Quem é ele, que faz isso no meio da rua?",
                                 "Eu trazia água para essa pessoa. Todo dia, água.", "Deus se lembrou da nossa rua."]
    private func react(_ e: Encounter) {
        guard let r = game.people?.crowd.near.first(where: { distance($0.pos, e.who.pos) < 9 && $0.station == nil }) else { return }
        say(SpokenWords(text: Self.wonder[memory.count % Self.wonder.count], ref: nil, speaker: StreetCrowd.label(r), voice: nil), by: nil)
    }
    /// Where he lives from now on: at the street before the house in which he lay, or where he always sat.
    private func home(of e: Encounter) -> Vec2 {
        if e.spot.house != nil, let h = game.world.physics.home(at: e.spot.at) { return places.gatepost(h) ?? h.doorstep }
        if evening.sick.contains(where: { $0 === e }) {
            for s in places.sites(around: e.spot.at, from: 24, to: 80, ahead: way) { if let p = places.spot(s, apart: 0...1.1), memory.healed.allSatisfy({ distance($0.at, p.at) > 9 }) { return p.at } }
        }
        return e.spot.at
    }
    /// The first joy is over, and he goes on with his life.
    func settled(_ e: Encounter) {
        let isEvening = evening.sick.contains { $0 === e }
        life.adopt(e, home: memory.healed.last { $0.n == e.n }?.at ?? e.spot.at, follows: !isEvening && e.spot.house == nil && memory.count % 3 == 1)
    }

    // MARK: What people say

    private var queue: [(words: SpokenWords, by: StagedPerson?)] = [], left = 0.0
    /// Nothing is being said.
    var isQuiet: Bool { queue.isEmpty }
    func say(_ words: SpokenWords, by who: StagedPerson?) {
        queue.append((words, who))
        if queue.count == 1 { begin() }
    }
    private func begin() {
        guard let q = queue.first else { return }
        left = q.words.seconds
        q.by?.speak(q.words.seconds * 0.7)
    }
    private func tell(_ dt: Double) {
        guard !queue.isEmpty, game.hasFreeHands else { return }
        left -= dt
        if left <= 0 { queue.removeFirst(); begin() }
    }
    /// A verse, literally, when the app has it.
    func quote(_ key: String, part: String? = nil) {
        guard let line = try? game.episodes?.words?.line(key, part: part) else { return }
        say(SpokenWords(text: line.texto, ref: line.ref, speaker: nil, voice: nil), by: nil)
    }
    public override var line: SpokenWords? { queue.first?.words }

    private static let winds = ["ao norte", "a nordeste", "a leste", "a sudeste", "ao sul", "a sudoeste", "a oeste", "a noroeste"]
    /// Somebody knows of one who suffers, says where he is, and from then on the map shows it.
    func news(from p: Vec2) -> String? {
        guard let w = memory.waiting.filter({ !$0.isKnown && !$0.isHeard && distance($0.spot.at, p) > 14 }).min(by: { distance($0.spot.at, p) < distance($1.spot.at, p) }) else { return nil }
        memory.change(w.n) { $0.isKnown = true }
        keep()
        let d = distance(p, w.spot.at), h = heading(from: p, to: w.spot.at), i = Int((h / (.pi / 4)).rounded()), steps = max(20, Int((d / 0.75 / 10).rounded()) * 10)
        let s = LifeStory.number(w.n).story, place = "Fica a uns \(steps) passos daqui, \(Self.winds[((i % 8) + 8) % 8])."
        switch w.n % 3 {
        case 0: return "Se é você quem cura, procure \(s.seen). \(place)"
        case 1: return "Você já viu \(s.seen)? \(place) Ninguém mais sabe o que fazer."
        default: return "Eu pensava agora em \(s.seen). \(place)"
        }
    }
    /// What a neighbour in the street answers to a greeting, when he has heard something.
    public override func hearsay(_ r: Resident) -> String? {
        asked[r.id, default: 0] += 1
        guard game.episodes?.play == nil, asked[r.id] == 1 || asked[r.id]! % 3 == 0 else { return nil }
        // Every second one knows somebody.
        if (r.id + memory.count) % 2 == 0, let t = news(from: r.pos) { return t }
        if evening.isExpected, game.life.period != .sunset {
            return "Todos falam disso. Quando o sol se puser, vão levar os doentes à porta da casa de Simão."
        }
        return nil
    }

    public override var pins: [MapPin] {
        guard game.episodes?.play == nil else { return [] }
        var all = memory.waiting.filter(\.isKnown).map { w -> MapPin in
            let (s, name) = LifeStory.number(w.n)
            return MapPin(at: w.spot.house == nil ? w.spot.at : w.spot.lane, label: w.isHeard ? name : s.seen.prefix(1).uppercased() + s.seen.dropFirst())
        }
        if evening.isExpected, game.life.period == .sunset, let door = evening.door { all.append(MapPin(at: door, label: "À porta da casa de Simão")) }
        return all
    }

    // MARK: The button

    private var everybody: [Encounter] { open + evening.sick }
    public override func offers() -> [SceneOffer] {
        guard game.episodes?.play == nil, game.motion.standing, !game.isAboveStreet, !game.rest.isActive, game.ride?.isActive != true, game.animals?.trip.isActive != true else { return [] }
        return everybody.flatMap { $0.offers() } + life.offers()
    }
    public override func took(_ offer: String) {
        let bits = offer.split(separator: "/").map(String.init)
        guard bits.count == 2, let n = Int(bits[0]) else { return }
        if let e = everybody.first(where: { $0.n == n && ($0.phase == .waiting || $0.phase == .caring) }) { e.took(bits[1]) } else { life.took(n, bits[1]) }
    }
    public override var grip: SceneOffer? { everybody.lazy.compactMap(\.grip).first }
    public override var beheld: [StagedPerson] { everybody.lazy.map(\.beheld).first { !$0.isEmpty } ?? [] }

    // MARK: Tests and pictures

    /// So many have been healed already that the whole town talks about it.
    func spreadRumour() {
        remind()
        for n in 0..<SunsetCrowd.rumour { memory.heal(200 + n, at: Vec2(300 + Double(n) * 10, 300)) }
    }
    /// Somebody with this trouble waits near him at once, whether he sees it or not.
    @discardableResult
    func bring(_ kind: Ailment, within far: Double = 30) -> Encounter? {
        guard game.stage != nil else { return nil }
        remind()
        let hero = game.hero.pos, numbers = Array(0..<90).filter { LifeStory.number($0).story.kind == kind }, used = Set(memory.healed.map(\.n) + memory.waiting.map(\.n))
        guard let n = numbers.first(where: { !used.contains($0) }) else { return nil }
        var spot: MercySpot?
        if kind == .fever {
            spot = game.world.physics.homes.filter { distance($0.doorstep, hero) < max(60, far) }.sorted { distance($0.doorstep, hero) < distance($1.doorstep, hero) }.lazy
                .filter { self.places.gatepost($0) != nil }.compactMap { self.places.court($0) }.first
        } else {
            let own = LifeStory.number(n).story
            for s in places.sites(around: hero, from: 4, to: far, ahead: Vec2(sin(game.hero.heading), -cos(game.hero.heading))) {
                guard var at = places.spot(s, apart: kind.apart, room: kind == .tormented ? 2.4 : 0), !open.contains(where: { distance($0.spot.at, at.at) < 9 }) else { continue }
                if own.kin != nil {
                    guard let p = places.beside(at.at, toward: at.lane, kind == .tormented ? 3.6...5.4 : 0.85...1.3) else { continue }
                    at.beside = p
                }
                spot = at
                break
            }
        }
        guard let spot, let e = Encounter(self, n, spot, isHeard: false) else { return nil }
        memory.pending.removeAll { $0 == n }
        memory.place(n, spot)
        open.append(e)
        return e
    }
}

extension GameSimulation {
    /// The healings of the streets. nil while the app has no bodies for people.
    var mercy: RoadOfMercy? { episodes?.streets.lazy.compactMap { $0 as? RoadOfMercy }.first }
    /// Only for pictures: somebody with this trouble is near him now. `ailment` as in `Ailment`. Gives the places of the two.
    /// With "porta" so many have been healed before that the town comes to the door of Simon at sunset, and there is no place to give.
    @discardableResult
    public func rehearseHealing(_ ailment: String, within far: Double = 30) -> (at: Vec2, lane: Vec2)? {
        if ailment == "porta" { mercy?.spreadRumour(); return nil }
        guard let kind = Ailment(rawValue: ailment) else { return nil }
        // Who needs much room may be farther away.
        guard let e = [far, 2 * far, 4 * far].lazy.compactMap({ self.mercy?.bring(kind, within: $0) }).first else { return nil }
        return (e.spot.at, e.spot.lane)
    }
}
