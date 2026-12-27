// Port of src/physics/world.ts and props.ts: the loose things of the village as rigid bodies, 120 steps a second.
//
// Only what is near the hero exists in the engine. A thing nobody has touched has no weight and never moves, so entering
// range cannot make it slide. Positions are written back once a frame, after the last step.
import CJolt
import Foundation

/// Where the loose things are: ground, walls and what can be asked about both.
public protocol ObjectLand: AnyObject {
    func ground(_ x: Double, _ z: Double) -> Double
    /// Side of the squares of the drawn ground, with corners on whole multiples of it.
    var groundLattice: Double { get }
    func surfaces(near p: Vec2, within r: Double) -> [Obstacle]
    func addObstacle(_ o: Obstacle)
    func replaceObstacle(_ o: Obstacle, with next: Obstacle)
    func supportAt(_ x: Double, _ z: Double, feetY: Double, grounded: Bool) -> Double
    func clearLine(_ a: Vec2, _ b: Vec2) -> Bool
}

extension VillagePhysics: ObjectLand {
    public var groundLattice: Double { terrain.size / Double(segments) }
}

/// What a renderer needs to draw one thing.
public struct ObjectView: Equatable, Sendable {
    public let index: Int
    public let id: String
    public let kind: ObjectKind
    /// Middle of the thing.
    public let position: Point3
    public let rotation: Rotation3
    public let half: Point3
    public let carried: Bool
    /// Only its pieces are left.
    public let isBroken: Bool

    /// Unit model with its origin in the middle, to world.
    public var transform: Mat4 {
        Mat4(translation: Float3(Float(position.x), Float(position.y), Float(position.z)), rotation: rotation.float4, scale: Float3(1, 1, 1))
    }
}

/// How many things may move at once.
public enum ObjectBudget: Int, Sendable { case phone = 32, desktop = 96 }

public struct ObjectDiagnostics: Equatable, Sendable {
    public var ticks = 0, awake = 0, sleeping = 0, present = 0, registered = 0, limit = 0
    public var walls = 0, tiles = 0, people = 0
    public var pushes = 0, stops = 0, entries = 0, skips = 0, afloat = 0, submerged = 0
    /// The last step dropped contacts because a fixed buffer was full.
    public var overflowed = false
}

final class LooseObject {
    let index: Int
    let placement: ObjectPlacement
    var position: Point3
    var rotation: Rotation3
    var body: cj_body?
    /// Untouched since it entered range.
    var primed = false
    var settled = true
    var carried = false
    var isBroken = false
    /// Too heavy to leave its place: it only rocks.
    var anchored: Bool
    var pending: (v: Point3, w: Point3)?
    var water: ObjectWater.Contact?
    var cooldown = 0.0
    var sway: ObjectPush.Sway?
    var clearingHero = false

    init(_ p: ObjectPlacement, index: Int) {
        placement = p
        box = p.box
        self.index = index
        position = p.center
        rotation = Rotation3(yaw: p.angle)
        anchored = p.kind.anchored
    }

    var id: String { placement.id }
    var kind: ObjectKind { placement.kind }
    var half: Point3 { placement.half }
    /// What stops the feet of the hero there. It goes where the thing goes.
    var box: Obstacle?
    var ground: Vec2 { Vec2(x: position.x, z: position.z) }
}

public final class ObjectPhysics {
    public static let enterRange = 12.0, leaveRange = 20.0
    private static let maxFrame = 1.0 / 12

    public let limit: Int
    /// Hands of the hero: what he can take, and what he carries.
    public private(set) var hands: ObjectHands!
    /// Everybody else who is near.
    public private(set) var people: ObjectPeople!
    /// Waves and bed of the lake. Without it nothing floats.
    public let water = ObjectWater()
    let push = ObjectPush()
    private let wind = ObjectWind()
    /// Nil while nothing can break, as in the original.
    private(set) var breaks: ObjectBreaks?
    let land: ObjectLand
    let world = SolidWorld()
    private let ground: ObjectGround

