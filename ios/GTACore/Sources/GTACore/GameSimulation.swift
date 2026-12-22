// The playable slice without any rendering: world, hero, doors, missions, camera and save.
// Camera and input numbers come from src/main.ts and src/input.ts.
import Foundation

public struct Cafarnaum {
    public let terrain: Terrain
    public let episode: EpisodeData
    public let routes: [Segment]
    public let homes: [Dwelling]
    public let physics: VillagePhysics
    public let goals: [Goal]
    /// Piers and shore, nil without the baked village.
    public let quay: Quay?
    public let walls: StoneWalls

    /// `scenery`: stalls, walls, trees and the harbour, which only the baked village knows. The loose objects are not here:
    /// `ObjectPhysics` adds theirs.
    public init(meta: Data, heights: Data, episode: Data, scenery: SceneryFile? = nil) throws {
        let decoder = JSONDecoder()
        let world = try decoder.decode(WorldMeta.self, from: meta)
        let t = try Terrain(meta: world, cm: decodeHeights(decoder.decode(HeightsFile.self, from: heights)))
        let town = world.places.first { $0.id == "Capernaum" }
        let routes = try missionRoutes(t)
        let lots = districts(t, original: settlementLayout(t, routes, cx: town?.x ?? 0, cz: town?.z ?? 0), routes: routes)
        terrain = t
        self.episode = try decoder.decode(EpisodeData.self, from: episode)
        self.routes = routes
        homes = lots.enumerated().map { planDwelling(t, $0.element, id: $0.offset) }
        let solids = scenery?.solids
        physics = VillagePhysics(t, homes: homes, extras: ((solids?.village ?? []) + (solids?.trees ?? [])).map(Obstacle.init(baked:)))
        goals = episodeGoals(world)
        walls = StoneWalls((solids?.stones ?? []).map(Obstacle.init(baked:)))
        quay = scenery.map { Quay($0.quay, rock: $0.rock) }
        for box in (solids?.bodies ?? []).map(Obstacle.init(baked:)) + (quay?.bodies ?? []) { physics.addBody(box) }
        for box in (solids?.screens ?? []).map(Obstacle.init(baked:)) { physics.addScreen(box) }
        for box in quay?.sight ?? [] { physics.addRail(box) }
    }

    /// The boards of a pier, or the ground and the floors.
    public func floor(_ x: Double, _ z: Double) -> Double { quay?.deck(x, z) ?? physics.heightAt(x, z) }
}

public struct GameInput: Sendable {
    /// Right and forward on the stick, length at most 1.
    public var moveX = 0.0, moveY = 0.0
    public var run = false
    /// Points dragged on the looking side since the last frame.
    public var lookX = 0.0, lookY = 0.0
    /// Presses since the last frame.
    public var jump = false, action = false
    /// The finger is still on the action button: holding it throws what he carries.
    public var actionHeld = false
    public init() {}
}

public struct CameraPose: Equatable, Sendable {
    public var eye: Point3
    public var target: Point3
    /// Vertical field of view in degrees.
    public var fov: Double
}

public final class GameSimulation {
    public enum Action: Equatable, Sendable {
        case call, openDoor(Int), closeDoor(Int), object(ObjectPrompt.Action), talk(Int), gift(Int), passage(Int)
        case fixture(Fixture.Kind, Int), station(Int), fillAtShore, teach, net, skipStone, standUp, work(Workshop.Action), ride(BoatRide.Action)
        case greetSailor(Int), creel(CreelFavour.Step)
        /// Asks a fisherman for the helm of his boat, or gives it back.
        case loan(Int, isReturn: Bool)
    }

    public let world: Cafarnaum
    public let hero = Walker()
    public let motion = Traversal()
    public private(set) var missions = MissionState()
    public private(set) var save: Save
    public private(set) var target: ActionTarget?
    public var action: Action? { target?.action }
    /// The things that can be pushed, taken and thrown, and the people of the streets. Tests of the bare world have neither.
    public let objects: ObjectPhysics?
    public let people: Townspeople?
    public let talk = StreetTalk()
    /// The fishermen on the boats and the basket that one of them lost.
    public let neighbours: LakeNeighbours?
    /// What somebody says to him now, on the street or over the water.
    public var spoken: SpokenLine? { neighbours?.spoken ?? talk.current }
    /// Bread, water, coins, lamps and the time of day, and the stalls where they change hands.
    public let life: Household
    public let market: MarketPlay?
    public let tasks: VillageTasks
    /// The cast net at the first pier, and the workshop tables.
    public let fishing: Fishing?
    public let handwork: Handwork?
    /// The boats of the lake, and the one he can row from the second pier.
    public let ride: BoatRide?
    public private(set) var fleet: [BoatPose] = []
    private let moorings: [Mooring], gates: [RopeGate]
    /// Oars, tiller and pole of the boat that he borrowed.
    public private(set) var rig: HelmRig?
    /// 0 on land, 1 when the camera has drawn back to show the boat.
    public private(set) var afloat = 0.0
    /// Seconds since he last turned the camera.
    private var lookIdle = 9.0
    /// The button of the jump offered the water on this side.
    private var offeredSide = 0.0
    /// The region, the way back, the teaching and the reading. Tests of the bare world have none.
    public private(set) var story: Story?
    public private(set) var storyEvents: [Story.Event] = []
    /// A place he marked on the map. It goes away when he arrives.
    public var pin: MapPin?
    public private(set) var light = DayLight()
    /// What he did in this frame that makes a sound, named as in the web version.
    public struct Deed: Equatable, Sendable { public let id: String; public var service = ""; public var coins = 0
        /// Where it was and how hard, for what happens away from him.
        public var at: Vec2?; public var strength = 0.0 }
    public private(set) var deeds: [Deed] = []
    /// The push of a person he brushed in this frame, to the right of the picture when positive.
    public private(set) var brushed = 0.0
    /// Short editorial message, such as asking for room for the door.
    public var notice: String { life.notice }
    /// The same button could also do something else here.
    public private(set) var hasChoice = false
    private var focus: Action?
    private var touches: [(x: Double, z: Double, power: Double, age: Double)] = []
    private var teaching = false
    public private(set) var time = 0.0
    public var yaw = 0.0, pitch = 0.2
    public private(set) var walkTime = 0.0, walkWeight = 0.0
    /// 100 is the original sensitivity.
    public var sensitivity = 100.0

