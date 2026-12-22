// The animals of the village as the game sees them: the herd around the hero, the care for it and what stands in his way.
// It keeps the order of src/main.ts within a frame.
import Foundation

public final class AnimalLife {
    /// The hero as the animals meet him.
    public struct Visitor {
        public var pos: Vec2, heading: Double
        /// Soles of his feet, and the speed of his body.
        public var y, vx, vz: Double
        /// On his feet in the street: not in the water, on board or on a roof.
        public var isOnFoot: Bool
        /// In the village and not in the middle of a story line.
        public var isVisiting: Bool
        public init(_ hero: Walker, y: Double, vx: Double = 0, vz: Double = 0, isOnFoot: Bool = true, isVisiting: Bool = true) {
            (pos, heading, self.y, self.vx, self.vz, self.isOnFoot, self.isVisiting) = (hero.pos, hero.heading, y, vx, vz, isOnFoot, isVisiting)
        }
    }
    private static let sight = 90.0

    public let ground: AnimalGround
    public let care: AnimalCare
    public let bond: DonkeyBond
    public let trip: RidingTrip
    public let space: AnimalSpace
    public let figures: AnimalFigures
    /// The living ones, drawn or not. Everybody makes room for them.
    var animals: [Animal] { herd.animals }
    /// Those within sight. Only these are heard, stand in his way and can be cared for.
    public private(set) var visible: [Animal] = []
    /// How his hand lies on the neck of the donkey in this frame.
    public private(set) var reach: PatReach?
    /// His bones, from the same file as his `SkinnedModel`. Without them `heroFigure` has nothing to show.
    public var heroRig: HeroRig?
    private(set) var rider: RiderPose?

    private let herd: AnimalHerd, motion: AnimalMotion, isPerson: AnimalGround.Occupied
    private var shown: [Animal] = [], seen: Set<String> = [], met: Set<String> = []
    private var sound = AnimalSound(), pat = PatPose()
    private var stand = Frame3()
    /// Where he left the street or comes back to it, and where that was beside the donkey when this way began. Nil in the saddle.
    private(set) var landing: (at: Point3, origin: Double3)?

    /// Without `models` there are no animals. `isPerson` answers for the people in the street, `isTaken` for what lies there now
    /// and is not in `ground`, and `isShore` for the planks, the moored boats and the quays, where no donkey goes.
    public convenience init(_ models: [AnimalModel], _ life: Household, ground: AnimalGround, routes: [Segment], buildings: [Building], start: Vec2,
                            isPerson: @escaping (Double, Double, Double) -> Bool, isTaken: @escaping (Double, Double, Double) -> Bool = { _, _, _ in false },
                            isShore: @escaping (Double, Double) -> Bool = { _, _ in false }) {
        self.init(kinds: Set(models.map(\.kind)), AnimalFigures(models), life, ground: ground, routes: routes, buildings: buildings, start: start,
                  isPerson: isPerson, isTaken: isTaken, isShore: isShore)
    }

    init(kinds: Set<AnimalKind>, _ figures: AnimalFigures, _ life: Household, ground: AnimalGround, routes: [Segment], buildings: [Building], start: Vec2,
         isPerson: @escaping AnimalGround.Occupied, isTaken: @escaping AnimalGround.Occupied, isShore: @escaping (Double, Double) -> Bool) {
        let physics = ground.physics, care = AnimalCare(life), motion = AnimalMotion(ground)
        let herd = AnimalHerd(ground, routes: routes, buildings: buildings, yards: AnimalHerd.yards(start: start), kinds: kinds)
        (self.ground, self.care, self.figures, self.herd, self.motion, self.isPerson) = (ground, care, figures, herd, motion, isPerson)
        space = AnimalSpace { p in physics.blocked(p.x, p.z) || ground.isTree(p.x, p.z, bodyRadius) || isTaken(p.x, p.z, bodyRadius) || isPerson(p.x, p.z, bodyRadius) }
        var hasMet: (Animal) -> Bool = { _ in false }
        bond = DonkeyBond(care, life, isReady: { hasMet($0) }, clear: { a, p, q in
            let n = max(1, Int((distance(p, q) / 0.085).rounded(.up)))
            var last = physics.heightAt(p.x, p.z)
            for i in 0...n {
                let u = Double(i), k = Double(n), x = p.x + (q.x - p.x) * u / k, z = p.z + (q.z - p.z) * u / k, y = physics.heightAt(x, z)
                if y < 0.25 || abs(y - last) > 0.032 || abs(y - a.y) > 0.42 || physics.terrain.slopeAt(x, z) > 0.26 { return false }
                if !physics.terrain.inside(x, z, margin: GameSimulation.margin) || physics.blocked(x, z) || ground.isTree(x, z, bodyRadius) || isTaken(x, z, bodyRadius) { return false }
                if physics.home(at: Vec2(x, z)) != nil || isShore(x, z) || isPerson(x, z, 0.306) { return false }
                last = y
            }
            return herd.animals.allSatisfy { $0 === a || squared($0.pos, a.pos) >= 20 || AnimalBody($0).isClear(p, q) }
        })
        let riding = RidingWorld(ground, isTaken: isTaken, isShore: isShore, isPerson: isPerson, animals: { herd.animals })
        trip = RidingTrip(care, life, riding, isReady: { hasMet($0) && (figures.models[.donkey].map { $0.pad != nil } ?? true) })
        hasMet = { [unowned self] in self.hasMet($0) }
    }

