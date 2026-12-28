// The three gestures for which the street comes to him: he teaches, shares a loaf out of his bag, and calls somebody to walk with him.
// Who comes, and how, is in StreetCircle.swift. What he teaches is Mark 4, word for word from the texts of the missions.
import Foundation

public enum GestureStep: Equatable, Sendable { case next, finish, farewell }

extension FreeGestures {
    /// Somebody of the circle wants to say this, so many seconds from now.
    struct Word { let id: Int, text: String; var after: Double, reach = 8.0 }

    struct Lesson {
        var isOpen = false, keys: [String] = [], said = 0, isTold = false, pause = 0.0
        /// Where he looks, the places that are still free, and who was asked already.
        var facing: Double?, places: [Vec2] = [], asked: Set<Int> = [], asks = 0.0
        /// The places that somebody did not find.
        var again: [Vec2] = []
        /// Those who have lifted their heads from their work.
        var heads: Set<Int> = [], sinceHeads = 0.0
    }
    struct Loaf {
        /// Who gets a piece, the weary first, and who stands before him with an open hand now.
        var isOpen = false, takers: [Int] = [], served: Set<Int> = [], now: Int?
        /// How far it is out of his mantle, broken and held out to somebody, and how far his hands have come together again.
        var facing: Double?, fetch = 0.0, progress = 0.0, give = 0.0, near = 0.0, sinceBroken = 0.0
        /// What there is of each half, and how much of a half the next one gets.
        var left = 1.0, right = 1.0
        var part: Double { takers.count > 3 || takers.count == 3 && !served.isEmpty ? 0.5 : 1 }
    }

    /// Written for the game, as everything that the people of the street say.
    private enum Said {
        /// With the verse that he must have heard to say it.
        static let lesson: [(needs: String?, text: String)] = [
            ("Mark.4.8", "O meu campo tem caminho, pedra e terra boa. Acho que eu também."), ("Mark.4.4", "Quanta semente minha já ficou para os pássaros!"),
            ("Mark.4.7", "Conheço bem esses espinhos. Tenho alguns para arrancar."), ("Mark.4.20", "Quero que a minha terra seja boa."),
            (nil, "Vou contar em casa o que ouvi aqui."), (nil, "Ninguém me falou assim antes, no meio da rua."), (nil, "Parei só um instante e acabei ficando."),
        ]
        static let asks = ["Posso ir com você um pouco?", "Vou na mesma direção. Posso acompanhar você?"]
        static let stays = ["Eu iria, mas as minhas pernas já não acompanham você.", "Vá na paz. Eu ando devagar demais para ir junto."]
        static let comes = ["Vou com você.", "Vou, sim. Hoje não me esperam cedo.", "Eu acompanho você até ali."]
        static let parts = ["Daqui eu volto. A paz esteja com você.", "Foi bom andar com você. O meu caminho é por ali.", "Preciso voltar. Até outro dia!"]
        static let stay = ["Vá na paz. A pé eu não acompanho você.", "Daqui você segue sem mim. A paz esteja com você."]
        static let night = "Está escurecendo. Vou para casa. A paz esteja com você."
        static let weary = ["Eu ainda não tinha comido hoje. A paz esteja com você.", "Você me serviu primeiro. Não vou esquecer."]
        static let bread = ["Que pão bom! A paz esteja com a sua casa.", "Um pedaço para mim e um pouco para quem ficou em casa.", "Pão repartido tem outro gosto."]
        static let hears = ["Fale mais. Estou ouvindo.", "Quero ouvir até o fim."], eats = ["A paz esteja com a sua casa.", "É bom comer junto."]
        static let goes = ["Vá na frente. Eu acompanho.", "Andando junto, o caminho fica curto."]
        /// On the same day, and on another one.
        static let lessonToday = ["Ainda penso no que você ensinou hoje.", "Quando você ensinar outra vez, eu paro para ouvir."]
        static let lessonLater = ["Contei em casa o que ouvi de você na rua.", "Eu me lembro do que você ensinou.", "Quando você ensinar outra vez, eu paro para ouvir."]
        static let breadToday = ["Aquele pedaço de pão me fez bem.", "Hoje você repartiu o seu pão comigo. A paz esteja com você."]
        static let breadLater = ["Você repartiu o seu pão comigo. Eu me lembro.", "Desde aquele pão, também reparto o meu."]
        static let roadToday = ["Foi bom andar com você.", "Já descansei. O caminho com você foi bom."]
        static let roadLater = ["Foi bom andar com você naquele dia.", "Se precisar de companhia no caminho, me chame."]
    }
    static func recalls(_ d: GestureMemory.Deed, isToday: Bool) -> [String] {
        switch d {
        case .lesson: return isToday ? Said.lessonToday : Said.lessonLater
        case .bread: return isToday ? Said.breadToday : Said.breadLater
        case .road: return isToday ? Said.roadToday : Said.roadLater
        }
    }
    /// What somebody says who has come to him and is still there.
    func presence(_ r: Resident) -> String? {
        guard let g = circle?[r.id] else { return nil }
        let list = g.phase == .leaving ? Self.recalls(g.why == .bread ? .bread : g.why == .road ? .road : .lesson, isToday: true) : g.why == .bread ? Said.eats : g.why == .road ? Said.goes : Said.hears
        return list[(r.id + Int(game.time / 20)) % list.count]
    }

