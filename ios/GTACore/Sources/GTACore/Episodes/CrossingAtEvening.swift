// Marcos 4:35-41, the scene code of mc-tempestade: the crew that comes over the plank, his sleep in the stern while others row, the water
// that comes in when the boat lies across the waves, the jar that throws it out again, and the calm after his word.
// The words are in ios/Dados/missoes/mc-tempestade.json, those who row in BoatCrew.swift.
//
// Uncertain: the text does not say from which beach they left, how far they had come, or what the cushion was. That he lay on the deck
// of the stern over the nets, with a sack of the boat under his head, follows what is known of the boats of this lake: the hull that was
// found at Ginosar in 1986 is about eight metres long. The wind comes from the west over the Arbel, as the sudden winds there do.
import Foundation

final class CrossingAtEvening: EpisodeScene {
    static let pier = Vec2(24.36, 355.6)
    /// In metres along the skiff: the place of the rower, his feet before the last thwart, and his heels when he lies there.
    private static let oars = 0.44, aft = -1.49, heels = -1.62
    /// Where the waves come from.
    static let windward = heading(from: Air.heading, to: Vec2(0, 0))
    /// Water in the hull that is worth a word, and the waves of the storm against those that the wind alone makes.
    private static let deep = 0.42, high = 3.4

    /// 0 at the oars, 1 before the last thwart; how far he sits and how far he lies.
    private var way = 0.0, sitting = 0.0, lying = 0.0
    /// Where he looks, clockwise from the bow.
    private var turned = 0.0
    /// Seconds with a hand on his shoulder.
    private var shaken = 0.0
    private var bailing = 0.0, bails = 0, lull = 0.0, clock = 0.0, nextWave = 1.4, hurry = 0.0, dice = SeededRandom(404), sprayed = 0.0
    /// How full the boat is, 0...1.
    private(set) var water = 0.0

    private var crew: BoatCrew? { game.episodes?.street(BoatCrew.self) }
    private var ride: BoatRide? { game.ride }
    private var isAfloat: Bool { ride?.pilot.phase == .free && ride?.others.active == nil }
    private var isStorm: Bool { (play.step.id == "temporal" || play.step.id == "acordar" || play.step.id == "ordem") && !has("ordem") }
    private func has(_ key: String) -> Bool { play.fact(key) == "sim" }
    private func note(_ key: String) { play.set(key, "sim") }
    /// What the scene wants of him now.
    private var isResting: Bool { play.step.id == "popa" ? has("popa") : play.step.id == "temporal" || play.step.id == "acordar" && !has("acordado") }
    private var isAft: Bool { isResting || play.step.id == "acordar" || play.step.id == "ordem" || play.step.id == "palavra" && !has("palavra") }

