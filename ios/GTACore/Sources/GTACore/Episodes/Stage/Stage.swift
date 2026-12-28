// The stage: the people that scenes bring into the world, the groups in which they move and the few things that they carry. They
// stand on the same ground as everybody, the people of the streets walk around them, and the same painter draws them.
import Foundation

/// What the people of a scene ask the world.
public struct StageGround {
    var floor: (Double, Double) -> Double
    /// What bears somebody whose feet are at a height, such as a roof.
    var support: (Double, Double, Double) -> Double
    /// A body goes from one place some way on, and slides along what stands there.
    var move: (Vec2, Double, Double, Double) -> Vec2
    var mesh: WalkMesh
    var sees: (Point3, Point3) -> Bool

    public func isFree(_ p: Vec2) -> Bool { !mesh.blocked(p.x, p.z) }
    /// The place itself, or a free one beside it.
    func standing(near p: Vec2) -> Vec2 { mesh.standing(near: p) }
    /// A free place near `p` in the same street or room as `other` and not in the lake: with him, and not behind a wall or a shut door.
    func standing(near p: Vec2, beside other: Vec2) -> Vec2 {
        let home = mesh.home(at: other)?.id, shore = min(-0.3, floor(other.x, other.z) + 0.02)
        for i in 0..<8 {
            let k = 1 - Double(i) * 0.125
            if let q = mesh.free(near: Vec2(mix(other.x, p.x, k), mix(other.z, p.z, k))), mesh.home(at: q)?.id == home, floor(q.x, q.z) > shore { return q }
        }
        return standing(near: other)
    }
    func open(from p: Vec2, toward goal: Vec2) -> Vec2? { mesh.open(from: p, toward: goal) }
}

extension WalkMesh {
    /// The place itself, or a free one beside it: whoever leans on something stands in no free place, and no search starts there.
    /// In the middle of a large building the nearest street is farther than a step: nobody is left inside of the stone.
    func standing(near p: Vec2) -> Vec2 {
        if let q = free(near: p) { return q }
        for r in stride(from: 1.7, through: 16, by: 0.6) {
            for i in 0..<24 {
                let a = Double(i) * .pi / 12, q = Vec2(p.x + cos(a) * r, p.z + sin(a) * r)
                if !blocked(q.x, q.z) { return q }
            }
        }
        return p
    }
    /// The same within a step or two, nil when there is none.
    func free(near p: Vec2) -> Vec2? {
        if !blocked(p.x, p.z) { return p }
        for r in [0.15, 0.3, 0.5, 0.8, 1.2] {
            for i in 0..<12 {
                let a = Double(i) * .pi / 6, q = Vec2(p.x + cos(a) * r, p.z + sin(a) * r)
                if !blocked(q.x, q.z) { return q }
            }
        }
        return nil
    }
    /// A place with room around it, eight metres away and as much as possible in the direction of `goal`. The wide steps of a long
    /// search do not fit between things that stand close together: who is shut in there goes to such a place first.
    func open(from p: Vec2, toward goal: Vec2) -> Vec2? {
        let ahead = atan2(goal.x - p.x, -(goal.z - p.z))
        for turn in [0, 0.5, -0.5, 1, -1, 1.6, -1.6, 2.3, -2.3, 3.1] {
            let q = Vec2(p.x + sin(ahead + turn) * 8, p.z - cos(ahead + turn) * 8)
            if !blocked(q.x, q.z), (0..<8).allSatisfy({ !blocked(q.x + cos(Double($0) * .pi / 4), q.z + sin(Double($0) * .pi / 4)) }) { return q }
        }
        return nil
    }
}

/// What the stage gives to the picture.
public struct StagePicture {
    public var people: [DrawnPerson] = []
    public var joints: [Int: [Mat4]] = [:]
    public var cords: [CordSegment] = []
    public var lamps: [StageLamp] = []
    /// The cold shade and the dust around those who are tormented.
    public var glooms: [Gloom] = []
    /// The roof that is open now, or was mended.
    public var hatch: RoofHatch?
    /// Things of the scenery that the scene has put somewhere: a sack, a bed mat, a heap of nets.
    public var goods: [StageGood] = []
    public init() {}
}