    private var circle: StreetCircle? { game.people?.circle }
    private var crowd: StreetCrowd? { game.people?.crowd }
    private var companions: [Companion] { (game.animals?.bodies ?? []) + (game.calling?.bodies ?? []) + (game.stage?.bodies ?? []) }

    // MARK: Whether he can

    func gatheringRefusal(_ g: FreeGesture) -> String? {
        switch g {
        case .breakBread:
            if act == .breakBread, !isLeaving { return nil }
            if game.life.bag.bread == 0 { return "Você não tem pão. Asse um no forno de casa ou compre na banca do padeiro." }
            if isSeated { return "Levante-se para repartir o pão." }
            return hungry().isEmpty ? "Não há ninguém por perto para receber o pão." : nil
        case .call:
            if act == .call, !isLeaving { return nil }
            if (circle?.followers.count ?? 0) >= StreetCircle.companions { return "Já há gente bastante caminhando com você." }
            if inFront() != nil { return nil }
            let friends = game.calling?.friends.contains { $0.duty == .following && !$0.isAway } == true
            return friends ? "Os seus discípulos já caminham com você. Para chamar mais alguém, fique de frente para a pessoa." : "Fique de frente para alguém que esteja livre."
        default: return nil
        }
    }

    private func isFree(_ r: Resident) -> Bool { circle?.isFree(r, hour: game.people?.hour) == true && r.attention < 0.1 }
    private func isWeary(_ r: Resident) -> Bool { Wardrobe.all[r.model].senior || [.old, .bent, .bowed, .lame, .staff].contains(Manner.fitting(r)) }
    /// His legs keep up with the hero.
    private func isSwift(_ r: Resident) -> Bool { Manner.fitting(r).fastest > 1.5 && !Wardrobe.all[r.model].senior }

    /// The one whom he looks at.
    private func inFront() -> Resident? {
        guard let crowd else { return nil }
        let hero = game.hero
        func off(_ r: Resident) -> Double { abs(turnBetween(hero.heading, heading(from: hero.pos, to: r.pos))) }
        return crowd.near.prefix(24).filter { isFree($0) && distance($0.pos, hero.pos) < 6.5 && off($0) < 1 }
            .sorted { distance($0.pos, hero.pos) * (1 + off($0)) < distance($1.pos, hero.pos) * (1 + off($1)) }.first { sees($0, 6.5) }
    }

    /// Those near him who have a hand free for a piece of bread: the old and the weary first.
    private func hungry() -> [Resident] {
        guard let crowd, let circle else { return [] }
        let list = crowd.near.prefix(30).filter { r in
            distance(r.pos, game.hero.pos) < 9 && cargo(for: r) == nil && (isFree(r) || circle[r.id].map { $0.phase == .following || $0.phase == .staying } == true) && sees(r, 9)
        }
        // Whoever would have to go round a house or a stall comes only when the others are few, and not from afar.
        let comes = list.map { circle.isNear($0, game.hero.pos) }, four = (zip(list, comes).filter(\.1) + zip(list, comes).filter { !$0.1 && distance($0.0.pos, game.hero.pos) < 8.2 }).prefix(4).map(\.0)
        return four.filter(isWeary) + four.filter { !isWeary($0) }
    }

