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
    /// What stands in the streets, as the animals need it. Nil without the baked village.
    let solids: SceneryFile.Solids?
    /// The region around the village and the piers of its towns. The village alone has neither.
    public let galilee: Galilee?
    /// The market of the street and the gear on the beach, with the baked village only.
    private(set) var furnishing: Furnishing?
    /// Where he lives, with the baked village only.
    public let home: Dwelling?
    public let ports: [RegionalPort]

    /// `scenery`: stalls, walls, trees and the harbour, which only the baked village knows. The loose objects are not here:
    /// `ObjectPhysics` adds theirs.
    public init(meta: Data, heights: Data, episode: Data, scenery: SceneryFile? = nil, region: RegionFiles? = nil) throws {
        let decoder = JSONDecoder()
        let world = try decoder.decode(WorldMeta.self, from: meta)
        let t = try Terrain(meta: world, cm: decodeHeights(decoder.decode(HeightsFile.self, from: heights)))
        let town = world.places.first { $0.id == "Capernaum" }
        let routes = try missionRoutes(t)
        let lots = districts(t, original: settlementLayout(t, routes, cx: town?.x ?? 0, cz: town?.z ?? 0), routes: routes)
        terrain = t
        self.episode = try decoder.decode(EpisodeData.self, from: episode)
        self.routes = routes
        var homes = lots.enumerated().map { planDwelling(t, $0.element, id: $0.offset) }
        let solids = scenery?.solids
        self.solids = solids
        let own = solids == nil ? nil : HomeHouse.choose(homes, start: WorldMeta.point(world.points.start))
        if let own { homes[own] = HomeHouse.settled(homes[own]) }
        self.homes = homes
        home = own.map { homes[$0] }
        // The ground grows before anything asks for its edges.
        let galilee = try region.map { try Galilee(t, field: $0.field, roads: $0.roads, places: $0.places, relief: $0.relief, beyond: $0.beyond) }
        self.galilee = galilee
        // The feet of the ladders and the run over the low walls stay free of goods.
        let free = RoofLadder.yards(homes) + StoneWalls.lanes((solids?.stones ?? []).map(Obstacle.init(baked:)))
        furnishing = solids.map { [galilee, homes, home] in Furnishing(t, $0, homes: lots, routes: routes, free: free, dwellings: homes, galilee: galilee, home: home) }
        let physics = VillagePhysics(t, homes: homes + (galilee?.homes ?? []), extras: ((solids?.village ?? []) + (solids?.trees ?? [])).map(Obstacle.init(baked:))
            + (scenery.map { Dressing.bodies($0, t) } ?? []) + (galilee?.stations.flatMap(\.colliders) ?? []) + (furnishing?.dressing.solids ?? []), halls: furnishing?.dressing.halls ?? [])
        self.physics = physics
        ports = galilee == nil ? [] : RegionalPort.plans(height: { t.heightAt($0, $1) }, blocked: { physics.blocked($0, $1) },
                                                         seatOffset: Floatation.station * SkiffPilot.berth.scale)
        goals = episodeGoals(world)
        walls = StoneWalls((solids?.stones ?? []).map(Obstacle.init(baked:)), in: physics)
        quay = scenery.map { Quay($0.quay, rock: $0.rock) }
        for box in (solids?.bodies ?? []).map(Obstacle.init(baked:)) + (quay?.bodies ?? []) + ports.flatMap(\.bodies) { physics.addBody(box) }
        for box in (solids?.screens ?? []).map(Obstacle.init(baked:)) + dressing.screens { box.isCloth = true; physics.addScreen(box) }
        for box in quay?.sight ?? [] { physics.addRail(box) }
        for f in scenery.map({ Foliage.all($0, dressing) }) ?? [] { physics.addFoliage(f) }
    }

    /// What the app lays in the baked village.
    public var dressing: Dressing { furnishing?.dressing ?? Dressing() }
    /// The same world without the lists of shapes to draw, from which only the scenery is built. The game keeps this one.
    public var built: Cafarnaum {
        var world = self
        world.furnishing?.dressing.forgetShapes()
        return world
    }
    /// The stalls of the fairs, numbered from 0.
    public var stalls: [Station] { furnishing?.stations ?? [] }

    /// The boards of the piers of the village and of the region, nil beside them.
    public func deck(_ x: Double, _ z: Double) -> Double? {
        if let y = quay?.deck(x, z) { return y }
        for p in ports { if let y = p.deck(x, z) { return y } }
        return nil
    }
    /// The boards of a pier, or the ground and the floors.
    public func floor(_ x: Double, _ z: Double) -> Double { deck(x, z) ?? physics.heightAt(x, z) }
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
    /// What he asked for in the fan of gestures since the last frame.
    public var gesture: FreeGesture?
    public init() {}
}

