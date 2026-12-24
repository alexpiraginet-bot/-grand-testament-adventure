// Those who were healed live on in the town: they carry, work, sit at the street and talk. By day they greet him, they tell him how
// they are, one of them has bread for him, and they know who else is suffering. Some of them walk with him for a stretch.
import Foundation

final class HealedLife {
    /// So many of them are in the world at the same time, besides those who go with him.
    private static let most = 3
    private static let hails = ["A paz esteja com você!", "É ele! Venha ver, é ele!", "Que alegria ver você por aqui!", "Bom dia! Hoje eu acordei e agradeci.", "Olhe para mim. De pé, no meio da rua!"]

    private final class Neighbour {
        let n: Int, story: LifeStory, name: String, who: StagedPerson, home: Vec2
        var kin: StagedPerson?, stops: [Vec2] = [], pause: Double, step = 0, hasGreeted = false, turned = 0.0
        /// The one who still has the mat or the staff of his bad years with him.
        var encounter: Encounter?
        init(_ n: Int, _ who: StagedPerson, home: Vec2) {
            (self.n, self.who, self.home) = (n, who, home)
            (story, name) = LifeStory.number(n)
            pause = 1 + Double(n % 5)
        }
    }
    unowned let road: RoadOfMercy
    private var game: GameSimulation { road.game }
    private var all: [Neighbour] = []
    /// Those who walk behind him, for how long still, and where they set out.
    private var companions: (group: Gathering, left: Double, from: Vec2)?
    private var watch = 0.0, period = SunPeriod.morning

    init(_ road: RoadOfMercy) { self.road = road }
    var people: [StagedPerson] { all.flatMap { [$0.who, $0.kin].compactMap { $0 } } }
    func isHere(_ n: Int) -> Bool { all.contains { $0.n == n } }

    /// He stays where he was healed. `follows`: first he goes a stretch of the way with him.
    func adopt(_ e: Encounter, home: Vec2, follows: Bool) {
        let one = Neighbour(e.n, e.who, home: home)
        one.kin = e.kin
        one.encounter = e
        one.hasGreeted = true
        one.pause = 5
        all.append(one)
        if follows { follow(one) }
    }
    private func follow(_ one: Neighbour) {
        guard let stage = road.stage, companions == nil else { return }
        one.kin?.faces = .nobody
        putAway(one)
        let group = stage.gather([one.who])
        group.pace = 1.45
        group.follow(nil)
        companions = (group, 75, game.hero.pos)
        road.say(SpokenWords(text: "Deixe-me ir um pouco com você.", ref: nil, speaker: one.name, voice: nil), by: one.who)
    }
    private func goBack() {
        guard let c = companions else { return }
        companions = nil
        for one in all where c.group.members.contains(where: { $0 === one.who }) {
            c.group.rest()
            one.who.hold(.hail)
            one.who.watches = .hero
            one.pause = 3
            if distance(one.who.pos, game.hero.pos) < 9 { road.say(SpokenWords(text: "Daqui eu volto. Vão querer ouvir de mim o que aconteceu.", ref: nil, speaker: one.name, voice: nil), by: one.who) }
        }
        road.stage?.dismiss(c.group)
    }

    private func leave(_ one: Neighbour) {
        if let c = companions, c.group.members.contains(where: { $0 === one.who }) { road.stage?.dismiss(c.group); companions = nil }
        for p in [one.who, one.kin] { if let p { road.stage?.leave(p, isSudden: true) } }
        one.encounter?.leave()
        all.removeAll { $0 === one }
    }
    func clear() { for one in all { leave(one) } }

    // MARK: Every frame

