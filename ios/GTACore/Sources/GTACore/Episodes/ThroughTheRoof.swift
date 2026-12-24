// Marcos 2:1-12, the scene code of mc-telhado: the four who come too late for the door, the ladder, the roof that opens over the
// heads of those who listen, the bed on four ropes, and the man who carries it home. The rest is in ios/Dados/missoes/mc-telhado.json.
import Foundation

final class ThroughTheRoof: EpisodeScene {
    /// The house, and the hole over its rear room, in metres of the house: along the street, into the depth, and its two sides.
    private static let hole = (u: 1.2, v: -1.75, w: 2.6, d: 1.0)
    /// Who sits under it, where each of them goes, and what he says on his way.
    private static let under: [(id: String, to: String, words: String)] = [
        ("sob-1", "sai-1", "Entrou terra no meu olho. Que barulho é esse?"), ("sob-2", "sai-2", "Tem gente lá em cima! Estou vendo uma mão!"),
        ("sob-3", "sai-3", "Eu saio, mas daqui eu ainda ouço."), ("sob-4", "sai-4", "É o telhado da minha vizinha. Ela vai gritar.")]
    /// Where a rope runs too fast: how high the bed is over the floor, and which corner sinks. 0 and 1 are at his feet, right and left.
    private static let slips: [(height: Double, corner: Int)] = [(2.55, 2), (1.75, 1), (1.05, 3)]
    /// Metres that a corner may be lower before they pull it up again.
    private static let limit = 0.4

    private enum Lesson { case waiting, speaking, gate, again, speakingOn, ladder, above, done }
    private var lesson = Lesson.waiting
    private var sent: Set<String> = [], leaving: Set<String> = []
    private var falling = 0.0, crumbs: [Crumb] = [], random = SeededRandom(2113)
    /// The bed on its ropes: over the floor, how far it has come over the hole, the corner that sinks and how much.
    private var height = 0.0, over = 0.0, slip = 0, loose: Int?, slack = 0.0, isPulling = 0.0, isDown = false
    private var rising = 0, clock = 0.0

    // MARK: Places