public struct CameraPose: Equatable, Sendable {
    public var eye: Point3
    public var target: Point3
    /// Vertical field of view in degrees.
    public var fov: Double

    public init(eye: Point3, target: Point3, fov: Double) { self.eye = eye; self.target = target; self.fov = fov }
}

public final class GameSimulation {
    public enum Action: Equatable, Sendable {
        case call, openDoor(Int), closeDoor(Int), object(ObjectPrompt.Action), talk(Int), gift(Int), passage(Int)
        case fixture(Fixture.Kind, Int), station(Int), fillAtShore, teach, net, skipStone, standUp, work(Workshop.Action), ride(BoatRide.Action)
        case greetSailor(Int), creel(CreelFavour.Step)
        /// Asks a fisherman for the helm of his boat, or gives it back.
        case loan(Int, isReturn: Bool)
        /// The way to a well with a neighbour, the rope of the well, a ladder or a jump between roofs, and an animal.
        case well(WellVisit.Action), rope(WellDraw.Action), roof(RoofVisit.Action), animal(AnimalAction)
        /// An errand between the towns at a counter, and the windlass of a pier, by their names.
        case journey(String), hoist(String)
        /// The bed of his house.
        case bed(BedAction)
        /// Something of a mission or of somebody whom he meets in the streets, by the name that its scene gave it.
        case scene(String)
        /// Goes on with what he teaches, ends it, or lets those who walk with him go.
        case gesture(GestureStep)
    }

