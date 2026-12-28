// Marcos 4:1-20, the scene code of mc-semeador: the crowd that leaves him no room on the beach, the seat in the bow of the skiff from
// which he tells the parable while a sower acts it behind them, the walk over the four soils, and a handful that he sows himself.
// The words are in ios/Dados/missoes/mc-semeador.json, the field in FieldOfTheSower.swift.
//
// Uncertain: the text says "junto ao mar" and no more. A late tradition shows a round bay west of the town, the Cove of the Sower,
// where a voice from the water carries far. This beach beside the piers, and a field within sight of it, are choices of the game.
import Foundation

final class SowerOnTheShore: EpisodeScene {
    /// Where he boards, and where the boat lies while he teaches: the bow points at the land.
    static let pier = Vec2(24.36, 355.6), mooring = (at: Vec2(42, 347.4), heading: 0.0)
    /// In metres along the skiff: the place of the rower, the thwart in the bow, and his feet before it.
    private static let oars = (ahead: 0.44, up: 0.407), thwart = (ahead: 1.79, up: 0.439), feet = (ahead: 2.24, up: 0.165)

    private struct Part { let soil: Soil?, label: String, verses: [String] }
    private static let parts = [
        Part(soil: nil, label: "Começar a parábola", verses: ["Mark.4.2", "Mark.4.3"]), Part(soil: .path, label: "Falar do caminho", verses: ["Mark.4.4"]),
        Part(soil: .stones, label: "Falar das pedras", verses: ["Mark.4.5", "Mark.4.6"]), Part(soil: .thorns, label: "Falar dos espinhos", verses: ["Mark.4.7"]),
        Part(soil: .good, label: "Falar da terra boa", verses: ["Mark.4.8", "Mark.4.9"]),
    ]
    /// On the walk over the field: what he shows, the verses of it, and what somebody beside him answers.
    private static let shown: [Soil: (label: String, verses: [String], answer: String, voice: String)] = [
        .path: ("Mostrar o caminho pisado", ["Mark.4.15"], "Aqui passa todo mundo. Nem o arado entra.", "semeador"),
        .stones: ("Mostrar as pedras", ["Mark.4.16", "Mark.4.17"], "Meu irmão foi assim. Chorou de alegria numa semana, e na outra não quis mais ouvir falar.", "moradora"),
        .thorns: ("Mostrar os espinhos", ["Mark.4.18", "Mark.4.19"], "Destes eu sei o nome. Um é dívida, outro é medo de faltar, e o maior é querer a casa do vizinho.", "cordoeiro"),
        .good: ("Mostrar a terra boa", ["Mark.4.20"], "Esta já foi pedra e espinho também. Revolvi três vezes, e tirei o resto com a mão.", "semeador"),
    ]
    /// What becomes of a handful in the wrong place.
    private static let wasted: [Soil: String] = [
        .path: "Os pardais descem antes que alguém cubra a semente. O semeador ri e abre o saco outra vez.",
        .stones: "Os grãos batem na laje e rolam. Não têm por onde entrar. No saco ainda há outros.",
        .thorns: "A semente some entre os espinhos, e a luz não chega lá embaixo. O semeador já abriu o saco de novo.",
    ]