    public private(set) var ticks = 0
    private(set) var items: [LooseObject] = []
    /// Things inside the engine, in the order they entered.
    private(set) var current: [LooseObject] = []
    /// Boxes that belong to the things and must not become walls.
    private(set) var ownBoxes = Set<ObjectIdentifier>()
    private var cells: [Int: [LooseObject]] = [:]
    private var focusPoint = Vec2(x: .infinity, z: .infinity)
    private var dirty = false
    private var remainder = 0.0
    private var overflowed = false
    private var changed: [Int] = []
    private var changedFlags: [Bool] = []
    private var hero: (body: cj_body, at: Point3)?

    /// The boxes of the placements are added to `land`, where they stop the hero. Do not add them there as well.
    public init(land: ObjectLand, layout: ObjectLayout, budget: ObjectBudget = .phone) {
        self.land = land
        limit = budget.rawValue
        ground = ObjectGround(world: world, land: land, piers: layout.piers)
        hands = ObjectHands(self)
        hands.deck = { x, z in layout.piers.firstResult { $0.deck(x, z) } }
        people = ObjectPeople(world)
        for p in layout.placements { add(p) }
    }

    /// Version of the physics engine.
    public static var engineVersion: String { SolidWorld.version }

    // MARK: Reading

    public var count: Int { items.count }
    /// In the order of the placements, which never changes.
    public subscript(index: Int) -> ObjectView {
        let o = items[index]
        return ObjectView(index: index, id: o.id, kind: o.kind, position: o.position, rotation: o.rotation, half: o.half, carried: o.carried, isBroken: o.isBroken)
    }
    /// Indices of the things that moved since the last call, each one once. Everything else is where it was.
    public func takeChanges() -> [Int] {
        for i in changed { changedFlags[i] = false }
        defer { changed.removeAll(keepingCapacity: true) }
        return changed
    }
    /// A walker or runner touched something. Things of 10 kg or more make a runner lose a stride (`Traversal.catchStep`).
    public var onHit: ((ObjectHit) -> Void)? {
        get { push.onHit }
        set { push.onHit = newValue }
    }

    /// The air around the things: velocity at a place and a height over the ground.
    public var air: ((Vec2, Double) -> Vec2)? {
        get { wind.air }
        set { wind.air = newValue }
    }

    /// From now on clay breaks, and a full amphora falls when somebody runs into it. Call it before anything enters.
    public func letBreak(_ notify: @escaping (ObjectBreak) -> Void) {
        let made = ObjectBreaks(land, deck: hands.deck)
        made.notify = notify
        breaks = made
        for o in items where o.kind == .amphora {
            o.anchored = false
            // The house has a solid of its own for its jar. From now on the two go together.
            guard o.box == nil, let solid = land.surfaces(near: o.ground, within: 0.1).first(where: {
                $0.hx > 0 && $0.hx < 0.5 && hypot($0.x - o.position.x, $0.z - o.position.z) < 0.02
            }) else { continue }
            o.box = solid
            keep(o, solid)
        }
    }

    /// The jar of a house stands where it was put, and holds its water.
    public func stands(_ id: String) -> Bool {
        if jars.isEmpty { for o in items where o.kind == .amphora { jars[o.id] = o } }
        guard let o = jars[id] else { return true }
        let q = o.rotation
        return !o.isBroken && hypot(o.position.x - o.placement.center.x, o.position.z - o.placement.center.z) < 0.5 && 1 - 2 * (q.x * q.x + q.z * q.z) > 0.8
    }
    private var jars: [String: LooseObject] = [:]

    public func diagnostics() -> ObjectDiagnostics {
        var d = ObjectDiagnostics()
        d.ticks = ticks
        d.present = current.count
        d.registered = items.count
        d.limit = limit
        for o in current where !o.anchored && !o.carried {
            if world.state(o.body!).awake { d.awake += 1 } else { d.sleeping += 1 }
        }
        d.walls = ground.wallCount
        d.tiles = ground.tileCount
        d.people = people.count
        d.pushes = push.hits
        d.stops = people.stops
        d.entries = water.entries
        d.skips = water.skips
        d.afloat = water.afloat
        d.submerged = water.submerged
        d.overflowed = overflowed
        return d
    }

    // MARK: Placements