    public let world: Cafarnaum
    public let hero = Walker()
    public let motion = Traversal()
    public internal(set) var missions = MissionState()
    public internal(set) var save: Save
    /// The finger stays on the button.
    public internal(set) var isHolding = false
    public internal(set) var target: ActionTarget?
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
    public internal(set) var fleet: [BoatPose] = []
    let moorings: [Mooring], gates: [RopeGate]
    /// Oars, tiller and pole of the boat that he borrowed.
    public internal(set) var rig: HelmRig?
    /// 0 on land, 1 when the camera has drawn back to show the boat.
    public internal(set) var afloat = 0.0
    /// Seconds since he last turned the camera.
    var lookIdle = 9.0
    /// Width by height of the picture that he sees.
    var pictured = 2.17
    /// Metres that the camera stays farther behind him than on a quiet walk alone.
    var roomBehind = 0.0
    /// The arm of the camera: in at once before a wall, out again without a jump. `orbitEye` is where it alone would have the eye.
    var boom = Spring1(x: 0), boomedAt = -1.0, orbitEye = Point3(x: 0, y: 0, z: 0)
    /// Where the eye has gone from its place behind him because there is no room for it.
    var detour = CameraDetour()
    /// Behind the first page: where he stands, and the part of the circle the camera has if it cannot go round him there.
    var opening: (at: Vec2, arc: OpenArc?)?
    /// How much of him the picture shows. With a wall at his back the eye is so near that he would fill it, and then he leaves it.
    public internal(set) var heroSeen = 1.0
    /// 0 on his feet, 1 seated on the ground.
    public var heroSeated: Double { ease(gestures.seat) }
    var rounding = Rounding()
    /// The button of the jump offered the water on this side.
    var offeredSide = 0.0
    /// The region, the way back, the teaching and the reading. Tests of the bare world have none.
    public private(set) var story: Story?
    /// The rope of the well, the neighbour who shows the way to it, and the ladders to the roofs.
    public private(set) var draw: WellDraw!
    public private(set) var visit: WellVisit?
    public private(set) var roofs: RoofVisit!
    /// Hens and donkeys, once their private models have been given to `bring`.
    public private(set) var animals: AnimalLife?
    /// His body, once the private model has been given to `wear`, and its joints in this frame.
    public internal(set) var body: HeroBody?
    /// False gives the steps of the web version back, which begin and end at once, to compare the two.
    public var hasWeight = true { didSet { body?.showsWeight = hasWeight } }
    public internal(set) var joints: [Mat4] = []
    var tunic: HeroTunic?
    /// The two callings of the passage, once the baked village is there. The four appear when `gather` has given them their bodies.
    public private(set) var calling: Calling?
    /// His speed over the ground as his feet have to show it.
    public internal(set) var pace = 0.0
    /// What the feet near the eye left in sand and dust.
    public internal(set) var prints = Footprints()
    /// The dust they lifted.
    public internal(set) var dust = StepDust()
    var treads = Treads()
    /// The shoulder of a passer-by against his: how hard, to the right when positive, and how long ago.
    var shove = (power: 0.0, age: 9.0)
    var wellCamera: WellCamera!
    var careCamera = CareCamera()
    /// How far the aim goes down to the saddle, and when the last picture was framed.
    var saddleTilt = 0.0, framedAt = 0.0
    var patCamera: PatCamera?
    public private(set) var storyEvents: [Story.Event] = []
    /// The people of scenes, what his hands do for them, and the missions of the open world. Nil in tests of the bare world.
    public private(set) var stage: Stage?
    public let care = Care()
    /// What he does of himself, anywhere.
    public private(set) lazy var gestures = FreeGestures(self)
    public private(set) var episodes: EpisodeDirector?
    /// The clock of the save, as it was given with the last frame.
    var now = 0.0
    /// A place he marked on the map. It goes away when he arrives.
    public var pin: MapPin? { get { waypoint.pin } set { waypoint.mark(newValue); judge(newValue) } }
    /// The region with its yards, woods and errands.
    public private(set) var region: OpenRegion?
    /// The way to the mark, the walk along it and the line of the interface that leads there.
    let guide: RegionalGuide, waypoint = Waypoint()
    public let cruise = RoadCruise()
    public internal(set) var compass: Waypoint.Line?
    var walk: GuidedWalk?
    var pinKind: LakeMark.Kind?, pinIsAfloat = false, portMark: MapPin?
    /// He walks freely, outside of the missions; what he had begun of them waits.
    public internal(set) var isVisiting = false
    var shelved: MissionState?
    let kept: VisitCheckpoint
    var footing = SafeFooting(), keptAt = Vec2(0, 0), sinceKept = 0.0
    /// The place of the visit was written.
    public internal(set) var isKept = true
    public internal(set) var light = DayLight()
    /// The hour, the days and his house.
    public let home: HomeLife
    /// How fast the light goes over to the next hour. 1 takes two seconds; a scene can let the day break slowly.
    var dayPace = 1.0
    /// The light of this hour at once, when he opens the game in the middle of a scene.
    func settleLight() {
        if home.isFixed { light = DayLight(life.period); return }
        if home.clock.isRunning || home.clock.period != life.period { home.clock.skip(to: DayClock.hour(of: life.period)) }
        home.known = life.period
        light = DayCourse.light(at: home.clock.hour)
        greetMorning()
    }
    /// Wind, clouds and rain. With `hasWeather` off it is always the breeze for which the original was made.
    public var climate = Climate() { didSet { swell.chop = climate.air.chop } }
    /// Height of the waves now, for what was made before the weather.
    private final class Swell { var chop = 1.0 }
    private let swell = Swell()
    public var hasWeather = true
    /// What he did in this frame that makes a sound, named as in the web version.
    public struct Deed: Equatable, Sendable { public let id: String; public var service = ""; public var coins = 0
        /// Where it was and how hard, for what happens away from him.
        public var at: Vec2?; public var strength = 0.0 }
    public internal(set) var deeds: [Deed] = []
    /// The push of a person he brushed in this frame, to the right of the picture when positive.
    public internal(set) var brushed = 0.0
    /// The camera on its way from the clouds to his shoulder, when a new story begins.
    var arrival = SkyArrival()
    /// Seconds that he has walked against something without getting on.
    var pressing = 0.0, leaning = 0.0, shoving = 0.0
    /// Short editorial message, such as asking for room for the door.
    public var notice: String { life.notice }
    /// The same button could also do something else here.
    public internal(set) var hasChoice = false
    var focus: Action?
    var touches: [(x: Double, z: Double, power: Double, age: Double)] = []
    /// Whether the lake carries his steps, as in Mark 6:48. Only a mission says so. When he leaves it, the lake holds until he is on land.
    enum LakeHold { case no, yes, untilLand }
    var lakeHold = LakeHold.no
    /// The four were left in a boat. They come along the shore as soon as he is on land.
    var isAwaited = false
    var tread = (way: 0.0, isLeft: false)
    /// Oars in the hands of a crew that a scene leads.
    var crewGear: [HelmRig.Piece] = []
    var teaching = false
    /// The first page is still open: the village lives behind it, but no mission goes on.
    public var isWaiting = false
    public private(set) var time = 0.0
    public var yaw = 0.0, pitch = GameSimulation.restingPitch
    public internal(set) var walkTime = 0.0, walkWeight = 0.0
    /// 100 is the original sensitivity.
    public var sensitivity = 100.0