/// A shape of the scenery in a place that a scene chooses, also on something that moves, such as a boat.
public struct StageGood: Sendable {
    public let shape: String
    public let instance: SceneryInstance
    public init(_ shape: String, at p: Point3, _ turn: Rotation3 = Rotation3(), scale: Float3 = Float3(1, 1, 1), tone: UInt32 = 0xffffff) {
        (self.shape, instance) = (shape, SceneryInstance(at: p, turn, scale: scale, tone: tone))
    }
    /// What scenes put out of its place although the houses have it in fixed ones: the painter has to know it. Everything of the fair can be put anywhere.
    public static let shapes: Set<String> = ["Casa / lamp", "Casa / mat", "Casa / grain", "Panos tingidos 1"]
}

/// A lamp on its stand that belongs to a scene: beside a bed, at a table, at a door in the evening. It burns as long as it is there.
public struct StageLamp: Sendable {
    /// The ground under its foot.
    public let at: Point3
    public let heading: Double
    /// 0 burns quietly, 1 is a flame that ducks and almost dies, as if somebody kept passing before it.
    public var unrest = 0.0
    /// A fire of wood on the ground instead of a lamp on its stand.
    public var isFire = false
    var radius: Double { isFire ? 0.4 : 0.2 }

    /// The stones around a fire and the wood in it.
    var hearth: [CordSegment] {
        let stones: [UInt32] = [0x77716a, 0x625d58, 0x8a837a], wood: [UInt32] = [0x3a2c22, 0x54402f, 0x2a211b]
        func at(_ a: Double, _ r: Double, _ up: Double) -> Point3 { Point3(x: self.at.x + sin(a) * r, y: self.at.y + up, z: self.at.z - cos(a) * r) }
        // Each stone is thick in the middle and thin at both ends, so that none of them looks sawn.
        var out = (0..<11).flatMap { i -> [CordSegment] in
            let a = Double(i) * 2 * .pi / 11 + 0.05 * sin(Double(i) * 5.1), r = 0.37 + 0.025 * sin(Double(i) * 3.3), thick = 0.056 + 0.016 * sin(Double(i) * 7.7)
            let half = 0.2 + 0.03 * sin(Double(i) * 2.9)
            let color = colorBytes(stones[i % 3]), far = r + 0.02 * sin(Double(i) * 4.1)
            func piece(_ from: Double, _ to: Double, _ size: Double) -> CordSegment {
                CordSegment(at(a + half * from, mix(r, far, from / 2 + 0.5), thick * 0.45), at(a + half * to, mix(r, far, to / 2 + 0.5), thick * 0.5), thick * size, color: color)
            }
            return [piece(-0.95, -0.4, 0.62), piece(-0.7, 0.2, 0.88), piece(-0.45, 0.5, 1), piece(0.1, 0.75, 0.85), piece(0.45, 0.96, 0.58)]
        }
        for i in 0..<7 {
            let a = Double(i) * 2.39 + 0.4, long = 0.25 + 0.05 * sin(Double(i) * 4.3)
            out.append(CordSegment(at(a, long, 0.03 + 0.012 * Double(i % 3)), at(a + .pi + 0.5, 0.07, 0.13 + 0.016 * Double(i)), 0.019 + 0.006 * Double(i % 3), color: colorBytes(wood[i % 3])))
        }
        return out
    }
}

public final class Stage {
    /// Farther away nobody is drawn, and nobody thinks about his way.
    static let sight = 95.0
    let ground: StageGround
    private let catalog: PersonCatalog
    private var figures: [String: PersonFigure] = [:]
    public private(set) var people: [StagedPerson] = []
    public private(set) var gatherings: [Gathering] = []
    public private(set) var litters: [Litter] = []
    public private(set) var mats: [Mat] = []
    public private(set) var lamps: [String: StageLamp] = [:]
    /// A scene opens the roof of a house, and has it mended. Feet and rain do not know it.
    public var hatch: RoofHatch?
    /// Things of wood and reed that scenes leave on the ground or in the hands of somebody, made anew in every picture.
    private var things: [String: () -> [CordSegment]] = [:]
    public private(set) var props: [String: Mat] = [:]
    private var goods: [String: () -> [StageGood]] = [:]
    private var drifts: [String: () -> [Gloom]] = [:]
    public private(set) var picture = StagePicture()
    /// The figures whose close-up is loaded.
    var portraits: Set<String> = []
    private var turn = 0, time = 0.0

    init(_ catalog: PersonCatalog, _ ground: StageGround) { (self.catalog, self.ground) = (catalog, ground) }

    public subscript(_ name: String) -> StagedPerson? { people.first { $0.name == name && !$0.isLeaving } }