    // MARK: The beginning

    func gather(_ g: FreeGesture) {
        guard let circle, let crowd else { return }
        let hero = game.hero, y = game.motion.y
        switch g {
        case .teach:
            let all = companions, most = crowd.activity.listeners
            lesson = Lesson()
            circle.free.removeAll()
            (lesson.isOpen, lesson.pause) = (true, 0.4)
            // He turns to where there is room for them and where the player sees them, and far round only for much more of it.
            var best = -Double.infinity
            for turn in isSeated ? [0] : [0, 0.45, -0.45, 0.9, -0.9, 1.5, -1.5, 2.2, -2.2, .pi] {
                var list = circle.places(hero.pos, y: y, heading: hero.heading + turn, all, most: most), yaw = hero.heading + turn
                if !isSeated, !list.isEmpty {
                    // Towards the middle of them, for a wall may take away one end.
                    yaw += list.reduce(0) { $0 + turnBetween(yaw, heading(from: hero.pos, to: $1)) } / Double(list.count)
                    list.removeAll { abs(turnBetween(yaw, heading(from: hero.pos, to: $0))) > 1.6 }
                }
                let sight = game.outlook(from: hero.pos, facing: yaw, Self.eyes(Array(list.prefix(8)), y: y), asides: Self.beside)
                // The first five make a circle, and the player should see them. More than that only fill it.
                let worth = 1.2 * Double(min(list.count, 5)) + 0.12 * Double(list.count) + sight.worth - 0.3 * abs(turn)
                if worth > best { (lesson.places, lesson.facing, view, best) = (list, yaw, sight.yaw, worth) }
            }
            if lesson.places.count < 3 { game.life.say("A rua aqui é estreita. Num lugar aberto, mais gente se junta.", 3.4) }
            lesson.keys = Self.lessons[(memory.lessons ?? 0) % Self.lessons.count].filter { words(of: $0) != nil }
        case .breakBread:
            loaf = Loaf()
            loaf.isOpen = true
            let list = hungry()
            guard let first = list.first else { return }
            // Towards the weary one, or beside it where there is more room for them.
            var yaw = heading(from: hero.pos, to: first.pos), spots: [Double] = []
            for turn in [0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2] where spots.count < list.count {
                let more = circle.table(hero.pos, y: y, heading: yaw + turn, companions, list.count)
                if more.count > spots.count { (spots, loaf.facing) = (more, yaw + turn) }
            }
            yaw = loaf.facing ?? yaw
            let takers = list.prefix(spots.count)
            // From the side, where the loaf and the faces are seen.
            view = game.outlook(from: hero.pos, facing: yaw, spots.map { Point3(circle.seat(at: hero.pos, yaw + $0, first), y: y + 1.45) }, asides: Self.across).yaw
            loaf.takers = takers.map(\.id)
            // They stand before him in the order in which they come, so that nobody crosses the way of another.
            func side(_ r: Resident) -> Double { turnBetween(yaw, heading(from: hero.pos, to: r.pos)) }
            for (r, a) in zip(takers.sorted { side($0) < side($1) }, spots) {
                circle.ask(r, .bread, to: circle.seat(at: hero.pos, yaw + a, r), wait: 0.5 + 0.45 * Double(loaf.takers.firstIndex(of: r.id) ?? 0))
            }
        case .call:
            called = inFront()?.id
            if let id = called, let yaw = gatheringHeading(.call) { view = game.outlook(from: hero.pos, facing: yaw, Self.eyes([crowd.people[id].pos], y: y), asides: Self.beside).yaw }
        default: break
        }
    }

    /// Radians that the camera stands beside the line over his shoulder while he speaks to them, and while the bread is seen in his hands.
    static let beside = [0.34, 0.48, 0.62, 0.76, 0.9], across = [0.9, 1.2, 1.5, 1.8, 2.1]

