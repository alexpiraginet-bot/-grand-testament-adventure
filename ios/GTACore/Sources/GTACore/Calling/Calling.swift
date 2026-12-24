// "Pescadores de gente": the two callings of Mark 1:16–20 as one scene. Simão and André throw the net in the shallows, Tiago and
// João mend theirs in the boat with their father and the hired men. When they are called they leave what they have in their
// hands, run to him through the water and go with him from then on. Who is called and when comes from the mission alone.
import Foundation

public final class Calling {
    /// What the rest of the game answers.
    struct Ground {
        var floor: (Double, Double) -> Double
        var bed: (Double, Double) -> Double
        var wave: (Double, Double) -> Double
        var move: (_ from: Vec2, _ dx: Double, _ dz: Double, _ y: Double) -> Vec2
        var isBlocked: (Double, Double) -> Bool
        /// Height of the waves now, 1 in the breeze.
        var chop: () -> Double = { 1 }
        /// People in the street near a place.
        var others: (Vec2) -> [Vec2] = { _ in [] }
    }
    struct Hero { var pos: Vec2, y, heading: Double, isWalking: Bool }

    public private(set) var friends: [Disciple] = []
    public let boat: ZebedeeBoat, own: ZebedeeBoat
    var boats: [ZebedeeBoat] { [boat, own] }
    let shallows: CallingStage, beach: CallingStage
    let ground: Ground
    private let family: BoatFamily?
    private(set) var round = CastRound(), splash = RingSplash()
    private(set) var trail = HeroTrail()
    private var lead = 0.0, heroVelocity = Vec2(0, 0), lastHero: Vec2?
    private var time = 0.0, isPlaced = false, callAge = 99.0
    /// The ways between the houses, for somebody who is sent alone.
    var mesh: WalkMesh?
    /// Water that they moved in this frame.
    var strike: (_ x: Double, _ z: Double, _ power: Double, _ age: Double) -> Void = { _, _, _, _ in }
    private(set) var mended: [CordSegment] = [], nets: [CordSegment] = []

    init(_ world: Cafarnaum, catalog: PersonCatalog?, _ ground: Ground) {
        self.ground = ground
        let meta = world.terrain.meta, points = meta.points
        func stage(_ p: [Double]) -> CallingStage { let at = WorldMeta.point(p); return CallingStage(world.terrain, at: at, tangent: meta.shoreline(at: at)) }
        (shallows, beach) = (stage(points.simao), stage(points.barco_margem))
        boat = ZebedeeBoat(world.terrain, beach)
        // Its bow out in the lake towards the two, clear of the net.
        own = ZebedeeBoat(world.terrain, shallows, aside: 6.3, turn: .pi + 0.54)
        family = catalog.map { BoatFamily($0) }
    }

    /// Gives one of them his body.
    func add(_ name: Disciple.Name, _ model: SkinnedModel, walks: WalkLibrary? = nil, terrain: Terrain) {
        var wake = SwimWake(terrain) { [ground] in lakeSurface($0, $1, time: $2, depth: -terrain.heightAt($0, $1), chop: ground.chop()) }
        wake.strike = { [unowned self] in self.strike($0, $1, $2, $3) }
        let ground = ground, deck = boat.deck
        weak var own: Disciple?
        guard let friend = Disciple(name, model, walks: walks, wake: wake, ground: { x, z in
            guard let own else { return 0 }
            if let e = own.errand, e.isAboard || e.leap != nil { return own.y }
            // In the boat and in the air his soles follow him, not the bed below.
            if own.leap != nil || own.duty == .working && (name == .tiago || name == .joao) { return own.y }
            if case .called = own.duty, name == .tiago || name == .joao { return deck }
            return ground.floor(x, z)
        }) else { return }
        own = friend
        friends.append(friend)
        isPlaced = false
    }

