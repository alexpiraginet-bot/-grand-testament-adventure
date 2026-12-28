// Marcos 2:13-17, the scene code of mc-levi and its places: the table of the toll beside the road to the piers, and the court of the
// house in which Levi gives his meal. The words and the way of it are in ios/Dados/missoes/mc-levi.json.
//
// Uncertain: the text says only that he passed by the toll when he came from the lake. That it stood here, where the road from the
// town meets the piers, and that this house was Levi's, are choices of the game.
import Foundation

final class TollByTheRoad: EpisodeScene {
    /// The middle of the counter. Its front looks west, to the road.
    static let table = Vec2(28.2, 312)
    static let bench = Vec2(29.76, 312)
    static let front = -Double.pi / 2
    /// In the court of the house: the low table, the bench at the inner wall, and the mat of those for whom the table has no room.
    static let meal = Vec2(-52, 303.3), mealBench = Vec2(-52, 304.62), mat = Vec2(-48.2, 302.95), farBench = Vec2(-47.7, 304.62)

    /// Those who look in from the street, and the places that wait for them.
    static let shy: [(name: String, place: String)] = [("carregador", "lugar-1"), ("malvista", "lugar-2"), ("tropeiro", "lugar-3")]
    /// The free end of the bench. From the other side the table is in the way, and Levi's knees.
    static let end = Vec2(-51.0, 304.1)
    static let his = SeatPlace(Vec2(-51.68, 304.525), 0), levis = SeatPlace(Vec2(-52.32, 304.525), 0)