    // MARK: The steps

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        crew?.meet()
        if ["convite", "jarro", "embarcar"].contains(step.id) { fetchSkiff() }
        switch step.id {
        case "jarro":
            guard !isSudden, let crowd = play.group("povo") else { return }
            leave(crowd)
        case "embarcar", "largo", "popa", "temporal", "acordar", "ordem", "palavra":
            if let crowd = play.group("povo") { for p in crowd.members { stage.leave(p, isSudden: true) } }
            bed()
            crew?.muster(isSudden: isAfloat)
            if step.id == "temporal" { (clock, bails, water, lull) = (0, 0, 0.06, 0) }
            if isAfloat, isSudden { settle() }
            // Who stopped after the word finds the lake as it was left.
            if step.id == "palavra", isSudden { game.climate.held = .fair; game.climate.jump(to: .fair) }
        default: break
        }
    }
    /// They go home along the beach and up the lanes.
    private func leave(_ crowd: Gathering) {
        crowd.rest()
        let out = [Vec2(6, 326), Vec2(20, 303), Vec2(48.9, 292), Vec2(62, 322)]
        for (i, p) in crowd.members.enumerated() {
            p.watches = .nobody
            p.after(1.2 + 0.7 * Double(i % 8)) { [weak p] in
                guard let p else { return }
                p.hold(.rest)
                p.go(to: out[i % out.count], pace: 1.05 + 0.04 * Double(i % 5), within: 1.4)
                p.leavesAtGoal = true
            }
        }
    }
    /// He is where this step wants him.
    private func settle() { (way, sitting, lying, turned) = (isAft ? 1 : 0, 0, isResting ? 1 : 0, 0) }

    // MARK: Every frame

    override func update(_ dt: Double, _ step: EpisodeStep) {
        guard let ride, let crew else { return }
        switch step.id {
        case "convite", "jarro": return
        case "embarcar" where !isAfloat: crew.muster(isSudden: false); return
        default: break
        }
        if !crew.isMustered { crew.muster(isSudden: isAfloat) }
        guard isAfloat else { (way, sitting, lying, water) = (0, 0, 0, 0); (ride.berth, ride.isRowedForHim, crew.sea) = (nil, false, nil); return }
        move(dt, ride)
        orders(ride, crew)
        if isStorm { rage(dt, ride, crew, step) } else { crew.sea = has("ordem") || step.id == "palavra" ? 0.32 : nil; water = max(0, water - dt * 0.05) }
        if step.id == "acordar" { wake(dt, crew) }
        if step.id == "palavra", has("dito"), !has("palavra"), play.isQuiet, !game.care.isActive { note("palavra") }
        if hurry > 0 {
            // The sky opens within a few breaths, not within minutes.
            hurry -= dt
            game.climate.update(dt * 7, mayTurn: false)
        }
        if step.id == "ordem", game.lookIdle > 0.6 {
            // From his side, so that his hand and the waves are in one picture. The player may turn it back.
            game.yaw += turnBetween(game.yaw, Self.windward - 1.15) * (1 - exp(-1.7 * dt))
            game.pitch += (0.1 - game.pitch) * (1 - exp(-1.7 * dt))
        }
    }

    /// Along the boat, down on the thwart, on his back, and all that again the other way.
    private func move(_ dt: Double, _ ride: BoatRide) {
        let isUp = sitting <= 0 && lying <= 0, isOnWay = isAft && way < 1
        // Astern he turns round first, and again before he sits down, so that he looks along the boat.
        let face = isOnWay ? .pi : play.step.id == "ordem" ? turnBetween(ride.pilot.heading, Self.windward) : 0
        turned += clamp(turnBetween(turned, face), -3.2 * dt, 3.2 * dt)
        let isTurned = abs(turnBetween(turned, face)) < 0.5
        if isAft { if isTurned { way = min(1, way + dt / 2.6) } } else if isUp, isTurned { way = max(0, way - dt / 2.6) }
        if isResting, way >= 1 {
            if lying > 0 || sitting >= 1 { lying = min(1, lying + dt / 2.2) } else if isTurned { sitting = min(1, sitting + dt / 1.3) }
        } else if lying > 0 {
            lying = max(0, lying - dt / 1.5)
            sitting = 1
        } else { sitting = max(0, sitting - dt / 1.1) }
        guard way > 0 else { ride.berth = nil; return }
        let l = ease(lying), ahead = mix(Self.oars, mix(Self.aft, Self.heels, l), way)
        // Down from the boards of the rower, over the thwart and down again.
        let walked = ahead > -0.6 ? mix(0.407, 0.165, smoothstep(-ahead, -0.15, 0.25)) : 0.165
        let over = smoothstep(-ahead, 0.62, 0.86) - smoothstep(-ahead, 1.18, 1.42)
        var b = BoatRide.Berth(ahead: ahead, up: mix(max(walked, mix(0.165, 0.46, over)), 0.585, l))
        b.facing = turned
        (b.sit, b.seat, b.lie, b.sleeps) = (ease(sitting) * (1 - l), 0.445, l, lying >= 1)
        b.pace = way < 1 && isTurned ? 0.75 : 0
        ride.berth = b
    }
    /// Somebody kneels beside him and shakes him. He opens his eyes at what they say.
    private func wake(_ dt: Double, _ crew: BoatCrew) {
        guard has("chamado"), !has("acordado"), let m = crew.second, m.isStill, m.at.ahead < -2 else { return }
        shaken += dt
        if shaken > 0.6, !has("dormia") { note("dormia"); play.say([.verse("Mark.4.38", part: nil)]) }
        if shaken > 3.2 { note("acordado") }
    }

    /// Who does what in the boat.
    private func orders(_ ride: BoatRide, _ crew: BoatCrew) {
        let isFree = way > 0.72 || (ride.berth?.ahead ?? Self.oars) < -0.75
        if isAft && isFree { crew.rower?.go([BoatCrew.Spot(-0.05, 0.42, up: 0.36), BoatCrew.oars]) }
        let rows = crew.rower.map { $0.isStill && $0.at.up > 0.4 && $0.at.ahead > 0.4 } ?? false
        crew.rower?.task = rows && !has("ordem") ? .row : .none
        ride.isRowedForHim = rows && !has("ordem")
        let isAtWork = bailing > 0
        for m in [crew.second, crew.third].compactMap({ $0 }) { m.haste = isAtWork ? 1.35 : 0.8 }
        if isStorm, !has("chamado") {
            crew.second?.go([BoatCrew.Spot(-0.22, -0.6, facing: -.pi / 2)])
            crew.second?.task = .bail
            crew.third?.go([BoatCrew.Spot(1.36, 0.6, facing: .pi / 2)])
            crew.third?.task = .bail
        } else if isStorm {
            // Over the thwarts to him, and a hand on his shoulder.
            crew.second?.go([BoatCrew.Spot(-0.72, -0.56), BoatCrew.Spot(-1.02, -0.56, up: 0.46), BoatCrew.Spot(-1.5, -0.56), BoatCrew.Spot(-1.95, -0.54, up: 0.46), BoatCrew.Spot(-2.2, -0.54, facing: 2.1)])
            crew.second?.task = has("acordado") ? .none : .wake(ride.point(-2.86, 0.78, -0.17))
            crew.third?.task = .bail
        }
        if has("ordem") {
            // Nobody rows and nobody bails. They look at him.
            for m in crew.all { m.task = .none }
            crew.third?.go([BoatCrew.Spot(1.33, 0.48, facing: .pi, sits: true)])
        }
        if has("ordem"), !has("palavra") {
            crew.rower?.go([BoatCrew.Spot(0.44, 0.001, facing: .pi, up: 0.407)])
            crew.second?.go([BoatCrew.Spot(-2.2, -0.55, facing: 0.6)])
        }
        if has("palavra") {
            crew.rower?.go([BoatCrew.Spot(-0.05, 0.42, up: 0.36), BoatCrew.Spot(-0.56, 0.5, sits: true)])
            crew.second?.go([BoatCrew.Spot(-1.95, -0.54, up: 0.46), BoatCrew.Spot(-1.5, -0.56), BoatCrew.Spot(-1.02, -0.56, up: 0.46), BoatCrew.Spot(-0.56, -0.5, sits: true)])
        }
    }

    // MARK: Water and wind

    /// The waves turn the boat across, and across it takes them in.
    private func rage(_ dt: Double, _ ride: BoatRide, _ crew: BoatCrew, _ step: EpisodeStep) {
        crew.sea = Self.high
        clock += dt
        lull = max(0, lull - dt)
        let off = turnBetween(ride.pilot.heading, Self.windward), across = sin(off) * sin(off), force = min(1, game.climate.air.wind / 11) * (lull > 0 ? 0.45 : 1)
        let isPlaying = play.phase == .play
        if step.id == "temporal" {
            if isPlaying { ride.pilot.heading -= dt * force * (0.12 * sin(2 * off) + 0.035 * sin(clock * 0.61)) }
        } else {
            // From here on the rower keeps the bow against them by himself.
            ride.pilot.heading += dt * clamp(off, -0.25, 0.25)
        }
        if bailing > 0 { bailing -= dt; water -= dt * 0.075 }
        if step.id == "temporal" {
            water += dt * force * (0.011 + 0.05 * across)
            if water >= 1 { swamp() }
        } else { water += (0.62 - water) * (1 - exp(-0.1 * dt)) }
        water = clamp(water)
        if step.id == "temporal", isPlaying, water > Self.deep || clock > 24, !has("onda") {
            note("onda")
            play.say([.verse("Mark.4.37", part: nil)])
        }
        crest(dt, ride, across, force)
    }
    /// Too much of it. All throw out water, the boat comes free, and he can go on.
    private func swamp() {
        (water, lull, bailing, bails) = (0.8, 8, 4.4, bails + 1)
        play.say([.told("O barco afunda de lado! Larguem tudo e tirem água, todos!", voice: speaker("simao"))])
        game.did(.init(id: "ride:splash", at: ride.map { Vec2($0.pose.x, $0.pose.z) }, strength: 1))
    }
    /// Crests that come over the bow or, much more of them, over the side.
    private func crest(_ dt: Double, _ ride: BoatRide, _ across: Double, _ force: Double) {
        nextWave -= dt
        guard nextWave <= 0 else { return }
        nextWave = mix(2.3, 1.2, across) * (0.75 + 0.5 * dice.next())
        let off = turnBetween(ride.pilot.heading, Self.windward), side = sin(off), front = cos(off), down = Self.windward + .pi
        let at = abs(side) > 0.55 ? ride.point(1.8 * (dice.next() * 2 - 1), 0.72, side > 0 ? 0.95 : -0.95) : ride.point(front > 0 ? 3.2 : -3.4, 0.86, 0.2 * (dice.next() * 2 - 1))
        crew?.spray.burst(at: at, toward: down, speed: 3.4 * force, up: 2.6 * force, spread: 0.5, count: 26 + Int(26 * across), size: 0.021, wide: abs(side) > 0.55 ? 1.3 : 0.5)
        game.did(.init(id: "ride:splash", at: Vec2(at.x, at.z), strength: 0.55 + 0.4 * across))
    }

    private func bed() {
        stage.place(play.full("barco")) { [weak self] in
            guard let self, let ride = self.ride, ride.others.active == nil, distance(self.game.hero.pos, Vec2(ride.pose.x, ride.pose.z)) < 90 else { return [] }
            return Self.nest(ride) + self.pool(ride) + self.vessels(ride) + (self.crew?.spray.goods ?? [])
        }
    }
    /// Dry nets behind the last thwart, a mat over them, and the cushion on the deck of the stern.
    static func nest(_ ride: BoatRide) -> [StageGood] {
        let turn = ride.pose.rotation
        return [
            StageGood("Feira / monte de rede", at: ride.point(-2.12, 0.17), turn * Rotation3(yaw: .pi / 2), scale: Float3(0.62, 0.95, 0.5), tone: 0xd8c9a4),
            StageGood("Casa / mat", at: ride.point(-2.42, 0.555), turn * Rotation3(yaw: .pi / 2), scale: Float3(0.5, 0.5, 0.86), tone: 0xd9c39a),
            StageGood("Feira / saco", at: ride.point(-3.2, 0.6), turn, scale: Float3(0.42, 0.38, 0.78), tone: 0xfff2d6),
        ]
    }
    /// The water in the hull. It stays almost level while the boat rolls around it.
    private func pool(_ ride: BoatRide) -> [StageGood] {
        guard water > 0.02 else { return [] }
        let p = ride.pose, level = Rotation3(yaw: p.yaw) * .aroundZ(p.pitch * 0.45), up = 0.13 + 0.23 * water, half = 2.35 + 0.1 * water, wide = 0.7 + 0.16 * water
        let at = ride.point(0, up)
        return [StageGood("Bicho / Água", at: at, level, scale: Float3(Float(half / 0.15), 1, Float(wide / 0.15)), tone: 0x5d6664)]
    }
    /// The jar in the hands of those who bail, or on the boards beside the thwart.
    private func vessels(_ ride: BoatRide) -> [StageGood] {
        var out: [StageGood] = []
        for (i, m) in [crew?.second, crew?.third].compactMap({ $0 }).enumerated() {
            if let p = m.bucket {
                out.append(StageGood(i == 0 ? "Ofício / jar próximo" : "Poço / balde", at: Point3(x: p.x, y: p.y - 0.12, z: p.z), Rotation3(yaw: -m.heading) * .aroundX(-m.pour * 1.1), scale: Float3(0.72, 0.72, 0.72)))
            }
        }
        if out.isEmpty { out.append(StageGood("Ofício / jar próximo", at: ride.point(-1.2, 0.17, 0.55), ride.pose.rotation, scale: Float3(0.72, 0.72, 0.72))) }
        return out
    }

    // MARK: The button

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        guard isAfloat, play.isQuiet || step.id == "temporal" else { return [] }
        switch step.id {
        case "popa": return has("popa") ? [] : [SceneOffer("popa", "Entregar os remos", symbol: "hands.sparkles.fill")]
        case "temporal": return bailing <= 0 && lying >= 1 && water > 0.1 ? [SceneOffer("agua", "Tirar água", symbol: "drop.fill")] : []
        case "acordar": return has("chamado") || lying < 1 ? [] : [SceneOffer("chamar", "Acordar o Mestre", symbol: "bell.fill")]
        // Not on the way aft, when somebody goes on from here: his hands are taken until he stands in the stern.
        case "ordem": return has("ordem") || sitting > 0 || way < 1 || game.care.isActive ? [] : [SceneOffer("ordem", "Repreender o vento e o mar", symbol: "hand.raised.fill")]
        case "palavra": return has("palavra") || way < 1 || game.care.isActive ? [] : [SceneOffer("palavra", "Falar aos seus", symbol: "text.bubble.fill")]
        default: return []
        }
    }

    override func took(_ offer: String, _ step: EpisodeStep) {
        switch offer {
        case "popa": note("popa")
        case "agua":
            (bailing, bails) = (2.4, bails + 1)
        case "chamar": note("chamado")
        case "ordem": command()
        case "palavra": speak()
        default: break
        }
    }

    private func command() {
        guard ride != nil else { return }
        var plan = Care.Plan(.command, hold: 4.6)
        plan.gaze = far(Self.windward, 3.4)
        plan.onTouch = { [weak self] in
            guard let self, !self.has("ordem") else { return }
            self.note("ordem")
            self.play.say([.verse("Mark.4.39", part: nil)])
            self.game.climate.held = .fair
            (self.hurry, self.bailing) = (9, 0)
        }
        game.care(plan)
    }
    private func speak() {
        guard let ride else { return }
        var plan = Care.Plan(.teach, hold: 4.4)
        plan.gaze = ride.point(0.5, 1.5)
        plan.onTouch = { [weak self] in
            guard let self, !self.has("dito") else { return }
            self.note("dito")
            self.play.say([.verse("Mark.4.40", part: nil), .verse("Mark.4.41", part: nil)])
        }
        game.care(plan)
    }
    private func far(_ heading: Double, _ up: Double) -> Point3 {
        let p = game.hero.pos
        return Point3(x: p.x + sin(heading) * 60, y: up, z: p.z - cos(heading) * 60)
    }
    /// Who says it, when he is in the boat. Otherwise it is told.
    private func speaker(_ name: String) -> String? { game.calling?.present.contains { $0.name.rawValue == name && $0.errand?.isAboard == true } == true ? name : nil }

    // MARK: When a step is done

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        case "embarcar": return isAfloat && crew?.isAboard == true
        case "popa": return has("popa") && lying >= 1 && crew?.rower?.task == .row
        case "temporal": return clock >= 40 && bails >= 3 && bailing <= 0 && has("onda") && play.isQuiet
        case "acordar": return has("acordado") && sitting <= 0 && lying <= 0 && play.isQuiet
        case "ordem": return has("ordem") && !game.care.isActive && game.climate.air.wind < 5 && game.climate.swell < 0.6 && play.isQuiet
        case "palavra": return has("palavra") && way <= 0 && crew?.isAboard == true
        default: return nil
        }
    }

    // MARK: What the panel says

    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "embarcar": return pier
        case "largo": return isAfloat ? nil : pier
        case "temporal":
            guard isAfloat, let ride else { return pier }
            // The mark lies where the bow belongs.
            return Vec2(ride.pose.x + sin(Self.windward) * 60, ride.pose.z - cos(Self.windward) * 60)
        case "popa", "acordar", "ordem", "palavra": return isAfloat ? nil : pier
        default: return nil
        }
    }
    /// Where he boards, wherever he has left the boat.
    private var pier: Vec2 { ride?.strayed?.at ?? Self.pier }
    override func hint(_ step: EpisodeStep) -> String? {
        let isOut = ["largo", "popa", "temporal", "acordar", "ordem", "palavra"].contains(step.id)
        if isOut || step.id == "embarcar", let back = ride?.strayed?.hint { return back }
        if isOut && ride?.pilot.phase == .tied { return "Embarque outra vez no segundo cais." }
        switch step.id {
        case "embarcar": return ride?.pilot.phase == .board ? "Eles sobem pela prancha, um de cada vez." : nil
        case "temporal":
            guard isAfloat, let ride else { return nil }
            let across = abs(sin(turnBetween(ride.pilot.heading, Self.windward))) > 0.6, full = Int((water * 10).rounded()) * 10
            return "Água no barco: \(full)%. " + (across ? "De lado, a onda entra. Vire a proa contra o vento." : "A proa corta as ondas. Segure assim.")
        default: return nil
        }
    }

    override func closed() {
        ride?.berth = nil
        ride?.isRowedForHim = false
        crew?.release()
        stage.place(play.full("barco"), nil)
    }

    /// The nets and the cushion stay in the stern.
    override class func remains(_ game: GameSimulation) {
        game.stage?.place("mc-tempestade/ninho") { [weak game] in
            guard let game, let ride = game.ride, distance(game.hero.pos, Vec2(ride.pose.x, ride.pose.z)) < 60 else { return [] }
            return nest(ride)
        }
    }
}