    /// Brings somebody into the world. nil when the app has none of the bodies of his look: then he is not there, and nobody takes
    /// his place. `y` puts him on something, such as a roof or a bed. `isSudden` is for scenes that begin or come back.
    @discardableResult
    public func enter(_ name: String, _ look: StageLook, at p: Vec2, y: Double? = nil, heading: Double = 0, _ posture: Posture = .standing, _ bearings: Bearings = .rest,
                      isSudden: Bool = true) -> StagedPerson? {
        if let known = self[name] { return known }
        guard let id = look.figures.first(where: { catalog.people[$0] != nil }), let spec = catalog.people[id] else { return nil }
        let body = figures[id] ?? PersonFigure(spec)
        figures[id] = body
        var number = -1001 - Int(name.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 } % 900_000)
        while people.contains(where: { $0.id == number }) { number -= 1 }
        let p = Vec2(p.x, p.z), who = StagedPerson(name: name, id: number, look: look, figure: body, at: p, y: y ?? ground.floor(p.x, p.z), heading: heading, posture: posture, bearings: bearings)
        if posture == .stooped || posture == .bent { who.upright = posture }
        if let y { who.rests(on: y, over: ground.floor(p.x, p.z)) }
        if !isSudden { who.fade = 0 }
        people.append(who)
        return who
    }
    /// He fades away. A scene lets people walk out of sight first.
    public func leave(_ who: StagedPerson, isSudden: Bool = false) {
        who.isLeaving = true
        who.gathering?.remove(who)
        if isSudden { who.fade = 0 }
        if who.fade <= 0 { people.removeAll { $0 === who } }
    }
    public func clear() { (people, gatherings, litters, mats, lamps, props, things, goods, drifts, picture) = ([], [], [], [], [:], [:], [:], [:], [:], StagePicture()) }

    public func gather(_ people: [StagedPerson]) -> Gathering {
        let g = Gathering(people, ground) { [unowned self] in
            let own = Set(self.gatherings.flatMap(\.members).map(ObjectIdentifier.init))
            return self.people.filter { $0.isSolid && !$0.isLeaving && !$0.leavesAtGoal && !own.contains(ObjectIdentifier($0)) }.map { $0.goal ?? $0.pos }
        }
        gatherings.append(g)
        return g
    }
    public func dismiss(_ g: Gathering) {
        for p in g.members { g.remove(p) }
        gatherings.removeAll { $0 === g }
    }
    public func lay(_ mat: Mat) { mats.append(mat) }
    public func lift(_ mat: Mat) { mats.removeAll { $0 === mat } }
    /// Small things of a scene that are drawn with cords: coins, a rope, a cushion. The same name is the same thing, and nil takes it away.
    public func prop(_ name: String, _ thing: Mat?) { props[name] = thing }
    /// Puts a burning lamp there, or takes it away with nil. A name of a script that begins with “fogo” is a fire of wood.
    public func lamp(_ name: String, at p: Vec2?, y: Double? = nil, heading: Double = 0) {
        lamps[name] = p.map { StageLamp(at: Point3($0, y: y ?? ground.floor($0.x, $0.z)), heading: heading) }
        lamps[name]?.isFire = name.split(separator: "/").last?.hasPrefix("fogo") == true
    }
    /// How restlessly a lamp burns.
    public func disturb(_ name: String, _ unrest: Double) { lamps[name]?.unrest = clamp(unrest) }
    /// A staff that was left, a mat under an arm. The closure is asked after the bodies of the picture stand; nil takes it away.
    func put(_ name: String, _ thing: (() -> [CordSegment])?) { things[name] = thing }
    /// The same for shapes of the scenery.
    func place(_ name: String, _ thing: (() -> [StageGood])?) { goods[name] = thing }
    /// Dust and shade on the ground where nobody stands.
    func drift(_ name: String, _ thing: (() -> [Gloom])?) { drifts[name] = thing }
    func has(_ name: String) -> Bool { things[name] != nil }
    /// A stretcher with the four who carry it and the one who lies on it.
    public func litter(_ bearers: [StagedPerson], with patient: StagedPerson?, at p: Vec2, heading: Double, isUp: Bool) -> Litter {
        let l = Litter(bearers, patient, ground, at: p, heading: heading, isUp: isUp)
        litters.append(l)
        return l
    }
    public func remove(_ l: Litter) {
        l.release()
        litters.removeAll { $0 === l }
    }

    /// The four take it up and carry it out of the scene. It leaves the world with them, at the place or when he is far away.
    public func takeAway(_ l: Litter, to p: Vec2, pace: Double = 1.0) {
        l.raise()
        l.go(to: p, pace: pace)
        l.leavesAtGoal = true
    }

    /// Whoever stands where the stretcher comes along takes a step to the side.
    private func makeWay(for l: Litter) {
        let f = Vec2(sin(l.heading), -cos(l.heading))
        for p in people where p.isSolid && !p.isCarried && !p.isGoing && !p.posture.isLow {
            let dx = p.pos.x - l.pos.x, dz = p.pos.z - l.pos.z, along = dx * f.x + dz * f.z, side = dz * f.x - dx * f.z
            guard along > 0.2, along < 2.9, abs(side) < 1.05 else { continue }
            for k in side >= 0 ? [1.0, -1.0] : [-1.0, 1.0] {
                let step = 1.25 * k - side, q = Vec2(p.pos.x - f.z * step, p.pos.z + f.x * step)
                if ground.isFree(q) { p.go(to: q, pace: 1.15); break }
            }
        }
    }

    /// Two who stand before each other fall into each other's arms. They let go when one of them gets another order for his arms.
    public func embrace(_ a: StagedPerson, _ b: StagedPerson) {
        let d = max(0.01, distance(a.pos, b.pos)), way = Vec2((b.pos.x - a.pos.x) / d, (b.pos.z - a.pos.z) / d)
        if d > 0.34 { b.go(to: Vec2(a.pos.x + way.x * 0.3, a.pos.z + way.z * 0.3), pace: 0.6, within: 0.03) }
        for (p, q) in [(a, b), (b, a)] {
            p.faces = .person(q)
            p.friend = q
            p.hold(.embrace)
            p.reach(true, to: q.back(left: false, up: 0.8), elbow: SIMD3(0, -1, 0))
            p.reach(false, to: q.back(left: true, up: 0.7), elbow: SIMD3(0, -1, 0))
        }
    }

    /// Where they stand, for those who walk around them.
    /// What the people of the streets walk around: those of the scenes and the fires on the ground.
    var bodies: [Companion] {
        people.filter { $0.isSolid && !$0.isLeaving }.map { Companion(pos: $0.pos, radius: $0.berth ?? ($0.posture.isLow ? 0.42 : 0.33)) }
            + lamps.values.filter(\.isFire).map { Companion(pos: Vec2($0.at.x, $0.at.z), radius: 0.5) }
    }
    /// Somebody of a scene stands or lies there.
    func occupied(_ x: Double, _ z: Double, radius: Double, but who: StagedPerson? = nil) -> Bool {
        if lamps.values.contains(where: { hypot($0.at.x - x, $0.at.z - z) < radius + $0.radius }) { return true }
        return somebody(x, z, radius, who)
    }
    /// A lamp, or somebody who sits, lies or is carried there and does not step aside.
    func isFixed(_ x: Double, _ z: Double, radius: Double, but who: StagedPerson?) -> Bool {
        lamps.values.contains { hypot($0.at.x - x, $0.at.z - z) < radius + $0.radius }
            || people.contains { p in p.isSolid && !p.isLeaving && p !== who && (p.posture.isLow || p.isCarried) && squared(p.pos, Vec2(x, z)) < (radius + 0.34) * (radius + 0.34) }
    }
    private func somebody(_ x: Double, _ z: Double, _ radius: Double, _ who: StagedPerson?) -> Bool {
        people.contains { p in p.isSolid && !p.isLeaving && p !== who && squared(p.pos, Vec2(x, z)) < (radius + (p.posture.isLow ? 0.34 : 0.27)) * (radius + (p.posture.isLow ? 0.34 : 0.27)) }
    }
    /// The hero cannot take this step, because somebody is there. Away from him he always can, and whoever gives way lets him pass.
    func blocks(_ x: Double, _ z: Double, from q: Vec2, but who: StagedPerson?) -> Bool {
        let to = Vec2(x, z)
        for l in lamps.values {
            let foot = Vec2(l.at.x, l.at.z), d = squared(foot, to), r = l.radius + 0.26
            if d < r * r && d < squared(foot, q) - 1e-9 { return true }
        }
        return people.contains { p in
            guard p.isSolid, !p.isLeaving, p !== who, p.yielding <= 0 else { return false }
            let r = p.posture.isLow ? 0.6 : 0.52, d = squared(p.pos, to)
            return d < r * r && d < squared(p.pos, q) - 1e-9
        }
    }
    /// He pushes on against somebody, who steps aside. Who lies or is carried lets him by.
    @discardableResult
    func press(_ hero: Vec2, _ way: Vec2) -> Bool {
        let near = people.filter { p in
            let dx = p.pos.x - hero.x, dz = p.pos.z - hero.z, d = hypot(dx, dz)
            return p.isSolid && d < 0.95 && dx * way.x + dz * way.z > 0.3 * d
        }.min { distance($0.pos, hero) < distance($1.pos, hero) }
        guard let p = near else { return false }
        p.yielding = 1.5
        guard !p.posture.isLow, !p.isCarried, !p.isGoing else { return true }
        let side = (p.pos.x - hero.x) * -way.z + (p.pos.z - hero.z) * way.x >= 0 ? 1.0 : -1.0
        for k in [side, -side] {
            let q = Vec2(p.pos.x - way.z * k * 0.85, p.pos.z + way.x * k * 0.85)
            if ground.isFree(q) { p.go(to: q, pace: 1.1); break }
        }
        return true
    }

    /// Nobody is there: nothing is drawn.
    func rest() {
        if !picture.people.isEmpty || !picture.cords.isEmpty || !things.isEmpty || !picture.goods.isEmpty || picture.lamps.count != lamps.count { picture = StagePicture() }
        picture.lamps = Array(lamps.values)
        for l in lamps.values where l.isFire { picture.cords += l.hearth }
        picture.hatch = hatch
        picture.goods = goods.values.flatMap { $0() }
        for t in things.values { picture.cords += t() }
    }

    /// After the hero has moved. With `dt` 0 nobody moves.
    func update(_ dt: Double, hero: Point3, others: [Companion], eye: Point3) {
        time += dt
        let at = Vec2(hero.x, hero.z), seen = Vec2(eye.x, eye.z)
        for g in gatherings { g.update(dt, hero: at) }
        for l in litters { l.update(dt) }
        for l in litters where l.isGoing { makeWay(for: l) }
        for l in litters where l.leavesAtGoal && (!l.isGoing || distance(l.pos, at) > 70) {
            let men = l.bearers + [l.patient].compactMap { $0 }
            remove(l)
            for m in men { leave(m) }
        }
        // One of them at a time looks for a way.
        var isThinking = false
        if !people.isEmpty { turn = (turn + 1) % people.count }
        let near = [Companion(pos: at, radius: 0.42)] + others + lamps.values.map { Companion(pos: Vec2($0.at.x, $0.at.z), radius: $0.radius) }
        for k in people.indices {
            let p = people[(k + turn) % people.count]
            // Whoever sits or lies makes room for nobody, and nobody pushes him out of the hands of Jesus.
            let isStill = p.isHeldClose || p.posture.isLow && !p.isGoing
            var around = isStill ? [] : near.dropFirst(p.awaitsHand ? 1 : 0).filter { squared($0.pos, p.pos) < 2.6 }
            // Those with the poles of a stretcher stand or kneel there as well, although it moves them.
            if !isStill { for q in people where q !== p && q !== p.friend && q.isSolid && squared(q.pos, p.pos) < 1.7 { around.append(Companion(pos: q.pos, radius: 0.3)) } }
            if p.step(dt, ground, hero: at, others: around, mayThink: !isThinking) { isThinking = true }
        }
        for p in people where (p.leavesAtGoal || p.goesHome) && !p.isGoing { leave(p) }
        people.removeAll { $0.isLeaving && $0.fade <= 0 }
        draw(dt, hero: hero, eye: eye, seen: seen)
    }

    private func draw(_ dt: Double, hero: Point3, eye: Point3, seen: Vec2) {
        picture = StagePicture()
        let ranked = people.map { ($0, distance($0.pos, seen)) }.sorted { $0.1 < $1.1 }
        for (rank, (p, away)) in ranked.enumerated() {
            p.isVisible = false
            guard away < Self.sight else { continue }
            p.aim(dt, hero: hero)
            if away < 9 { p.inSight = true } else if time >= p.nextSight {
                p.nextSight = time + 0.14 + Double(abs(p.id) % 7) * 0.026
                p.inSight = ground.sees(eye, Point3(p.pos, y: p.y + p.height * 0.92)) || ground.sees(eye, Point3(p.pos, y: p.y + 0.6))
            }
            guard p.inSight else { continue }
            p.animate(dt, distance: away, isNear: rank < 9 && away < 11, portrait: portraits.contains(p.figure))
            p.isVisible = true
            picture.people.append(p.drawn)
            picture.joints[p.id] = p.actor.staged
            if p.hasStaff { picture.cords += staff(of: p) }
            if p.marks.gloom > 0.02 { picture.glooms.append(Gloom(of: p, ground)) }
        }
        for t in things.values { picture.cords += t() }
        picture.goods = goods.values.flatMap { $0() }
        picture.glooms += drifts.values.flatMap { $0() }
        for m in mats + Array(props.values) where distance(m.at, seen) < 45 { picture.cords += m.cords }
        picture.lamps = Array(lamps.values)
        for l in lamps.values where l.isFire { picture.cords += l.hearth }
        picture.hatch = hatch
        for l in litters where distance(l.pos, seen) < 60 { picture.cords += l.cords }
    }

    private func staff(of p: StagedPerson) -> [CordSegment] {
        let grip = p.actor.part(27, up: 0, ahead: 0), ahead = Vec2(sin(p.heading), -cos(p.heading))
        let foot = Point3(x: grip.x + ahead.x * 0.05, y: ground.floor(grip.x, grip.z), z: grip.z + ahead.z * 0.05)
        let lean = grip - foot, top = grip + lean * (0.42 / max(0.3, lean.size))
        return [CordSegment(foot, top, 0.015, color: colorBytes(0x8a6a45)), CordSegment(top, top + lean * 0.03, 0.021, color: colorBytes(0x7a5a38))]
    }
}