    subscript(_ name: Disciple.Name) -> Disciple? { friends.first { $0.name == name } }
    /// Those who are here in this scene.
    public var present: [Disciple] { friends.filter { !$0.isAway } }
    /// Everybody beside him at once, for the beginning of a scene.
    func regroup() { isPlaced = false; for d in friends { (d.errand, d.isAway) = (nil, false) } }
    /// Only these go with him from now on.
    func keep(_ names: [String], isSudden: Bool) {
        for d in friends {
            let stays = names.contains(d.name.rawValue)
            if stays && d.isAway, let at = lastHero { join(d, at) }
            d.isAway = !stays
            if stays { d.errand = nil }
        }
    }
    /// He comes back from behind the hero, where nobody looks.
    func join(_ d: Disciple, _ hero: Vec2) {
        let back = trail.behind(9)?.at ?? hero
        put(d, at: isFree(back) ? back : hero, facing: nil)
        (d.isAway, d.errand, d.duty, d.crumb) = (false, nil, .following, max(trail.first, trail.last - Int(9 / HeroTrail.step)))
    }
    /// Stands there at once.
    func put(_ d: Disciple, at p: Vec2, facing: Double?) {
        (d.pos, d.y, d.velocity, d.leap, d.air, d.duty) = (p, ground.floor(p.x, p.z), Vec2(0, 0), nil, (0, 0, 0), .following)
        (d.detour, d.held, d.aim) = (nil, 0, nil)
        if let facing { d.heading = facing }
        d.wake.clear()
        isPlaced = true
    }
    /// For the people of the street, who walk around them.
    var bodies: [Companion] { present.filter { $0.duty == .following || $0.duty == .coming }.map { Companion(pos: $0.pos, radius: 0.34) } }

    // MARK: Their places

    private static let post: [Disciple.Name: Double] = [.simao: -0.75, .andre: 1.15]
    private var depthOut: Double { 9.1 }
    private var target: Vec2 { shallows.place(depthOut + 4.35, -0.35) }
    private var front: Vec2 { shallows.place(depthOut + 1.0, 0.1) }
    /// Beside him or right behind, where the camera sees them. Metres to his right and behind him.
    private static let slots: [Disciple.Name: Vec2] = [.simao: Vec2(-1.2, -0.1), .andre: Vec2(1.25, 0.25), .tiago: Vec2(-0.98, 1.6), .joao: Vec2(1.02, 1.85)]
    private static let berth: [Disciple.Name: (x: Double, z: Double)] = [.tiago: (0.62, 0.1), .joao: (1.86, 0.02)]

    private func station(_ d: Disciple) {
        d.duty = .working
        (d.velocity, d.leap, d.air, d.rest) = (Vec2(0, 0), nil, (0, 0, 0), 0)
        if let a = Self.post[d.name] {
            d.pos = shallows.place(depthOut + (d.name == .andre ? 0.5 : 0), a)
            d.y = ground.floor(d.pos.x, d.pos.z)
            d.heading = GTACore.heading(from: d.pos, to: target)
        } else if let b = Self.berth[d.name] {
            let p = boat.point(b.x, ZebedeeBoat.planks * ZebedeeBoat.scale, b.z)
            (d.pos, d.y) = (Vec2(p.x, p.z), p.y)
            // The two brothers face each other over the net and look half towards the beach.
            let bow = GTACore.heading(from: Vec2(boat.pose.x, boat.pose.z), to: { Vec2($0.x, $0.z) }(boat.point(1, 0, 0))), shore = GTACore.heading(from: Vec2(0, 0), to: Vec2(-beach.out.x, -beach.out.z))
            let along = d.name == .tiago ? bow : bow + .pi
            d.heading = along + turnBetween(along, shore) * 0.55
        }
    }