    /// Rings on the lake around the hero, and the foam that he, a stone or a dive leaves on it.
    public internal(set) var contacts = LakeContacts()
    public internal(set) var wake: SwimWake
    /// Sitting on a bench, and skipping a stone over the lake.
    public let rest: BenchRest
    public let bed: BedRest?
    public let skipping: StoneSkipping

    var shown: CameraPose?
    /// Where the camera of the last picture was, on the ground plan.
    public var shownEye: Vec2? { shown.map { Vec2($0.eye.x, $0.eye.z) } }
    static let margin = 60.0

    /// `village` keeps what he did in the houses and at the stalls.
    /// `bible` and `lesson` are the reading order and Mark 1:21–22, `place` is where the teaching happens.
    /// `isDetailed` shows the trees and the people of the region from farther away.
    public init(_ world: Cafarnaum, save: Save, objects: ObjectPhysics? = nil, people: Townspeople? = nil, village: KeyValueStore? = nil,
                bible: BibleData? = nil, lesson: TeachingData? = nil, place: TeachingPlace? = nil, isDetailed: Bool = false,
                missions book: [Episode] = []) {
        self.world = world
        self.save = save
        self.objects = objects
        self.people = people
        life = Household(world.physics, isRegional: world.galilee != nil)
        life.bind(save.id, village)
        home = HomeLife(world.home)
        home.bind(save.id, village, period: life.period)
        light = DayCourse.light(at: home.clock.hour)
        market = people.map { [life] in MarketPlay($0.market, life) }
        market?.isClosed = { [weak people] in people?.crowd.isClosed($0) == true }
        market?.day = home.clock.day
        region = world.galilee.map { [market] in OpenRegion(world, $0, market: market, catalog: people?.catalog, isDetailed: isDetailed) }
        region?.journey?.bind(save.id, village)
        // The wider land came later: it keeps the places that were saved in the region.
        let isEndless = world.terrain.wider != nil
        kept = VisitCheckpoint(extent: isEndless ? GalileeField.size : world.terrain.extent, margin: Self.margin, isEndless: isEndless)
        kept.bind(save.id, village)
        // He is led around everything that a walker meets, except people: they move on.
        var isOffRoad: (Double, Double) -> Bool = { _, _ in false }
        guide = RegionalGuide(WalkMesh(blocked: { [physics = world.physics] in isOffRoad($0, $1) || physics.blocked($0, $1) }, height: { world.floor($0, $1) }, homes: world.physics.homes,
                                       clearLine: { [physics = world.physics] in physics.clearLine($0, $1) },
                                       gateOpen: { [physics = world.physics] in physics.doors[$0].map { $0.moving ? !$0.open : $0.open } == true }),
                              roads: world.galilee?.network ?? RoadNetwork([]))
        tasks = VillageTasks(life)
        tasks.bind(save.id, village)
        fishing = world.quay?.piers.first.map(Fishing.init)
        ride = world.quay.flatMap { quay in
            BoatRide(world.terrain, piers: quay.piers.map { ($0.x, $0.z, $0.length, $0.half, $0.top) }, story: WorldMeta.point(world.terrain.meta.points.barco),
                     solids: quay.sight)
        }
        ride?.openLake(world.ports)
        moorings = Mooring.lines(world.quay?.piers ?? [])
        gates = world.quay?.piers.first.map(RopeGate.all) ?? []
        rig = world.quay?.piers.first.map { HelmRig(.init(x: $0.x, z: $0.z, length: $0.length, half: $0.half, top: $0.top)) }
        ride?.busy = { [weak people] in people?.crowd.occupied($0, $1, radius: 0.3) == true }
        rest = BenchRest(world.physics)
        bed = world.home.map { [physics = world.physics] in BedRest($0, physics) }
        skipping = StoneSkipping(world.terrain)
        skipping.bind(village)
        wake = SwimWake(world.terrain) { [swell] in lakeSurface($0, $1, time: $2, depth: -world.terrain.heightAt($0, $1), chop: swell.chop) }
        handwork = people.map { [life] in Handwork(life, $0.worktops) }
        handwork?.bind(save.id, village)
        story = bible.map { Story(world, bible: $0, lesson: lesson, place: place, save: save.id, store: village, margin: Self.margin) }
        let lived = story?.lived ?? WorldRecord(village, save: save.id)
        neighbours = people.flatMap { world.quay == nil ? nil : LakeNeighbours($0.catalog, lived) }
        let progress = save.progress(world.episode.id)
        let resumed = progress.missionsDone > 0 && progress.missionsDone < world.episode.missoes.count
        if resumed { missions = MissionState(restoring: world.episode, goals: world.goals, missionsDone: progress.missionsDone) }
        let start = WorldMeta.point(world.terrain.meta.points.start)
        hero.pos = start
        hero.heading = Self.firstLook(world, from: start)
        if let place = save.current, place.episode == world.episode.id, place.mission == missions.mission, resumed || place.mission == 0,
           canStand(place.pos) {
            hero.pos = place.pos
            hero.heading = withoutTurns(place.heading)
        }
        yaw = hero.heading
        isOffRoad = { [unowned self] in self.isOffRoad($0, $1, people: false) }
        tasks.carrying = { [unowned self] in self.carrying }
        market?.needsHands = { [unowned self] in self.episodes?.isRunning == true }
        handwork?.bench.otherwiseBlocked = { [quay = world.quay] x, z, _ in quay?.occupied(x, z) == true }
        handwork?.bench.bystander = { [weak people] in people?.crowd.occupied($0, $1, radius: $2) == true }
        handwork?.bench.onImpact = { [unowned self] hit in
            self.did(Deed(id: hit.broken ? "work:crack" : "work:land", service: hit.kind.rawValue))
            if hit.broken { self.life.say(hit.kind == .jar ? "O jarro quebrou. Recolha os cacos." : "A tigela quebrou. Recolha os cacos.", 3.1) }
        }
        let edge: (Double, Double) -> Bool = { !world.terrain.inside($0, $1, margin: Self.margin) }
        rest.busy = { [weak people, quay = world.quay, unowned self] x, z in edge(x, z) || self.region?.blocked(x, z, self.ride) == true || quay?.occupied(x, z) == true || people?.crowd.occupied(x, z, radius: 0.34) == true }
        bed?.busy = { [weak people] x, z in people?.crowd.occupied(x, z, radius: bodyRadius) == true }
        skipping.clear = { [weak self, weak people, quay = world.quay, physics = world.physics] x, z in
            if edge(x, z) || physics.blocked(x, z, radius: 0.32) || people?.crowd.occupied(x, z, radius: 0.68) == true { return false }
            return world.deck(x, z) == nil && self?.region?.blocked(x, z, self?.ride) != true && quay.map { !$0.occupied(x, z) && !$0.hull(x, z, from: Vec2(1e6, 0)) } ?? true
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
        objects?.air = { [unowned self] in self.climate.air.velocity(at: $0, height: $1) }
        objects?.letBreak { [unowned self] in
            self.did(Deed(id: "work:crack", service: "jar", at: Vec2($0.place.x, $0.place.z)))
        }
        life.hasWater = { [unowned self] in self.objects?.stands("house:\($0)") ?? true }
        objects?.hands.isTaken = { [unowned self] p, r in self.people?.crowd.occupied(p.x, p.z, radius: r) == true || self.stage?.occupied(p.x, p.z, radius: r) == true }
        objects?.hands.onRelease = { [unowned self] thrown in if thrown { self.did(Deed(id: "work:toss")) } }
        climbAndDraw()
        if world.quay != nil { setCalling() }
        setStage(book, village)
        // A saved game is looked at before its first step: on 27/12/2026 the ropes of boats that lay nowhere yet closed it for good.
        if let quay = world.quay { moor(quay) { [unowned self] in self.waterHeight($0, $1) } }
    }

    /// Ground, ways and sight for the people of scenes. They walk where he can be led, but not through other people.
    private func setStage(_ book: [Episode], _ village: KeyValueStore?) {
        guard let people else { return }
        let physics = world.physics, world = world
        var mesh = guide.mesh
        mesh.blocked = { [unowned self] in self.isOffRoad($0, $1, people: false) || physics.blocked($0, $1, radius: 0.26) }
        stage = Stage(people.catalog, StageGround(floor: { world.floor($0, $1) }, support: { physics.supportAt($0, $1, feetY: $2, grounded: true) }, move: { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: true) }, mesh: mesh,
                                                  sees: { physics.cameraRay($0, $1, radius: 0.02) > 0.98 }))
        calling?.mesh = mesh
        let director = EpisodeDirector(self, book: book, EpisodeRecord(village, save: save.id))
        episodes = director
        director.openStreets()
    }