/// A mat of reeds on the ground, or on what somebody carries.
public final class Mat {
    public let at: Vec2, y, heading: Double
    let cords: [CordSegment]
    public init(at: Vec2, y: Double, heading: Double, length: Double = 1.86, width: Double = 0.74) {
        (self.at, self.y, self.heading) = (at, y, heading)
        cords = Self.reeds(Point3(at, y: y + 0.014), heading: heading, length: length, width: width)
    }
    /// Another small thing, with cords of its own.
    init(at p: Point3, heading: Double = 0, cords: [CordSegment]) { (at, y, self.heading, self.cords) = (Vec2(p.x, p.z), p.y, heading, cords) }
    static func reeds(_ c: Point3, heading: Double, length: Double, width: Double, sag: Double = 0) -> [CordSegment] {
        let f = Vec2(sin(heading), -cos(heading)), r = Vec2(cos(heading), sin(heading)), n = 27
        func p(_ u: Double, _ v: Double, _ up: Double) -> Point3 { Point3(x: c.x + f.x * v + r.x * u, y: c.y + up, z: c.z + f.z * v + r.z * u) }
        let tones: [UInt32] = [0xbba77c, 0xab966b, 0xc6b48a, 0xa18c61, 0xb5a073]
        var out: [CordSegment] = []
        for i in 0..<n {
            let s = Double(i) / Double(n - 1) * 2 - 1, u = s * width / 2, low = -sag * (1 - s * s), end = length / 2 - 0.03 * abs(sin(Double(i) * 2.4))
            let color = colorBytes(tones[(i * 3) % 5])
            if sag == 0 { out.append(CordSegment(p(u, -end, low), p(u, end, low), 0.0155, color: color)) } else {
                out.append(CordSegment(p(u, -end, low * 0.3), p(u, -end * 0.4, low), 0.0155, color: color))
                out.append(CordSegment(p(u, -end * 0.4, low), p(u, end * 0.4, low), 0.0155, color: color))
                out.append(CordSegment(p(u, end * 0.4, low), p(u, end, low * 0.3), 0.0155, color: color))
            }
        }
        for v in [-0.44, -0.22, 0, 0.22, 0.44] {
            for (a, b) in [(-0.5, -0.17), (-0.17, 0.17), (0.17, 0.5)] {
                func low(_ s: Double) -> Double { -sag * (1 - 4 * s * s) * (abs(v) > 0.3 ? 0.45 : 1) + 0.013 }
                out.append(CordSegment(p(a * width, v * length, low(a)), p(b * width, v * length, low(b)), 0.006, color: colorBytes(0x907b54)))
            }
        }
        return out
    }
}