    /// Everybody where the mission has him, without a walk: when the game opens or starts again.
    private func arrange(_ called: [String], _ hero: Hero) {
        isPlaced = true
        round = CastRound(clock: 0.4)
        splash.clear()
        trail.clear()
        trail.note(hero.pos)
        lead = hero.heading
        heroVelocity = Vec2(0, 0)
        lastHero = hero.pos
        for d in friends {
            if called.contains(d.name.rawValue) {
                d.duty = .following
                (d.velocity, d.leap, d.air) = (Vec2(0, 0), nil, (0, 0, 0))
                d.pos = berthBeside(hero, slot(d.name, hero), but: d)
                d.y = ground.floor(d.pos.x, d.pos.z)
                d.heading = hero.heading
                d.crumb = trail.last
            } else { station(d) }
            d.wake.clear()
        }
        if called.contains("simao") { round.dropped = (9, RoundNet.Form(center: Point3(x: front.x, y: ground.bed(front.x, front.z) + 0.05, z: front.z), radius: 0.72, drop: 0.03, fold: 0.55, spin: 1.9)) }
        for d in friends { d.start() }
    }

    // MARK: Every frame

    /// `called` are the followers of the mission. `isLine` is true while the passage is on the screen.
    func update(_ dt: Double, time t: Double, hero: Hero, called: [String], isLine: Bool, eye: Vec2) {
        time = t
        if !isPlaced || friends.contains(where: { $0.duty != .working && !called.contains($0.name.rawValue) }) { arrange(called, hero) }
        watch(hero, dt)
        callAge += dt
        for d in friends where d.duty == .working && called.contains(d.name.rawValue) {
            d.duty = .called(0)
            callAge = min(callAge, dt)
            if !isLine { callAge = 99 }
        }
        cast(dt)
        for (i, d) in friends.enumerated() where !d.isAway {
            switch d.duty {
            case .working: work(d, dt, hero)
            case .called(let age): hear(d, age + dt, hero, dt)
            case .leaping(let age): fly(d, age + dt, dt)
            case .coming: come(d, hero, isLine: isLine, dt)
            case .following: if let errand = d.errand { (d.detour, d.held) = (nil, 0); obey(d, errand, hero, dt) } else { follow(d, i, hero, dt) }
            }
            let depth = d.leap == nil && d.errand?.isAboard != true ? max(0, ground.wave(d.pos.x, d.pos.z) - d.y) : 0, isWet = depth > 0.012 && ground.bed(d.pos.x, d.pos.z) < 0 && d.leap == nil && d.y < 0.05
            let away = distance(d.pos, eye)
            d.water = isWet ? depth : 0
            d.animate(dt, depth: isWet ? depth : 0, distance: away)
            guard away < 60 else { d.wake.clear(); continue }
            d.wake.update(dt, .init(at: d.pos, heading: d.heading, speed: d.speed, depth: depth, wet: isWet, splash: d.air.land > 0.6 ? 0.42 : 0, walkTime: d.body.walkTime), time: t,
                          limbs: .init(fingers: d.body.points.knuckles, toes: d.body.points.balls))
        }
        family?.update(dt, time: t, boat: boat, beach: beach, eye: eye, brothers: friends.filter { $0.name == .tiago || $0.name == .joao })

    }

    private func watch(_ hero: Hero, _ dt: Double) {
        if let p = lastHero {
            let k = 1 - exp(-9 * dt), v = Vec2((hero.pos.x - p.x) / dt, (hero.pos.z - p.z) / dt)
            heroVelocity = hypot(v.x, v.z) > 14 ? Vec2(0, 0) : Vec2(mix(heroVelocity.x, v.x, k), mix(heroVelocity.z, v.z, k))
        }
        lastHero = hero.pos
        if hero.isWalking { trail.note(hero.pos) }
        if hypot(heroVelocity.x, heroVelocity.z) > 0.5 {
            let step = turnBetween(lead, atan2(heroVelocity.x, -heroVelocity.z))
            lead += clamp(step * (1 - exp(-4 * dt)), -2.4 * dt, 2.4 * dt)
        }
    }

    private func cast(_ dt: Double) {
        guard let simao = self[.simao] else { return }
        if var left = round.dropped { left.age += dt; round.dropped = left; splash.update(dt); return }
        let before = round.clock
        round.clock += dt
        if round.clock >= CastRound.whole { round.clock -= CastRound.whole; round.release = nil }
        if before < CastRound.thrown && round.clock >= CastRound.thrown { round.release = simao.body.points.grip }
        if before < CastRound.landed && round.clock >= CastRound.landed {
            splash.strike(target, radius: RoundNet.radius, surface: ground.wave(target.x, target.z))
            for i in 0..<6 { let a = Double(i) / 6 * 2 * .pi; strike(target.x + 1.9 * cos(a), target.z + 1.9 * sin(a), 0.8, 0) }
        }
        splash.update(dt)
    }