    /// Rings on the lake around the hero, and the foam that he, a stone or a dive leaves on it.
    public private(set) var contacts = LakeContacts()
    public private(set) var wake: SwimWake
    /// Sitting on a bench, and skipping a stone over the lake.
    public let rest: BenchRest
    public let skipping: StoneSkipping

    private var shown: CameraPose?
    private var walkedFrom = Vec2(0, 0)
    static let margin = 60.0

    /// `village` keeps what he did in the houses and at the stalls.
    /// `bible` and `lesson` are the reading order and Mark 1:21–22, `place` is where the teaching happens.
    public init(_ world: Cafarnaum, save: Save, objects: ObjectPhysics? = nil, people: Townspeople? = nil, village: KeyValueStore? = nil,
                bible: BibleData? = nil, lesson: TeachingData? = nil, place: TeachingPlace? = nil) {
        self.world = world
        self.save = save
        self.objects = objects
        self.people = people
        life = Household(world.physics)
        life.bind(save.id, village)
        light = DayLight(life.period)
        market = people.map { [life] in MarketPlay($0.market, life) }
        tasks = VillageTasks(life)
        tasks.bind(save.id, village)
        fishing = world.quay?.piers.first.map(Fishing.init)
        ride = world.quay.flatMap { quay in
            BoatRide(world.terrain, piers: quay.piers.map { ($0.x, $0.z, $0.length, $0.half, $0.top) }, story: WorldMeta.point(world.terrain.meta.points.barco),
                     solids: quay.sight)
        }
        moorings = Mooring.lines(world.quay?.piers ?? [])
        gates = world.quay?.piers.first.map(RopeGate.all) ?? []
        rig = world.quay?.piers.first.map { HelmRig(.init(x: $0.x, z: $0.z, length: $0.length, half: $0.half, top: $0.top)) }
        ride?.busy = { [weak people] in people?.crowd.occupied($0, $1, radius: 0.3) == true }
        rest = BenchRest(world.physics)
        skipping = StoneSkipping(world.terrain)
        skipping.bind(village)
        wake = SwimWake(world.terrain) { lakeElevation($0, $1, time: $2, depth: -world.terrain.heightAt($0, $1)) }
        handwork = people.map { [life] in Handwork(life, $0.worktops) }
        handwork?.bind(save.id, village)
        story = bible.map { Story(world, bible: $0, lesson: lesson, place: place, save: save.id, store: village, margin: Self.margin) }
        let lived = story?.lived ?? WorldRecord(village, save: save.id)
        neighbours = people.flatMap { world.quay == nil ? nil : LakeNeighbours($0.catalog, lived) }
        let progress = save.progress(world.episode.id)
        let resumed = progress.missionsDone > 0 && progress.missionsDone < world.episode.missoes.count
        if resumed { missions = MissionState(restoring: world.episode, goals: world.goals, missionsDone: progress.missionsDone) }
        let start = WorldMeta.point(world.terrain.meta.points.start), beach = WorldMeta.point(world.terrain.meta.points.beach)
        hero.pos = start
        hero.heading = heading(from: start, to: beach)
        if let place = save.current, place.episode == world.episode.id, place.mission == missions.mission, resumed || place.mission == 0,
           canStand(place.pos) {
            hero.pos = place.pos
            hero.heading = place.heading
        }
        yaw = hero.heading
        tasks.carrying = { [unowned self] in self.carrying }
        handwork?.bench.otherwiseBlocked = { [quay = world.quay] x, z, _ in quay?.occupied(x, z) == true }
        handwork?.bench.bystander = { [weak people] in people?.crowd.occupied($0, $1, radius: $2) == true }
        handwork?.bench.onImpact = { [unowned self] hit in
            self.did(Deed(id: hit.broken ? "work:crack" : "work:land", service: hit.kind.rawValue))
            if hit.broken { self.life.say(hit.kind == .jar ? "O jarro quebrou. Recolha os cacos." : "A tigela quebrou. Recolha os cacos.", 3.1) }
        }
        let edge: (Double, Double) -> Bool = { !world.terrain.inside($0, $1, margin: Self.margin) }
        rest.busy = { [weak people, quay = world.quay] x, z in edge(x, z) || quay?.occupied(x, z) == true || people?.crowd.occupied(x, z, radius: 0.34) == true }
        skipping.clear = { [weak people, quay = world.quay, physics = world.physics] x, z in
            if edge(x, z) || physics.blocked(x, z, radius: 0.32) || people?.crowd.occupied(x, z, radius: 0.68) == true { return false }
            return quay.map { $0.deck(x, z) == nil && !$0.occupied(x, z) && !$0.hull(x, z, from: Vec2(1e6, 0)) } ?? true
        }
        skipping.wave = { [unowned self] in self.waterHeight($0, $1) }
        skipping.say = { [unowned self] in self.life.say($0) }
        skipping.onSkip = { [unowned self] x, z, strength, heading in
            if self.wake.skip(x, z, strength: strength, heading: heading) { self.did(Deed(id: "stone:skip", at: Vec2(x, z), strength: strength)) }
        }
        ride?.others.water.contacts.notify = { [unowned self] in self.did(Deed(id: "ride:knock", service: $0.sound, strength: $0.speed)) }
        wake.strike = { [unowned self] x, z, power, age in self.touches.append((x, z, power, age)) }
        // Restored on the floor, never on top of a roof.
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z))
        objects?.water.lake = .init(wave: { [unowned self] in self.waterHeight($0, $1) }, bed: { world.terrain.heightAt($0, $1) })
        objects?.onHit = { [unowned self] in
            if $0.mass >= 10 { self.motion.catchStep(.load, speed: $0.speed) }
            if $0.speed > 1.2 { self.did(Deed(id: "work:land", service: $0.kind.sound)) }
        }
        objects?.hands.onRelease = { [unowned self] thrown in if thrown { self.did(Deed(id: "work:toss")) } }
    }

    public func canStand(_ p: Vec2) -> Bool {
        p.x.isFinite && p.z.isFinite && world.terrain.inside(p.x, p.z, margin: Self.margin) && !world.physics.blocked(p.x, p.z)
            && world.quay?.occupied(p.x, p.z) != true && world.quay?.hull(p.x, p.z, from: p) != true
    }

    public func begin() { _ = missions.start() }

    /// Something in his hands: a thing of the streets, a piece of the workshop or the jar of an order.
    public var carrying: Bool { objects?.hands.carrying == true || handwork?.carrying == true }
    private var speed: Double { hypot(motion.vx, motion.vz) }

    /// Every mission of the episode was done before.
    public var isFinished: Bool { save.progress(world.episode.id).missionsDone >= world.episode.missoes.count }

    /// After the last mission he stays with those who were called; somebody who had finished comes back only to walk.
    public func explore() {
        if missions.phase == .done { story?.explore(); return }
        guard missions.phase == .intro, isFinished else { return }
        missions = MissionState(finished: world.episode, goals: world.goals)
        story?.openRegion()
    }

    /// A finished episode starts again; its record stays.
    public func restart(now: Double) {
        save = save.restarting(world.episode.id, now: now)
        missions = MissionState()
        _ = missions.start()
        hero.pos = WorldMeta.point(world.terrain.meta.points.start)
        hero.heading = heading(from: hero.pos, to: world.goals[0].at)
        yaw = hero.heading
        pitch = 0.2
        ride?.secure()
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z))
        objects?.reset()
        talk.clear()
        neighbours?.clear()
        pin = nil
        story?.restart()
    }

    /// The step of the reading that is being lived.
    public var readingStep: Int { story.map { $0.reading.current(missions, $0.roam.phase, $0.place == nil ? nil : $0.teaching.phase) } ?? 0 }

    public var distanceToGoal: Double? { missions.distanceToGoal(world.goals, hero.pos) }

    /// Angle of a place relative to the view, clockwise from straight ahead.
    public func bearing(_ p: Vec2) -> Double {
        let a = heading(from: hero.pos, to: p) - yaw
        return atan2(sin(a), cos(a))
    }
    public var goalBearing: Double? { distanceToGoal.map { _ in bearing(world.goals[missions.mission].at) } }

    public func waterHeight(_ x: Double, _ z: Double) -> Double {
        lakeElevation(x, z, time: time, depth: -world.terrain.heightAt(x, z))
    }

    @discardableResult
    public func update(_ dt: Double, _ input: GameInput, now: Double) -> [MissionEvent] {
        guard dt > 0, dt.isFinite else { return [] }
        time += dt
        deeds.removeAll(keepingCapacity: true)
        brushed = 0
        look(input, dt)
        let playing = missions.phase != .intro
        var drive = Drive()
        if playing {
            let fx = sin(yaw), fz = -cos(yaw), rx = cos(yaw), rz = sin(yaw)
            drive.x = fx * input.moveY + rx * input.moveX
            drive.z = fz * input.moveY + rz * input.moveX
            drive.run = input.run
            drive.jump = input.jump
        }
        drive.loaded = carrying
        let space = travel(playing)
        float(dt)
        if ride?.isActive == true, playing { sail(dt, input, space) } else { motion.update(dt, hero, rest.guide(hero, motion, drive, dt), space) }
        steer()
        if motion.tripped { did(Deed(id: "stride:catch")) }
        life.tick(dt, hero.pos)
        tasks.tick()
        market?.tick(dt)
        light.update(life.period, dt)
        live(dt, input, playing)
        fishing?.update(time, hero.pos)
        handwork?.update(dt, hero, feet: motion.y)
        animate(dt)
        stir(dt)
        neighbours?.float(time, dt, fleet, isWading: motion.wet && ride?.isActive != true) { waterHeight($0, $1) }

        // Decide on this frame's position, as the prompt is painted from the previous one.
        let call = input.action && playing ? use(availableTarget(), input, now: now) : false
        let events = missions.step(world.episode, world.goals, pos: hero.pos,
                                   groundHeight: world.terrain.heightAt(hero.pos), action: call, dt: dt)
        for event in events {
            if case .missionDone(let k) = event {
                save = save.recording(world.episode.id, mission: k, total: world.episode.missoes.count, now: now)
            }
        }
        storyEvents = playing ? story?.step(hero.pos, teach: teaching, dt: dt, now: now) ?? [] : []
        teaching = false
        carry(dt)
        if let mark = pin {
            // The mark of the favour goes with the basket and then with its owner.
            if CreelFavour.isPin(mark) { pin = favour?.pin } else { pin = follow(mark) }
        }
        if playing { save.playSeconds += dt }
        target = playing ? availableTarget() : nil
        return events
    }

    /// The save with the current place, ready to be written.
    public func checkpoint(now: Double) -> Save {
        save.updatedAt = now
        handwork?.persist()
        let open = missions.phase == .play || missions.phase == .line
        save.current = open && canStand(hero.pos) && motion.standing && ride?.isActive != true
            ? SavedPlace(episode: world.episode.id, mission: missions.mission, pos: hero.pos, heading: hero.heading)
            : missions.phase == .done ? nil : save.current
        return save
    }

    // MARK: The world around him

    /// Ground, piers, walls, boats and people, as the walking body meets them.
    private func travel(_ playing: Bool) -> TravelSpace {
        let physics = world.physics, terrain = world.terrain, quay = world.quay, crowd = people?.crowd, motion = motion, objects = objects
        var space = TravelSpace { x, z, y, standing in
            max(physics.supportAt(x, z, feetY: y, grounded: standing), quay?.height(x, z) ?? -.infinity)
        }
        space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
        space.riser = { physics.riserAt($0, $1, feetY: $2) }
        space.wave = { [unowned self] in self.waterHeight($0, $1) }
        let edge: (Double, Double) -> Bool = { !terrain.inside($0, $1, margin: Self.margin) }
        space.move = { [unowned self] p, dx, dz, y, standing in
            if standing && motion.standing { objects?.touch(p, feet: y, vx: motion.vx, vz: motion.vz) }
            let other: (Double, Double) -> Bool = { x, z in
                if edge(x, z) { return true }
                guard let quay else { return false }
                return quay.hull(x, z, from: p) || quay.height(x, z) > y + (standing ? bodyStep : 0.001) || quay.steep(x, z, from: p, limit: y + bodyStep)
            }
            guard let crowd else { return physics.moveBody(p, dx: dx, dz: dz, feetY: y, grounded: standing, other: other) }
            let q = crowd.moveHero(physics, p, dx: dx, dz: dz, feetY: y, grounded: standing, other: other)
            if playing && !motion.airborne && !motion.swimming && !crowd.isAbove(physics, q, y),
               let bump = crowd.brush(q, vx: motion.vx, vz: motion.vz, feetY: y, clear: { physics.clearLine($0, $1) }) {
                self.meet(bump)
                self.brushed = (cos(self.yaw - atan2(motion.vx, -motion.vz)) < 0 ? 1 : -1) * bump.side * bump.strength
            }
            return q
        }
        let walls = world.walls, ride = ride
        space.climbEnd = { [unowned self] grip in
            let boat = grip.vessel ?? Fleet.skiff
            guard grip.boat, ride?.takeHelm(boat) == true else { return }
            self.life.say(boat == Fleet.skiff ? "Você está a bordo." : "Você assumiu o leme. Use o movimento para pilotar.", 2.6)
            self.focus = nil
        }
        space.ledge = { p, y, heading, drive, speed in
            func busy(_ x: Double, _ z: Double, _ r: Double) -> Bool { edge(x, z) || crowd?.occupied(x, z, radius: r) == true }
            if y < 0.04, let boat = ride?.ledge(p, heading, within: 1.64) { return boat.grip }
            if y < 0.2, let grip = quay?.ledge(p, y, heading, busy: { busy($0, $1, 0.31) || physics.blocked($0, $1) }) { return grip }
            return walls.ledge(physics, p, y, heading, drive, speed) { busy($0, $1, 0.33) || quay?.deck($0, $1) != nil || quay?.occupied($0, $1) == true }
        }
        return space
    }

    /// The boats on their ropes and at work, before he moves among them.
    private func float(_ dt: Double) {
        guard let quay = world.quay else { return }
        let wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        ride?.rest(dt, time: time, wave)
        if ride?.isActive != true { moor(quay, wave) }
        afloat = mix(ride?.isActive == true ? ride!.zoom : 0, afloat, exp(-5.7 * dt))
    }

    private func moor(_ quay: Quay, _ wave: BoatPose.Wave) {
        fleet = Fleet.plans.enumerated().map { i, plan in 
            i == Fleet.skiff && ride != nil ? ride!.pose : ride?.others.moved(i) ?? .moored(plan, i, time: time, wave)
        }
        quay.moor(fleet)
    }

    /// He is on board: the boat moves him, unless he jumps over the side.
    private func sail(_ dt: Double, _ input: GameInput, _ space: TravelSpace) {
        guard let ride, let quay = world.quay else { return }
        let side = abs(input.moveX) > 0.38 ? (input.moveX < 0 ? -1.0 : 1) : 0, wasOffered = side != 0 && side == offeredSide
        var hop = input.jump && !motion.airborne
        if hop && side != 0 {
            if leap(side) {
                motion.update(dt, hero, Drive(), space)
                return
            }
            // The button said "Nadar": he does not hop in place instead.
            if wasOffered { hop = false; life.say("Passagem bloqueada. Escolha um lado livre.", 2) }
        }
        let wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        if ride.tick(hero, &yaw, Helm(x: input.moveX, y: input.moveY, run: input.run), idle: lookIdle, dt, time: time, wave) { did(Deed(id: "ride:splash")) }
        moor(quay, wave)
        if ride.isActive && !ride.isCrossing {
            motion.ride(dt, hero, floor: ride.seat.y, jump: hop && ride.canHop)
        } else {
            motion.reset(hero.pos, floor: ride.floor(hero.pos.x, hero.pos.z) ?? world.floor(hero.pos.x, hero.pos.z), free: false)
        }
        offeredSide = side != 0 && ride.canHop && !motion.airborne && ride.clearSide(side) ? side : 0
    }

    /// Over the side into the water, onto a pier or onto the shore. The boat drops its anchor.
    private func leap(_ side: Double) -> Bool {
        guard let ride else { return false }
        let seat = ride.seat.y, heading = (side > 0 ? .pi : 0) - ride.helmPose.yaw, speed = ride.velocity
        guard ride.dropAnchor(side) else { return false }
        motion.jumpOverboard(hero, seat: seat, heading: heading, inertia: speed)
        offeredSide = 0
        return true
    }

    /// Oars, tiller, sheet and pole of a borrowed boat, and the wake that it leaves.
    private func steer() {
        guard let ride else { return }
        let terrain = world.terrain
        let splashed = rig?.update(ride, hero, isSteady: !motion.airborne, time: time, { [unowned self] in self.waterHeight($0, $1) }, bed: { renderedGroundHeight(terrain, $0, $1) },
                                   strike: { [unowned self] in self.touches.append(($0, $1, $2, 0)) })
        if splashed == true { did(Deed(id: "ride:splash")) }
    }

    /// What the button of the jump does now, nil when it does nothing.
    public var jumpLabel: String? {
        if let ride, ride.isActive { return ride.canHop ? offeredSide != 0 ? "Nadar" : "Pular" : nil }
        switch motion.button {
        case .jump: return "Pular"
        case .swim: return "Nadar"
        case .climb: return "Subir"
        }
    }

    /// The boats as they are drawn now.
    public var boats: BoatPicture {
        var picture = BoatPicture(fleet, ride, rig, moorings, gates, hero: hero.pos, light: Double(light.environment)) { [unowned self] in self.waterHeight($0, $1) }
        if let neighbours {
            let creel = neighbours.creel
            picture.ropes += neighbours.crew.lines + (creel.cord.map { [CordSegment($0.from, $0.to, 0.009, color: colorBytes(0xd3b376))] } ?? [])
            picture.creel = creel.place.map { CreelPicture(at: creel.at, turn: creel.turn, hasStraps: creel.hasStraps, isHome: $0 == .stern) }
        }
        return picture
    }

    /// People first, so that the objects meet them where they are now.
    private func live(_ dt: Double, _ input: GameInput, _ playing: Bool) {
        talk.tick(dt)
        if let people {
            let eye = shown?.eye ?? camera(portrait: true).eye
            people.update(player: hero.pos, feetY: motion.y, dt: dt, eye: eye)
        }
        guard let objects else { return }
        objects.people.begin(around: hero.pos)
        for r in people?.crowd.near ?? [] where distance(r.pos, hero.pos) < ObjectPeople.range { objects.people.add(String(r.id), at: r.pos, ground: r.y) }
        objects.people.end()
        objects.hands.button(hero, feet: motion.y, dt, down: playing && input.actionHeld)
        objects.hands.follow(dt, hero, feet: motion.y, wet: motion.swimming || motion.climbing)
        objects.advance(dt, hero: hero.pos, feet: motion.y)
    }

    /// The lake around him, and the stone that he throws over it.
    private func stir(_ dt: Double) {
        if let heading = skipping.heading, speed < 0.16 {
            let turn = atan2(sin(heading - hero.heading), cos(heading - hero.heading))
            hero.heading += turn * (1 - exp(-12 * dt))
        }
        let busy = ride?.isActive == true || motion.airborne || motion.swimming || motion.climbing || carrying || speed > 0.25 || talk.current != nil || fishing?.isActive == true
        skipping.update(dt, hero.pos, yaw: yaw, interrupted: busy)
        wake.update(dt, .init(at: hero.pos, heading: hero.heading, speed: speed, depth: motion.depth, wet: motion.wet && ride?.isActive != true,
                              swim: motion.swim, stroke: motion.stroke, splash: motion.splash, kick: motion.kick, walkTime: walkTime), time: time)
        for t in touches { contacts.strike(t.x, t.z, strength: t.power, time: time - t.age) }
        touches.removeAll(keepingCapacity: true)
    }

    /// The fishermen, and the basket in the hands that have it now.
    private func carry(_ dt: Double) {
        guard let neighbours, let quay = world.quay else { return }
        let terrain = world.terrain, wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        neighbours.crew.portraits = people?.portraits ?? []
        neighbours.crew.update(time, hero.pos, fleet)
        let helm = ride.flatMap { $0.isActive && !$0.isCrossing ? (pose: $0.helmPose, scale: $0.helmScale) : nil }
        neighbours.creel.carry(time, dt, neighbours.stage, .init(at: Point3(hero.pos, y: motion.y), heading: hero.heading), helm: helm,
                               owner: fleet[CreelFavour.owner], wave: wave, clear: motion.swimming ? { terrain.heightAt($0, $1) < -0.28 && quay.canFloat($0, $1) } : nil)
    }

    /// He can speak over the water or reach for the basket: he wades, swims or steers, and nothing else holds him.
    private var waterContext: CreelFavour.Context? {
        guard missions.phase != .line, missions.phase != .intro, story?.isSpeaking != true, !carrying, !motion.climbing else { return nil }
        if let ride, ride.isActive {
            guard ride.isManual else { return nil }
            let hull = ride.helmPose
            return .init(pos: Vec2(ride.seat.x, ride.seat.z), aboard: true, deck: .init(at: Vec2(hull.x, hull.z), yaw: hull.yaw, scale: ride.helmScale))
        }
        return motion.wet ? .init(pos: hero.pos) : nil
    }

    private func did(_ deed: Deed) {
        deeds.append(deed)
        tasks.action(deed.id, service: deed.service, coins: deed.coins)
    }

    private func meet(_ bump: StreetBump) { if let r = people?.crowd.people[bump.id] { talk.exchange(bump, with: r) } }

    // MARK: The button

    /// True when it was the call of the mission.
    private func use(_ target: ActionTarget?, _ input: GameInput, now: Double) -> Bool {
        guard let target else { return false }
        if target.action != .standUp { rest.reset() }
        switch target.action {
        case .call: return true
        case .teach: teaching = true
        case .openDoor(let id), .closeDoor(let id): if life.toggleDoor(id, hero.pos) { did(Deed(id: "door:\(id)")) }
        case .fixture(let kind, let house): if life.use(kind, house) { did(Deed(id: "\(kind.rawValue):\(house)")) }
        case .station(let id):
            let before = life.trade.coins
            if let kind = market?.stations[id].kind, handwork?.canTrade(kind) == false { break }
            if market?.use(id) == true {
                did(Deed(id: "station:\(id)", service: market?.stations[id].kind.rawValue ?? "", coins: life.trade.coins - before))
                if let seat = market?.stations[id], seat.kind == .seat { _ = rest.begin(seat, hero, motion) }
            }
            people?.crowd.near.first { $0.station?.id == id }?.attention = 2.3
        case .fillAtShore:
            life.bag.water = Satchel.limit
            life.persist()
            life.say("Cantil cheio. Guarde a água para a caminhada.", 2.6)
            did(Deed(id: "shore:fill"))
        case .skipStone: if skipping.start(hero.pos, feet: motion.y, yaw: yaw, pitch: pitch) { did(Deed(id: "shore:skip")) }
        case .standUp: rest.leave()
        case .net:
            if carrying { life.say("Deixe sua carga antes de lançar a rede."); break }
            guard let result = fishing?.use(hero.pos) else { break }
            if result.coins > 0 {
                life.trade.coins += result.coins
                life.persist()
            }
            life.say(result.message)
            did(Deed(id: "harbor:net", coins: result.coins))
        case .work(let action):
            if handwork?.use(action, hero, speed: speed) == true { did(Deed(id: action.id)) }
        case .ride(.off(let side)):
            if !leap(side) { life.say("A lateral ficou ocupada. Vire para um trecho livre.") }
            focus = nil
        case .ride(let action):
            guard let said = ride?.use(action, hero, loaded: carrying) else { break }
            life.say(said)
            did(Deed(id: "ride:" + action.name))
            if action == .deck { focus = nil }
        case .greetSailor(let boat): _ = neighbours?.greet(boat, hero.pos, time: time)
        case .loan(let boat, let isReturn):
            if let boats = ride?.others, neighbours?.handOver(boat, isReturn: isReturn, boats, hero.pos, time: time) == true { focus = nil }
        case .creel(let step):
            guard let kept = neighbours?.help(step, waterContext, time: time, now: now) else { break }
            if !kept { life.say("O progresso da busca só vale nesta visita.", 3.5) }
            if step != .help { did(Deed(id: "basket:" + step.rawValue)) }
            focus = nil
        case .object(let action):
            guard let objects, objects.hands.use(action, hero, feet: motion.y, down: input.actionHeld) else { break }
            if case .take = action {
                life.say(ObjectHands.hint)
                did(Deed(id: "work:take-prop"))
            }
        case .talk(let id):
            if let r = people?.crowd.greet(id) { talk.greet(r, label: StreetCrowd.label(r)) }
        case .gift(let id):
            if let r = people?.crowd.greet(id), let line = market?.offer(StreetCrowd.label(r)) {
                talk.thank(line, r, 4.1)
                did(Deed(id: "gift:\(id)"))
            }
            focus = nil
        case .passage(let id):
            if let bump = people?.crowd.askPassage(id, hero.pos, heading: hero.heading, height: motion.y) { meet(bump) }
        }
        return false
    }

    /// The next thing the button could do here.
    public func switchTarget() {
        let list = missions.phase == .intro ? [] : candidates().map(\.action)
        guard list.count > 1 else { return }
        let now = focus.flatMap(list.firstIndex(of:)) ?? 0
        focus = list[(now + 1) % list.count]
        target = availableTarget()
    }

    private func availableTarget() -> ActionTarget? {
        let list = candidates()
        hasChoice = list.count > 1
        if let chosen = list.first(where: { $0.action == focus }) { return chosen }
        focus = nil
        return list.first
    }

    /// What he can do here, with the people of the lake. The basket within reach comes first, an offer of help comes last.
    private func candidates() -> [ActionTarget] {
        neighbours?.look(waterContext, ride?.others, time: time)
        var list = ashore()
        guard let neighbours, list.first?.action != .call else { return list }
        func over(_ action: Action, _ label: String, _ at: Vec2, _ y: Double, _ kind: ActionTarget.Kind) -> ActionTarget {
            ActionTarget(action: action, kind: kind, label: label, anchor: at, height: y, reached: true)
        }
        if let s = neighbours.sailor { list.append(over(.greetSailor(s.boat), "Cumprimentar", s.at, s.height, .talk)) }
        if let o = neighbours.loan { list.append(over(.loan(o.boat, isReturn: o.isReturn), o.label, o.at, o.height, .talk)) }
        if let o = neighbours.offer {
            list.insert(over(.creel(o.step), o.label, o.anchor, o.height, o.step == .pick ? .act : .talk), at: o.step == .help ? list.count : 0)
        }
        return list
    }

    /// What is in his hands, then the mission, then things to do, then people.
    private func ashore() -> [ActionTarget] {
        let feet = motion.y
        func here(_ action: Action, _ label: String) -> ActionTarget {
            ActionTarget(action: action, kind: .act, label: label, anchor: hero.pos, height: feet, reached: true)
        }
        if let ride, ride.isActive { return missions.phase == .line ? [] : ride.targets(hero.pos).map { here(.ride($0.action), $0.label) } }
        if let hands = objects?.hands, hands.carrying { return hands.prompts(hero, feet: feet).prefix(1).map { here(.object($0.action), $0.label) } }
        guard motion.standing, missions.phase != .line, story?.isSpeaking != true else { return [] }
        if missions.phase == .play, case .call(let at, let radius, _) = world.goals[missions.mission], distance(hero.pos, at) <= radius { return [here(.call, "Chamar")] }
        let wet = motion.depth > 0
        var targets = story?.offersTeaching == true ? [here(.teach, Teaching.action)] : []
        if wet && motion.depth <= 0.82 && life.bag.water < Satchel.limit { targets.append(here(.fillAtShore, "Encher cantil")) }
        if speed < 0.16, talk.current == nil, !carrying, fishing?.isActive != true, skipping.canStart(hero.pos, feet: feet, yaw: yaw) {
            targets.append(here(.skipStone, StoneSkipping.action))
        }
        if world.floor(hero.pos.x, hero.pos.z) < -0.52 { return targets }
        if let label = rest.leaveLabel { targets.insert(here(.standUp, label), at: 0) }
        targets += life.targets(hero.pos) + (market?.targets(hero.pos) ?? []).filter { t in rest.station.map { t.action != .station($0) } ?? true }
        targets += (handwork?.targets(hero, speed: speed) ?? []) + (fishing?.targets(hero.pos) ?? [])
        if fishing?.isActive != true { targets += (ride?.targets(hero.pos) ?? []).map { here(.ride($0.action), $0.label) } }
        let free = !carrying && fishing?.isActive != true
        for p in free ? objects?.hands.prompts(hero, feet: feet) ?? [] : [] {
            targets.append(ActionTarget(action: .object(p.action), kind: .act, label: p.label, anchor: p.anchor, height: feet, reached: true))
        }
        if let crowd = people?.crowd {
            let near = Dictionary(uniqueKeysWithValues: crowd.near.prefix(40).map { ($0.id, $0) })
            for o in crowd.talkable(hero.pos) {
                guard let r = near[o.resident] else { continue }
                targets.append(ActionTarget(action: .talk(r.id), kind: .talk, label: o.label, anchor: r.pos, height: r.y))
                if life.trade.figs > 0 {
                    targets.append(ActionTarget(action: .gift(r.id), kind: .talk, label: "Oferecer figos · " + StreetCrowd.label(r), anchor: r.pos, height: r.y, explicit: true))
                }
            }
            if free, !wet, neighbours?.stage != .returned, world.quay?.deck(hero.pos.x, hero.pos.z) == nil, let o = crowd.passageOffer(hero.pos, heading: hero.heading, height: feet),
               let r = near[o.resident] { targets.append(ActionTarget(action: .passage(o.resident), kind: .talk, label: o.label, anchor: r.pos, height: r.y)) }
        }
        return ActionTarget.ranked(targets, hero, height: feet) { [physics = world.physics] in physics.clearLine($0, $1) }
    }

    private func look(_ input: GameInput, _ dt: Double) {
        lookIdle = input.lookX != 0 || input.lookY != 0 ? 0 : lookIdle + dt
        // Touch gain 1.6 of input.ts, then the orbit rates of main.ts.
        let gain = 1.6 * sensitivity / 100
        yaw += input.lookX * gain * 0.0042
        pitch = clamp(pitch + input.lookY * gain * 0.003, -0.25, 0.85)
    }

    private func animate(_ dt: Double) {
        var speed = speed
        if let ride, ride.isActive { speed = ride.isCrossing ? distance(walkedFrom, hero.pos) / dt : ride.deck.isActive ? ride.deck.speed : 0 }
        walkedFrom = hero.pos
        let walking = speed > 0.06 && !motion.airborne
        walkWeight = mix(walkWeight, walking ? 1 : 0, 1 - exp(-12 * dt))
        if walking { walkTime += dt * cadence(speed) }
    }

    public func camera(portrait: Bool) -> CameraPose {
        let physics = world.physics
        let base = portrait ? 5.2 : 4.4
        let fov = portrait ? 62.0 : 52.0
        let indoors = physics.home(at: hero.pos) != nil
        let range = missions.phase == .intro ? 7 : indoors ? min(2.48, base) : mix(base * (1 - 0.18 * motion.swim), portrait ? 13.6 : 11.75, afloat)
        let angle = missions.phase == .intro ? 0.24 : indoors ? min(0.39, pitch) : pitch + 0.075 * (motion.swim + afloat)
        // On the waves the camera keeps the seat and only a part of the hop.
        let follow = ride.map { $0.isActive && !$0.isCrossing ? $0.seat.y + 0.36 * (motion.y - $0.seat.y) : motion.followY } ?? motion.followY
        let turn = missions.phase == .intro ? yaw + 0.12 * time : yaw
        let head = Point3(x: hero.pos.x, y: max(0.54, follow + 1.55 - rest.cameraDrop), z: hero.pos.z)
        var eye = Point3(x: head.x - sin(turn) * cos(angle) * range, y: head.y + sin(angle) * range,
                         z: head.z + cos(turn) * cos(angle) * range)
        eye.y = max(eye.y, max(world.floor(eye.x, eye.z), 0) + 0.4)
        let hit = min(physics.cameraRay(head, eye, radius: 0.16), handwork?.bench.ray(head, eye, 0.16) ?? 1)
        if hit < 1 {
            let length = (pow(eye.x - head.x, 2) + pow(eye.y - head.y, 2) + pow(eye.z - head.z, 2)).squareRoot()
            let u = max(0.095, hit * length - 0.055) / max(length, 0.001)
            eye = Point3(x: mix(head.x, eye.x, u), y: mix(head.y, eye.y, u), z: mix(head.z, eye.z, u))
        }
        // Sitting, the face stays above the buttons. Near a wall the arm of the camera is short, and so is the correction.
        let length = pow(pow(eye.x - head.x, 2) + pow(eye.y - head.y, 2) + pow(eye.z - head.z, 2), 0.5)
        let aim = Point3(x: head.x, y: head.y - rest.cameraTilt * smoothstep(length, 0.65, 2.82), z: head.z)
        let pose = CameraPose(eye: eye, target: aim, fov: fov)
        shown = pose
        return pose
    }
}
