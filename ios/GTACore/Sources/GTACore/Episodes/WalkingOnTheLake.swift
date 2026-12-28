// Marcos 6:45-52, the scene code of mc-sobre-o-mar: the boat with its crew, which rows against the wind all night, the light that
// is seen from the hill, and the way over the water. The rest is in ios/Dados/missoes/mc-sobre-o-mar.json.
//
// The wind of the game blows from the west, so the boat fights for the western shore. The text names Bethsaida, and says
// nothing about the direction of the wind.
import Foundation

final class WalkingOnTheLake: EpisodeScene {
    /// One of the boats of the lake that belong to nobody, with its sail tied up.
    static let boat = 10
    private static let plan = Fleet.plans[boat], deck = 0.176
    /// Where each of them stands in the hull, from the stern to the bow, and to starboard. The first two row.
    private static let posts = [(x: 1.15, z: 0.0), (x: -1.8, z: 0.0), (x: 2.75, z: 0.12), (x: -2.8, z: -0.1)]
    /// Over the stern into the boat, and over the bow on the other shore.
    private static let stern = (x: -1.5, z: 1.5), bow = (x: 2.1, z: 1.4)

    /// One of those in the boat: one of the four, or somebody of the stage where they have no bodies.
    private final class Mate {
        enum Way { case ashore, toHull, waiting(Double), over(Point3, Point3, Double), along, atPost, toBow, down(Point3, Point3, Double), toLand(Vec2), landed }
        let post: Int
        weak var friend: Disciple?
        weak var person: StagedPerson?
        let errand: Errand
        var way = Way.ashore
        /// On land and in the air, in the world. On the boards, in the frame of the hull.
        var at = Point3(x: 0, y: 0, z: 0), heading = 0.0, spot = (x: 0.0, z: 0.0)
        var place: () -> (at: Point3, heading: Double) = { (Point3(x: 0, y: 0, z: 0), 0) }

        init(_ post: Int, _ friend: Disciple?, _ person: StagedPerson?) {
            (self.post, self.friend, self.person) = (post, friend, person)
            var ask: () -> (at: Point3, heading: Double) = { (Point3(x: 0, y: 0, z: 0), 0) }
            errand = Errand(.held { ask() })
            ask = { [unowned self] in self.place() }
        }
        var isAboard: Bool {
            switch way {
            case .along, .atPost, .toBow: return true
            default: return false
            }
        }
        var isAtPost: Bool { if case .atPost = way { return true } else { return false } }
        var isLed: Bool {
            switch way {
            case .ashore, .landed: return false
            default: return true
            }
        }
        var side: Double { post % 2 == 0 ? 1 : -1 }
    }
    private var crew: [Mate] = []
    /// The boat, while nobody of the player is at its helm.
    private var at = Vec2(0, 0), heading = 0.0, pace = 0.0, stroke = 0.0, effort = 0.0, wet = [false, false, false, false]
    /// Where it rests, and where it flees to.
    private var berth = Vec2(0, 0), refuge: Vec2?
    private var clock = 0.0, sent = -1.0, looked = -1.0, hurry = 0.0, trouble: String?
    private var hasSaid = false, hasBoarded = false, isGoing = false

    // MARK: Places

    private func spot(_ name: String) -> Vec2 { play.place(name)! }
    private var sea: Vec2 { spot("barco-no-mar") }
    /// Into the wind, to the other shore.
    private var windward: Double { GTACore.heading(from: sea, to: spot("praia-do-oeste")) }
    private var hull: HullFrame { HullFrame(game.fleet.indices.contains(Self.boat) ? game.fleet[Self.boat] : BoatPose(x: at.x, y: 0, z: at.z, yaw: .pi / 2 - heading, pitch: 0, roll: 0), Self.plan.scale) }
    private var isSteering: Bool { game.ride?.others.active?.id == Self.boat }

    // MARK: Beginning