    private func form(_ simao: Disciple) -> RoundNet.Form {
        let p = target, grip = simao.body.points.grip ?? Point3(simao.pos, y: simao.y + 1)
        let d = Vec2((p.x - simao.pos.x) / 4.4, (p.z - simao.pos.z) / 4.4)
        return round.form(grip: grip, aim: p, front: front, toward: d, surface: ground.wave(p.x, p.z), bed: ground.bed(round.isHauling ? front.x : p.x, round.isHauling ? front.z : p.z))
    }

    private func work(_ d: Disciple, _ dt: Double, _ hero: Hero) {
        let near = 1 - smoothstep(distance(d.pos, hero.pos), 5, 11)
        switch d.name {
        case .simao:
            d.gesture = round.thrower
            (d.stoop, d.looksUp) = (round.stoop, round.clock > CastRound.hold && round.clock < CastRound.pull)
            d.turn(to: GTACore.heading(from: d.pos, to: target) + round.windup, rate: round.clock > CastRound.hold && round.clock < CastRound.thrown ? 16 : 6, dt)
        case .andre:
            d.gesture = round.helper
            (d.stoop, d.looksUp) = (round.helperStoop, round.clock < CastRound.landed)
            d.turn(to: GTACore.heading(from: d.pos, to: target) - 0.12, rate: 4, dt)
        case .tiago, .joao:
            // Both draw a mesh together, look and draw the next one.
            let beat = time * 1.7 + (d.name == .joao ? 1.9 : 0)
            d.gesture = HandGesture(reach: 0.44 + 0.07 * sin(beat), lift: 0.17 + 0.09 * max(0, sin(beat * 0.5)) + 0.05 * near)
        }
    }

    /// He turns his head, lets go of the net and starts.
    private func hear(_ d: Disciple, _ age: Double, _ hero: Hero, _ dt: Double) {
        d.duty = .called(age)
        let delay: [Disciple.Name: Double] = [.simao: 0.3, .andre: 0.48, .tiago: 0.34, .joao: 0.62], late = delay[d.name]!
        let inBoat = Self.berth[d.name] != nil
        d.looksUp = age > late * 0.6
        // The head comes up first. Then he drops the net where he is and goes off out of his bent knees.
        if !inBoat, age > late { d.stoop = max(d.stoop, 0.8) }
        if age > late { d.turn(to: GTACore.heading(from: d.pos, to: hero.pos), rate: 6.5, dt) }
        if age > late + 0.35 {
            d.gesture = nil
            if !inBoat && round.dropped == nil, let simao = self[.simao] { round.dropped = (0, form(simao)) }
        }
        guard age > late + 0.62 else { return }
        if inBoat {
            // From where he stands over the rail on the side of the beach.
            let b = Self.berth[d.name]!, side = boat.beachSide(beach), to = boat.point(b.x + (d.name == .tiago ? -0.25 : 0.2), 0, side * 2.25)
            d.leap = (d.place, Vec2(to.x, to.z), ground.floor(to.x, to.z))
            d.duty = .leaping(0)
        } else { d.duty = .coming }
    }

    private static let hop = 0.74
    private func fly(_ d: Disciple, _ age: Double, _ dt: Double) {
        guard let leap = d.leap else { d.duty = .coming; return }
        d.duty = .leaping(age)
        let u = min(1, age / Self.hop), rise = 0.98 + max(0, leap.from.y - leap.floor) * 0.2
        d.pos = Vec2(mix(leap.from.x, leap.to.x, u), mix(leap.from.z, leap.to.z, u))
        d.y = mix(leap.from.y, leap.floor, u) + 4 * rise * 0.78 * u * (1 - u)
        d.velocity = Vec2((leap.to.x - leap.from.x) / Self.hop, (leap.to.z - leap.from.z) / Self.hop)
        d.turn(to: atan2(d.velocity.x, -d.velocity.z), rate: 12, dt)
        d.air = (smoothstep(u, 0, 0.12), (leap.floor - leap.from.y + 4 * rise * 0.78 * (1 - 2 * u)) / Self.hop, 0)
        if u >= 1 { (d.leap, d.duty, d.air, d.y) = (nil, .coming, (0, 0, 1), leap.floor) }
    }

