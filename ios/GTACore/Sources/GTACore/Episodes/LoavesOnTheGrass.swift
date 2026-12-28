// Marcos 6:30-44, the scene code of mc-paes: the people sit down in rounds on the slope, the baskets fill while he breaks the bread,
// the disciples carry them up, one round is forgotten, and what is left over comes back in twelve baskets. The rest is in
// ios/Dados/missoes/mc-paes.json.
import Foundation

final class LoavesOnTheGrass: EpisodeScene {
    private static let rounds = 6, baskets = 12, hampers = 5
    private enum Way { case home, up(Int), back(Int) }
    private struct Carrier { let who: StagedPerson, home: Vec2; var way = Way.home, wait = 0.0 }

    private var carriers: [Carrier] = []
    /// The rounds that walk to their place in the grass.
    private var sitting: Set<Int> = []
    private var patience: [Int: Double] = [:]
    private var helped = 0.0, broken = 0.0, chew = 0.0, check = 0.0, haste = 0.0, trouble: String?
    /// The baskets on the mat, those in the middle of the rounds and those of the row, as things of the world.
    private var stock: [Int] = [], middle: [Int: Int] = [:], row: [Int] = []
    private var empty: [Int] = [], first: [Int] = [], mat: Mat?

    // MARK: What is remembered

    private func rounds(_ name: String) -> Set<Int> { Set((play.fact(name) ?? "").split(separator: ",").compactMap { Int($0) }) }
    private func note(_ name: String, _ n: Int) { play.set(name, rounds(name).union([n]).sorted().map(String.init).joined(separator: ",")) }
    private var seated: Set<Int> { rounds("sentados") }
    private var served: Set<Int> { rounds("servidos") }
    private var gathered: Int { min(Self.baskets, max(0, Int(play.fact("cestos") ?? "") ?? 0)) }

    private func round(_ n: Int) -> Gathering? { play.group("grupo-\(n)") }
    private func place(_ n: Int) -> Vec2 { play.place("roda-\(n)") ?? Vec2(0, 0) }
    private func floor(_ p: Vec2) -> Double { game.world.floor(p.x, p.z) }
    private var table: Vec2 { play.place("esteira") ?? Vec2(0, 0) }
    /// The four who carry, and the round of each.
    private var disciples: [StagedPerson] { (1...4).compactMap { play["discipulo-\($0)"] } }