/// A stretcher: two poles with a mat of reeds between them, carried by four.
public final class Litter {
    static let half = 0.33, length = 2.5, carried = 0.74
    public let bearers: [StagedPerson]
    /// Who lies on it, until he rises.
    public private(set) var patient: StagedPerson?
    private let ground: StageGround
    public private(set) var pos: Vec2
    /// Over the ground under it, and the ground itself.
    public private(set) var lift: Double
    public private(set) var y: Double
    public private(set) var heading: Double
    public private(set) var cords: [CordSegment] = []
    private var path: [Vec2] = [], next = 0, search: FootpathSearch?, goal: Vec2?, speed = 0.0, liftGoal: Double, pace = 0.9
    var leavesAtGoal = false
    /// The bearers leave it: it hangs, stands or sinks where the scene puts it.
    public private(set) var isHeld = true
    /// On ropes one corner may sink: metres that the edge of its right side and its front end are lower for each metre from the middle.
    public var tilt = (side: 0.0, end: 0.0)

    init(_ bearers: [StagedPerson], _ patient: StagedPerson?, _ ground: StageGround, at p: Vec2, heading: Double, isUp: Bool) {
        (self.bearers, self.patient, self.ground, pos, self.heading) = (bearers, patient, ground, p, heading)
        lift = isUp ? Self.carried : 0.05
        liftGoal = lift
        y = ground.floor(p.x, p.z)
        for (i, b) in bearers.enumerated() {
            b.isCarried = true
            b.take(isUp ? .standing : .oneKnee, .pole(isLeft: i % 2 == 0))
            b.settle()
        }
        patient?.isCarried = true
        update(0)
    }