    override func began(_ step: EpisodeStep, isSudden: Bool) {
        (looked, hurry, trouble, hasSaid) = (-1, 0, nil, false)
        if crew.isEmpty { muster() }
        guard isSudden else { return }
        let start = spot("barco-na-praia"), n = play.number, k = n == 1 ? 0 : n == 2 ? 0.35 : n == 3 ? 0.6 : 1
        let last = n == 10 ? spot("praia-do-oeste") : Vec2(mix(start.x, sea.x, k), mix(start.z, sea.z, k))
        (at, berth, refuge, pace, isGoing) = (last, last, nil, 0, n == 2 || n == 3)
        heading = n == 1 ? GTACore.heading(from: start, to: sea) : n < 4 ? GTACore.heading(from: at, to: sea) : windward
        game.ride?.others.put(Self.boat, at: at, heading: heading)
        if n > 1 { for m in crew { m.way = .atPost; (m.spot.x, m.spot.z) = Self.posts[m.post]; hold(m) } }
        if n > 2 { scatter() }
        for house in play.state.done { if let g = play.group("casa-" + house) { for p in g.members { stage.leave(p, isSudden: true) } } }
    }

    /// The four where they have bodies, and as many others as the oars still need.
    private func muster() {
        let four = [Disciple.Name.simao, .andre, .joao, .tiago].compactMap { n in game.calling?.present.first { $0.name == n } }
        crew = four.enumerated().map { Mate($0, $1, nil) }
        for i in 1...2 {
            guard let p = play["remador-\(i)"] else { continue }
            if crew.count < 2 { crew.append(Mate(crew.count, nil, p)) } else { stage.leave(p, isSudden: true) }
        }
        for m in crew { m.place = { [weak self, unowned m] in self?.place(of: m) ?? (m.at, m.heading) } }
    }
    /// The people of the shore have gone home.
    private func scatter() {
        for name in ["avo", "pai", "tecela"] {
            if let p = play[name] { stage.leave(p, isSudden: true) }
            if let g = play.group("casa-" + name) { for p in g.members { stage.leave(p, isSudden: true) } }
        }
    }

    // MARK: Those in the boat

    private func place(of m: Mate) -> (at: Point3, heading: Double) {
        guard m.isAboard else { return (m.at, m.heading) }
        return (hull.world(Point3(x: m.spot.x, y: Self.deck, z: m.spot.z)), .pi / 2 - hull.pose.yaw + m.heading)
    }
    /// From now on the scene moves him.
    private func hold(_ m: Mate) {
        if m.isAboard { m.heading = 0 }
        m.friend?.errand = m.errand
        m.person?.stop()
        m.person?.isCarried = true
        m.person?.faces = .nobody
    }
    private func release(_ m: Mate) {
        guard m.isLed else { return }
        m.way = .landed
        (m.errand.isAboard, m.errand.isOnFoot, m.errand.leap) = (false, false, nil)
        if m.friend?.errand === m.errand { m.friend?.errand = nil }
        if let p = m.person { p.isCarried = false; p.letGo(); p.place(at: Vec2(m.at.x, m.at.z), heading: m.heading) }
    }

    /// One step along the ground or through the shallows, around him.
    private func tread(_ m: Mate, to goal: Vec2, _ speed: Double, _ dt: Double) -> Bool {
        let p = Vec2(m.at.x, m.at.z), d = distance(p, goal)
        if d < 0.12 { return true }
        var x = p.x + (goal.x - p.x) / d * min(d, speed * dt), z = p.z + (goal.z - p.z) / d * min(d, speed * dt)
        for o in [game.hero.pos] + crew.filter({ $0 !== m && !$0.isAboard }).map({ Vec2($0.at.x, $0.at.z) }) {
            let gap = max(0.01, hypot(x - o.x, z - o.z))
            // To one side of him, and on.
            if gap < 0.7 { let k = min(0.7 - gap, 2.2 * dt) / gap, dx = x - o.x, dz = z - o.z; x += (dx + dz * 0.8) * k; z += (dz - dx * 0.8) * k }
        }
        m.heading += clamp(turnBetween(m.heading, GTACore.heading(from: p, to: goal)), -4 * dt, 4 * dt)
        m.at = Point3(x: x, y: game.world.floor(x, z), z: z)
        return false
    }
    private func fly(_ a: Point3, _ b: Point3, _ u: Double, _ rise: Double) -> Point3 {
        Point3(x: mix(a.x, b.x, u), y: mix(a.y, b.y, u) + 4 * rise * u * (1 - u), z: mix(a.z, b.z, u))
    }