    /// The run through the water to the place before him.
    private func come(_ d: Disciple, _ hero: Hero, isLine: Bool, _ dt: Double) {
        d.air.land = max(0, d.air.land - dt * 3.4)
        let stage = Self.berth[d.name] == nil ? shallows : beach, from = stage.place(9)
        let way = distance(from, hero.pos), dir = way > 1 ? Vec2((from.x - hero.pos.x) / way, (from.z - hero.pos.z) / way) : stage.out
        let side = d.name == .simao || d.name == .tiago ? -0.66 : 0.66, front = d.name == .simao || d.name == .joao ? 1.95 : 2.15
        let goal = Vec2(hero.pos.x + dir.x * front - dir.z * side, hero.pos.z + dir.z * front + dir.x * side), gap = distance(d.pos, goal)
        if gap < 0.32 || !isLine && gap < 1.5 {
            d.steer(Vec2(0, 0), grip: 9, dt)
            d.turn(to: GTACore.heading(from: d.pos, to: hero.pos), rate: 6, dt)
            if !isLine { d.duty = .following; d.crumb = trail.last }
        } else {
            // As fast as the space before him allows: the last steps he walks, as somebody who has arrived.
            let walk = 1.45, near = 1.35, v = gap > near ? min(4.35, (walk * walk + 2 * 4.2 * (gap - near)).squareRoot()) : min(walk, (2 * 1.9 * max(0, gap - 0.2)).squareRoot() + 0.25)
            d.steer(Vec2((goal.x - d.pos.x) / gap * v, (goal.z - d.pos.z) / gap * v), grip: 7, dt)
        }
        step(d, dt)
    }

    // MARK: On the way with him

    private func slot(_ name: Disciple.Name, _ hero: Hero, narrow: Double = 1) -> Vec2 {
        let s = Self.slots[name]!, x = s.x * narrow, back = s.z + (1 - narrow) * 1.1
        return Vec2(hero.pos.x + cos(lead) * x - sin(lead) * back, hero.pos.z + sin(lead) * x + cos(lead) * back)
    }
    /// What bears him counts: the boards of a pier lie over deep water.
    private func isFree(_ p: Vec2) -> Bool { !ground.isBlocked(p.x, p.z) && ground.floor(p.x, p.z) > -0.75 }
    /// Straight ahead without a wall, deep water or an edge too high.
    private func isClear(_ a: Vec2, _ b: Vec2) -> Bool {
        let n = max(1, Int((distance(a, b) / 0.28).rounded(.up)))
        guard n < 60 else { return false }
        var y = ground.floor(a.x, a.z)
        for i in 1...n {
            let k = Double(i) / Double(n), p = Vec2(mix(a.x, b.x, k), mix(a.z, b.z, k)), h = ground.floor(p.x, p.z)
            if !isFree(p) || abs(h - y) > 0.34 { return false }
            y = h
        }
        return true
    }
    private func free(_ p: Vec2, from a: Vec2) -> Vec2 {
        for k in [1.0, 0.8, 0.6, 0.4] { let q = Vec2(mix(a.x, p.x, k), mix(a.z, p.z, k)); if isFree(q) && isClear(a, q) { return q } }
        return a
    }