    func gatheringHeading(_ g: FreeGesture) -> Double? {
        switch g {
        case .teach: return lesson.facing
        case .breakBread: return loaf.facing
        case .call: return called.flatMap { id in crowd.map { heading(from: game.hero.pos, to: $0.people[id].pos) } }
        default: return nil
        }
    }

    /// The hero is somewhere else now: they go home on foot, or are there at once if nobody can see it.
    func scatter() {
        (lesson, loaf, called, gaze, away, ridden) = (Lesson(), Loaf(), nil, nil, 0, 0)
        words.removeAll()
        // The street may not be there yet.
        if game.people?.crowd.guests.isEmpty == false, let circle { for g in circle.guests { circle.release(g, forGood: true) } }
    }

    // MARK: Every frame

    func goOn(_ g: FreeGesture, _ dt: Double) {
        switch g {
        case .teach: teach(dt)
        case .breakBread: share(dt)
        case .call: beckon()
        default: break
        }
    }

    /// Those who are with him, and what they say.
    func accompany(_ dt: Double) {
        if lesson.isOpen, act != .teach || isLeaving { endLesson() }
        if loaf.isOpen, act != .breakBread || isLeaving { endBread() }
        guard let circle else { return }
        let hero = game.hero, isAround = isAmongThem, rides = game.ride?.isActive == true || game.animals?.trip.isActive == true
        if !circle.guests.isEmpty {
            // Whoever came to hear him or for his bread stays as long as he goes on, also at the foot of a pier.
            let isBusy = lesson.isOpen || loaf.isOpen
            away = isAround || isBusy ? 0 : away + dt
            ridden = rides ? ridden + dt : 0
            let isNeeded = sceneHasHim, hour = game.people?.hour
            for (i, g) in circle.guests.enumerated() where g.phase != .leaving {
                let isLate = hour.map { !StreetHours.isOut(g.r, $0) } ?? false, gap = distance(g.r.pos, hero.pos)
                // In the saddle and in the boat nobody goes along on foot: they say so while he is still near.
                let isLeft = ridden > 0.6 + 0.8 * Double(i)
                if isNeeded || isLate || isLeft || away > 40 || g.phase == .following && (g.walked > StreetCircle.longest || gap > 17 || distance(g.post, hero.pos) > StreetCircle.farthest) {
                    if g.phase == .following, gap < 14, !isNeeded, words.count < 3 { words.append(Word(id: g.r.id, text: isLate ? Said.night : isLeft ? Said.stay[g.r.id % Said.stay.count] : Said.parts[g.r.id % Said.parts.count], after: 0, reach: 20)) }
                    circle.release(g, after: 0.8, forGood: true)
                }
            }
        }
        circle.update(dt, .init(pos: hero.pos, y: game.motion.y, heading: hero.heading, pace: game.pace, isAround: isAround), circle.guests.isEmpty ? [] : companions) { [game] in game.isUnseen($0) }
        speak(dt)
        look(dt)
    }

    /// On foot in the street, where people can walk with him.
    private var isAmongThem: Bool {
        let motion = game.motion, p = game.hero.pos
        return !motion.wet && !motion.swimming && !motion.onLake && !motion.climbing && game.ride?.isActive != true && game.animals?.trip.isActive != true && !game.isAboveStreet
            && game.bed?.isActive != true && game.world.deck(p.x, p.z) == nil && game.world.physics.home(at: p) == nil
    }

    /// One after the other, and never into the words of the Gospel.
    private func speak(_ dt: Double) {
        guard !words.isEmpty else { return }
        for i in words.indices { words[i].after -= dt }
        guard let crowd, shown == nil, game.talk.current == nil, game.episodes?.line == nil, game.episodes?.said == nil, let i = words.firstIndex(where: { $0.after <= 0 }) else { return }
        let w = words.remove(at: i), r = crowd.people[w.id]
        guard distance(r.pos, game.hero.pos) < w.reach, w.after > -14 else { return }
        game.talk.tell(SpokenLine(speaker: StreetCrowd.label(r), text: w.text), r, readingTime(w.text))
    }

    // MARK: Ensinar