    func update(_ dt: Double, mayCome: Bool) {
        let hero = game.hero.pos
        if game.life.period != period {
            period = game.life.period
            for one in all { one.hasGreeted = false }
        }
        if var c = companions {
            c.left -= dt
            companions = c
            let far = c.group.members.map { distance($0.pos, hero) }.max() ?? 0
            if c.left <= 0 || far > 26 || distance(c.from, hero) > 150 || game.ride?.isActive == true { goBack() }
        }
        for one in all { live(one, dt) }
        watch -= dt
        if watch > 0 { return }
        watch = 0.7
        let hour = game.home.clock.hour
        for one in all {
            // He is through the door, and whoever came with him is on the way there.
            if one.who.isLeaving { if one.kin.map({ $0.isLeaving || game.isUnseen($0.pos) }) ?? true { leave(one) }; continue }
            let isSeen = [one.who, one.kin].contains { $0.map { !game.isUnseen($0.pos) } ?? false }
            if !isSeen, distance(one.who.pos, hero) > 100 { leave(one); continue }
            // In the evening they go home, as the residents and the people of the missions do. Whoever is talking to him finishes first.
            guard !StreetHours.isOut(one.n, hour), one.turned == 0, !one.who.goesHome else { continue }
            if companions?.group.members.contains(where: { $0 === one.who }) == true { goBack(); continue }
            putAway(one)
            (one.who.cargo, one.pause) = (nil, 2)
            for p in [one.who, one.kin] { if let p, !p.isLeaving { game.sendHome(p) } }
        }
        if mayCome { bring(hero, hour) }
    }

    /// The nearest of them who are not here yet, where he cannot see them come.
    private func bring(_ hero: Vec2, _ hour: Double) {
        guard let stage = road.stage, all.count < Self.most else { return }
        let near = road.memory.healed.filter { h in StreetHours.isOut(h.n, hour) && distance(h.at, hero) < 84 && distance(h.at, hero) > 16 && !isHere(h.n) && !road.isOpen(h.n) }
        guard let h = near.min(by: { distance($0.at, hero) < distance($1.at, hero) }), !road.isBegun || game.isUnseen(h.at), stage.ground.isFree(h.at),
              !stage.people.contains(where: { distance($0.pos, h.at) < 2.5 }) else { return }
        let (story, _) = LifeStory.number(h.n)
        guard let who = stage.enter(Encounter.prefix + String(h.n), Encounter.look(h.n, story), at: h.at, heading: road.places.lane(near: h.at).map { heading(from: h.at, to: $0) } ?? 0) else { return }
        all.append(Neighbour(h.n, who, home: h.at))
    }

    /// The things of an ordinary day.
    private func live(_ one: Neighbour, _ dt: Double) {
        let who = one.who, d = distance(who.pos, game.hero.pos)
        if companions?.group.members.contains(where: { $0 === who }) == true { return }
        one.turned = max(0, one.turned - dt)
        if one.turned > 0 || who.goesHome || who.isLeaving { return }
        if !one.hasGreeted, d < 4.6, d > 0.8, who.isUp, road.isQuiet, game.hasFreeHands, game.episodes?.play == nil {
            one.hasGreeted = true
            one.turned = 4.2
            (who.cargo, who.isBusy) = (nil, false)
            who.stop()
            (who.faces, who.watches) = (.hero, .hero)
            who.hold(.hail)
            who.after(2.4) { [weak who] in if who?.bearings == .hail { who?.hold(.rest) } }
            road.say(SpokenWords(text: Self.hails[(one.n + road.memory.count) % Self.hails.count], ref: nil, speaker: one.name, voice: nil), by: who)
            return
        }
        if who.isGoing { return }
        one.pause -= dt
        if one.pause > 0 { return }
        one.step += 1
        if one.encounter != nil, one.step == 1 { putAway(one) }
        (who.faces, who.watches) = (.nobody, d < 9 ? .hero : .nobody)
        // From where he was healed to where he lives, and his people with him.
        if distance(who.pos, one.home) > 6 {
            who.hold(.rest)
            who.isBusy = false
            who.go(to: one.home, pace: 1.25)
            one.kin?.faces = .nobody
            one.kin?.hold(.rest)
            one.kin?.go(to: Vec2(one.home.x + 0.8, one.home.z + 0.3), pace: 1.25, within: 0.5)
            one.pause = 2
            return
        }
        if one.stops.isEmpty { one.stops = [one.home] + road.places.paces(around: one.home, lane: road.places.lane(near: one.home) ?? one.home, 2.6) }
        who.hold(.rest)
        switch (one.n + one.step / 4) % 3 {
        case 0:
            // To and fro with a basket.
            who.isBusy = false
            who.cargo = one.stops.count > 1 && one.step % 2 == 1 ? (one.n % 2 == 0 ? .bread : .figs) : nil
            if one.stops.count > 1 { who.go(to: one.stops[one.step % one.stops.count], pace: 1.05) }
            one.pause = 4
        case 1:
            who.cargo = nil
            if distance(who.pos, one.home) > 0.6 { who.go(to: one.home, pace: 1); one.pause = 1; one.step -= 1 } else { who.isBusy = true; one.pause = 12 }
        default:
            // With his people, or alone at the edge of the street, watching who goes by.
            (who.cargo, who.isBusy) = (nil, false)
            if let k = one.kin, distance(k.pos, who.pos) < 5 {
                (who.faces, who.watches, k.faces, k.watches) = (.person(k), .person(k), .person(who), .person(who))
                (one.step % 2 == 0 ? who : k).speak(3)
            } else { who.speak(0.1); who.watches = d < 14 ? .hero : .nobody }
            one.pause = 5
        }
    }
    /// The rolled mat goes to the wall, the lamp home.
    private func putAway(_ one: Neighbour) {
        one.encounter?.gather()
        one.encounter = nil
    }