    /// Where he stands when the story is taken up again: in his place, or in a small room wherever there is one beside the hero.
    private func berthBeside(_ hero: Hero, _ place: Vec2, but d: Disciple) -> Vec2 {
        func isOpen(_ q: Vec2) -> Bool {
            distance(q, hero.pos) > 0.62 && isFree(q) && isClear(hero.pos, q) && !friends.contains { $0 !== d && $0.duty == .following && distance($0.pos, q) < 0.6 }
        }
        let first = free(place, from: hero.pos)
        if isOpen(first) { return first }
        let back = lead + .pi / 2
        for reach in [1.25, 0.95, 0.7, 1.7, 2.3] {
            for turn in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.4, -2.4, 3.1] {
                let q = Vec2(hero.pos.x + cos(back + turn) * reach, hero.pos.z + sin(back + turn) * reach)
                if isOpen(q) { return q }
            }
        }
        return first
    }

    /// On a pier or in a corner there is no room for their places. Each of them stays where he stands, or takes the nearest free
    /// place around him, an arm's length from everybody.
    private func aside(_ d: Disciple, _ hero: Hero) -> Vec2? {
        let taken = friends.filter { $0 !== d && $0.duty == .following }.flatMap { [$0.pos, $0.aim ?? $0.pos] }
        func isOpen(_ q: Vec2) -> Bool { distance(q, hero.pos) > 0.85 && taken.allSatisfy { distance($0, q) > 0.75 } && !ground.others(q).contains { distance($0, q) < 0.7 } }
        if isOpen(d.pos) { return d.pos }
        var best: Vec2?
        for reach in [1.0, 1.4, 1.9, 2.5] {
            for k in 0..<16 {
                let a = Double(k) * .pi / 8, q = Vec2(hero.pos.x + sin(a) * reach, hero.pos.z - cos(a) * reach)
                if best.map({ distance($0, d.pos) > distance(q, d.pos) }) ?? true, isOpen(q), isFree(q), isClear(d.pos, q) { best = q }
            }
        }
        return best
    }

    /// Where he goes now: his place beside the hero, a nearer one in a narrow street, or the way that the hero went.
    private func look(_ d: Disciple, _ hero: Hero) -> (at: Vec2, isPlace: Bool) {
        for k in [1.0, 0.62, 0.3] {
            let p = slot(d.name, hero, narrow: k)
            if isFree(p) && isClear(d.pos, p) { return (p, true) }
        }
        if hypot(heroVelocity.x, heroVelocity.z) < 0.3, distance(d.pos, hero.pos) < 3, let p = aside(d, hero) { return (p, true) }
        guard !trail.points.isEmpty else { return (d.pos, true) }
        // The newest point of the trail that he can walk to, first near the end and then from where he was.
        let end = trail.last - Int(abs(Self.slots[d.name]!.z) / HeroTrail.step) - 2
        for i in stride(from: end, to: max(d.crumb, end - 24), by: -3) where i >= trail.first && distance(trail[i], d.pos) < 16 && isClear(d.pos, trail[i]) {
            d.crumb = i
            return (trail[i], i >= end)
        }
        while d.crumb < end && distance(trail[d.crumb], d.pos) < 0.7 { d.crumb += 1 }
        return (trail[max(trail.first, d.crumb)], d.crumb >= end)
    }

    private func follow(_ d: Disciple, _ i: Int, _ hero: Hero, _ dt: Double) {
        if let way = d.detour {
            // As soon as his place beside him is free and open, or the way is done, he follows again.
            if time >= d.nextLook {
                d.nextLook = time + 0.3 + 0.021 * Double(i)
                let p = slot(d.name, hero)
                if way.isThere || distance(d.pos, p) < 16 && isFree(p) && isClear(d.pos, p) { (d.detour, d.held, d.aim, d.crumb) = (nil, 0, nil, max(trail.first, d.mark)) }
            }
            if d.detour != nil { obey(d, way, hero, dt); return }
        }
        d.air.land = max(0, d.air.land - dt * 3.4)
        let pace = hypot(heroVelocity.x, heroVelocity.z)
        if time >= d.nextLook || d.aim == nil {
            d.nextLook = time + 0.13 + 0.021 * Double(i)
            d.aim = look(d, hero).at
        }
        let isPlace = d.aim.map { distance($0, slot(d.name, hero)) < 1.6 } ?? false
        // While he walks, his place walks with him.
        if isPlace && pace > 0.3 { d.aim!.x += heroVelocity.x * dt; d.aim!.z += heroVelocity.z * dt }
        let aim = d.aim!, dx = aim.x - d.pos.x, dz = aim.z - d.pos.z, gap = hypot(dx, dz)
        var v = Vec2(0, 0)
        let isMoving = d.speed > 0.1
        if isPlace {
            if pace > 0.3 { v = Vec2(heroVelocity.x + dx * 1.7, heroVelocity.z + dz * 1.7) }
            else if gap > (isMoving ? 0.22 : 0.75) { let s = min(2.6, 0.7 + gap * 1.2); v = Vec2(dx / gap * s, dz / gap * s) }
        } else if gap > 0.1 {
            let s = clamp(pace + 0.9, 1.6, 5.5)
            v = Vec2(dx / gap * s, dz / gap * s)
        }
        // Nobody stands in his way, in that of another or in that of a passer-by.
        for (p, r, force) in [(hero.pos, 0.92, 2.6)] + friends.filter({ $0 !== d }).map({ ($0.pos, 0.78, 1.5) }) + ground.others(d.pos).map({ ($0, 0.8, 1.7) }) {
            var ax = d.pos.x - p.x, az = d.pos.z - p.z, l = hypot(ax, az)
            // On the very same spot, each has his own way out of it.
            if l < 1e-3 { (ax, az, l) = (cos(Double(i) * 2.4) * 0.05, sin(Double(i) * 2.4) * 0.05, 0.05) }
            if l < r { let k = force * (1 - l / r) / l; v = Vec2(v.x + ax * k, v.z + az * k) }
        }
        let l = hypot(v.x, v.z), top = 5.6
        if l > top { v = Vec2(v.x / l * top, v.z / l * top) } else if l < 0.16 { v = Vec2(0, 0) }
        d.steer(v, grip: 8.5, dt)
        if d.speed < 0.12 {
            d.rest += dt
            // He looks at him when they stay somewhere.
            let to = GTACore.heading(from: d.pos, to: hero.pos)
            if d.rest > 0.8, abs(turnBetween(d.heading, to)) > 0.75 { d.turn(to: to, rate: 2.4, dt) }
        } else { d.rest = 0 }
        let isPressing = !isPlace && gap > 0.5
        step(d, dt)
        // Behind a table or between benches the way of the hero is not his. After a while he looks for one of his own.
        d.held = isPressing && d.speed < 0.25 ? d.held + dt : max(0, d.held - dt * 2)
        if d.held > 1.2, mesh != nil, !trail.points.isEmpty {
            d.held = 0
            d.mark = max(trail.first, trail.last - 4)
            d.detour = Errand(.walk(to: trail[d.mark], pace: clamp(distance(d.pos, hero.pos) / 5, 1.6, 4.4), facing: nil))
        }
    }

    func step(_ d: Disciple, _ dt: Double) {
        if d.speed > 0 {
            let from = d.pos
            d.pos = ground.move(from, d.velocity.x * dt, d.velocity.z * dt, d.y)
            let done = distance(from, d.pos) / dt
            // Against a wall he does not walk in place.
            if done < d.speed * 0.6 { d.velocity = Vec2((d.pos.x - from.x) / dt, (d.pos.z - from.z) / dt); d.nextLook = min(d.nextLook, time + 0.05) }
        }
        let h = ground.floor(d.pos.x, d.pos.z)
        d.y = abs(h - d.y) > 0.6 ? h : mix(d.y, h, 1 - exp(-16 * dt))
    }

    // MARK: The picture

    /// What this adds to a frame.
    public struct Picture {
        /// The net that Simão throws, for the piece with a skeleton.
        public var cast: SoftCast?
        public var nets: [CordSegment] = [], foam: [BoatWake.Vertex] = [], lace: [BoatWake.Vertex] = [], spray: [WaterPuff] = [], drops: [SceneryInstance] = [], people: [DrawnPerson] = []
        public var boats: [BoatPose] = []
        /// The 31 joints of each of the people.
        public var joints: [Int: [Mat4]] = [:]
    }

    /// `net` is the piece with a skeleton. Without it the net is woven of threads.
    public func picture(eye: Vec2, fine: Bool, net: SoftPiece? = nil) -> Picture {
        var p = Picture()
        for b in [boat, own] where distance(eye, Vec2(b.pose.x, b.pose.z)) < 240 { p.boats.append(b.pose) }
        if let simao = self[.simao], distance(eye, target) < 90 {
            let f = form(simao), grip = simao.body.points.grip
            if let net {
                let toward = Vec2((target.x - simao.pos.x) / 4.4, (target.z - simao.pos.z) / 4.4)
                p.cast = SoftCast(net, round, hands: grip ?? Point3(simao.pos, y: simao.y + 1), aim: target, toward: toward, surface: ground.wave(target.x, target.z), bed: ground.bed)
            }
            if p.cast == nil { p.nets += RoundNet.weave(f, time: time, fine: fine && distance(eye, target) < 40, floor: ground.bed) }
            if round.dropped == nil, round.clock > CastRound.thrown, round.clock < CastRound.whole - 0.3, let grip {
                let sag = round.isHauling ? 0.05 : round.clock < CastRound.landed ? 0.18 : 0.3
                p.nets += RoundNet.line(grip, f.center, sag: sag, floor: ground.bed)
                if round.helper != nil, let hands = self[.andre]?.body.points.grip {
                    let d = atan2(hands.z - f.center.z, hands.x - f.center.x), r = f.radius * 0.9
                    let rim = Point3(x: f.center.x + r * cos(d), y: f.center.y - f.drop * 0.8, z: f.center.z + r * sin(d))
                    p.nets += RoundNet.line(hands, rim, sag: sag, floor: ground.bed)
                }
            }
            p.foam += splash.foam(surface: ground.wave)
            p.drops += splash.droplets(surface: ground.wave)
        }
        for d in friends where distance(d.pos, eye) < 60 {
            p.foam += d.wake.foam; p.drops += d.wake.droplets
            p.lace += d.wake.lace; p.spray += d.wake.spray
        }
        if let family {
            p.nets += family.net(boat, beach, time: time, fine: fine, brothers: friends, eye: eye)
            p.people = family.drawn
            p.joints = Dictionary(uniqueKeysWithValues: family.drawn.map { ($0.id, family.joints(of: $0.id)) })
        }
        return p
    }

    // MARK: The camera

    /// While the passage is read, over his shoulder to the ones who come.
    var framed: (at: Vec2, height: Double, age: Double)? {
        guard callAge < 7 else { return nil }
        let who = friends.filter { [.simao, .andre].contains($0.name) == (self[.tiago]?.duty == .working || self[.tiago] == nil) && $0.duty != .working }
        guard !who.isEmpty else { return nil }
        let n = Double(who.count)
        return (Vec2(who.reduce(0) { $0 + $1.pos.x } / n, who.reduce(0) { $0 + $1.pos.z } / n), who.reduce(0) { $0 + $1.y } / n + 1.25, callAge)
    }
    func endFraming() { callAge = 99 }

    var portraits: Set<String> { get { family?.portraits ?? [] } set { family?.portraits = newValue } }
}

extension WorldMeta {
    /// Direction of the shoreline near a place: `shoreDir` of src/episode.ts.
    func shoreline(at p: Vec2) -> Vec2 {
        let s = shoreline
        guard let best = s.indices.min(by: { hypot(s[$0][0] - p.x, s[$0][1] - p.z) < hypot(s[$1][0] - p.x, s[$1][1] - p.z) }) else { return Vec2(1, 0) }
        let a = s[max(0, best - 3)], b = s[min(s.count - 1, best + 3)], dx = b[0] - a[0], dz = b[1] - a[1], l = hypot(dx, dz)
        return l > 0 ? Vec2(dx / l, dz / l) : Vec2(1, 0)
    }
}