    /// The four that he calls, from their private models. One without a model is not there.
    public func gather(_ models: [Disciple.Name: SkinnedModel], walks: WalkLibrary? = nil) {
        for name in Disciple.Name.allCases { if let model = models[name] { calling?.add(name, model, walks: walks, terrain: world.terrain) } }
    }

    private func setCalling() {
        let physics = world.physics, world = world, crowd = people?.crowd
        let calling = Calling(world, catalog: people?.catalog, .init(
            floor: { world.floor($0, $1) }, bed: { world.terrain.heightAt($0, $1) }, wave: { [unowned self] in self.waterHeight($0, $1) },
            move: { physics.moveBody($0, dx: $1, dz: $2, feetY: $3, grounded: true) },
            isBlocked: { [unowned self] x, z in physics.blocked(x, z) || world.quay?.occupied(x, z) == true || self.region?.blocked(x, z, self.ride) == true || self.calling?.boats.contains { $0.holds(x, z) } == true },
            chop: { [swell] in swell.chop },
            others: { p in crowd?.near.prefix(24).compactMap { squared($0.pos, p) < 1.4 ? $0.pos : nil } ?? [] }))
        calling.strike = { [unowned self] in self.touches.append(($0, $1, $2, $3)) }
        // The hull stops his feet and the camera, as those at the piers do.
        for b in calling.boats { physics.addBody(b.solid); physics.addScreen(b.solid) }
        self.calling = calling
    }