    /// The sower, and what he says about it, one after the other. The keys are those of ios/Dados/missoes/textos/mc-semeador.json.
    static let lessons = [(3...9).map { "Mark.4.\($0)" }, (14...20).map { "Mark.4.\($0)" }]
    /// Literal. Where the verse says first that he speaks, only what he says.
    func words(of key: String) -> Fala? {
        guard let text = game.episodes?.book.first(where: { $0.passage.versiculos[key] != nil })?.passage, let whole = text.versiculos[key] else { return nil }
        let own = whole.range(of: "disse-lhes: ").map { String(whole[$0.upperBound...]) }
        return try? text.line(key, part: own)
    }

    private func sayNext() {
        guard lesson.said < lesson.keys.count, let line = words(of: lesson.keys[lesson.said]) else { isLeaving = true; return }
        lesson.said += 1
        lesson.pause = 1.3
        show(line)
        // Told is what was heard for the most part. Broken off before, it is told again the next time.
        if lesson.said * 2 > lesson.keys.count { told() }
    }
    private func told() {
        guard !lesson.isTold else { return }
        lesson.isTold = true
        memory.lessons = (memory.lessons ?? 0) + 1
        keep()
    }

    private func teach(_ dt: Double) {
        guard weight > 0.6, let circle, let crowd else { return }
        reframe(.lesson, asides: Self.beside)
        if shown == nil, !isSpokenOver {
            lesson.pause -= dt
            // Without the text of the mission he teaches with his hands alone.
            if lesson.pause <= (lesson.keys.isEmpty ? -30 : 0) { sayNext() }
        }
        lesson.asks -= dt
        // Where one found no way another may find one, from the other side. Nobody is sent there a third time.
        if !circle.free.isEmpty {
            let new = circle.free.filter { !lesson.again.contains($0) }
            lesson.places += new
            lesson.again += new
            circle.free.removeAll()
        }
        if lesson.asks <= 0, !lesson.places.isEmpty, circle.of(.lesson).count < crowd.activity.listeners {
            lesson.asks = 0.5
            let hero = game.hero.pos, reach = min(StreetCircle.hearing, 9 + age * 0.8)
            if let r = crowd.near.prefix(110).first(where: { r in
                distance(r.pos, hero) < (isSwift(r) ? reach : min(12, reach)) && !lesson.asked.contains(r.id) && abs(r.y - game.motion.y) < 1.3 && isFree(r)
            }) {
                let few = lesson.places.prefix(4).indices, i = few.min { distance(lesson.places[$0], r.pos) < distance(lesson.places[$1], r.pos) }!, place = lesson.places.remove(at: i)
                let g = circle.ask(r, .lesson, to: place, wait: 0.5 + 0.35 * r.phase.truncatingRemainder(dividingBy: 2))
                // Those in front sit down, so that the others see him.
                if distance(place, hero) < 2.75, cargo(for: r) == nil, r.id % 4 != 0 { circle.seat(g) }
                lesson.asked.insert(r.id)
                lesson.asks = 1.7 + 0.5 * r.phase.truncatingRemainder(dividingBy: 1)
            }
        }
        // Whoever cannot leave his work or his stall lifts his head for a moment.
        lesson.sinceHeads += dt
        if lesson.sinceHeads > 13 { lesson.sinceHeads = 0; lesson.heads.removeAll(keepingCapacity: true) }
        looked -= dt
        if looked <= 0 {
            looked = 0.9
            if let r = crowd.near.prefix(40).first(where: { r in (r.purpose == .labour || r.station != nil || r.partner != nil) && r.heed == 0 && !lesson.heads.contains(r.id) && sees(r, 8.6) }) {
                lesson.heads.insert(r.id)
                (r.heed, r.heedsHim, r.reverence) = (2.7, true, 0.12)
            }
            // Where no place is left in the circle, whoever comes by stops for some words and goes on.
            if lesson.places.isEmpty, crowd.near.prefix(40).filter({ $0.heed > 0 && $0.heedsHim }).count < crowd.activity.witnesses,
               let r = crowd.near.prefix(40).first(where: { !lesson.asked.contains($0.id) && $0.heed == 0 && isFree($0) && sees($0, Self.hearing) && isBeforeHim($0) }) {
                lesson.asked.insert(r.id)
                (r.heed, r.heedsHim, r.reverence) = (5 + 4 * r.phase.truncatingRemainder(dividingBy: 1), true, 0.2)
                memory.keep(r.id, day: day, isBlessed: true, .lesson)
                keep()
            }
        }
        for g in circle.guests where g.why == .lesson && g.phase == .staying && g.age < dt * 1.5 { memory.keep(g.r.id, day: day, isBlessed: true, .lesson); keep() }
    }