    /// 0 at the oars, 1 before the thwart; then how far he sits.
    private var way = 0.0, sitting = 0.0, isLeaving = false, looked = 0.0
    private var sowing: Sowing?, seed = ThrownSeed(), dice = SeededRandom(77), sparrows: Sparrows?
    private var isScattered = false, company: Gathering?
    private var told: Int { min(Self.parts.count, max(0, Int(play.fact("partes") ?? "") ?? 0)) }
    private var seen: [String] { (play.fact("terras") ?? "").split(separator: " ").map(String.init) }
    private var hasSeed: Bool { play.fact("punhado") == "sim" }
    private var sower: StagedPerson? { play["semeador"] }
    private var crowd: [StagedPerson] { (play.group("povo")?.members ?? []) + (play.group("mais")?.members ?? []) }
    private var isAfloat: Bool { game.ride?.pilot.phase == .free && game.ride?.others.active == nil }
    private var isOnBoard: Bool { game.ride?.isActive == true && game.ride?.others.active == nil }

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        openField()
        if ["saco", "margem", "aperto"].contains(step.id) { fetchSkiff() }
        switch step.id {
        case "saco": sower?.hasStaff = false
        case "margem", "aperto":
            sow(.path, isSudden: isSudden)
            if step.id == "aperto" { press(isSudden: isSudden) }
        case "remar", "parabola":
            seat(isSudden: isSudden)
            sow(step.id == "parabola" ? Self.parts[min(told, 4)].soil ?? .path : .path, isSudden: isSudden)
            cushion()
        case "volta":
            cushion()
            sow(.good, isSudden: isSudden)
            sparrows?.isFed = false
            scatter(isSudden: isSudden)
        case "terras", "punhado":
            stage.place(play.full("almofada"), nil)
            scatter(isSudden: isSudden)
            gather()
            sowing?.isAtWork = false
            sower?.stop()
            if isSudden { sower?.place(at: Vec2(47.2, 312.4), heading: .pi) } else { sower?.go(to: Vec2(43.2, 312.6), pace: 0.8, within: 0.5, facing: 1.5 * .pi) }
            for p in [sower, play["moradora"], play["cordoeiro"]] { p?.watches = .hero }
        default: break
        }
    }

    /// The bag at his side, the birds over the way, and the seed on the ground.
    private func openField() {
        guard sowing == nil, let sower else { return }
        let floor: (Double, Double) -> Double = game.world.terrain.heightAt
        let s = Sowing(sower, floor)
        sowing = s
        let home = game.world.homes.min { distance(Vec2($0.plan.x, $0.plan.z), Soil.path.at) < distance(Vec2($1.plan.x, $1.plan.z), Soil.path.at) }
        let birds = Sparrows(9, over: Soil.path.at, half: Vec2(0.7, 5), perch: home.map { buildingPoint($0.plan, 0, -$0.plan.d / 2 + 0.15) } ?? Vec2(36, 303), high: (home.map { $0.plan.y + $0.plan.h } ?? 2) + 0.02, floor)
        sparrows = birds
        stage.put(play.full("semente")) { [weak self, weak s, weak birds] in
            guard let self else { return [] }
            return (s?.cords ?? []) + (birds?.cords ?? []) + self.seed.cords
        }
        stage.place(play.full("semente")) { [weak s, weak birds] in (s?.goods ?? []) + (birds?.goods ?? []) }
    }
    private func sow(_ soil: Soil, isSudden: Bool) {
        sowing?.isAtWork = true
        sowing?.work(on: soil, isSudden: isSudden)
        if soil != .path { sparrows?.isFed = true }
    }

    /// They come so near that he has the water at his heels.
    private func press(isSudden: Bool) {
        guard let at = play.place("margem") else { return }
        for (name, r) in [("povo", 1.15), ("mais", 2.7)] {
            guard let g = play.group(name) else { continue }
            g.pace = 1.5
            g.gather(around: at, radius: r, open: .pi)
            if isSudden { g.settle() }
        }
    }

    /// In rows along the water with their faces to the boat, those in front on the ground.
    private func seat(isSudden: Bool) {
        let rows: [(z: Double, n: Int, wide: Double)] = [(335.1, 5, 5.4), (333.7, 6, 7), (332.2, 7, 8.4), (330.7, 6, 7.6)]
        var places: [(Vec2, Int)] = []
        for (k, r) in rows.enumerated() {
            for i in 0..<r.n {
                let u = r.n > 1 ? Double(i) / Double(r.n - 1) * 2 - 1 : 0
                places.append((Vec2(Self.mooring.at.x + u * r.wide / 2 + 0.22 * sin(Double(i * 5 + k * 3)), r.z - 0.7 * u * u + 0.16 * sin(Double(i * 7 + k))), k))
            }
        }
        for g in ["povo", "mais"] { play.group(g)?.rest() }
        var free = places
        for (i, p) in crowd.sorted(by: { $0.pos.z > $1.pos.z }).enumerated() where !free.isEmpty {
            let k = free.indices.min { distance(free[$0].0, p.pos) + 1.2 * Double(free[$0].1) < distance(free[$1].0, p.pos) + 1.2 * Double(free[$1].1) }!
            let (spot, row) = free.remove(at: k), at = stage.ground.standing(near: spot)
            let low: Posture = row == 0 ? (i % 2 == 0 ? .sitting : .onHeels) : row == 1 && i % 3 != 0 ? .onHeels : .standing
            (p.faces, p.watches) = (.nobody, .hero)
            if isSudden {
                p.place(at: at, heading: heading(from: at, to: Self.mooring.at))
                p.take(low, .rest)
                p.settle()
            } else {
                p.go(to: at, pace: 1.3, within: 0.2, facing: heading(from: at, to: Self.mooring.at))
                rests[p.id] = (low, false)
            }
        }
    }
    /// How each of them will sit down when he has come to his place.
    private var rests: [Int: (posture: Posture, isDown: Bool)] = [:]

    /// They go home with it. Two stay.
    private func scatter(isSudden: Bool) {
        if isScattered { return }
        isScattered = true
        rests = [:]
        let out = [Vec2(38.4, 291), Vec2(48.9, 292), Vec2(14, 322), Vec2(20, 303), Vec2(62, 322), Vec2(8, 330)]
        for (i, p) in crowd.enumerated() {
            if isSudden { stage.leave(p, isSudden: true); continue }
            p.watches = .nobody
            p.after(0.5 + 0.55 * Double(i % 9)) { [weak p] in
                guard let p else { return }
                p.hold(.rest)
                p.go(to: out[i % out.count], pace: 1.05 + 0.04 * Double(i % 6), within: 1.4)
                p.leavesAtGoal = true
            }
        }
    }
    /// Those who asked him walk with him over the field.
    private func gather() {
        if company != nil { return }
        let two = ["moradora", "cordoeiro"].compactMap { play[$0] }
        guard !two.isEmpty else { return }
        let g = stage.gather(two)
        g.follow()
        company = g
    }

    // MARK: Every frame

    override func update(_ dt: Double, _ step: EpisodeStep) {
        let floor: (Double, Double) -> Double = game.world.terrain.heightAt
        sowing?.update(dt)
        seed.update(dt, floor)
        sparrows?.update(dt, near: [game.hero.pos] + stage.people.filter { $0.isSolid && distance($0.pos, Soil.path.at) < 14 }.map(\.pos))
        for p in crowd { if let r = rests[p.id], !r.isDown, !p.isGoing, p.isUp { rests[p.id]?.isDown = true; if r.posture != .standing { p.take(r.posture, .rest) } } }
        switch step.id {
        case "saco":
            // He goes along as soon as somebody else has the sack.
            if play.phase == .play, game.objects?.hands.carried != nil, let sower, !sower.isGoing, distance(sower.pos, Vec2(39, 318.6)) > 1.5 { sower.go(to: Vec2(39, 318.6), pace: 1.35, within: 0.3, facing: 2) }
        case "parabola": teach(dt)
        default: break
        }
        if looked > 0 {
            looked -= dt
            if looked <= 0 { for p in crowd { p.watches = .hero } }
        }
    }

    /// To the bow, down on the thwart, and at the end back to the oars.
    private func teach(_ dt: Double) {
        guard let ride = game.ride, isAfloat else {
            (way, sitting, isLeaving) = (0, 0, false)
            // Without him the skiff is not held before the people. The buttons of every other boat would be off as well.
            game.ride?.pilot.mooring = nil
            return
        }
        if !isLeaving, ride.pilot.mooring == nil { ride.pilot.mooring = Self.mooring }
        let isDown = ride.pilot.isThere && !isLeaving
        if isDown { way = min(1, way + dt / 2.1) } else if sitting <= 0 { way = max(0, way - dt / 2.1) }
        // The camera comes round to his side, so that he and those who listen are in one picture. The player may turn it back.
        if isDown, told < 1, game.lookIdle > 0.6 {
            game.yaw += turnBetween(game.yaw, 0.72) * (1 - exp(-1.6 * dt))
            game.pitch += (0.1 - game.pitch) * (1 - exp(-1.6 * dt))
        }
        if isDown, way >= 1 { sitting = min(1, sitting + dt / 1.3) } else if isLeaving { sitting = max(0, sitting - dt / 1.2) }
        if way > 0 {
            // Over the thwart, not through it.
            let ahead = mix(Self.oars.ahead, Self.feet.ahead, way), up = ahead < 1.4 ? mix(Self.oars.up, 0.46, smoothstep(ahead, 1.0, 1.4)) : mix(0.46, Self.feet.up, smoothstep(ahead, 1.8, Self.feet.ahead))
            var b = BoatRide.Berth(ahead: ahead, up: up)
            (b.sit, b.seat, b.pace) = (sitting * sitting * (3 - 2 * sitting), 0.445, way < 1 ? 0.86 : 0)
            ride.berth = b
        } else { ride.berth = nil }
        if !isLeaving, told >= Self.parts.count, play.isQuiet, !game.care.isActive {
            isLeaving = true
        }
        if isLeaving, way <= 0 { ride.pilot.mooring = nil }
    }
    /// The sack on the thwart that he sits on.
    private func cushion() {
        stage.place(play.full("almofada")) { [weak self] in
            guard let ride = self?.game.ride, ride.others.active == nil else { return [] }
            return [StageGood("Feira / saco", at: ride.point(Self.thwart.ahead, Self.thwart.up - 0.01), ride.pose.rotation * Rotation3(yaw: .pi / 2), scale: Float3(0.62, 0.52, 0.5), tone: 0xeadcc2)]
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "aperto": return isAfloat
        case "parabola": return isLeaving && way <= 0 && game.ride?.pilot.isMoored != true
        case "volta": return game.ride?.isActive != true
        case "terras": return seen.count >= Soil.allCases.count && play.isQuiet && !game.care.isActive
        case "punhado": return play.fact("semeado") == "sim" && !game.care.isActive
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) {
        if step.id == "aperto" { seat(isSudden: false) }
        if step.id == "parabola" { (way, sitting, isLeaving) = (0, 0, false) }
    }

    // MARK: The button

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "parabola":
            guard sitting >= 1, !isLeaving, told < Self.parts.count, play.isQuiet, isReady(told) else { return [] }
            return [SceneOffer("parte", Self.parts[told].label, symbol: "text.bubble.fill")]
        case "terras":
            guard play.isQuiet, let soil = Soil.under(game.hero.pos), !seen.contains(soil.rawValue), let s = Self.shown[soil] else { return [] }
            return [SceneOffer("terra:" + soil.rawValue, s.label, symbol: "hand.point.up.left.fill")]
        case "punhado":
            if play.fact("semeado") == "sim" { return [] }
            if !hasSeed { return sower.map { [SceneOffer("receber", "Receber um punhado", $0, reach: 2, symbol: "hand.raised.fill")] } ?? [] }
            return Soil.under(game.hero.pos) == nil ? [] : [SceneOffer("semear", "Semear aqui", symbol: "leaf.fill")]
        default: return []
        }
    }
    /// The sower has come to the soil of this part, or is on his way for so long that nobody waits for him.
    private func isReady(_ i: Int) -> Bool { Self.parts[i].soil.map { sowing?.isOn($0) ?? true } ?? true }

    override func took(_ offer: String, _ step: EpisodeStep) {
        switch offer {
        case "parte": tell()
        case "receber": receive()
        case "semear": cast()
        default: if offer.hasPrefix("terra:"), let soil = Soil(rawValue: String(offer.dropFirst(6))) { show(soil) }
        }
    }

    private func tell() {
        let i = told, part = Self.parts[i], next = i + 1 < Self.parts.count ? Self.parts[i + 1].soil : nil
        var plan = Care.Plan(.teach, hold: i == 0 ? 3.4 : 5.4)
        plan.gaze = Point3(x: Self.mooring.at.x, y: 1.3, z: 334)
        plan.onTouch = { [weak self] in
            guard let self, self.told == i else { return }
            self.play.say(part.verses.map { .verse($0, part: nil) })
            self.play.set("partes", "\(i + 1)")
            // Heads turn to the man on the field behind them, and back to him.
            if part.soil != nil, let sower = self.sower {
                for (k, p) in self.crowd.enumerated() where k % 4 != 1 { p.watches = .person(sower) }
                self.looked = 4.2
            }
            if part.soil == .path { self.sparrows?.isFed = true }
            if let next { self.sowing?.work(on: next, isSudden: false) }
        }
        game.care(plan)
    }

    private func show(_ soil: Soil) {
        guard let s = Self.shown[soil], !seen.contains(soil.rawValue) else { return }
        var plan = Care.Plan(.teach, hold: 3.6)
        plan.gaze = Point3(soil.at, y: game.world.terrain.heightAt(soil.at))
        plan.onTouch = { [weak self] in
            guard let self, !self.seen.contains(soil.rawValue) else { return }
            self.play.set("terras", (self.seen + [soil.rawValue]).joined(separator: " "))
            self.play.say(s.verses.map { .verse($0, part: nil) } + [.told(s.answer, voice: s.voice)])
        }
        game.care(plan)
    }

    private func receive() {
        guard let sower else { return }
        sower.stop()
        sower.faces = .hero
        sower.hold(.offer)
        var plan = Care.Plan(.invite, for: sower, hold: 0.9)
        plan.onTouch = { [weak self] in
            guard let self else { return }
            self.play.set("punhado", "sim")
            self.game.did(.init(id: "gift:campo", service: "grains", at: self.game.hero.pos))
        }
        plan.onEnd = { [weak sower] in sower?.hold(.rest) }
        game.care(plan)
    }

    private func cast() {
        guard let soil = Soil.under(game.hero.pos) else { return }
        var plan = Care.Plan(.invite, hold: 1.5)
        plan.gaze = Point3(x: game.hero.pos.x + sin(game.hero.heading) * 2, y: game.motion.y, z: game.hero.pos.z - cos(game.hero.heading) * 2)
        plan.onTouch = { [weak self] in
            guard let self, self.hasSeed else { return }
            let at = self.game.hero.pos, turn = self.game.hero.heading, hand = Point3(x: at.x + sin(turn) * 0.5, y: self.game.motion.y + 1.13, z: at.z - cos(turn) * 0.5)
            for k in [-0.5, 0, 0.5] { self.seed.cast(from: hand, heading: turn + k, count: 14, &self.dice) }
            self.game.did(.init(id: "gift:campo", service: "grains", at: at))
            self.play.set("punhado", nil)
            if soil == .good {
                self.play.set("semeado", "sim")
                self.sower?.go(to: self.stage.ground.standing(near: Vec2(at.x + sin(turn) * 1.5, at.z - cos(turn) * 1.5)), pace: 1.1, within: 0.25)
            } else {
                if soil == .path { self.sparrows?.isFed = true }
                self.play.say([.told(Self.wasted[soil]!, voice: nil)])
            }
        }
        game.care(plan)
    }

    // MARK: What the panel says

    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "aperto": return game.ride?.strayed?.at ?? Self.pier
        case "remar", "parabola": return isOnBoard ? play.place("largo") : game.ride?.strayed?.at ?? Self.pier
        case "volta": return Self.pier
        case "terras": return Soil.allCases.filter { !seen.contains($0.rawValue) }.map(\.at).min { distance($0, game.hero.pos) < distance($1, game.hero.pos) }
        case "punhado": return hasSeed ? Soil.good.at : sower?.pos
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        let back = game.ride?.strayed?.hint
        switch step.id {
        case "aperto": return isOnBoard ? nil : back
        case "remar": return isOnBoard ? nil : back ?? "Embarque outra vez no segundo cais."
        case "parabola":
            guard isAfloat, let ride = game.ride else { return back ?? "Embarque outra vez no segundo cais." }
            if !ride.pilot.isThere || sitting < 1 { return isLeaving ? "O barco volta à água funda." : nil }
            guard told < Self.parts.count, let soil = Self.parts[told].soil else { return "Todos olham para o barco." }
            let name = [Soil.path: "ao caminho", .stones: "às pedras", .thorns: "aos espinhos", .good: "à terra boa"][soil]!
            return isReady(told) ? "Atrás do povo, o semeador chegou \(name)." : "Espere. O semeador está indo \(name)."
        case "volta": return isAfloat ? game.ride.map { "Escolha \($0.homeward)." } : nil
        case "terras": return "Pare em cada terra e conte o que ela significa. \(seen.count) de 4."
        case "punhado": return hasSeed ? "Escolha a terra." : nil
        default: return nil
        }
    }

    override func closed() {
        if let ride = game.ride { (ride.berth, ride.pilot.mooring) = (nil, nil) }
        stage.put(play.full("semente"), nil)
        stage.place(play.full("semente"), nil)
        stage.place(play.full("almofada"), nil)
        if let company { stage.dismiss(company) }
        company = nil
        sowing = nil
    }

    /// Some days later the field answers. He sees it when he comes back to it, not under his eyes.
    override class func remains(_ game: GameSimulation) {
        guard let stage = game.stage else { return }
        let floor: (Double, Double) -> Double = game.world.terrain.heightAt, field = Soil.good.at, green = Sprouts.cords(floor)
        var isUp = distance(game.hero.pos, field) > 40
        stage.put("mc-semeador/brotos") { [weak game] in
            guard let game else { return [] }
            let away = distance(game.hero.pos, field)
            if away > 40 { isUp = true }
            return isUp && away < 75 ? green : []
        }
    }
}