    /// Everybody goes on with what he is doing.
    private func lead(_ m: Mate, _ dt: Double, _ f: HullFrame) {
        var foot = 0.0
        m.errand.leap = nil
        m.errand.gesture = nil
        switch m.way {
        case .ashore, .landed: return
        case .toHull:
            let to = f.world(Point3(x: Self.stern.x, y: 0, z: Self.stern.z * m.side))
            foot = 1.5
            if tread(m, to: Vec2(to.x, to.z), foot, dt) { m.way = .waiting(clock) }
        case .waiting:
            // One after the other over the rail.
            m.heading += clamp(turnBetween(m.heading, .pi / 2 - f.pose.yaw - m.side * .pi / 2), -3 * dt, 3 * dt)
            if crew.contains(where: { if case .over = $0.way { return true } else { return false } }) || crew.contains(where: { $0.isAboard && !$0.isAtPost && abs($0.spot.x - Self.stern.x) < 0.7 }) { break }
            m.way = .over(m.at, f.world(Point3(x: Self.stern.x, y: Self.deck, z: 0.2 * m.side)), clock)
        case .over(let a, let b, let since), .down(let a, let b, let since):
            let u = min(1, (clock - since) / 0.84), isUp = b.y > a.y, rise = isUp ? 0.92 : 0.7
            m.at = fly(a, b, u, rise)
            m.errand.leap = (smoothstep(u, 0, 0.12), (b.y - a.y + 4 * rise * (1 - 2 * u)) / 0.84)
            if u < 1 { break }
            m.errand.leap = nil
            if isUp {
                (m.way, m.spot, m.heading) = (.along, (Self.stern.x, 0.2 * m.side), 0)
                game.ride?.others.pool[Self.boat]?.heel(-9 * m.side)
            } else {
                game.touches.append((m.at.x, m.at.z, 0.6, 0))
                m.way = .toLand(land(for: m))
            }
        case .along, .toBow:
            var isBow = false
            if case .toBow = m.way { isBow = true }
            let to = isBow ? (x: Self.bow.x, z: 0.2 * m.side) : Self.posts[m.post], d = hypot(to.x - m.spot.x, to.z - m.spot.z)
            foot = 0.8
            if d > 0.03 {
                let k = min(1, foot * dt / d)
                m.spot = (m.spot.x + (to.x - m.spot.x) * k, m.spot.z + (to.z - m.spot.z) * k)
            } else if !isBow { m.way = .atPost } else if !crew.contains(where: { if case .down = $0.way { return true } else { return false } }) {
                let from = f.world(Point3(x: m.spot.x, y: Self.deck, z: m.spot.z)), out = f.world(Point3(x: Self.bow.x, y: 0, z: Self.bow.z * m.side))
                (m.at, m.heading) = (from, .pi / 2 - f.pose.yaw + m.side * 1.2)
                m.way = .down(from, Point3(x: out.x, y: game.world.floor(out.x, out.z), z: out.z), clock)
            }
        case .atPost: break
        case .toLand(let goal):
            foot = 1.3
            if tread(m, to: goal, foot, dt) { release(m); return }
        }
        m.errand.isOnFoot = foot > 0
        m.errand.isAboard = m.isAboard
        let isRowing = m.isAtPost && m.post < 2
        if isRowing { m.errand.gesture = HandGesture(reach: 0.52, lift: 0.25, oars: [wrist(-1), wrist(1)]) }
        let hero = Point3(game.hero.pos, y: game.motion.y + 1.6), sees = play.number >= 7 || m.isAtPost && isSteering
        m.errand.gaze = m.isAtPost && sees && !(isRowing && effort > 0.5) ? hero : nil
        if let p = m.person {
            let q = place(of: m)
            p.carry(to: Vec2(q.at.x, q.at.z), y: q.at.y, heading: q.heading, speed: foot, dt)
            p.watches = m.errand.gaze == nil ? .nobody : .hero
            if isRowing {
                let ahead = f.turn.turning(Point3(x: 1, y: 0, z: 0))
                for side in [-1.0, 1] { p.reach(side < 0, to: f.world(palm(m, side)), fingers: SIMD3(0, -1, 0), palm: SIMD3(ahead.x, 0, ahead.z), elbow: SIMD3(0, -1, 0)) }
            } else { p.letGo() }
        }
    }
    /// Beside the place where he goes ashore.
    private func land(for m: Mate) -> Vec2 {
        let p = spot("areia"), a = 0.4 + 1.5 * Double(m.post)
        return stage.ground.standing(near: Vec2(p.x + 2.6 * cos(a), p.z + 2.6 * sin(a)))
    }