    private lazy var seating = Seating(stage)
    private var isSitting = false, called: [String] = [], away = 0.0, warmth = 0.0, late = 0.0

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        let isHome = ["lugares", "mesa", "escribas", "resposta", "ausente", "volta"].contains(step.id)
        if isHome { door("mesa", open: true, isSudden: isSudden) }
        if step.id == "casa" { door("mesa", open: false, isSudden: true) }
        if ["praia", "ensino", "cesto", "chamado"].contains(step.id) { goods(); if isSudden { sitAtToll() } }
        if step.id == "ensino" { away = 0 }
        if isHome {
            seating.seat(play["levi"], Self.levis, isSudden: isSudden)
            settleGuests(isSudden: isSudden)
        }
        if step.id == "lugares" { called = play.fact("chamados")?.split(separator: ",").map(String.init) ?? [] }
        // Whoever already has his place sits there when the mission is taken up again.
        if isSudden, isHome {
            let inside = step.id == "lugares" ? called : Self.shy.map(\.name).filter { $0 != "carregador" || ["mesa", "escribas"].contains(step.id) }
            for (name, place) in Self.shy where inside.contains(name) { sit(name, place, isSudden: true) }
        }
        if step.id == "volta" { play["carregador"]?.hold(.rest) }
    }

    /// He and the other man of the toll sit behind the counter.
    private func sitAtToll() {
        seating.seat(play["levi"], SeatPlace(Vec2(29.665, 312.32), 270), isSudden: true)
        seating.seat(play["cobrador"], SeatPlace(Vec2(29.665, 311.62), 270), isSudden: true)
    }

    override func update(_ dt: Double, _ step: EpisodeStep) {
        seating.update(dt)
        switch step.id {
        case "ensino": listen(dt)
        case "lugares":
            for (name, place) in Self.shy where called.contains(name) { sit(name, place, isSudden: false) }
        case "mesa", "escribas": friends(dt)
        case "volta" where play.phase == .after: sit("carregador", "lugar-1", isSudden: false)
        default: friends(dt)
        }
        if ["lugares", "mesa"].contains(step.id) {
            settleGuests(isSudden: false)
            late += dt
            if late > 1.6 { late = 0; play.group("fila")?.urge() }
        }
    }

    /// The people of the beach sit down in the sand, one after the other, those in front first.
    private func listen(_ dt: Double) {
        guard let crowd = play.group("povo") else { return }
        away += dt
        for (i, p) in crowd.members.enumerated() where i % 5 != 4 && !p.isGoing && !p.posture.isLow && p.isUp && distance(p.pos, game.hero.pos) < 5.4 && away > 0.8 + 0.35 * Double(i % 9) {
            p.take(i % 3 == 0 ? .onHeels : .sitting, .rest)
        }
    }

    /// Those who came along from the toll sit around the mat. Nobody sits down before he has reached it: the door is narrow.
    private func settleGuests(isSudden: Bool) {
        guard let guests = play.group("fila") else { return }
        for (i, p) in guests.members.enumerated() where !p.posture.isLow && (isSudden || p.isUp && !p.isGoing && distance(p.pos, Self.mat) < 1.3) {
            p.take(i % 2 == 0 ? .sitting : .onHeels, .rest)
            if isSudden { p.settle() }
        }
    }

    /// Two of the four have the other bench.
    private func friends(_ dt: Double) {
        for name in [Disciple.Name.simao, .joao] {
            guard let d = game.calling?[name], let e = d.errand, let at = play.place("banco-\(name.rawValue)"), distance(d.pos, at) < 0.6, e.isThere else { continue }
            let now = e.seat?.weight ?? 0
            d.errand?.seat = .init(weight: min(1, now + dt / 0.9), surface: 0.5, inset: 0.457)
        }
    }

    private func sit(_ name: String, _ place: String, isSudden: Bool) {
        guard let who = play[name], let at = play.place(place) else { return }
        if isSudden {
            who.place(at: at, heading: .pi)
            who.take(name == "malvista" ? .onHeels : .sitting, .rest)
            who.settle()
        } else if !who.posture.isLow, who.isUp, !who.isGoing {
            // Who sat down now would shut him in between the mats and the table.
            if distance(who.pos, at) < 0.7 { if isInTheirWay(at) { return }; who.take(name == "malvista" ? .onHeels : .sitting, .rest) } else if let g = who.gathering { g.remove(who) } else { who.go(to: at, pace: 1.0, within: 0.25, facing: .pi) }
        }
    }

    // MARK: The button

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "lugares":
            return Self.shy.filter { !called.contains($0.name) }.compactMap { s in play[s.name].map { SceneOffer("chamar:" + s.name, "Chamar para a mesa", $0, reach: 2.6, symbol: "hand.wave.fill") } }
        case "mesa":
            if game.rest.isOwn { return game.rest.stage == .sit ? [SceneOffer("partir", "Partir o pão", symbol: "takeoutbag.and.cup.and.straw.fill")] : [] }
            // From whichever side he comes along the bench.
            let at = Vec2(clamp(game.hero.pos.x, Self.his.front.x, Self.end.x), Self.end.z)
            return [SceneOffer("sentar", "Sentar-se à mesa", at: at, height: game.world.floor(at.x, at.z), reach: 1.2, symbol: "chair.fill")]
        default: return []
        }
    }

    override func took(_ offer: String, _ step: EpisodeStep) {
        if offer == "sentar" { game.sit(Self.his) }
        if offer == "partir" {
            var plan = Care.Plan(.breakBread, hold: 4.2)
            plan.onTouch = { [weak self] in self?.play.set("pao", "partido") }
            game.care(plan)
        }
        guard offer.hasPrefix("chamar:"), let who = play[String(offer.dropFirst(7))] else { return }
        var plan = Care.Plan(.invite, for: who, hold: 1.5)
        plan.onTouch = { [weak self] in self?.come(who) }
        game.care(plan)
    }

    /// What they answer before they come in.
    private static let answers = [
        "carregador": "Eu? Devo mais do que ganho num ano inteiro. Ninguém me chama para comer.",
        "malvista": "Se eu entrar, vão falar do senhor também.",
        "tropeiro": "Eu durmo ao lado dos jumentos e cheiro a estrada. Tem certeza?",
    ]
    private func come(_ who: StagedPerson) {
        guard let name = Self.shy.first(where: { play[$0.name] === who })?.name, !called.contains(name) else { return }
        who.watches = .hero
        who.faces = .hero
        play.say([.told(Self.answers[name]!, voice: name)])
        who.after(3.2) { [weak self, weak who] in
            guard let self, let who, let at = self.play.place(Self.shy.first { $0.name == name }!.place) else { return }
            who.watches = .nobody
            who.go(to: at, pace: 1.0, within: 0.25, facing: .pi)
        }
        called.append(name)
        play.set("chamados", called.joined(separator: ","))
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "lugares": return called.count == Self.shy.count && Self.shy.allSatisfy { play[$0.name].map { $0.posture.isLow } ?? true } && play.isQuiet
        case "mesa": return play.fact("pao") != nil && !game.care.isActive
        default: return nil
        }
    }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "lugares": return Self.shy.filter { !called.contains($0.name) }.compactMap { play[$0.name]?.pos }.min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        case "mesa": return Self.end
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        guard step.id == "lugares" else { return nil }
        let waits = Self.shy.contains { s in called.contains(s.name) && play[s.name]?.posture.isLow == false && play.place(s.place).map { isInTheirWay($0) } == true }
        return waits ? "Dê um passo para o lado: é ali que eles vão se sentar." : "\(step.detalhe) \(called.count) de \(Self.shy.count)."
    }

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard name == "levi", step.id == "chamado", let levi = play["levi"] else { return }
        // The one beside him keeps the table, and Levi comes out from behind it.
        seating.rise(levi)
        play["cobrador"]?.watches = .person(levi)
    }

    private func isInTheirWay(_ at: Vec2) -> Bool { distance(game.hero.pos, at) < 0.95 }

    override func ended(_ step: EpisodeStep) {
        // He puts the bread down and goes, before anybody can say a word to him.
        guard step.id == "escribas", let man = play["carregador"], let to = play.place("muro") else { return }
        man.hold(.rest)
        man.watches = .nobody
        man.go(to: to, pace: 1.35, within: 0.3)
    }

    override func closed() {
        seating.clear()
        for d in game.calling?.friends ?? [] { d.errand?.seat = nil }
    }

    // MARK: On the counter

    /// Scales, coins in small piles and the tablet with the names of who still owes.
    private func goods() { stage.prop(play.full("contas"), Self.scales(on: Self.table, y: game.world.terrain.heightAt(Self.table) + 0.835)) }
    private static func scales(on p: Vec2, y: Double) -> Mat {
        let frame = Frame(x: p.x, z: p.z, rot: front)
        func at(_ u: Double, _ v: Double, _ up: Double) -> Point3 { Point3(buildingPoint(frame, u, v), y: y + up) }
        let bronze = colorBytes(0x9a7440), silver = colorBytes(0xb9b6a6), copper = colorBytes(0x9c6238), wood = colorBytes(0x7c5a38), wax = colorBytes(0x4c3a22), string = colorBytes(0x5f5038)
        var c = [CordSegment(at(-0.42, 0, 0), at(-0.42, 0, 0.36), 0.009, color: bronze), CordSegment(at(-0.47, 0, 0.004), at(-0.37, 0, 0.004), 0.02, color: bronze),
                 CordSegment(at(-0.6, 0, 0.335), at(-0.24, 0, 0.352), 0.006, color: bronze)]
        for (u, h) in [(-0.6, 0.335), (-0.24, 0.352)] {
            for (du, dv) in [(0.045, 0.0), (-0.03, 0.04), (-0.03, -0.04)] { c.append(CordSegment(at(u, 0, h), at(u + du, dv, h - 0.21), 0.0016, color: string)) }
            c.append(CordSegment(at(u, 0, h - 0.216), at(u, 0, h - 0.208), 0.056, color: bronze))
        }
        for (i, high) in [6, 9, 4, 7, 3].enumerated() {
            let u = 0.1 + 0.055 * Double(i % 3) + 0.02 * Double(i / 3), v = 0.12 - 0.06 * Double(i / 3)
            c.append(CordSegment(at(u, v, 0), at(u, v, 0.0032 * Double(high)), 0.0115, color: i % 2 == 0 ? silver : copper))
        }
        for i in 0..<7 { let a = Double(i) * 2.1; c.append(CordSegment(at(0.3 + 0.05 * sin(a), 0.1 + 0.04 * cos(a), 0), at(0.3 + 0.05 * sin(a), 0.1 + 0.04 * cos(a), 0.003), 0.011, color: i % 3 == 0 ? copper : silver)) }
        // The tablet: two leaves of wood with wax in them, and the pen.
        for leaf in [0.0, 0.135] {
            for i in 0..<5 { c.append(CordSegment(at(0.52 + leaf + 0.026 * Double(i), -0.2, 0.004), at(0.52 + leaf + 0.026 * Double(i), -0.01, 0.004), 0.014, color: i == 0 || i == 4 ? wood : wax)) }
        }
        c.append(CordSegment(at(0.5, 0.05, 0.006), at(0.64, 0.09, 0.006), 0.0035, color: bronze))
        return Mat(at: Point3(p, y: y), cords: c)
    }
}