    @discardableResult
    func add(_ p: ObjectPlacement) -> LooseObject {
        let o = LooseObject(p, index: items.count)
        items.append(o)
        changedFlags.append(false)
        if let box = p.box {
            keep(o, box)
            land.addObstacle(box)
        }
        store(o)
        return o
    }
    private func keep(_ o: LooseObject, _ box: Obstacle) {
        ownBoxes.insert(ObjectIdentifier(box))
        box.isLoose = true
        box.isLight = !o.anchored && o.kind.goods.mass < 6
        homes.append((o, Obstacle(x: box.x, z: box.z, hx: box.hx, hz: box.hz, rot: box.rot, bottom: box.bottom, top: box.top)))
    }
    /// The boxes as they were placed.
    private var homes: [(LooseObject, Obstacle)] = []

    /// Everything back where it was placed.
    public func reset() {
        hands.forget()
        push.forget()
        breaks?.forget()
        for o in current { world.remove(o.body!) }
        current = []
        cells = [:]
        for o in items {
            o.body = nil
            o.primed = false
            o.settled = true
            o.carried = false
            if o.isBroken { mark(o) }
            o.isBroken = false
            o.pending = nil
            o.water = nil
            o.cooldown = 0
            o.sway = nil
            o.clearingHero = false
            if o.position != o.placement.center || o.rotation != Rotation3(yaw: o.placement.angle) { mark(o) }
            o.position = o.placement.center
            o.rotation = Rotation3(yaw: o.placement.angle)
            store(o)
        }
        for (o, box) in homes { land.replaceObstacle(o.box!, with: box) }
        focusPoint = Vec2(x: .infinity, z: .infinity)
        remainder = 0
    }

    private static func key(_ i: Int, _ j: Int) -> Int { i + 65536 * j }
    private static func cell(_ v: Double) -> Int { Int(floor(v / enterRange)) }

    func store(_ o: LooseObject) {
        cells[Self.key(Self.cell(o.position.x), Self.cell(o.position.z)), default: []].append(o)
        dirty = true
    }

    /// Takes it out of the list of its place, before it is put somewhere else.
    func forget(_ o: LooseObject) { cells[Self.key(Self.cell(o.position.x), Self.cell(o.position.z))]?.removeAll { $0 === o } }
    /// A thing of this kind from somewhere far from him stands at a place from now on. nil when the world has none to spare.
    /// `known`: one that already lies so near the place is the one that was meant.
    func bring(_ kind: ObjectKind, to p: Vec2, y: Double, but hero: Vec2, known: Double = 0) -> Int? {
        let whole = items.filter { $0.kind == kind && !$0.carried && !$0.anchored && !$0.isBroken }
        if known > 0, let there = whole.first(where: { distance($0.ground, p) < known && abs($0.position.y - y) < 1 }) { return there.index }
        // One that stops nobody where it stands now, when there is one. Otherwise its obstacle moves with it.
        let light = whole.filter { $0.box == nil }, spare = light.isEmpty ? whole : light
        func farthest(_ all: [LooseObject]) -> LooseObject? { all.max { distance($0.ground, hero) < distance($1.ground, hero) } }
        // By night the merchants have taken theirs in: one of those.
        let taken = spare.isEmpty ? farthest(items.filter { $0.kind == kind && $0.isBroken && $0.box == nil }) : nil
        if let taken { forget(taken); bringBack(taken) }
        guard let o = taken ?? farthest(spare) else { return nil }
        move(o, to: Point3(p, y: y + o.half.y + 0.01))
        return o.index
    }
    /// Out of his hands and out of sight, back to where it belongs.
    func putAway(_ i: Int) {
        guard items.indices.contains(i) else { return }
        if hands.carried == i { hands.forget() }
        move(items[i], to: items[i].placement.center)
    }
    private func move(_ o: LooseObject, to p: Point3) {
        if let body = o.body { world.remove(body); current.removeAll { $0 === o } } else {
            let k = Self.key(Self.cell(o.position.x), Self.cell(o.position.z))
            cells[k]?.removeAll { $0 === o }
        }
        o.body = nil
        (o.primed, o.settled, o.carried, o.clearingHero) = (false, true, false, false)
        (o.pending, o.water, o.sway) = (nil, nil, nil)
        o.position = p
        o.rotation = Rotation3(yaw: o.placement.angle)
        moved(o)
        store(o)
    }