    // MARK: The oars

    /// His wrist in his own frame, as at the helm of any boat.
    private func wrist(_ side: Double) -> Point3 {
        let lift = effort * (0.5 + 0.5 * sin(stroke))
        return Point3(x: side * (0.187 + 0.021 * lift), y: 1.094 + 0.227 * lift, z: -0.335 + 0.115 * cos(stroke) * effort)
    }
    private func palm(_ m: Mate, _ side: Double, _ f: HullFrame? = nil) -> Point3 {
        let w = wrist(side), s = Self.plan.scale
        // Where the hand of his body is in this frame, unless he is far away and moves less often.
        if let f, let hands = m.friend?.body.points.oars, hands.count == 2 {
            let p = f.local(hands[side < 0 ? 0 : 1]), x = m.spot.x - w.z / s
            if hypot(p.x - x, p.z - m.spot.z - w.x / s) < 0.3 { return p }
        }
        return Point3(x: m.spot.x - w.z / s, y: Self.deck + (w.y - 0.031) / s, z: m.spot.z + w.x / s)
    }
    private func row(_ f: HullFrame) {
        game.crewGear = []
        let reach = Fleet.hull(0, 1, 1).z, size = Float3(repeating: Float(f.scale))
        for m in crew where m.isAtPost && m.post < 2 {
            let x = Self.posts[m.post].x + 0.493, narrow = Fleet.hull(x / (Fleet.length / 2), 1, 1).z / reach
            game.crewGear.append(.init(shape: .forks, at: f.world(Point3(x: x - 0.093, y: 0, z: 0)), turn: f.turn, scale: size * Float3(1, 1, Float(narrow))))
            for side in [-1.0, 1] {
                let hand = palm(m, side, f), pin = Point3(x: x, y: 1.066, z: 0.971 * narrow * side), way = (pin - hand).unit
                let feather = smoothstep(-sin(stroke), 0.02, 0.87) * effort * side * 1.16
                game.crewGear.append(.init(shape: .oar, at: f.world(hand), turn: f.turn * PierTools.aim(way, feather), scale: Float3(1, 1, 1)))
                // A ring where the blade goes in.
                let tip = f.world(hand + way * (Oars.shaft / f.scale)), i = m.post * 2 + (side > 0 ? 1 : 0), isIn = tip.y < game.waterHeight(tip.x, tip.z)
                if isIn && !wet[i] && effort > 0.3 { game.touches.append((tip.x, tip.z, 0.4, 0)) }
                wet[i] = isIn
            }
        }
    }

    // MARK: Every frame

    override func update(_ dt: Double, _ step: EpisodeStep) {
        clock += dt
        let f = hull
        for m in crew { lead(m, dt, f) }
        row(f)
        move(dt, step)
        light(f)
        // From the first step on the water until he sits in the boat.
        if isSteering, play.number >= 6 { hasBoarded = true }
        if (6...9).contains(play.number), !hasBoarded { game.lakeHold = .yes } else if case .yes = game.lakeHold { game.lakeHold = .no }
        guard play.phase == .play else { return }
        // Face to face with them while he speaks.
        if game.care.isActive, step.id == "barco" || step.id == "falar" { game.hero.heading += turnBetween(game.hero.heading, GTACore.heading(from: game.hero.pos, to: at)) * (1 - exp(-5 * dt)) }
        switch step.id {
        case "ver" where looked >= 0: looked += dt
        case "andar": walk(dt)
        // Whoever climbs aboard without a word says it there.
        case "falar" where isSteering && play.isQuiet: speak()
        case "terra": disembark(f)
        default: break
        }
    }