extension Furnisher {
    /// The toll: a counter under a roof of reeds, the bench behind it, and what was paid in goods. Then what stands in Levi's court.
    mutating func tollByTheRoad(_ homes: [Dwelling]) {
        let p = TollByTheRoad.table, rot = TollByTheRoad.front, frame = Frame(x: p.x, z: p.z, rot: rot), turn = Rotation3(yaw: rot)
        let foot = terrain.heightAt(p), y = foot + 0.03
        guard foot > 0.3 else { return }
        func at(_ u: Double, _ v: Double) -> Vec2 { buildingPoint(frame, u, v) }
        plot.take(Footprint(x: at(0, -0.6).x, z: at(0, -0.6).z, hx: 2.6, hz: 2.1, rot: rot))
        let size = Float3(0.86, 0.93, 0.84)
        dressing.lay("Mercado / table", at: Point3(p, y: y), turn, size: size, far: 90)
        dressing.lay("Mercado / cloth", at: Point3(p, y: y), turn, size: size, tone: 0xb98a5e, far: 70)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.95, hz: 0.39, rot: rot, bottom: foot - 0.1, top: y + Market.tabletop * 0.93))
        shade(p, rot, 2.4, 1.3)
        bench(TollByTheRoad.bench, rot, y: terrain.heightAt(TollByTheRoad.bench))
        // The roof, and posts that nobody walks through.
        let roof = at(0, -0.75), under = Point3(roof, y: terrain.heightAt(roof))
        dressing.lay("Madeiramento", at: under, turn, far: 110)
        dressing.posts(roof, rot)
        dressing.lay("Coberta de caniço", at: under, turn, far: 120)
        func put(_ kind: ObjectKind, _ u: Double, _ v: Double, _ half: Point3, _ parts: [Dressing.Part]) {
            let q = at(u, v)
            dressing.set(kind, at: Point3(q, y: terrain.heightAt(q)), yaw: rot + u * 5 + v * 3, half: half, parts)
        }
        // North of the counter, away from the way to it.
        for (i, spot) in [(-1.55, -0.1), (-1.7, -0.8), (-2.15, -0.35)].enumerated() {
            let s = [0.92, 0.86, 0.8][i]
            put(.sack, spot.0, spot.1, Point3(x: 0.42 * s, y: 0.19 * s, z: 0.32 * s), [Dressing.Part(name: i == 1 ? "Feira / saco 2" : "Feira / saco", scale: s, tone: [0xeadcc2, 0xe2cda8, 0xf2e6cf][i])])
        }
        put(.sack, -1.65, 0.6, Point3(x: 0.26, y: 0.28, z: 0.26), [Dressing.Part(name: "Feira / saco aberto", scale: 1)])
        put(.fruit, 1.75, -1.0, Point3(x: 0.27, y: 0.155, z: 0.27), [Dressing.Part(name: "Feira / cesto", scale: 1.12), Dressing.Part(name: "Banca de frutas · 2", lift: 0.2, scale: 0.8, far: 30)])
        for (i, u) in [1.6, 2.05].enumerated() {
            put(.pitcher, u, -0.35 - 0.1 * Double(i), Point3(x: 0.19, y: 0.25, z: 0.18), [Dressing.Part(name: "Oficina de cerâmica · \(i + 1)", scale: 1.12, tone: [0xffffff, 0xe8cdb4][i])])
        }
        put(.coil, 2.2, -1.1, Point3(x: 0.36, y: 0.03, z: 0.31), [Dressing.Part(name: "Rolos de corda", lift: 0.02, scale: 1.2)])

        // ---- the court of the meal
        guard let home = homes.first(where: { abs(localPoint($0.plan, TollByTheRoad.meal.x, TollByTheRoad.meal.z).x) < $0.plan.w / 2 && abs(localPoint($0.plan, TollByTheRoad.meal.x, TollByTheRoad.meal.z).z) < $0.plan.d / 2 }) else { return }
        let floor = home.plan.y, m = TollByTheRoad.meal, low = Float3(0.86, 0.4, 0.84), board = floor + Market.tabletop * 0.4
        dressing.lay("Mercado / table", at: Point3(m, y: floor), Rotation3(yaw: 0), size: low, far: 40)
        dressing.lay("Mercado / cloth", at: Point3(m, y: floor), Rotation3(yaw: 0), size: low, tone: 0xe8d9bd, far: 40)
        dressing.stop(Obstacle(x: m.x, z: m.z, hx: 0.95, hz: 0.39, rot: 0, bottom: floor - 0.1, top: board))
        bench(TollByTheRoad.mealBench, 0, y: floor, far: 40)
        bench(TollByTheRoad.farBench, 0, y: floor, far: 40)
        func dish(_ shape: String, _ x: Double, _ z: Double, _ y: Double, _ scale: Double, _ yaw: Double = 0, tone: UInt32 = 0xffffff) {
            dressing.lay(shape, at: Point3(x: x, y: y, z: z), Rotation3(yaw: yaw), scale: scale, tone: tone, far: 30)
        }
        dish("Mesa do pão · 1", m.x - 0.5, m.z, board, 0.66)
        dish("Mesa do pão · 2", m.x + 0.12, m.z + 0.06, board, 0.6, 0.4)
        dish("Mesa de pescados · 2", m.x + 0.62, m.z - 0.05, board, 0.56, 0.2)
        dish("Ofício / bowl distante", m.x - 0.14, m.z - 0.24, board, 0.9)
        dish("Ofício / bowl distante", m.x + 0.36, m.z + 0.24, board, 0.8, 1, tone: 0xe8cdb4)
        dish("Ofício / jar distante", m.x + 0.82, m.z + 0.26, board, 0.7, 2)
        let mat = TollByTheRoad.mat
        dish("Esteira de secagem", mat.x, mat.z, floor + 0.012, 0.62, 0.05, tone: 0xf6ead2)
        dish("Mesa do pão · 3", mat.x - 0.2, mat.z, floor + 0.03, 0.62, 0.7)
        dish("Banca de frutas · 1", mat.x + 0.28, mat.z + 0.05, floor + 0.03, 0.55, 0.2)
        dish("Ofício / bowl distante", mat.x + 0.05, mat.z - 0.24, floor + 0.03, 0.9)
    }
}