    private func isBeforeHim(_ r: Resident) -> Bool { abs(turnBetween(game.hero.heading, heading(from: game.hero.pos, to: r.pos))) < 1.75 }

    private func endLesson() {
        lesson.isOpen = false
        (shown, verseLeft) = (nil, 0)
        lesson.places.removeAll()
        guard let circle else { return }
        defer { keep() }
        greetAt = max(greetAt, game.time + 45)
        let heard = Set(lesson.keys.prefix(lesson.said)), mayFollow = !sceneHasHim && hindrance == nil && !isLate
        var room = min(StreetCircle.companions - circle.followers.count, mayFollow ? circle.of(.lesson).filter { $0.phase == .staying }.count / 3 : 0, 2)
        var wait = 0.6, told = 0, lines = Said.lesson.filter { l in l.needs.map { heard.contains($0) } ?? true }
        for (i, g) in circle.of(.lesson).enumerated() {
            guard g.phase == .staying else { circle.release(g, after: 0.3 * Double(i % 4)); continue }
            if room > 0, i > 0, isSwift(g.r), cargo(for: g.r) == nil {
                words.append(Word(id: g.r.id, text: Said.asks[room % Said.asks.count], after: 0.5 + 3.4 * Double(told)))
                circle.join(g)
                memory.keep(g.r.id, day: day, isBlessed: true, .road)
                (room, told) = (room - 1, told + 1)
                continue
            }
            // They go by ones and twos.
            circle.release(g, after: wait)
            wait += i % 3 == 0 ? 1.6 : 0.5
            if told < 4, i % 2 == 0, !lines.isEmpty, !heard.isEmpty {
                words.append(Word(id: g.r.id, text: lines.remove(at: (g.r.id + told) % lines.count).text, after: 0.3 + 3.4 * Double(told)))
                told += 1
            }
        }
    }
    private var isLate: Bool { game.people?.hour.map { StreetHours.share($0) < 0.5 } ?? false }

    // MARK: Repartir o pão

    private func share(_ dt: Double) {
        guard let circle, let crowd, weight == 1 else { return }
        // Out of the fold of his mantle, where he had it, and then he breaks it.
        loaf.fetch = min(1, loaf.fetch + dt / Care.fetching)
        guard loaf.fetch == 1 else { return }
        loaf.progress = min(1, loaf.progress + dt / 3.3)
        guard loaf.progress >= 0.95 else { return }
        reframe(.bread, asides: Self.across)
        loaf.sinceBroken += dt
        if let id = loaf.now, let g = circle[id], g.phase == .staying {
            // First he turns to him, and his hand goes out when they stand face to face.
            let hero = game.hero, off = turnBetween(hero.heading, heading(from: hero.pos, to: g.r.pos))
            if abs(off) > 0.1 { game.hero.heading += clamp(off * 4, -1.7, 1.7) * dt }
            g.does = .serve
            guard loaf.give > 0 || abs(off) < 0.3 else { return }
            loaf.give = min(1, loaf.give + dt / 0.7)
            // He takes hold of it before it is let go.
            if loaf.give > 0.2 { g.takesAt = game.offered }
            guard loaf.give == 1, g.takes == 1 else { return }
            let part = min(loaf.part, loaf.right)
            loaf.right -= part
            // The loaf leaves his bag with the first piece that somebody has in his hand.
            if loaf.served.isEmpty {
                game.life.bag.bread -= 1
                game.life.persist()
                sound(.breakBread)
            }
            loaf.served.insert(id)
            loaf.now = nil
            g.take(part)
            memory.keep(id, day: day, isBlessed: true, .bread)
            keep()
            if loaf.served.count == 1 || loaf.served.count == loaf.takers.count {
                let list = isWeary(crowd.people[id]) && loaf.served.count == 1 ? Said.weary : Said.bread
                words.append(Word(id: id, text: list[id % list.count], after: 0.2))
            }
            return
        }
        loaf.now = nil
        loaf.give = max(0, loaf.give - dt / 0.45)
        guard loaf.give == 0 else { return }
        let left = loaf.takers.filter { id in !loaf.served.contains(id) && circle[id].map { $0.why == .bread && $0.phase != .leaving } == true }
        if left.isEmpty || loaf.sinceBroken > 24 {
            isLeaving = true
            if loaf.served.isEmpty { game.life.say("Ninguém conseguiu chegar até aqui. O pão voltou para a bolsa.", 3.4) }
            return
        }
        if halve(isLast: left.count == 1, dt) { return }
        // The weary one is served first, also when others were quicker.
        loaf.now = (loaf.sinceBroken < 6 ? Array(left.prefix(1)) : left).first { id in circle[id].map { $0.phase == .staying && $0.age > 0.4 } == true }
    }