    private var home: Dwelling? { house("patio") }
    private var bed: Litter? { play.litters["leito"] }
    private var man: StagedPerson? { play["paralitico"] }
    private var men: [StagedPerson] { bed?.bearers ?? (1...4).compactMap { play["leito#\($0)"] } }
    private func at(_ u: Double, _ v: Double) -> Vec2 {
        guard let b = home?.plan else { return play.place("leito") ?? game.hero.pos }
        return Vec2(b.x + u * cos(b.rot) + v * sin(b.rot), b.z - u * sin(b.rot) + v * cos(b.rot))
    }
    private var floor: Double { let p = play.place("leito") ?? game.hero.pos; return game.world.floor(p.x, p.z) }
    /// The top of the mud under the feet of the four.
    private var roof: Double { (home?.roofs.first?.top ?? 3.2) + (home?.plan.y ?? 0.45) }
    /// The feet of the man in the bed point to where he stands who speaks.
    private var feet: Double { heading(from: at(1, 0), to: at(0, 0)) }
    private func open(_ share: Double) {
        guard let home else { return }
        let o = Self.hole
        stage.hatch = RoofHatch(home: home.id, x: o.u, z: o.v, w: o.w * share, d: o.d * min(1, share * 1.3))
    }
    private func eye(_ u: Double, _ v: Double, _ y: Double) -> Point3 { Point3(at(u, v), y: floor + y) }

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        door("patio", open: true, isSudden: isSudden)
        clock = 0
        switch step.id {
        case "ensinar":
            lesson = .waiting
            stage.hatch = nil
        case "espaco":
            climb()
            open(0.36)
            if isSudden { for u in Self.under where sent.contains(u.id) { settle(u) } }
            falling = 0.4
        case "cordas":
            climb()
            open(1)
            if isSudden { for u in Self.under { settle(u) } }
            (height, over, slip, loose, slack, isPulling, isDown) = (roof - floor + 0.16, 0, 0, nil, 0, 0, false)
            hang()
            ropes()
        case "perdao", "rostos", "pergunta", "levanta":
            open(1)
            if isSudden {
                climb()
                for u in Self.under { settle(u) }
                litter()
                land()
            }
            if step.id == "perdao", !isSudden { lookUp() }
            rising = 0
        case "saida":
            open(1)
            stage.put("cordas", nil)
            if isSudden, let man {
                litter()
                for u in Self.under { settle(u) }
                man.place(at: at(0.2, -1.2), heading: heading(from: at(0, 0), to: at(0, 1)))
                man.take(.standing, .rest)
                man.settle()
            }
            descend(isSudden)
            if let bed { bed.hang(at: at(Self.hole.u, Self.hole.v), y: floor + 0.05, heading: feet); play.litters["leito"] = nil; stage.remove(bed) }
            shoulder()
            if isSudden, let to = play.place("fim-dele") { man?.go(to: to, pace: step.passo ?? 1.05) }
            play.group("corte")?.part(from: at(0, -0.3), to: at(0, 3.4), width: 1.35)
            play.group("rua")?.part(from: at(0, 3.4), to: at(0.6, 8.6), width: 1.6)
            play.group("vindos")?.part(from: at(0, 3.4), to: at(0.6, 8.6), width: 1.6)
        default: stage.hatch = nil
        }
    }

    override func closed() {
        for name in ["cordas", "barro", "leito-nas-costas"] { stage.put(name, nil) }
        if play.phase == .done { Self.remains(game) } else { stage.hatch = nil }
    }
    /// New reeds and fresh mud, a hand higher than the rest of the roof.
    override class func remains(_ game: GameSimulation) {
        guard let home = game.world.physics.home(at: Vec2(-16.73, 319.91)) else { return }
        game.stage?.hatch = RoofHatch(home: home.id, x: hole.u, z: hole.v, w: hole.w, d: hole.d, isMended: true)
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard dt > 0 else { return }
        clock += dt
        fall(dt)
        switch step.id {
        case "ensinar": teach(step)
        case "espaco": crumble(dt); walkAway()
        case "cordas": lower(dt)
        case "levanta": rise(dt)
        default: break
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "ensinar": return lesson == .done && play.isQuiet
        case "espaco": return sent.count == Self.under.count && leaving.isEmpty
        case "cordas": return isDown
        case "levanta": return rising >= 4
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) {
        if step.id == "saida" { meet() }
        if step.id == "espaco" {
            open(1)
            shed(46, wide: 1)
            game.did(.init(id: "roof:clod", at: at(Self.hole.u, Self.hole.v)))
        }
    }

    /// To the nearest who still sits there, or to the corner that sinks.
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "espaco": return Self.under.filter { !sent.contains($0.id) }.compactMap { play[$0.id]?.pos }.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        case "cordas": return loose.flatMap { i in bed.map { let k = $0.knot(i); return Vec2(k.x, k.z) } }
        default: return nil
        }
    }

    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "ensinar":
            switch lesson {
            case .waiting, .again: return nil
            case .gate, .ladder: return "Lá fora, quatro homens procuram um jeito de entrar."
            case .above, .done: return "Alguém anda no telhado."
            default: return "Todos escutam."
            }
        case "cordas":
            if isPulling > 0 { return "Eles puxam o leito de volta para cima." }
            return loose == nil ? nil : "Uma corda corre depressa demais. Vá até aquele canto e erga a mão."
        case "levanta": return rising > 0 ? "Ele enrola o leito." : nil
        default: return nil
        }
    }

    // MARK: He speaks, and they look for a way in

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "ensinar":
            guard play.isQuiet, let spot = play.place("lugar-dele"), distance(spot, game.hero.pos) < step.raio ?? 2.2 else { return [] }
            if lesson == .waiting { return [SceneOffer("falar", "Ensinar", symbol: "text.bubble.fill")] }
            return lesson == .again ? [SceneOffer("falar", "Continuar a ensinar", symbol: "text.bubble.fill")] : []
        case "espaco":
            return Self.under.filter { !sent.contains($0.id) }.compactMap { u in play[u.id].map { SceneOffer(u.id, "Fazer sinal para que saia", $0, reach: 2.1) } }
        case "cordas":
            guard let loose, let bed, isPulling <= 0 else { return [] }
            // Also when he looks the other way: he turns to that corner with his hand.
            let k = bed.knot(loose)
            return distance(Vec2(k.x, k.z), game.hero.pos) < 1.6 ? [SceneOffer("corda", "Erguer a mão: devagar", symbol: "hand.raised.fill")] : []
        default: return []
        }
    }

    override func took(_ offer: String, _ step: EpisodeStep) {
        switch offer {
        case "falar":
            let isFirst = lesson == .waiting
            var plan = Care.Plan(.teach, hold: 4.6)
            plan.gaze = Point3(at(1.4, -1.6), y: floor + 1.0)
            plan.onTouch = { [weak self] in
                guard let self, isFirst else { return }
                play.say([.verse("Mark.2.2", part: "e ele lhes falava a palavra.")])
            }
            if game.care(plan) { lesson = isFirst ? .speaking : .speakingOn }
        case "corda":
            guard let i = loose, let bed else { return }
            let k = bed.knot(i)
            var plan = Care.Plan(.command, hold: 0.9)
            plan.gaze = Point3(x: k.x, y: roof + 0.9, z: k.z)
            plan.onTouch = { [weak self] in
                guard let self, loose == i else { return }
                loose = nil
                slip += 1
                play.say([.told(["O homem da corda firma o pé e segura.", "Assim. Agora os quatro no mesmo passo.", "Falta pouco. Devagar."][min(2, slip - 1)], voice: slip == 1 ? nil : "leito#\(i + 1)")])
            }
            _ = game.care(plan)
        default:
            guard let u = Self.under.first(where: { $0.id == offer }), let who = play[u.id] else { return }
            var plan = Care.Plan(.command, hold: 0.5)
            plan.gaze = who.point(.eyes)
            plan.onTouch = { [weak self] in self?.send(u) }
            _ = game.care(plan)
        }
    }

    private func teach(_ step: EpisodeStep) {
        guard !game.care.isActive else { return }
        switch lesson {
        case .speaking where play.isQuiet:
            lesson = .gate
            clock = 0
            if let to = play.place("esquina") { bed?.go(to: to, pace: 1.05) }
            for p in play.group("rua")?.members.prefix(4) ?? [] { if let man { p.watches = .person(man) } }
            play.show(from: eye(4.4, 11.2, 2.7), to: eye(-0.7, 6.9, 0.8), fov: 44, seconds: 15)
            play.say([.verse("Mark.2.3", part: nil), .told("Abram, por favor! Ele não anda!", voice: "leito#1"), .told("Aqui não passa nem um cesto. Voltem à tarde.", voice: "corte#1"),
                      .told("À tarde, não. E o telhado?", voice: "leito#2")])
        case .gate where play.isQuiet && clock > 9:
            lesson = .again
            play.endShot()
        case .speakingOn where play.isQuiet:
            lesson = .ladder
            clock = 0
            hoist()
            play.show(from: eye(-10.6, 1.7, 1.9), to: eye(-5.0, -1.5, 2.3), fov: 46, seconds: 7.5)
            play.say([.told("Puxem do lado dele! Mais um pouco!", voice: "leito#1"), .told("Se eu cair, que seja para dentro.", voice: "paralitico")])
        case .ladder:
            // The bed goes up lying across the rungs.
            let share = clamp((clock - 0.4) / 6.6), up = 0.55 + 2.35 * share
            bed?.hang(at: at(-6.02 + 1.62 * up / 3.2 - 0.24, -1.7), y: floor + up, heading: heading(from: at(0, 0), to: at(0, -1)))
            for (i, m) in men.prefix(2).enumerated() { pull(m, i * 2, by: up) }
            if clock > 7.6 {
                lesson = .above
                clock = 0
                climb()
                open(0.36)
                play.show(from: eye(5.6, 1.2, 6.3), to: eye(0.4, -1.75, 3.2), fov: 46, seconds: 5)
                game.did(.init(id: "roof:reeds"))
                play.say([.told("O barro está seco. Aqui, entre as duas vigas.", voice: "leito#2")])
            }
        case .above where clock > 5.2:
            lesson = .done
            shed(16, wide: 0.36)
            game.did(.init(id: "roof:clod", at: at(Self.hole.u, Self.hole.v)))
            for u in Self.under { play[u.id]?.watches = .place(Point3(at(Self.hole.u, Self.hole.v), y: roof)) }
            for n in ["esq-1", "esq-2", "esq-3", "escriba-1", "escriba-2", "escriba-3"] { play[n]?.watches = .place(Point3(at(Self.hole.u, Self.hole.v), y: roof)) }
        default: break
        }
    }

    // MARK: On the roof

    /// The four stand at the corners of the hole, and the bed lies beside it.
    private func climb() {
        litter()
        for (i, m) in men.enumerated() { post(m, i) }
        bed?.hang(at: at(Self.hole.u - 3.15, Self.hole.v), y: roof + 0.05, heading: feet)
    }
    /// A mission that is taken up again needs the bed off the shoulders of the four.
    private func litter() { bed?.hang(at: at(Self.hole.u, Self.hole.v), y: roof + 0.05, heading: feet) }
    /// The man of a corner: in line with the knot, a step away from the edge.
    private func post(_ m: StagedPerson, _ i: Int) {
        let side = i % 2 == 0 ? 1.0 : -1.0, end = i < 2 ? -1.0 : 1.0
        // Seen from above with his feet to the front, his right is on the far side.
        let spot = at(Self.hole.u + end * 0.86, Self.hole.v - side * 0.92)
        m.place(at: spot, y: roof, heading: heading(from: spot, to: at(Self.hole.u + end * 0.7, Self.hole.v)))
        m.rests(on: roof, over: floor)
        m.isSolid = false
        m.watches = .place(Point3(at(Self.hole.u, Self.hole.v), y: floor + 1))
        m.faces = .nobody
        m.take(.oneKnee, .rest)
        m.settle()
        dig(m, 0)
    }
    private func dig(_ m: StagedPerson, _ t: Double) {
        let f = Vec2(sin(m.heading), -cos(m.heading)), r = Vec2(cos(m.heading), sin(m.heading))
        for (isLeft, side) in [(true, -0.13), (false, 0.13)] {
            let reach = 0.44 + 0.07 * sin(t * 5 + side * 12)
            m.reach(isLeft, to: Point3(x: m.pos.x + f.x * reach + r.x * side, y: roof + 0.1 + 0.05 * abs(sin(t * 5 + side * 12)), z: m.pos.z + f.z * reach + r.z * side), palm: SIMD3(0, -1, 0))
        }
    }

    /// Two pull from the edge of the roof, two push from below.
    private func hoist() {
        litter()
        for (i, m) in men.enumerated() {
            let v = i % 2 == 0 ? -2.55 : -0.85
            if i < 2 {
                m.place(at: at(-3.9, v), y: roof, heading: heading(from: at(0, 0), to: at(-1, 0)))
                m.rests(on: roof, over: floor)
                m.take(.oneKnee, .rest)
            } else {
                m.place(at: at(-6.75, v), heading: heading(from: at(-1, 0), to: at(0, 0)))
                m.take(.standing, .praise)
            }
            m.isSolid = false
            m.faces = .nobody
            if let man { m.watches = .person(man) }
            m.settle()
        }
        stage.put("cordas") { [weak self] in
            guard let self, let bed else { return [] }
            return men.prefix(2).enumerated().flatMap { i, m in self.rope(m, bed.knot(i == 0 ? 0 : 2)) }
        }
    }
    private func pull(_ m: StagedPerson, _ k: Int, by t: Double) {
        guard let bed else { return }
        let to = bed.knot(k), d = max(0.2, distance(m.pos, Vec2(to.x, to.z))), way = Vec2((to.x - m.pos.x) / d, (to.z - m.pos.z) / d)
        for (isLeft, phase) in [(true, 0.0), (false, Double.pi)] {
            let reach = 0.34 + 0.08 * sin(t * 6 + phase)
            m.reach(isLeft, to: Point3(x: m.pos.x + way.x * reach, y: m.y + 0.62 - 0.08 * sin(t * 6 + phase), z: m.pos.z + way.z * reach))
        }
    }

    /// From his hands over the edge to the bed, and what is left of it behind his knee.
    private func rope(_ m: StagedPerson, _ knot: Point3) -> [CordSegment] {
        let hand = m.point(.rightHand), other = m.point(.leftHand), hemp = colorBytes(0xa98d5c)
        let back = Vec2(-sin(m.heading), cos(m.heading)), end = Point3(x: m.pos.x + back.x * 0.35, y: m.y + 0.015, z: m.pos.z + back.z * 0.35)
        return [CordSegment(hand, knot, 0.011, color: hemp), CordSegment(other, hand, 0.011, color: hemp), CordSegment(other, end, 0.011, color: hemp)]
    }
    private func ropes() {
        for m in men { m.letGo(); m.take(.oneKnee, .rest) }
        stage.put("cordas") { [weak self] in
            guard let self, let bed else { return [] }
            return men.enumerated().flatMap { i, m in self.rope(m, bed.knot(i)) }
        }
    }

    // MARK: Under the hole

    private func send(_ u: (id: String, to: String, words: String)) {
        guard let who = play[u.id], let to = play.place(u.to), !sent.contains(u.id) else { return }
        sent.insert(u.id)
        leaving.insert(u.id)
        who.watches = .nobody
        who.isSolid = false
        who.go(to: to, pace: 1.05)
        who.after(9) { [weak self] in self?.leaving.remove(u.id) }
        play.say([.told(u.words, voice: u.id)])
    }
    /// He is there, and sits or stands where he can see.
    private func settle(_ u: (id: String, to: String, words: String)) {
        guard let who = play[u.id], let to = play.place(u.to) else { return }
        sent.insert(u.id)
        who.place(at: stage.ground.standing(near: to), y: game.world.floor(to.x, to.z), heading: heading(from: to, to: at(Self.hole.u, Self.hole.v)))
        who.take(.standing, .rest)
        who.watches = .place(Point3(at(Self.hole.u, Self.hole.v), y: floor + 1.6))
        who.settle()
    }
    private func walkAway() {
        for id in leaving {
            guard let who = play[id], let u = Self.under.first(where: { $0.id == id }), let to = play.place(u.to) else { leaving.remove(id); continue }
            if distance(who.pos, to) < 0.5 || (!who.isGoing && distance(who.pos, at(Self.hole.u, Self.hole.v)) > 1.6) {
                leaving.remove(id)
                who.isSolid = true
                who.faces = .place(Point3(at(Self.hole.u, Self.hole.v), y: floor + 1.6))
                who.watches = who.faces
            }
        }
        for (i, m) in men.enumerated() { dig(m, clock + Double(i)) }
    }
    private func crumble(_ dt: Double) {
        falling -= dt
        guard falling <= 0 else { return }
        falling = 1.5 + random.next() * 1.4
        shed(5, wide: 0.42)
        game.did(.init(id: random.next() < 0.5 ? "roof:reeds" : "roof:clod", at: at(Self.hole.u, Self.hole.v)))
        let below = Self.under.compactMap { play[$0.id] }.filter { $0.posture.isLow }
        if !below.isEmpty {
            let p = below[Int(random.next() * Double(below.count) * 0.999)]
            p.hold(.coverFace)
            p.after(1.3) { [weak p] in if p?.bearings == .coverFace { p?.hold(.rest) } }
        }
    }
    override func failed(_ step: EpisodeStep) {
        guard step.id == "espaco" else { return }
        shed(22, wide: 0.5)
        game.did(.init(id: "roof:clod", at: at(Self.hole.u, Self.hole.v)))
    }

    /// Dry mud and pieces of reed. What has fallen lies there until the mission is over.
    private struct Crumb { var at: Point3; let end: Double; var speed: Double; let long: Vec2, lift, radius: Double, color: UInt32 }
    private func shed(_ n: Int, wide: Double) {
        let o = Self.hole
        for _ in 0..<n where crumbs.count < 170 {
            let p = at(o.u + (random.next() - 0.5) * o.w * wide, o.v + (random.next() - 0.5) * o.d * wide), isReed = random.next() < 0.4, a = random.next() * .pi * 2
            let long = isReed ? 0.06 + random.next() * 0.12 : 0.008 + random.next() * 0.02, thick = isReed ? 0.004 + random.next() * 0.003 : 0.012 + random.next() * random.next() * 0.04
            crumbs.append(Crumb(at: Point3(p, y: roof - 0.25 + random.next() * 0.5), end: game.world.floor(p.x, p.z) + thick * 0.8, speed: random.next() * 0.6, long: Vec2(cos(a) * long, sin(a) * long),
                                lift: (random.next() - 0.5) * long, radius: thick, color: colorBytes(isReed ? 0xb59a5e : [0x8d7355, 0x7d6549, 0x9a8062][Int(random.next() * 2.99)])))
        }
        stage.put("barro") { [weak self] in
            (self?.crumbs ?? []).map { c in
                CordSegment(Point3(x: c.at.x - c.long.x, y: c.at.y - (c.speed > 0 ? c.lift : 0), z: c.at.z - c.long.z), Point3(x: c.at.x + c.long.x, y: c.at.y + (c.speed > 0 ? c.lift : 0), z: c.at.z + c.long.z), c.radius, color: c.color)
            }
        }
    }
    private func fall(_ dt: Double) {
        for i in crumbs.indices where crumbs[i].at.y > crumbs[i].end {
            crumbs[i].speed += 9.8 * dt
            crumbs[i].at.y = max(crumbs[i].end, crumbs[i].at.y - crumbs[i].speed * dt)
            if crumbs[i].at.y == crumbs[i].end { crumbs[i].speed = 0 }
        }
    }

    // MARK: Down on the ropes

    private func lower(_ dt: Double) {
        guard !isDown else { return }
        if clock < 1 { return }
        over = min(1, over + dt / 3.2)
        if over < 1 { hang(); return }
        if isPulling > 0 {
            isPulling -= dt
            height = min(roof - floor - 0.1, height + 0.3 * dt)
            slack = max(0, slack - 0.4 * dt)
        } else if loose != nil {
            slack += 0.062 * dt
            height -= 0.03 * dt
            if slack > Self.limit {
                (loose, isPulling) = (nil, 2.2)
                play.say([.told("Para, para! Está virando! Puxem de volta!", voice: "leito#3")])
                game.did(.init(id: "roof:rope", at: at(Self.hole.u, Self.hole.v)))
            }
        } else {
            slack = max(0, slack - 0.3 * dt)
            height -= (slack > 0.02 ? 0.06 : 0.21) * dt
            if slip < Self.slips.count, slack == 0, height < Self.slips[slip].height {
                loose = Self.slips[slip].corner
                game.did(.init(id: "roof:rope", at: at(Self.hole.u, Self.hole.v)))
            }
        }
        if height <= 0.05 { land(); isDown = true }
        hang()
    }
    /// Which corner is low, also after the hand has gone up and the rope is pulled in again.
    private var low = 0
    private func hang() {
        guard let bed else { return }
        if let loose { low = loose }
        let share = over * over * (3 - 2 * over), side = low % 2 == 0 ? 1.0 : -1.0, end = low < 2 ? 1.0 : -1.0
        bed.tilt = (side: side * slack * 0.42, end: end * slack * 0.36)
        // It sways a little as long as it hangs.
        let sway = over < 1 || isDown ? 0 : 0.02 * sin(clock * 1.7) * min(1, height)
        bed.hang(at: at(Self.hole.u - 3.15 * (1 - share) + sway, Self.hole.v + sway * 0.5), y: floor + height, heading: feet + sway)
        guard over >= 1, !isDown else { return }
        for (i, m) in men.enumerated() {
            let hands = 0.5 + 0.1 * sin(clock * 3 + Double(i) * 1.3)
            let f = Vec2(sin(m.heading), -cos(m.heading))
            m.reach(false, to: Point3(x: m.pos.x + f.x * 0.42, y: roof + hands - (loose == i ? 0.14 : 0), z: m.pos.z + f.z * 0.42))
            m.reach(true, to: Point3(x: m.pos.x + f.x * 0.26, y: roof + 1.02 - hands, z: m.pos.z + f.z * 0.26))
        }
    }
    /// The bed stands on the floor, and the ropes go up again.
    private func land() {
        (height, slack, loose) = (0.05, 0, nil)
        bed?.tilt = (0, 0)
        bed?.hang(at: at(Self.hole.u, Self.hole.v), y: floor + 0.05, heading: feet)
        stage.put("cordas", nil)
        for m in men { m.letGo(); m.watches = man.map { .person($0) } ?? .nobody }
        man?.watches = .hero
    }
    /// What he sees when he lifts his eyes.
    private func lookUp() {
        let hero = game.hero.pos
        play.show(from: Point3(hero, y: floor + 1.45), to: Point3(at(Self.hole.u - 0.1, Self.hole.v), y: roof + 0.5), fov: 58, seconds: 5)
    }

    // MARK: He rises

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard step.id == "levanta", name == "paralitico" else { return }
        rising = 1
        clock = 0
        for m in men { m.hold(.praise) }
    }
    /// First his hands and his feet, then the bed: he kneels beside it, rolls it up and takes it on his shoulder.
    private func rise(_ dt: Double) {
        guard let man else { return }
        switch rising {
        case 1 where man.isUp && !game.care.isActive && clock > 3:
            rising = 2
            clock = 0
            man.watches = .place(Point3(man.pos, y: floor))
            man.hold(.showHand)
        case 2 where clock > 2.2:
            rising = 3
            clock = 0
            man.take(.crouching, .rest)
            man.isBusy = true
            game.did(.init(id: "mat:stir", at: man.pos))
        case 3 where clock > 2.4:
            rising = 4
            man.isBusy = false
            if let bed { play.litters["leito"] = nil; stage.remove(bed) }
            man.take(.standing, .rest)
            shoulder()
        default: break
        }
    }
    /// The rolled bed with its two poles on his right shoulder.
    private func shoulder() {
        guard let man else { return }
        man.isCarried = false
        man.watches = .nobody
        stage.put("leito-nas-costas") { [weak man] in
            guard let man else { return [] }
            let f = Vec2(sin(man.heading), -cos(man.heading)), r = Vec2(cos(man.heading), sin(man.heading)), y = man.point(.shoulder).y + 0.12
            func p(_ ahead: Double, _ side: Double, _ up: Double) -> Point3 {
                Point3(x: man.pos.x + f.x * ahead + r.x * (0.2 + side), y: y + up + ahead * 0.13, z: man.pos.z + f.z * ahead + r.z * (0.2 + side))
            }
            man.reach(false, to: p(0.3, 0.02, -0.02), fingers: SIMD3(0, 1, 0), elbow: SIMD3(0, -1, 0))
            let wood = colorBytes(0x7d6141), reed = [0xc2a468, 0xb39457, 0xcbb077, 0xa98a50].map { colorBytes($0) }, hemp = colorBytes(0x6f5636)
            var out = [CordSegment(p(-1.12, -0.03, 0.02), p(1.12, -0.03, 0.02), 0.022, color: wood), CordSegment(p(-1.12, 0.035, -0.01), p(1.12, 0.035, -0.01), 0.022, color: wood)]
            for i in 0..<9 {
                let a = Double(i) * .pi * 2 / 9
                out.append(CordSegment(p(-0.82, 0.062 * cos(a), 0.062 * sin(a)), p(0.82, 0.062 * cos(a), 0.062 * sin(a)), 0.026, color: reed[i % 4]))
            }
            for at in [-0.55, 0.55] { out.append(CordSegment(p(at - 0.02, 0, 0), p(at + 0.02, 0, 0), 0.094, color: hemp)) }
            return out
        }
    }
    /// He lays the bed down in the street, and he who tied the ropes holds him.
    private func meet() {
        guard let man, let friend = men.min(by: { distance($0.pos, man.pos) < distance($1.pos, man.pos) }) else { return }
        let p = man.pos, along = man.heading + .pi / 2
        man.letGo()
        game.did(.init(id: "mat:stir", at: p))
        let f = Vec2(sin(along), -cos(along)), side = Vec2(p.x - f.z * 0.7, p.z + f.x * 0.7), y = game.world.floor(side.x, side.z)
        let wood = colorBytes(0x7d6141), reed = colorBytes(0xb39457)
        stage.put("leito-nas-costas") {
            [(1.12, 0.0, 0.03, 0.022, wood), (1.12, 0.07, 0.03, 0.022, wood), (0.82, 0.03, 0.08, 0.085, reed)].map { long, out, up, thick, color in
                let c = Vec2(side.x - f.z * out, side.z + f.x * out)
                return CordSegment(Point3(x: c.x - f.x * long, y: y + up, z: c.z - f.z * long), Point3(x: c.x + f.x * long, y: y + up, z: c.z + f.z * long), thick, color: color)
            }
        }
        stage.embrace(friend, man)
    }
    /// The four come down by the ladder and wait for him in the street.
    private func descend(_ isSudden: Bool) {
        for (i, m) in men.enumerated() {
            let to = at(-0.9 + 0.95 * Double(i % 2), 8.7 + 0.8 * Double(i / 2))
            m.letGo()
            m.isSolid = true
            m.place(at: stage.ground.standing(near: isSudden ? to : at(-6.5 - 0.7 * Double(i % 2), 0.6 + 0.8 * Double(i))), heading: heading(from: at(0, 0), to: at(0, 1)))
            m.y = game.world.floor(m.pos.x, m.pos.z)
            m.take(.standing, .rest)
            m.settle()
            if !isSudden { m.go(to: to, pace: 1.7, within: 0.4) }
            if let man { m.watches = .person(man); m.faces = .person(man) }
        }
    }
}