    // MARK: The button

    func offers() -> [SceneOffer] {
        guard road.isQuiet else { return [] }
        return all.flatMap { one -> [SceneOffer] in
            guard one.encounter == nil || one.pause < 3, one.who.isUp || one.who.isGoing, !one.who.isLeaving else { return [] }
            var list = [SceneOffer("\(one.n)/conversar", "Conversar · \(one.name)", one.who, reach: 2.3, symbol: "bubble.left.fill")]
            if hasBread(one) { list.insert(SceneOffer("\(one.n)/pao", "Receber o pão · \(one.name)", one.who, reach: 2.3, symbol: "basket.fill"), at: 0) }
            return list
        }
    }
    private func record(_ n: Int) -> MercyMemory.Healed? { road.memory.healed.first { $0.n == n } }
    /// Every second one bakes for him, once, and not on the day itself.
    private func hasBread(_ one: Neighbour) -> Bool {
        guard let r = record(one.n), !r.gave, one.n % 2 == 0, r.talks > 0 else { return false }
        return game.life.bag.bread < Satchel.limit
    }

    func took(_ n: Int, _ what: String) {
        guard let one = all.first(where: { $0.n == n }), let i = road.memory.healed.firstIndex(where: { $0.n == n }) else { return }
        let who = one.who
        who.stop()
        one.turned = 6
        one.hasGreeted = true
        (who.cargo, who.isBusy, who.faces, who.watches) = (nil, false, .hero, .hero)
        func tell(_ t: String) { road.say(SpokenWords(text: t, ref: nil, speaker: one.name, voice: nil), by: who) }
        if what == "pao" {
            guard hasBread(one) else { return }
            who.hold(.offer)
            who.after(2.6) { [weak who] in who?.hold(.thanks) }
            game.life.bag.bread += 1
            road.memory.healed[i].gave = true
            game.life.persist()
            game.life.say("Você recebeu um pão.", 2.6)
            tell("Leve este pão. Foi feito com as minhas mãos, para o seu caminho.")
        } else {
            let talks = road.memory.healed[i].talks
            road.memory.healed[i].talks += 1
            who.hold(.rest)
            // Now and then he knows of somebody who still suffers.
            if talks % 2 == 1, let news = road.news(from: who.pos) { tell(news) } else { tell(one.story.later[talks / 2 % one.story.later.count]) }
        }
        road.keep()
    }
}