    // MARK: Beginning

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (trouble, helped, broken, haste) = (nil, 0, 0, 0)
        if carriers.isEmpty { carriers = disciples.enumerated().map { Carrier(who: $1, home: play.place("fila-\($0 + 1)") ?? $1.pos) } }
        animals(.donkey, "burros", facing: 2.6)
        let now = play.number
        if now >= 5, let man = play["homem"] { round(3)?.add(man) }
        if isSudden, now > 5 { for n in 1...Self.rounds { sit(n, isSudden: true) } } else if isSudden, now == 5 { for n in seated { sit(n, isSudden: true) } }
        if now >= 5, mat == nil { lay() }
        if isSudden, now >= 8 { fill() }
        switch step.id {
        case "grama": send { i in Vec2(self.place(i + 1).x + 4.4, self.place(i + 1).z + 1) }
        case "ceu": for d in game.calling?.present ?? [] { d.errand = nil }
        case "repartir": if isSudden { for n in served { give(n) } }
        case "sobras":
            if isSudden { for n in 1...Self.rounds { give(n) } }
            for _ in 0..<gathered { add() }
            // The baskets of the four lower rounds are theirs, and the two others are left for him.
            for i in carriers.indices { carriers[i].wait = 1.5 + Double(i) }
        default: break
        }
    }

    /// The mat with the five loaves, the two fish and the empty baskets of the disciples.
    private func lay() {
        let c = table, y = floor(c), m = Mat(at: c, y: y, heading: .pi / 2, length: 3.1, width: 1.1)
        stage.lay(m)
        mat = m
        first = [thing(.bread, Vec2(c.x - 0.2, c.z + 0.32)), thing(.fish, Vec2(c.x + 0.35, c.z + 0.32))].compactMap { $0 }
        empty = (0..<Self.hampers).compactMap { thing(.basket, spot($0)) }
    }
    private func spot(_ i: Int) -> Vec2 { Vec2(table.x - 1.2 + 0.6 * Double(i), table.z - 0.24) }
    private func thing(_ kind: ObjectKind, _ at: Vec2) -> Int? { game.objects?.bring(kind, to: at, y: floor(at), but: game.hero.pos) }
    /// Out of the scene, and free to be brought again.
    private func clear(_ i: Int) {
        stock.removeAll { $0 == i }
        first.removeAll { $0 == i }
        for (n, k) in middle where k == i { middle[n] = nil }
        game.objects?.putAway(i)
    }
    /// An empty basket is a full one.
    private func fillNext() {
        guard let i = empty.first else { return }
        empty.removeFirst()
        game.objects?.putAway(i)
        if let full = thing(.bread, spot(Self.hampers - empty.count - 1)) { stock.append(full) }
    }
    private func fill() { while !empty.isEmpty { fillNext() } }

    /// The four who have bodies of their own go to somewhere each.
    private func send(_ to: (Int) -> Vec2) {
        for (i, d) in (game.calling?.present ?? []).enumerated() { d.errand = Errand(.walk(to: stage.ground.standing(near: to(i)), pace: 1.7, facing: nil)) }
    }

    // MARK: On the green grass

    private func sit(_ n: Int, isSudden: Bool) {
        guard let g = round(n) else { return }
        g.pace = 1.35
        // One side is open for who brings the basket.
        g.gather(around: place(n), radius: g.members.count > 13 ? 2.5 : 1.9, open: heading(from: place(n), to: play.place("mesa") ?? place(n)))
        if isSudden { g.settle(); for (i, p) in g.members.enumerated() { p.take(i % 7 == 3 ? .propped : .sitting, .rest); p.settle() } } else { sitting.insert(n); patience[n] = 0 }
        if !seated.contains(n) { note("sentados", n) }
    }
    private func lower(_ dt: Double) {
        for n in sitting {
            guard let g = round(n) else { sitting.remove(n); continue }
            patience[n, default: 0] += dt
            let late = patience[n]! > 24
            for (i, p) in g.members.enumerated() where !p.posture.isLow && (late || patience[n]! > 1 && !p.isGoing) {
                if late { p.stop() }
                p.take(i % 7 == 3 ? .propped : .sitting, .rest)
            }
            if g.members.allSatisfy(\.posture.isLow) { sitting.remove(n) }
        }
    }
    /// Somebody of a round that still stands, near him.
    private var standing: (n: Int, who: StagedPerson)? {
        let left = (1...Self.rounds).filter { !seated.contains($0) }
        return left.flatMap { n in (round(n)?.members ?? []).map { (n, $0) } }.min { distance($0.1.pos, game.hero.pos) < distance($1.1.pos, game.hero.pos) }
    }

    // MARK: Bread for everybody

    /// The basket stands in the middle of the round, and beside him when he stands there.
    private func give(_ n: Int) {
        var at = place(n)
        let h = game.hero.pos, d = distance(at, h)
        if d < 0.95 {
            let way = d > 0.1 ? Vec2((at.x - h.x) / d, (at.z - h.z) / d) : Vec2(sin(game.hero.heading), -cos(game.hero.heading))
            at = Vec2(h.x + way.x, h.z + way.z)
        }
        if middle[n] == nil, let i = thing(.bread, at) { middle[n] = i }
        if !served.contains(n) { note("servidos", n) }
    }
    private func eat(_ dt: Double) {
        chew -= dt
        guard chew <= 0 else { return }
        chew = 0.35
        let all = served.compactMap(round).flatMap(\.members).filter { distance($0.pos, game.hero.pos) < 45 && $0.isSettled }
        for (i, p) in all.enumerated() where (Int(play.clock / 0.35) + i * 5) % 11 == 0 {
            if i % 4 == 1 { p.hold(.offer); p.after(1.9) { [weak p] in p?.hold(.rest) } } else {
                p.reach(false, to: p.point(.mouth), fingers: SIMD3(0, 1, 0))
                p.after(1.0) { [weak p] in p?.letGo() }
            }
        }
    }

    private func carry(_ dt: Double, _ step: EpisodeStep) {
        for i in carriers.indices {
            let who = carriers[i].who
            carriers[i].wait -= dt
            switch carriers[i].way {
            case .up(let n):
                let to = place(n)
                if distance(who.pos, to) < 1.35 {
                    who.stop()
                    if step.id == "repartir" {
                        (who.cargo, carriers[i].way) = (nil, .home)
                        give(n)
                        who.go(to: carriers[i].home, pace: 1.7)
                    } else {
                        // He takes what they have gathered for him.
                        if let k = middle[n] { clear(k) }
                        (who.cargo, carriers[i].way) = (.bread, .back(n))
                        who.go(to: rowEnd, pace: 1.7, within: 0.5)
                    }
                } else if !who.isGoing { who.go(to: to, pace: 1.75, within: 1.1) }
            case .back:
                if !who.isGoing || distance(who.pos, rowEnd) < 0.7 {
                    (who.cargo, carriers[i].way, carriers[i].wait) = (nil, .home, 0.8)
                    who.stop()
                    if gathered < Self.baskets { count() }
                }
            case .home:
                guard step.id == "sobras", carriers[i].wait <= 0 else { continue }
                let under = carriers.reduce(0) { n, c in if case .home = c.way { return n }; return n + 1 }
                // Two are for him, as long as he has not brought them.
                guard gathered + under < Self.baskets - min(2, middle.keys.filter { $0 > 4 }.count + (isCarrying ? 1 : 0)) else {
                    if distance(who.pos, carriers[i].home) > 1, !who.isGoing { who.go(to: carriers[i].home, pace: 1.4) }
                    continue
                }
                carriers[i].way = .up(i + 1)
                who.go(to: place(i + 1), pace: 1.75, within: 1.1)
            }
        }
    }
    private var rowEnd: Vec2 { let p = slot(min(gathered, Self.baskets - 1)); return Vec2(p.x, p.z - 0.75) }
    private func slot(_ i: Int) -> Vec2 { let a = play.place("fileira") ?? table; return Vec2(a.x + 0.62 * Double(i), a.z) }
    private func add() { if row.count < Self.baskets, let i = thing(.bread, slot(row.count)) { row.append(i) } }
    private func count() { play.set("cestos", String(gathered + 1)); add() }

    private var isCarrying: Bool { game.objects?.hands.carried.map { game.objects![$0].kind == .bread } ?? false }
    /// Bread does not like a run.
    private func watchHaste(_ dt: Double) {
        haste = isCarrying && game.pace > 3 ? haste + dt : 0
        guard haste > 0.7, let o = game.objects, o.hands.ready else { return }
        haste = 0
        if let i = o.hands.carried, !stock.contains(i) { stock.append(i) }
        o.hands.use(.place, game.hero, feet: game.motion.y)
        trouble = "O cesto escapou na corrida. Pegue de novo e vá andando."
    }
    /// There is always enough: what rolled away or fell into the lake is replaced.
    private func restock(_ dt: Double) {
        check -= dt
        guard check <= 0, let o = game.objects else { return }
        check = 1.5
        let left = Self.rounds - served.count - carriers.filter { $0.who.cargo != nil }.count
        stock.removeAll { i in o[i].isBroken || distance(Vec2(o[i].position.x, o[i].position.z), table) > 75 }
        if stock.count < left, let i = thing(.bread, spot(stock.count % Self.hampers)) { stock.append(i) }
    }

    // MARK: Every frame

    override func update(_ dt: Double, _ step: EpisodeStep) {
        lower(dt)
        if play.phase == .play { play(dt, step) }
        if play.number >= 8 { eat(dt); carry(dt, step) }
    }
    private func play(_ dt: Double, _ step: EpisodeStep) {
        switch step.id {
        case "grama":
            // The disciples do the same at another round.
            if helped > 0 { helped -= dt; if helped <= 0, let far = (1...Self.rounds).last(where: { !seated.contains($0) }) { sit(far, isSudden: false) } }
        case "ceu":
            // He took the loaves before he lifted up his eyes.
            if game.care.isActive { game.care.hasBread = true }
        case "partir":
            if game.care.phase == .hold { broken -= dt; if broken <= 0 { broken = 1; fillNext() } }
        case "repartir":
            watchHaste(dt)
            restock(dt)
            if served.count >= 4, play.fact("chamado") == nil, play.isQuiet, let one = round(6)?.members.first {
                play.set("chamado", "sim")
                one.take(.standing, .praise)
                one.faces = .hero
                play.say([.told("Aqui em cima! Para nós ainda não chegou nada.", voice: "grupo-6#1")])
            }
        case "sobras":
            watchHaste(dt)
            // One that is lost has to be gathered again, and the disciples do it.
            if let o = game.objects { for (n, i) in middle where o[i].isBroken || distance(Vec2(o[i].position.x, o[i].position.z), table) > 75 { middle[n] = nil } }
        default: break
        }
    }

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard play.phase == .play else { return [] }
        switch step.id {
        case "grama":
            guard helped <= 0, let s = standing else { return [] }
            return [SceneOffer("sentar:\(s.n)", "Mostrar a grama a eles", s.who, reach: 4, symbol: "hand.point.down.fill")]
        case "repartir":
            if isCarrying {
                let near = (1...Self.rounds).filter { !served.contains($0) && !isOnItsWay($0) }.min { distance(place($0), game.hero.pos) < distance(place($1), game.hero.pos) }
                return near.map { [SceneOffer("pousar:\($0)", "Pôr o cesto no meio deles", at: place($0), height: floor(place($0)), reach: 3, symbol: "basket.fill")] } ?? []
            }
            return carriers.indices.compactMap { i in
                guard case .home = carriers[i].way, !served.contains(i + 1), !stock.isEmpty else { return nil }
                return SceneOffer("dar:\(i)", "Dar um cesto a ele", carriers[i].who, reach: 2.6, symbol: "basket.fill")
            }
        case "sobras":
            guard isCarrying else { return [] }
            let a = slot(0), to = Vec2(clamp(game.hero.pos.x, a.x, slot(Self.baskets - 1).x), a.z)
            return [SceneOffer("fileira", "Pôr na fileira", at: to, height: floor(to), reach: 2.6, symbol: "basket.fill")]
        default: return []
        }
    }
    private func isOnItsWay(_ n: Int) -> Bool { carriers.contains { if case .up(let k) = $0.way { return k == n }; return false } }

    override func took(_ offer: String, _ step: EpisodeStep) {
        let bits = offer.split(separator: ":"), n = bits.count > 1 ? Int(bits[1]) ?? 0 : 0
        switch bits.first {
        case "sentar":
            guard let who = standing?.who else { return }
            var plan = Care.Plan(.bless, for: who, hold: 0.8)
            plan.isFromAfar = true
            plan.onTouch = { [weak self] in
                guard let self, !seated.contains(n) else { return }
                sit(n, isSudden: false)
                helped = 2.6
            }
            _ = game.care(plan)
        case "dar":
            guard carriers.indices.contains(n) else { return }
            var plan = Care.Plan(.lay(.rightHand), for: carriers[n].who, hold: 0.7)
            carriers[n].who.hold(.offer)
            plan.onTouch = { [weak self] in
                guard let self, case .home = carriers[n].way, let i = stock.first else { return }
                clear(i)
                let who = carriers[n].who
                (who.cargo, who.faces, who.watches, carriers[n].way) = (.bread, .nobody, .nobody, .up(n + 1))
                who.hold(.rest)
                who.go(to: place(n + 1), pace: 1.75, within: 1.1)
            }
            _ = game.care(plan)
        case "pousar":
            guard let i = game.objects?.hands.carried else { return }
            clear(i)
            trouble = nil
            give(n)
            if n == 6, let one = round(6)?.members.first { one.take(.sitting, .rest) }
        case "fileira":
            guard let i = game.objects?.hands.carried else { return }
            clear(i)
            trouble = nil
            count()
        default: break
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "grama": return seated.count >= Self.rounds && sitting.isEmpty && !game.care.isActive
        case "repartir": return served.count >= Self.rounds && play.isQuiet
        case "sobras": return gathered >= Self.baskets && play.isQuiet
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) { if step.id == "partir" { fill() } }

    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "grama": return standing?.who.pos ?? play.place("mesa")
        case "repartir":
            if isCarrying { return (1...Self.rounds).last { !served.contains($0) && !isOnItsWay($0) }.map(place) }
            return stock.compactMap { game.objects?[$0].position }.map { Vec2($0.x, $0.z) }.max { distance($0, table) < distance($1, table) } ?? table
        case "sobras":
            if isCarrying { return slot(min(gathered, Self.baskets - 1)) }
            return middle.filter { $0.key > 4 }.min { $0.key > $1.key }.flatMap { game.objects?[$0.value].position }.map { Vec2($0.x, $0.z) } ?? play.place("mesa")
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        if let trouble { return trouble }
        switch step.id {
        case "grama": return "Vá até as pessoas e mostre a elas a grama. \(seated.count) de \(Self.rounds) grupos."
        case "repartir":
            if isCarrying { return "Leve o cesto até a roda que ainda não recebeu. Vá andando." }
            if served.count + carriers.filter({ $0.who.cargo != nil }).count >= 4 { return "Duas rodas ainda esperam. Pegue você mesmo um cesto da esteira." }
            return nil
        case "sobras": return "\(gathered) de \(Self.baskets) cestos. " + (isCarrying ? "Ponha este na fileira." : "Busque os das rodas mais altas.")
        default: return nil
        }
    }

    override func closed() {
        if let mat { stage.lift(mat) }
        // The row stays in the grass.
        for i in stock + first + empty + Array(middle.values) { game.objects?.putAway(i) }
        for d in game.calling?.present ?? [] { d.errand = nil }
        for c in carriers { c.who.cargo = nil }
        (mat, stock, first, empty, middle) = (nil, [], [], [], [:])
    }
}