    /// He has been near enough for this donkey to be touched and saddled.
    func hasMet(_ a: Animal) -> Bool { met.contains(a.id) && visible.contains { $0 === a } }

    /// He starts again somewhere else.
    public func reset() {
        trip.reset()
        bond.reset()
    }

    // MARK: Those in the street

    /// Somebody else must not walk into an animal, nor throw something at it.
    public func occupied(_ x: Double, _ z: Double, radius: Double) -> Bool {
        animals.contains { squared($0.pos, Vec2(x, z)) < (radius + $0.radius) * (radius + $0.radius) }
    }
    /// For the people who walk there. The donkey under him is longer than one disc, and his way to the saddle is taken too.
    public var bodies: [Companion] {
        animals.filter { $0 !== trip.animal }.map { Companion(pos: $0.pos, radius: $0.radius) } + trip.bodies().map { Companion(pos: $0.pos, radius: $0.radius) }
    }

    /// Bends a step of the walking hero around them. `feet` as in `AnimalSpace`; nil keeps the step.
    public func pass(_ p: Vec2, dx: Double, dz: Double, _ feet: AnimalSpace.Feet) -> Vec2? {
        bond.isActive ? nil : space.pass(p, dx: dx, dz: dz, feet)
    }

    // MARK: On the map

    /// The nearest one of a kind that he can see, otherwise the yard where it lives.
    public func pin(_ kind: AnimalKind, near p: Vec2) -> MapPin? {
        let seen = visible.filter { $0.kind == kind }.min { squared($0.pos, p) < squared($1.pos, p) }?.pos
        return (seen ?? herd.yards.first { $0.kind == kind }?.at).map { MapPin(at: $0, label: kind.name) }
    }

    // MARK: The button

    /// All that he can choose while he strokes the donkey or rides, nil when he is free.
    public func only(_ p: Vec2, _ y: Double) -> [AnimalTarget]? {
        if bond.isActive || bond.touch != nil { return bond.isActive ? bond.options([], p, y, allowed: true) : [] }
        return trip.isActive ? trip.controls(p, y) : nil
    }
    /// To be ranked with everything else within reach. `mayRide` with free hands and both feet on dry ground.
    public func targets(_ p: Vec2, _ y: Double, mayRide: Bool) -> [AnimalTarget] { care.targets(p) + (mayRide ? trip.offers(p, y) : []) }

    /// The last word on the ranked list. Riding comes before spending water on the same donkey, and the hand on the neck and the
    /// whistle find their places. `mayTouch` while he stands idle in the street.
    public func arrange<T: AnimalOffer>(_ ranked: [T], _ p: Vec2, _ y: Double, mayTouch: Bool) -> [T] {
        var list = ranked
        for i in list.indices.dropFirst() {
            guard case .mount(let id)? = list[i].animalAction else { continue }
            if let j = list.firstIndex(where: { $0.animalAction?.touched == id }), j < i { list.insert(list.remove(at: i), at: j) }
        }
        return bond.options(list, p, y, allowed: mayTouch || care.calling != nil)
    }