    /// Carries it there at a careful pace.
    public func go(to p: Vec2, pace: Double = 0.9) { (goal, self.pace, path, search, isTight) = (p, pace, [], nil, false) }
    public func stop() { (goal, path, search, isTight) = (nil, [], nil, false) }
    /// They look for the way there. Whoever asks for another goal every moment has to wait for this, or a long way is never found.
    var isSeeking: Bool { goal != nil && search != nil }
    /// There is no wide way from here: they take one on which a single man has room.
    private var isTight = false
    public var isGoing: Bool { goal != nil }
    /// Carried there and set down.
    public func lower(at p: Vec2, pace: Double = 0.9) { raise(); go(to: p, pace: pace); lowersAtGoal = true }
    private var lowersAtGoal = false
    /// It moves no more, and somebody can kneel beside it.
    public var isResting: Bool { goal == nil && !lowersAtGoal && abs(lift - liftGoal) < 0.02 }
    /// Stands there at once, for a scene that begins or comes back.
    public func place(at p: Vec2, heading: Double?) { stop(); (pos, speed, y) = (p, 0, ground.floor(p.x, p.z)); if let heading { self.heading = heading }; update(0) }
    public func raise() { lowersAtGoal = false; liftGoal = Self.carried; for b in bearers { b.take(.standing) } }
    public func lower() { stop(); liftGoal = 0.05; for b in bearers { b.take(.oneKnee) } }
    public var isDown: Bool { lift < 0.07 }
    /// It is already as high as it should be.
    func settle() { lift = liftGoal; for b in bearers { b.settle() }; update(0) }
    /// For a scene that lowers it by ropes, over a wall or through a roof: the bearers stay where they are.
    public func hang(at p: Vec2, y: Double, heading: Double) {
        if isHeld { isHeld = false; for b in bearers { b.isCarried = false } }
        stop()
        (lowersAtGoal, speed) = (false, 0)
        (pos, self.y, self.heading, lift, liftGoal) = (p, y, heading, 0, 0)
    }
    /// Who carried it is free again, and who lay on it lies on the ground.
    func release() {
        for b in bearers where isHeld { b.isCarried = false; b.hold(.rest); b.letGo(); if b.posture.isLow { b.take(.standing) } }
        patient?.isCarried = false
    }