    /// It broke: nothing of it is left in the engine, nor in the way of the hero.
    func takeAway(_ o: LooseObject) {
        // Out of the list of its place as well, or it would come back unseen when he walks by, and twice in the morning.
        if let body = o.body { world.remove(body) } else { forget(o) }
        current.removeAll { $0 === o }
        o.body = nil
        (o.primed, o.settled, o.isBroken) = (false, true, true)
        (o.pending, o.water, o.sway) = (nil, nil, nil)
        moved(o)
    }

    /// Another one like it stands where it was placed.
    func bringBack(_ o: LooseObject) {
        o.isBroken = false
        o.position = o.placement.center
        o.rotation = Rotation3(yaw: o.placement.angle)
        if let home = homes.first(where: { $0.0 === o }) { land.replaceObstacle(home.0.box!, with: home.1) }
        mark(o)
        store(o)
    }

    func mark(_ o: LooseObject) {
        if changedFlags[o.index] { return }
        changedFlags[o.index] = true
        changed.append(o.index)
    }

    private func enter(_ o: LooseObject) {
        let body = world.addObject(o.kind, half: o.half, at: o.position, o.rotation, tag: o.index, fixed: o.anchored)
        o.body = body
        current.append(o)
        if o.anchored { return }
        o.primed = true
        // Bare feet step over a pebble. Only a running kick sends it away.
        if o.kind == .stone { world.ignoreHero(body, true) }
        if let pending = o.pending {
            o.pending = nil
            activate(o)
            world.setVelocity(body, pending.v, pending.w)
        }
    }

    private func leave(_ o: LooseObject) {
        sync(o)
        if !o.settled {
            let s = world.state(o.body!)
            o.pending = (s.velocity, s.spin)
        }
        world.remove(o.body!)
        o.body = nil
        o.primed = false
        o.settled = true
        store(o)
    }

    func focus(_ at: Vec2) {
        let moved = focusPoint != at
        var left = false
        for o in current {
            if o.carried || (!moved && !dirty && o.settled) { continue }
            let r2 = squared(at, o.ground)
            if r2 <= Self.leaveRange * Self.leaveRange { continue }
            // A throw lands before it is put away. Travelling further keeps its motion for later.
            if !o.settled && r2 < 4 * Self.leaveRange * Self.leaveRange && !water.atRest(o, world) { continue }
            leave(o)
            left = true
        }
        if left { current.removeAll { $0.body == nil } }
        guard moved || dirty else { return }
        focusPoint = at
        dirty = false
        for j in Self.cell(at.z - Self.enterRange)...Self.cell(at.z + Self.enterRange) {
            for i in Self.cell(at.x - Self.enterRange)...Self.cell(at.x + Self.enterRange) {
                let k = Self.key(i, j)
                guard let row = cells[k] else { continue }
                let near = row.filter { squared(at, $0.ground) <= Self.enterRange * Self.enterRange }
                if near.isEmpty { continue }
                cells[k] = row.filter { squared(at, $0.ground) > Self.enterRange * Self.enterRange }
                for o in near { enter(o) }
            }
        }
    }

    /// Gives the thing its weight and lets it move.
    func activate(_ o: LooseObject) {
        guard let body = o.body, !o.anchored else { return }
        if o.primed {
            o.primed = false
            world.loosen(body)
        }
        world.wake(body)
        o.settled = false
    }

    /// Nothing has moved since it was placed, so there is nothing to solve.
    private var dormant: Bool {
        for o in current where !o.anchored {
            if !o.primed || o.carried || world.state(o.body!).awake { return false }
        }
        return true
    }

    /// The engine wakes what a moving thing touches. A real shove sets it free; a mere touch does not.
    private func settleNew() {
        for o in current where o.primed && !o.carried {
            let s = world.state(o.body!)
            guard s.awake else { continue }
            let v = s.velocity, w = s.spin
            if v.x * v.x + v.y * v.y + v.z * v.z + w.x * w.x + w.y * w.y + w.z * w.z > 1e-7 { activate(o) } else { world.sleep(o.body!) }
        }
    }

    /// Keeps awake the nearest ones only.
    func enforceBudget() {
        if current.count <= limit { return }
        let awake = current.filter { !$0.anchored && !$0.carried && world.state($0.body!).awake }
        if awake.count <= limit { return }
        let sorted = awake.map { ($0, squared(focusPoint, $0.ground)) }.sorted { ($0.1, $0.0.index) < ($1.1, $1.0.index) }
        for (o, _) in sorted[limit...] { world.sleep(o.body!) }
    }