    /// His right hand is empty: it comes to the left one and takes of the other half. True as long as he does that.
    private func halve(isLast: Bool, _ dt: Double) -> Bool {
        guard loaf.right < loaf.part - 0.01, loaf.left > 0.01 else {
            loaf.near = max(0, loaf.near - dt / 0.4)
            return loaf.near > 0
        }
        loaf.near = min(1, loaf.near + dt / 0.4)
        if loaf.near == 1 {
            let part = isLast ? loaf.left : min(loaf.part, loaf.left)
            (loaf.left, loaf.right) = (loaf.left - part, loaf.right + part)
        }
        return true
    }

    /// What is left goes back into the mantle before his hands come down. True as long as that lasts.
    func stow(_ dt: Double, isNeeded: Bool) -> Bool {
        loaf.give = max(0, loaf.give - dt / 0.3)
        guard loaf.fetch > 0, loaf.left + loaf.right > 0.02 else { return false }
        loaf.fetch = max(0, loaf.fetch - dt / (isNeeded ? 0.2 : Care.stowing))
        return loaf.fetch > 0
    }

    private func endBread() {
        loaf.isOpen = false
        guard let circle else { return }
        greetAt = max(greetAt, game.time + 45)
        for (i, g) in circle.of(.bread).enumerated() { circle.release(g, after: g.bread > 0 ? 1.6 + 0.7 * Double(i) : 0.2) }
    }

    /// The loaf between his hands, and what is left of each half.
    var loafInHands: (hold: CareHold, left: Double, right: Double)? {
        guard act == .breakBread, loaf.fetch > 0 else { return nil }
        return (gatheringHold(.breakBread, game.hero, y: game.motion.y), loaf.left, loaf.right)
    }
    /// The pieces of the others, each in his closed right hand.
    var pieces: [Mat4] {
        guard let people = game.people, !people.crowd.guests.isEmpty else { return [] }
        return people.circle.guests.compactMap { g in g.bread > 0 ? people.fist(of: g.r.id).map { Self.piece(in: $0, g.bread) } : nil }
    }
    /// `size`: 1 is half a loaf. It lies flat on the palm under the fingers, and most of it shows on the side of the thumb.
    static func piece(in fist: Mat4, _ size: Double) -> Mat4 {
        let s = Float(min(0.84, size.squareRoot()))
        // The person is taller or broader than his mesh, and the bread is not.
        func axis(_ v: Float4) -> Float3 { normalized(Float3(v.x, v.y, v.z)) }
        let palm = axis(fist.c0), back = axis(fist.c1), thumb = axis(fist.c2), at = Float3(fist.c3.x, fist.c3.y, fist.c3.z) - back * (0.034 * s) - palm * 0.012 + thumb * (0.05 * s)
        return Mat4(Float4(back * s, 0), Float4(palm * (0.4 + 0.6 * s), 0), Float4(thumb * -s, 0), Float4(at, 1))
    }

    // MARK: Chamar