    /// The well, the way to it and the roofs, which need everything else to exist.
    private func climbAndDraw() {
        let physics = world.physics, quay = world.quay, crowd = people?.crowd, terrain = world.terrain, world = world
        let roots = world.solids?.roots ?? []
        func isTree(_ x: Double, _ z: Double, _ r: Double) -> Bool { roots.contains { squared(Vec2($0[0], $0[1]), Vec2(x, z)) < ($0[2] + r) * ($0[2] + r) } }
        func isShore(_ x: Double, _ z: Double) -> Bool { world.deck(x, z) != nil || quay?.occupied(x, z) == true || quay?.hull(x, z, from: Vec2(1e6, 0)) == true }
        roofs = RoofVisit(physics, hero, motion) { p in
            !terrain.inside(p.x, p.z, margin: Self.margin) || isTree(p.x, p.z, 0.26) || crowd?.occupied(p.x, p.z, radius: 0.30) == true
        }
        draw = WellDraw(.init(clear: { [unowned self] s, p, q in
            let isFree = physics.levelGround(p, q, y: s.y) { x, z in isTree(x, z, bodyRadius) || isShore(x, z) || crowd?.occupied(x, z, radius: 0.306) == true }
            return isFree && self.animals?.isClear(p, q) != false
        }, fill: { [unowned self] s in
            guard self.handwork?.canTrade(.well) != false, let market = self.market else { return false }
            market.fill()
            self.life.persist()
            self.visit?.filled(s.id)
            self.tasks.action("station:\(s.id)", service: "well", coins: 0)
            return true
        }, notice: { [unowned self] in self.life.say($0, $1) }, hold: { [unowned self] in self.visit?.drawing($0) }))
        visit = crowd.map { crowd in
            WellVisit(hero, crowd.people, crowd.guide, .init(clear: { physics.clearLine($0, $1) }, free: { [unowned self] p in
                !physics.blocked(p.x, p.z) && !physics.isInside(p) && world.deck(p.x, p.z) == nil && self.region?.blocked(p.x, p.z, self.ride) != true && self.animals?.occupied(p.x, p.z, radius: 0.34) != true
            }, notice: { [unowned self] in self.life.say($0, $1) }, say: { [unowned self] in self.talk.say($0, $1, self.hero) }, hush: { [unowned self] in self.talk.clear() }))
        }
        wellCamera = WellCamera(.init(ray: { [unowned self] in min(physics.cameraRay($0, $1, radius: $2), self.handwork?.bench.ray($0, $1, $2) ?? 1) },
                                      floor: { [world] in max(world.floor($0, $1), 0) + 0.4 },
                                      inside: { physics.home(at: Vec2($0, $1)) != nil }, trees: isTree))
    }