    /// The boat without him at the helm.
    private func move(_ dt: Double, _ step: EpisodeStep) {
        if isSteering, let p = game.ride?.others.active {
            // He holds the tiller and they row.
            (at, heading, berth, refuge) = (Vec2(p.x, p.z), p.heading, Vec2(p.x, p.z), nil)
            effort.approach(abs(p.speed) > 0.3 ? 0.8 : 0, 3, dt)
            stroke = (stroke + dt * (2.1 + 0.45 * abs(p.speed))).truncatingRemainder(dividingBy: 2 * .pi)
            return
        }
        let n = play.number
        // They leave as soon as the last of them stands in his place.
        if n == 1, sent >= 0, crew.allSatisfy(\.isAtPost) { isGoing = true }
        var goal: Vec2?, speed = 2.3
        if isGoing { goal = sea } else if let refuge { (goal, speed) = (refuge, 2.5) } else if n == 10, !crew.isEmpty, crew.contains(where: \.isAtPost), !isSteering, isTooDeep(hull) { (goal, speed) = (spot("praia-do-oeste"), 1.2) }
        if let to = goal {
            let left = distance(at, to), turn = turnBetween(heading, GTACore.heading(from: at, to: to))
            heading += clamp(turn, -0.5 * dt, 0.5 * dt)
            pace.approach(min(speed, 0.25 + left * 0.5) * max(0.15, cos(turn)), 1.4, dt)
            at = Vec2(at.x + sin(heading) * pace * dt, at.z - cos(heading) * pace * dt)
            berth = at
            effort.approach(1, 3, dt)
            if left < 0.8 { if isGoing { isGoing = false } else { refuge = nil } }
        } else {
            // Night and wind: they pull, and stay where they are.
            let isStruggling = (2...6).contains(n) && !(n == 6 && play.phase == .after)
            pace.approach(0, 1.5, dt)
            effort.approach(isStruggling ? 1 : 0, 2, dt)
            if isStruggling { heading += clamp(turnBetween(heading, windward + 0.05 * sin(clock * 0.43)), -0.3 * dt, 0.3 * dt) }
            let along = effort * (0.24 * sin(stroke - 0.7) + 0.5 * sin(clock * 0.31))
            at = Vec2(berth.x + sin(heading) * along, berth.z - cos(heading) * along)
        }
        stroke = (stroke + dt * 2.9 * (0.25 + 0.75 * effort)).truncatingRemainder(dividingBy: 2 * .pi)
        game.ride?.others.put(Self.boat, at: at, heading: heading)
    }

    /// A lamp near the bow, which is all that is seen from the land.
    private func light(_ f: HullFrame) {
        let isLit = play.number >= 3 && game.life.period != .morning, p = f.world(Point3(x: 1.98, y: Self.deck, z: -0.42))
        stage.lamp("barco/luz", at: isLit ? Vec2(p.x, p.z) : nil, y: p.y, heading: heading)
    }

    // MARK: On the lake