    /// True when it was done. `y` is the ground under him.
    public func use(_ action: AnimalAction, _ hero: Walker, _ y: Double) -> Bool {
        bond.dismiss()
        switch action {
        case .pat, .call, .stop: return bond.use(action, hero.pos)
        case .mount, .cancelMount, .stayMounted, .dismount: return trip.use(action, hero, y)
        default: return care.use(action, hero.pos)
        }
    }

    /// At the end of the frame, when he has moved.
    public func update(_ delta: Double, _ hero: Visitor) {
        guard delta > 0, delta.isFinite else { return }
        if herd.update(hero.pos, occupied: isPerson) {
            shown = shown.filter { a in animals.contains { $0 === a } }
            shown += animals.filter { a in !shown.contains { $0 === a } }
            let ids = Set(shown.map(\.id))
            seen.formIntersection(ids)
            met.formIntersection(ids)
            figures.sync(shown)
            look()
        }
        care.tick(delta, hero.pos)
        let walker = hero.isOnFoot && !trip.isActive ? Passerby(pos: hero.pos, y: hero.y, vx: hero.vx, vz: hero.vz, reserved: bond.reserved, called: care.calling ?? bond.waiting) : nil
        let discs = trip.bodies()
        motion.step(animals, around: hero.pos, hero: walker, ridden: trip.animal, delta) { [isPerson] x, z, r in
            isPerson(x, z, r) || discs.contains { squared($0.pos, Vec2(x, z)) < (r + $0.radius) * (r + $0.radius) }
        }
        seen = []
        for a in shown {
            let d = distance(a.pos, hero.pos)
            if d <= Self.sight { seen.insert(a.id) }
            if hero.isVisiting && a.kind == .donkey && d < 23 { met.insert(a.id) }
        }
        look()
        figures.update(min(delta, 0.1), self, near: hero.pos, isVisiting: hero.isVisiting, touch: bond.touch, riding: trip.animal.map { ($0, trip.mount) })
        stand = Frame3(at: Double3(hero.pos.x, hero.y, hero.pos.z), turn: Rotation3(yaw: -hero.heading))
        reach = nil
        if hero.isOnFoot, !trip.isActive, let touch = bond.touch, let palm = figures.palm { reach = pat.update(touch, palm: palm, hero: stand) }
        seatHim(min(delta, 0.1))
    }

    private func seatHim(_ dt: Double) {
        guard let seat = figures.seat else { (rider, landing) = (nil, nil); return }
        let spot = trip.spot, scale = seat.place.size
        if let at = spot?.at, landing?.at != at { landing = (at, seat.place.inside(Double3(at.x, at.y, at.z))) }
        if spot == nil { landing = nil }
        guard trip.mount > 0 else { rider = nil; return }
        let frame = spot.flatMap { s in landing.map { RiderFrame(climbing: trip.mount, side: s.side, from: $0.origin, seat.grip, scale: scale) } } ?? RiderFrame(seat.grip, scale: scale)
        rider = RiderPose(frame, seat, mount: trip.mount, isClimbing: spot != nil, after: rider, dt)
    }

    /// His body while his hand lies on the donkey or he is on its back, nil when his walk is all there is to see. `walking` and
    /// `time` are those of the walk.
    public func heroFigure(walking: Double, time: Double) -> HeroRig.Figure? {
        guard let rig = heroRig, rider != nil || reach != nil else { return nil }
        var body = rig.street(stand, walking: walking, time)
        guard let rider else {
            if let reach { rig.stroke(reach, &body) }
            return rig.figure(body)
        }
        rig.ride(rider, &body)
        var figure = rig.figure(body)
        figure.tunic = rig.tunic.drape(figure.joints, figure.place, over: rider.seat, mount: rider.mount)
        return figure
    }

    private func look() {
        visible = shown.filter { seen.contains($0.id) }
        care.visible = visible
        space.sync(visible)
    }

    /// What they let hear in this frame. The whistle and the hand on the coat are in `bond.cues`.
    public func sounds(_ dt: Double, _ mix: TownMix, random: () -> Double = { Double.random(in: 0..<1) }) -> [AnimalNoise] {
        var hooves: HoofBeat?
        if trip.isSeated, let stride = figures.seat?.stride, stride.strikes != 0 { hooves = HoofBeat(strikes: stride.strikes, trot: stride.trot) }
        return sound.update(dt, mix, visible, mounted: trip.animal, hooves: hooves, random: random)
    }
}