    /// Hens and donkeys from the private models. Without models there are none.
    public func bring(_ models: [AnimalModel]) {
        guard !models.isEmpty, let solids = world.solids else { return }
        let physics = world.physics, quay = world.quay, crowd = people?.crowd
        let ground = AnimalGround(physics, solids: solids)
        let homes = world.homes + (world.galilee?.homes ?? []), ways = world.routes + (world.galilee?.waysOutside(world.terrain.size / 2) ?? [])
        animals = AnimalLife(models, life, ground: ground, routes: ways, buildings: homes.map(\.plan),
                             start: WorldMeta.point(world.terrain.meta.points.start), wells: world.stalls, isPerson: { crowd?.occupied($0, $1, radius: $2) == true },
                             isShore: { [world, unowned self] x, z in world.deck(x, z) != nil || self.region?.blocked(x, z, self.ride) == true || quay?.occupied(x, z) == true || quay?.hull(x, z, from: Vec2(1e6, 0)) == true })
        patCamera = PatCamera(physics, ground: ground)
    }

    /// Whatever he was in the middle of ends at once, because he is somewhere else now.
    func letGo() {
        care.reset()
        gestures.reset()
        careCamera.reset()
        cruise.cancel()
        walk = nil
        draw.reset()
        visit?.cancel()
        roofs.reset()
        animals?.reset()
        wellCamera.reset()
        patCamera?.reset()
        rest.reset()
        bed?.reset()
    }

    public func canStand(_ p: Vec2) -> Bool {
        p.x.isFinite && p.z.isFinite && world.terrain.inside(p.x, p.z, margin: Self.margin) && !world.physics.blocked(p.x, p.z)
            && world.quay?.occupied(p.x, p.z) != true && world.quay?.hull(p.x, p.z, from: p) != true && region?.blocked(p.x, p.z, ride) != true && calling?.boats.contains { $0.holds(p.x, p.z) } != true
    }

    public func begin() { _ = missions.start() }

    /// Something in his hands: a thing of the streets, a piece of the workshop or the jar of an order.
    public var carrying: Bool { objects?.hands.carrying == true || handwork?.carrying == true }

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
    /// Low ground is the beach only with the lake beside it. The bed of the dry stream in the town lies as low, two hundred metres before.
    func isShore(_ p: Vec2) -> Bool {
        world.terrain.heightAt(p) > 0.6 || (0..<16).contains {
            let a = Double($0) * .pi / 8
            return world.terrain.heightAt(p.x + cos(a) * 45, p.z + sin(a) * 45) < 0
        }
    }

    /// Whoever begins, for the first time or again, looks down the street that leads to the first place. Straight towards it stands a house.
    static func firstLook(_ world: Cafarnaum, from start: Vec2) -> Double {
        let goal = world.goals.first?.at ?? WorldMeta.point(world.terrain.meta.points.beach)
        return heading(from: start, to: Journey.route(world.routes, player: start, goal: goal).first { distance($0, start) > 12 } ?? goal)
    }