    private func sync(_ o: LooseObject) {
        if o.carried || o.anchored { return }
        let s = world.state(o.body!)
        if o.settled && !s.awake { return }
        o.position = s.position
        o.rotation = s.rotation
        if !s.awake && !o.settled { dirty = true }
        o.settled = !s.awake
        mark(o)
        ground.track(o)
    }

    func moved(_ o: LooseObject) {
        mark(o)
        ground.track(o)
    }

    // MARK: Time

    /// The feet of the hero during one substep of his walk, before the walls stop him. Call it from `GameSimulation.onStride`.
    public func touch(_ at: Vec2, feet y: Double, vx: Double, vz: Double) { push.touch(self, at, y, vx, vz) }

    /// Advances by whole steps of `Motion.step` and keeps the rest for the next call. Long pauses are not caught up.
    /// With `feet` the hero is also a solid capsule for what is already loose. Returns the number of steps.
    @discardableResult
    public func advance(_ seconds: Double, hero at: Vec2? = nil, feet: Double? = nil) -> Int {
        guard seconds > 0, seconds.isFinite else { return 0 }
        remainder += min(Self.maxFrame, seconds)
        let count = Int(floor((remainder + 1e-10) / Motion.step))
        guard count > 0 else { return 0 }
        remainder = max(0, remainder - Double(count) * Motion.step)
        if let at { focus(at) }
        enforceBudget()
        wind.gather(self)
        ground.update(current, ownBoxes: ownBoxes)
        let still = dormant
        let goal = at.flatMap { p in feet.map { Point3(p, y: $0 + bodyHeight / 2) } }
        let start = hero?.at
        placeHero(goal)
        if still {
            people.idle()
            if let hero { world.teleport(hero.body, to: hero.at) }
            water.count(current)
        }
        for i in 1...count {
            push.step(self, Motion.step)
            breaks?.step(Motion.step)
            ticks += 1
            if still { continue }
            let u = Double(i) / Double(count)
            people.step(u, Motion.step)
            if let hero {
                let a = start ?? hero.at, b = hero.at
                world.movePerson(hero.body, to: Point3(x: mix(a.x, b.x, u), y: mix(a.y, b.y, u), z: mix(a.z, b.z, u)), Motion.step)
            }
            water.step(self, Motion.step)
            wind.step(self, Motion.step)
            breaks?.watch(self)
            overflowed = !world.step(Motion.step)
            people.stop(items, world)
            breaks?.judge(self)
            settleNew()
            enforceBudget()
        }
        for o in current { sync(o) }
        if let hero { releaseCleared(hero.at) }
        if let at { breaks?.renew(Double(count) * Motion.step, hero: at, self) }
        return count
    }

    private func placeHero(_ goal: Point3?) {
        guard let goal else {
            if let hero { world.remove(hero.body) }
            hero = nil
            return
        }
        guard let old = hero else {
            hero = (world.addPerson(hero: true, radius: bodyRadius, height: bodyHeight, at: goal, tag: 0), goal)
            return
        }
        // A cut in the journey does not sweep the streets in between.
        let d = squared(Vec2(x: old.at.x, z: old.at.z), Vec2(x: goal.x, z: goal.z)) + (old.at.y - goal.y) * (old.at.y - goal.y)
        if d > 1.44 {
            world.remove(old.body)
            hero = (world.addPerson(hero: true, radius: bodyRadius, height: bodyHeight, at: goal, tag: 0), goal)
        } else {
            hero = (old.body, goal)
        }
    }

    /// What leaves his hands starts inside his capsule. It meets him again once it is clear of him, and a tilted sack is wider than a level one.
    private func releaseCleared(_ at: Point3) {
        for o in current where o.clearingHero && !o.carried {
            if contact(at.x, at.z, footprint(o), bodyRadius + 0.02) == nil || abs(o.position.y - at.y) > bodyHeight / 2 + o.half.y + 0.02 {
                o.clearingHero = false
                world.ignoreHero(o.body!, false)
                ground.track(o)
            }
        }
    }
}