    private func beckon() {
        guard let circle, let crowd, let id = called else { return }
        let r = crowd.people[id]
        if age < 0.9, isFree(r) || r.attention > 0, distance(r.pos, game.hero.pos) < 9 { r.attention = max(r.attention, 1.15); return }
        guard age > 1.15 else { return }
        called = nil
        r.attention = 0
        guard isFree(r), distance(r.pos, game.hero.pos) < 9 else { return }
        gaze = Point3(r.pos, y: r.y + r.height * 0.92)
        guard isSwift(r) else {
            r.attention = 2.4
            words.append(Word(id: id, text: Said.stays[id % Said.stays.count], after: 0.1))
            return
        }
        circle.join(circle.ask(r, .road, to: r.pos))
        words.append(Word(id: id, text: Said.comes[(id + circle.followers.count) % Said.comes.count], after: 0.1))
        memory.keep(id, day: day, isBlessed: true, .road)
        keep()
    }

    // MARK: The button

    /// What the button offers beside the fan: the next verse, the end of the lesson, and the farewell of those who walk with him.
    func targets() -> (first: [ActionTarget], last: [ActionTarget]) {
        guard game.hasFreeHands, let circle else { return ([], []) }
        if act == .teach {
            guard !isLeaving, weight > 0.5 else { return ([], []) }
            let end = game.here(.gesture(.finish), "Encerrar o ensino")
            return (lesson.said < lesson.keys.count && !isSpokenOver ? [game.here(.gesture(.next), "Próximo versículo"), end] : [end], [])
        }
        guard act == nil, !isSeated, game.pace < 0.3, circle.followers.contains(where: { $0.walked > 3 && distance($0.r.pos, game.hero.pos) < 4.5 }) else { return ([], []) }
        return ([], [game.here(.gesture(.farewell), "Seguir seu caminho")])
    }

    func use(_ step: GestureStep) {
        switch step {
        case .next: if act == .teach, !isSpokenOver { sayNext() }
        case .finish:
            guard act == .teach else { return }
            // He closes it himself, and somebody has heard more than its beginning.
            if lesson.said > 2 { told() }
            isLeaving = true
        case .farewell:
            guard let circle else { return }
            for (i, g) in circle.followers.enumerated() {
                if i < 2 { words.append(Word(id: g.r.id, text: Said.parts[(g.r.id + i) % Said.parts.count], after: 0.2 + 3 * Double(i))) }
                circle.release(g, after: 1.4 + 0.9 * Double(i))
            }
        }
    }

    // MARK: For the picture

    /// The one to whom he turns his eyes now.
    private var sought: Point3? {
        guard let circle, let crowd else { return nil }
        func face(_ r: Resident) -> Point3 { Point3(r.pos, y: r.y + r.height * (0.92 - 0.42 * r.seat)) }
        switch act {
        case .teach:
            let there = circle.guests.filter { $0.why == .lesson && $0.phase == .staying }
            guard !there.isEmpty else { return nil }
            return face(there[Int(age / 3.4) % there.count].r)
        case .breakBread: return (loaf.now ?? loaf.takers.first { !loaf.served.contains($0) }).map { face(crowd.people[$0]) }
        case .call: return called.map { face(crowd.people[$0]) }
        default: return nil
        }
    }
    /// His head goes from one to the other as slowly as a head does.
    private func look(_ dt: Double) {
        guard act == .teach || act == .breakBread || act == .call else { gaze = nil; return }
        guard let to = sought else { return }
        guard let old = gaze else { gaze = to; return }
        gaze = old + (to - old) * (1 - exp(-2.6 * dt))
    }

    func gatheringHold(_ act: FreeGesture, _ hero: Walker, y: Double) -> CareHold {
        let f = Vec2(sin(hero.heading), -cos(hero.heading)), ahead = Point3(x: hero.pos.x + f.x * 6, y: y + 1.45, z: hero.pos.z + f.z * 6)
        var h = CareHold(act == .teach ? .teach : act == .call ? .invite : .breakBread, weight: weight, gaze: gaze ?? ahead)
        if act == .teach { h.progress = age }
        if act == .breakBread { (h.progress, h.give, h.fetch, h.near) = (loaf.progress, loaf.give, loaf.fetch, loaf.near) }
        return h
    }
}