    public func restart(now: Double) {
        leaveEpisode()
        episodes?.closeEnd()
        save = save.restarting(world.episode.id, now: now)
        (isVisiting, shelved) = (false, nil)
        arrival.stop()
        missions = MissionState()
        _ = missions.start()
        hero.pos = WorldMeta.point(world.terrain.meta.points.start)
        hero.heading = Self.firstLook(world, from: hero.pos)
        yaw = hero.heading
        pitch = Self.restingPitch
        ride?.secure()
        letGo()
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z))
        objects?.reset()
        // It opens under a fair sky again, unless he chose another.
        let chosen = climate.held
        climate = Climate()
        if let chosen { climate.held = chosen }
        // And by day, unless he keeps the light standing still.
        if !home.isFixed { turn(to: .morning, isCut: true) }
        talk.clear()
        neighbours?.clear()
        pin = nil
        footing.reset()
        story?.restart()
    }

    /// The step of the reading that is being lived.
    public var readingStep: Int {
        story.map { $0.reading.current(shelved ?? missions, shelved == nil ? $0.roam.phase : .off, $0.place == nil ? nil : $0.teaching.phase) } ?? 0
    }

    public var distanceToGoal: Double? { missions.distanceToGoal(world.goals, hero.pos) }

    /// Angle of a place relative to the view, clockwise from straight ahead.
    public func bearing(_ p: Vec2) -> Double {
        let a = heading(from: hero.pos, to: p) - yaw
        return atan2(sin(a), cos(a))
    }
    public var goalBearing: Double? { distanceToGoal.map { _ in bearing(world.goals[missions.mission].at) } }

    public func waterHeight(_ x: Double, _ z: Double) -> Double {
        lakeSurface(x, z, time: time, depth: -world.terrain.heightAt(x, z), chop: climate.air.chop)
    }

    @discardableResult
    public func update(_ dt: Double, _ given: GameInput, now: Double) -> [MissionEvent] {
        guard dt > 0, dt.isFinite else { return [] }
        // As long as the picture comes down to him, nobody walks him out of it.
        let input = arrival.isActive || isWaiting ? GameInput() : given
        arrival.update(dt)
        time += dt
        self.now = now
        deeds.removeAll(keepingCapacity: true)
        brushed = 0
        look(input, dt)
        let playing = missions.phase != .intro && !isWaiting
        isHolding = playing && input.actionHeld
        let jump = prepare(dt, input), space = travel(playing)
        seekPath()
        float(dt)
        move(dt, input, jump: jump, space)
        steer()
        if motion.tripped { did(Deed(id: "stride:catch")) }
        workYards()
        life.tick(dt, hero.pos)
        tasks.tick()
        market?.tick(dt)
        passTime(dt)
        if hasWeather { climate.update(dt, mayTurn: hasFreeHands) }
        ride?.blow = climate.air.onSails
        people?.crowd.hurry = smoothstep(climate.air.rain, 0.1, 0.6)
        if playing { gestures.update(dt) }
        live(dt, input, playing)
        fishing?.update(time, hero.pos)
        animate(dt)
        accompany(dt)
        perform(dt)
        step(dt)
        stir(dt)
        neighbours?.float(time, dt, fleet, isWading: motion.wet && ride?.isActive != true) { waterHeight($0, $1) }

        // Decide on this frame's position, as the prompt is painted from the previous one.
        let call = input.action && playing ? use(availableTarget(), input, now: now) : false
        let events = isWaiting ? [] : missions.step(world.episode, world.goals, pos: hero.pos,
                                   groundHeight: isShore(hero.pos) ? world.terrain.heightAt(hero.pos) : .infinity, action: call, dt: dt)
        for event in events {
            if case .missionDone(let k) = event {
                save = save.recording(world.episode.id, mission: k, total: world.episode.missoes.count, now: now)
            }
        }
        storyEvents = playing ? story?.step(hero.pos, teach: teaching, dt: dt, now: now) ?? [] : []
        teaching = false
        carry(dt)
        leadOn(dt)
        if playing { keepUp(dt) }
        if playing && !isVisiting { save.playSeconds += dt }
        target = playing ? availableTarget() : nil
        return events
    }

    /// Another passage was lived in its own phase. His place here stays as it was.
    public func adopt(_ episode: String, from other: Save) {
        save.episodes[episode] = other.episodes[episode]
        save.updatedAt = other.updatedAt
    }

    /// The save with the current place, ready to be written.
    public func checkpoint(now: Double) -> Save {
        save.updatedAt = now
        handwork?.persist()
        home.persist()
        gestures.persist()
        // A visit has a place of its own. That of the mission waits for him.
        if isVisiting { episodes?.play?.keep(); keepPlace(); return save }
        let open = missions.phase == .play || missions.phase == .line
        // On a roof or in the saddle the last place in the street stays.
        if open && (isAboveStreet || animals?.trip.isActive == true) { return save }
        save.current = open && canStand(hero.pos) && motion.standing && !motion.onLake && ride?.isActive != true
            ? SavedPlace(episode: world.episode.id, mission: missions.mission, pos: hero.pos, heading: hero.heading)
            : missions.phase == .done ? nil : save.current
        return save
    }

    func did(_ deed: Deed) {
        deeds.append(deed)
        tasks.action(deed.id, service: deed.service, coins: deed.coins)
    }

    func meet(_ bump: StreetBump) { if let r = people?.crowd.people[bump.id] { talk.exchange(bump, with: r, hero) } }
}