/// Somebody who walks up and down a soil and throws seed: the bag hangs at his left side, and his right hand goes out in a wide arc.
final class Sowing {
    private weak var who: StagedPerson?
    private let floor: (Double, Double) -> Double
    var isAtWork = false
    private(set) var soil = Soil.path
    private var turn = 0, beat = 0.0, hasThrown = false, swing = 0.0, seed = ThrownSeed(), dice = SeededRandom(5)
    /// Seconds since he was sent to this soil.
    private var since = 0.0

    init(_ who: StagedPerson, _ floor: @escaping (Double, Double) -> Double) { (self.who, self.floor) = (who, floor) }

    /// The corners between which he goes, a little beside what stands there.
    private var corners: [Vec2] {
        let a = soil.at, h = soil.half
        switch soil {
        case .path: return [Vec2(a.x, a.z + 5.5), Vec2(a.x, a.z - 3.5)]
        case .stones: return [Vec2(a.x - 2.6, a.z + h.z + 0.5), Vec2(a.x + 2.4, a.z + h.z + 0.5)]
        case .thorns: return [Vec2(a.x - h.x - 0.5, a.z - 2), Vec2(a.x - h.x - 0.5, a.z + 2)]
        case .good: return [Vec2(a.x + 4.6, a.z - 1), Vec2(a.x - 4.6, a.z - 1), Vec2(a.x - 4.6, a.z + 1.2), Vec2(a.x + 4.6, a.z + 1.2)]
        }
    }
    func work(on soil: Soil, isSudden: Bool) {
        if soil != self.soil { since = 0 }
        self.soil = soil
        turn = 0
        guard let who else { return }
        who.faces = .nobody
        if isSudden { who.place(at: corners[0], heading: heading(from: corners[0], to: corners[1])); turn = 1 }
        who.go(to: corners[turn], pace: 0.72, within: 0.3)
    }
    func isOn(_ s: Soil) -> Bool {
        guard s == soil, let who else { return true }
        return s.holds(who.pos, 1.3) || since > 24
    }