    /// Where a rope is tied: 0 and 1 at the feet, right and left, 2 and 3 at the head.
    func knot(_ i: Int) -> Point3 { corner(i % 2 == 0 ? Self.half : -Self.half, i < 2 ? 0.92 : -0.92, 0.02) }

    private func corner(_ side: Double, _ end: Double, _ up: Double = 0) -> Point3 {
        let f = Vec2(sin(heading), -cos(heading)), r = Vec2(cos(heading), sin(heading))
        return Point3(x: pos.x + r.x * side + f.x * end, y: y + lift + up - tilt.side * side - tilt.end * end, z: pos.z + r.z * side + f.z * end)
    }

    func update(_ dt: Double) {
        let ready = bearers.allSatisfy(\.isSettled)
        if ready || !isHeld { lift += clamp(liftGoal - lift, -0.42 * dt, 0.42 * dt) }
        var want = 0.0
        if let goal, isHeld, lift > Self.carried - 0.02 {
            if path.isEmpty {
                var wide = ground.mesh
                let narrow = wide.blocked
                wide.blocked = { x, z in narrow(x, z) || narrow(x + 0.5, z) || narrow(x - 0.5, z) || narrow(x, z + 0.5) || narrow(x, z - 0.5) }
                if ground.mesh.canWalk(pos, goal) { path = [pos, goal]; next = 1 } else {
                    let s = search ?? FootpathSearch(isTight ? ground.mesh : wide, from: isTight ? ground.standing(near: pos) : pos, to: goal)
                    search = s
                    for _ in 0..<10 where s.result == nil { s.advance() }
                    if let found = s.result {
                        search = nil
                        if found.points.count > 1 { (path, next) = (found.points, 1) } else if isTight { stop() } else { isTight = true }
                    }
                }
            }
            if next < path.count {
                while next < path.count - 1, distance(pos, path[next]) < 0.5 { next += 1 }
                let end = distance(pos, path[path.count - 1])
                if end < 0.12 { stop() } else {
                    let turn = turnBetween(heading, GTACore.heading(from: pos, to: path[next]))
                    heading += clamp(turn, -0.9 * dt, 0.9 * dt)
                    want = min(pace, end * 1.6 + 0.1) * max(0, cos(turn))
                }
            }
        }
        if lowersAtGoal, goal == nil, speed < 0.05 { lowersAtGoal = false; lower() }
        speed += (want - speed) * (1 - exp(-3.5 * dt))
        if want == 0 && speed < 0.03 { speed = 0 }
        pos = Vec2(pos.x + sin(heading) * speed * dt, pos.z - cos(heading) * speed * dt)
        if isHeld { y += (ground.floor(pos.x, pos.z) - y) * (dt == 0 ? 1 : 1 - exp(-8 * dt)) }
        if isHeld {
            for (i, b) in bearers.prefix(4).enumerated() {
                let side = i % 2 == 0 ? 1.0 : -1.0, end = i < 2 ? 1.0 : -1.0, c = corner(side * (Self.half + 0.24), end * 0.98)
                let p = Vec2(c.x, c.z)
                b.carry(to: p, y: ground.floor(p.x, p.z), heading: heading, speed: speed, dt)
                // On his left side the pole is at the right of who walks there, and the other way round.
                b.reach(i % 2 == 0, to: corner(side * Self.half, end * 0.98, 0.0), fingers: SIMD3(0, -1, 0), elbow: SIMD3(0, 0, 1))
            }
        }
        if let p = patient, !p.posture.isLow { p.isCarried = false; p.slant = (0, 0); patient = nil }
        if let patient {
            let f = Vec2(sin(heading), -cos(heading))
            // His feet go first, his hips are a little behind the middle.
            patient.slant = tilt
            patient.carry(to: Vec2(pos.x - f.x * 0.02, pos.z - f.z * 0.02), y: y + lift + 0.012, heading: heading, dt)
        }
        let wood = colorBytes(0x7d6141)
        cords = [-1.0, 1.0].map { CordSegment(corner($0 * Self.half, -Self.length / 2), corner($0 * Self.half, Self.length / 2), 0.024, color: wood) }
        cords += [-0.86, 0.86].map { CordSegment(corner(-Self.half, $0), corner(Self.half, $0), 0.017, color: wood) }
        cords += Mat.reeds(corner(0, 0, 0.012), heading: heading, length: 1.8, width: 0.62, sag: lift > 0.1 ? 0.035 : 0.004).map { c in
            guard tilt.side != 0 || tilt.end != 0 else { return c }
            func sunk(_ x: Float, _ z: Float) -> Float {
                let dx = Double(x) - pos.x, dz = Double(z) - pos.z
                return Float(tilt.side * (dx * cos(heading) + dz * sin(heading)) + tilt.end * (dx * sin(heading) - dz * cos(heading)))
            }
            var c = c
            c.ay -= sunk(c.ax, c.az)
            c.by -= sunk(c.bx, c.bz)
            return c
        }
    }
}