    private func walk(_ dt: Double) {
        let hero = game.hero.pos, d = distance(hero, at)
        if game.motion.onLake, !hasSaid, game.world.floor(hero.x, hero.z) < -0.35 {
            hasSaid = true
            play.say([.verse("Mark.6.48", part: "Então, perto da quarta vigília da noite, veio a eles andando sobre o mar, e queria passar por eles.")])
        }
        // Somebody runs towards them over the water in the dark.
        hurry = game.pace > 3.2 && d < 36 && refuge == nil ? hurry + dt : 0
        guard hurry > 0.6 else { if trouble != nil, refuge == nil, game.pace < 2.6, d < 26 { trouble = nil }; return }
        hurry = 0
        var to = Vec2(at.x + (at.x - hero.x) / max(1, d) * 22, at.z + (at.z - hero.z) / max(1, d) * 22)
        let away = distance(to, sea)
        if away > 48 { to = Vec2(sea.x + (to.x - sea.x) / away * 48, sea.z + (to.z - sea.z) / away * 48) }
        if game.world.floor(to.x, to.z) > -1.4 { to = sea }
        refuge = to
        if trouble == nil { play.say([.told("Tem alguém ali fora! Remem, remem!", voice: "joao")]) }
        trouble = "Eles se assustaram e remaram para longe. Vá devagar, sem correr."
    }

    // MARK: On the other shore

    private func isTooDeep(_ f: HullFrame) -> Bool {
        let p = f.world(Point3(x: Self.bow.x, y: 0, z: Self.bow.z))
        return game.world.floor(p.x, p.z) < -0.75 && distance(at, spot("praia-do-oeste")) > 0.8
    }
    /// Once he has left the boat, they follow him.
    private func disembark(_ f: HullFrame) {
        guard !isSteering, game.ride?.isActive != true, !isTooDeep(f) else { return }
        // The one at the bow first.
        for post in [2, 0, 1, 3] {
            guard let m = crew.first(where: { $0.post == post }), m.isAtPost else { continue }
            if crew.contains(where: { if case .toBow = $0.way { return true } else { return false } }) { return }
            m.way = .toBow
            return
        }
    }

    // MARK: What the player does

    override func offers(_ step: EpisodeStep) -> [SceneOffer] {
        switch step.id {
        case "barco" where sent < 0 && distance(game.hero.pos, spot("beira")) < 9: return [SceneOffer("barco", "Mandar que subam no barco", symbol: "hand.point.right.fill")]
        case "ver" where looked < 0: return [SceneOffer("olhar", "Olhar para o lago", symbol: "eye.fill")]
        // First what they saw and cried, then his word.
        case "falar" where !hasSaid && play.isQuiet: return [SceneOffer("falar", "Falar com eles", symbol: "hand.raised.fill")]
        default: return []
        }
    }
    override func took(_ offer: String, _ step: EpisodeStep) {
        if offer == "olhar" {
            looked = 0
            play.say([.verse("Mark.6.48", part: "E viu que se cansavam muito remando, porque o vento lhes era contrário.")])
            return
        }
        let speaks = offer == "falar"
        var plan = Care.Plan(speaks ? .bless : .command, for: nil, hold: speaks ? 4.2 : 2.2)
        plan.gaze = Point3(at, y: speaks ? 1.5 : 1)
        plan.onTouch = { [weak self] in if speaks { self?.speak() } else { self?.send() } }
        _ = game.care(plan)
    }
    private func speak() {
        guard !hasSaid else { return }
        hasSaid = true
        play.say([.verse("Mark.6.50", part: "Então logo falou com eles, dizendo: Tende coragem! Sou eu, não tenhais medo.")])
    }
    private func send() {
        guard sent < 0 else { return }
        sent = clock
        play.say([.verse("Mark.6.45", part: nil)])
        for m in crew {
            let from = m.friend.map(\.place) ?? m.person.map { Point3($0.pos, y: $0.y) } ?? m.at
            (m.at, m.heading, m.way) = (from, m.friend?.heading ?? m.person?.heading ?? 0, .toHull)
            hold(m)
        }
    }

    override func touched(_ name: String, _ step: EpisodeStep) {
        guard step.id == "despedir", let g = play.group("casa-" + name), let to = play.place(["avo": "estrada-1", "pai": "estrada-2"][name] ?? "estrada-3") else { return }
        // The whole house goes with the one who spoke.
        g.rest()
        for (i, p) in g.members.enumerated() {
            p.watches = .nobody
            p.after(1.4 + 0.5 * Double(i)) { [weak p, unowned stage] in
                p?.go(to: stage.ground.standing(near: Vec2(to.x + 1.4 * sin(Double(i) * 2.4), to.z + 1.4 * cos(Double(i) * 2.4))), pace: 1.1 + 0.04 * Double(i % 4), within: 0.8)
                p?.leavesAtGoal = true
            }
        }
    }