    func update(_ dt: Double) {
        seed.update(dt, floor)
        guard let who else { return }
        since += dt
        if isAtWork, who.isUp, !who.isGoing {
            turn = (turn + 1) % corners.count
            who.go(to: corners[turn], pace: 0.72, within: 0.3)
        }
        // Farther than from one soil to the next he only walks.
        let works = isAtWork && who.isUp && soil.holds(who.pos, 1.3)
        swing.approach(works ? 1 : 0, 3, dt)
        guard works else { if swing < 0.4 { who.letGo() }; return }
        beat += dt / 2.2
        if beat >= 1 { beat -= 1; hasThrown = false }
        let k = who.height / 1.73, h = who.heading
        func at(_ aside: Double, _ up: Double, _ ahead: Double) -> Point3 {
            Point3(x: who.pos.x + (cos(h) * aside + sin(h) * ahead) * k, y: who.y + up * k, z: who.pos.z + (sin(h) * aside - cos(h) * ahead) * k)
        }
        // Into the bag, out before him from left to right, and back again.
        let out = smoothstep(beat, 0.3, 0.62) - smoothstep(beat, 0.72, 1), angle = mix(-0.75, 1.15, out), far = 0.24 + 0.27 * sin(.pi * clamp(out))
        let hand = beat < 0.3 && out <= 0 ? at(-0.12, 0.95 - 0.04 * sin(.pi * beat / 0.3), 0.21) : at(0.04 + sin(angle) * (far + 0.1), 0.97 + 0.16 * out, 0.14 + cos(angle) * far)
        who.reach(false, to: hand, fingers: SIMD3(sin(h + angle), 0.05, -cos(h + angle)), palm: SIMD3(0, 1, 0), elbow: SIMD3(cos(h) * 0.5, -1, sin(h) * 0.5))
        who.reach(true, to: at(-0.25, 0.97, 0.15), fingers: SIMD3(cos(h), -0.2, sin(h)), palm: SIMD3(0, -1, 0))
        if beat > 0.46, !hasThrown {
            hasThrown = true
            for a in [-0.3, 0.25, 0.8] { seed.cast(from: hand, heading: h + a, count: 5, &dice) }
        }
    }

    private static let band = colorBytes(0xa88f66)
    /// Beside him, from the ground up, and before him.
    private func at(_ aside: Double, _ up: Double, _ ahead: Double, _ who: StagedPerson) -> Point3 {
        let k = who.height / 1.73, h = who.heading
        return Point3(x: who.pos.x + (cos(h) * aside + sin(h) * ahead) * k, y: who.y + up * k, z: who.pos.z + (sin(h) * aside - cos(h) * ahead) * k)
    }
    /// An open sack of seed at his left hip.
    var goods: [StageGood] {
        guard let who, who.isVisible, !who.posture.isLow else { return [] }
        return [StageGood("Feira / saco aberto", at: at(-0.235, 0.74, 0.05, who), Rotation3(yaw: -who.heading) * .aroundZ(0.12), scale: Float3(0.36, 0.44, 0.42))]
    }
    /// The band over the right shoulder that carries it, and the seed in the air.
    var cords: [CordSegment] {
        guard let who, who.isVisible, !who.posture.isLow else { return seed.cords }
        let shoulder = who.point(.shoulder), top = Point3(x: mix(shoulder.x, who.pos.x, 0.35), y: shoulder.y + 0.055, z: mix(shoulder.z, who.pos.z, 0.35))
        let way = [at(-0.24, 0.93, 0.13, who), at(-0.17, 1.02, 0.17, who), at(-0.04, 1.2, 0.165, who), top, at(0.02, 1.22, -0.14, who), at(-0.14, 1.03, -0.13, who), at(-0.24, 0.93, -0.03, who)]
        return seed.cords + zip(way, way.dropFirst()).map { CordSegment($0, $1, 0.011, color: Self.band) }
    }
}