    override func isDone(_ step: EpisodeStep) -> Bool? {
        switch step.id {
        // Nobody waits for the boat to come out of sight.
        case "barco": return crew.isEmpty ? sent >= 0 && play.isQuiet : sent >= 0 && isGoing && distance(at, spot("barco-na-praia")) > 9 && play.isQuiet
        case "ver": return looked > Self.glide * 2 + Self.gazes && play.isQuiet
        case "andar": return isSteering || refuge == nil && distance(game.hero.pos, at) < 17 && game.pace < 3.2 && hasSaid && play.isQuiet
        case "falar": return hasSaid && !game.care.isActive && play.isQuiet
        case "subir": return isSteering
        // All of them set foot on it.
        case "terra": return distance(game.hero.pos, spot("areia")) < 5 && !game.motion.wet && crew.allSatisfy { !$0.isLed }
        default: return nil
        }
    }
    override func goal(_ step: EpisodeStep) -> Vec2? {
        switch step.id {
        case "ver", "andar", "falar", "subir": return at
        case "margem": return isSteering ? nil : at
        default: return nil
        }
    }
    override func hint(_ step: EpisodeStep) -> String? {
        switch step.id {
        case "andar": return trouble
        case "margem": return isSteering ? nil : "Volte para o barco, encoste nele e toque em Subir."
        default: return nil
        }
    }
    override func ended(_ step: EpisodeStep) {
        // The wind lies down as he comes aboard.
        if step.id == "subir" { game.climate.held = .fair }
    }

    // MARK: From the hill

    private static let glide = 3.4, gazes = 7.0
    /// His eyes go out over the lake to them, and come back.
    override var senses: SceneSenses {
        guard play.step.id == "ver", play.phase == .play, looked >= 0, looked < Self.glide * 2 + Self.gazes else { return SceneSenses() }
        let k = looked < Self.glide ? looked / Self.glide : clamp((Self.glide * 2 + Self.gazes - looked) / Self.glide), s = k * k * k * (k * (6 * k - 15) + 10)
        let hero = game.hero.pos, look = GTACore.heading(from: hero, to: berth), eyes = Point3(x: hero.x + sin(look) * 0.5, y: game.motion.y + 1.72, z: hero.z - cos(look) * 0.5)
        // Before the bow, to one side, near the water.
        let turn = windward + 0.62 + 0.05 * (looked - Self.glide) / Self.gazes, there = Point3(x: berth.x + sin(turn) * 12.5, y: 2.35, z: berth.z - cos(turn) * 12.5)
        let boat = Point3(x: berth.x, y: 1.25, z: berth.z)
        return SceneSenses(eye: CameraPose(eye: eyes.toward(there, s), target: boat, fov: mix(34, 32, s)))
    }

    // MARK: Leaving

    override func closed() {
        game.crewGear = []
        stage.lamp("barco/luz", at: nil)
        game.lakeHold = game.motion.onLake ? .untilLand : .no
        for m in crew {
            // Ashore he goes on with him. Out on the lake he stays behind and comes along the shore.
            let isFar = m.isAboard || m.isLed && game.world.floor(m.at.x, m.at.z) < -0.7
            release(m)
            guard isFar else { continue }
            if let p = m.person { stage.leave(p, isSudden: true) }
            if let d = m.friend { d.isAway = true; game.isAwaited = true }
        }
        crew = []
    }
    /// The boat lies where they came ashore, unless he has taken it somewhere else.
    override class func remains(_ game: GameSimulation) {
        guard let book = game.episodes?["mc-sobre-o-mar"], let to = book.at("praia-do-oeste"), let boats = game.ride?.others, boats.pool[boat] == nil else { return }
        boats.put(boat, at: to, heading: GTACore.heading(from: book.at("barco-no-mar") ?? to, to: to))
    }
}
