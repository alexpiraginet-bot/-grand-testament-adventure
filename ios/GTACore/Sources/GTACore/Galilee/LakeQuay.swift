// The working yards behind the four piers: port of src/lake-quay-layout.ts, of the windlass in src/lake-quay-yard.ts and of the
// hands and moving parts in src/lake-quay-rig.ts. The buildings themselves are baked.
import Foundation

/// A windlass turned by hand. It starts and stops gently, and the load swings under the beam.
public struct Windlass: Sendable {
    static let top = 1.51
    /// Metres that the load is up, its swing in radians.
    public private(set) var lift = 0.0, tilt = 0.0
    public private(set) var isRaised = false
    private var speed = 0.0, rate = 0.0

    public var isMoving: Bool { abs((isRaised ? Self.top : 0) - lift) > 0.0001 }
    /// Angle of the drum and its handle.
    public var turn: Double { lift / 0.105 }
    /// Rope between the beam and the load.
    public var rope: Double { 2.28 - lift }

    mutating func reverse() -> Bool {
        if isMoving { return false }
        isRaised.toggle()
        return true
    }
    mutating func advance(_ dt: Double) {
        guard dt.isFinite, dt > 0 else { return }
        let n = Int(ceil(min(0.5, dt) * 120)), h = min(0.5, dt) / Double(n)
        for _ in 0..<n {
            let error = (isRaised ? Self.top : 0) - lift, way = error > 0 ? 1.0 : error < 0 ? -1 : 0
            let goal = way * min(0.71, (2 * 1.21 * abs(error)).squareRoot()), push = clamp((goal - speed) / h, -1.34, 1.34)
            speed += push * h
            var dy = speed * h
            if abs(dy) >= abs(error) { dy = error; speed = 0 }
            lift += dy
            let pull = -9.81 * sin(tilt) / rope - 0.22 * push / rope, drag = 1.55 - 2 * speed / rope
            rate += (pull - drag * rate) * h
            tilt += rate * h
        }
    }
}

public final class LakeQuay {
    public enum Kind: String, Sendable { case hoist, shed, shade, rack, stack, palm }
    /// In the frame of the yard: +x is right when one looks inland, +z is the lake. `y` is the ground of the world.
    public struct Piece: Sendable {
        public let kind: Kind
        public let x, y, z, rot, w, d, h: Double
        public let seed: Int
    }
    /// Somebody at work, in the coordinates of the world.
    public struct Keeper: Sendable { public let at: Point3; public let heading, height: Double; public let role: String; public let palette: Int; public let serves: Bool }
    public struct Box { public let body: Obstacle; public let stopsWalkers: Bool }

    fileprivate struct Item {
        let kind: Kind
        let x, z, rot, w, d, h: Double
        init(_ kind: Kind, _ x: Double, _ z: Double, _ rot: Double, _ w: Double, _ d: Double, _ h: Double) {
            (self.kind, self.x, self.z, self.rot, self.w, self.d, self.h) = (kind, x, z, rot, w, d, h)
        }
        static func shed(_ x: Double, _ z: Double, _ rot: Double, _ w: Double, _ d: Double, _ h: Double) -> Item { Item(.shed, x, z, rot, w, d, h) }
        static func shade(_ x: Double, _ z: Double, _ rot: Double) -> Item { Item(.shade, x, z, rot, 4.09, 2.71, 2.72) }
        static func rack(_ x: Double, _ z: Double, _ rot: Double) -> Item { Item(.rack, x, z, rot, 3.45, 0.48, 2.28) }
        static func stack(_ x: Double, _ z: Double, _ rot: Double) -> Item { Item(.stack, x, z, rot, 2.21, 1.42, 1.36) }
        static func palm(_ x: Double, _ z: Double, _ rot: Double, _ h: Double) -> Item { Item(.palm, x, z, rot, 0.49, 0.49, h) }
    }
    private static let hoist = Item(.hoist, 4.86, -2.64, 0, 2.21, 1.42, 3.66)
    private static let ids = ["port-gennesaret", "port-magdala", "port-tiberias", "port-bethsaida"]
    /// The load of each windlass.
    static let cargo = ["figos", "pescado salgado", "tecidos", "pescado"]
    private static let vendors = [["hortela", "padeira"], ["feirante", "pescador"], ["escriba", "tecela"], ["pescador", "feirante"]]

    public let port: RegionalPort
    /// 0 Genesaré, 1 Magdala, 2 Tibérias, 3 Betsaida.
    public let index: Int
    /// Middle of the yard, at the dry end of the pier, and its turn around y.
    public let at: Vec2
    public let rot: Double
    /// Where one stands to turn the windlass.
    public let anchor: Vec2
    public private(set) var pieces: [Piece] = [], boxes: [Box] = [], crew: [Keeper] = []
    public internal(set) var windlass = Windlass()
    private let terrain: Terrain

    static func turned(_ x: Double, _ z: Double, _ at: Vec2, _ rot: Double) -> Vec2 {
        let c = cos(rot), s = sin(rot)
        return Vec2(at.x + x * c + z * s, at.z - x * s + z * c)
    }
    static func local(_ p: Vec2, _ at: Vec2, _ rot: Double) -> Vec2 {
        let c = cos(rot), s = sin(rot), x = p.x - at.x, z = p.z - at.z
        return Vec2(c * x - s * z, s * x + c * z)
    }
    public func world(_ x: Double, _ z: Double) -> Vec2 { Self.turned(x, z, at, rot) }
    /// The ground as it is drawn near the player, in triangles of 12 m.
    static func surface(_ terrain: Terrain, _ p: Vec2) -> Double {
        let a = floor(p.x / 12) * 12, b = floor(p.z / 12) * 12, u = (p.x - a) / 12, v = (p.z - b) / 12
        let e = terrain.heightAt(a + 12, b), s = terrain.heightAt(a, b + 12)
        return u + v <= 1 ? terrain.heightAt(a, b) * (1 - u - v) + e * u + s * v : terrain.heightAt(a + 12, b + 12) * (u + v - 1) + e * (1 - v) + s * (1 - u)
    }

    /// What stands on a road, in the water or in a wall is left out. `lanes` are the roads, the trails and the streets of the towns.
    init(_ terrain: Terrain, _ port: RegionalPort, lanes: [(width: Double, points: [Vec2])], blocked: (Double, Double) -> Bool) {
        self.terrain = terrain
        self.port = port
        index = Self.ids.firstIndex(of: port.site.id)!
        at = port.site.at
        rot = atan2(port.forward.x, port.forward.z)
        anchor = Self.turned(4.81, -1.59, at, rot)
        var paths: [(a: Point3, b: Point3, pad: Double)] = []
        for lane in lanes {
            for (a, b) in zip(lane.points, lane.points.dropFirst()) {
                if min(a.x, b.x) > at.x + 43 || max(a.x, b.x) < at.x - 43 || min(a.z, b.z) > at.z + 43 || max(a.z, b.z) < at.z - 43 { continue }
                paths.append((Point3(a, y: 0), Point3(b, y: 0), lane.width / 2 + 0.42))
            }
        }
        for (i, item) in ([Self.hoist] + Self.sites[index]).enumerated() {
            let ground = Self.surface(terrain, world(item.x, item.z))
            let p = Piece(kind: item.kind, x: item.x, y: ground, z: item.z, rot: item.rot, w: item.w, d: item.d, h: item.h, seed: i + index * 73)
            let shift = p.kind == .hoist ? -0.71 : 0, foot = box(p, shift, 0, p.w, p.d, -0.5, p.h)
            let flat = Obstacle(x: foot.x, z: foot.z, hx: foot.hx, hz: foot.hz, rot: foot.rot)
            if paths.contains(where: { impact($0.a, $0.b, flat, $0.pad) < .infinity }) || p.y < 0.09 || blocked(foot.x, foot.z) { continue }
            let firm = [(-0.5, -0.5), (-0.5, 0.5), (0.5, -0.5), (0.5, 0.5)].allSatisfy { a, b in
                let c = place(p, a * p.w + shift, b * p.d)
                return Self.surface(terrain, c) >= 0.02 && !blocked(c.x, c.z)
            }
            if !firm { continue }
            pieces.append(p)
            furnish(p, i, foot)
        }
    }

    private func place(_ p: Piece, _ x: Double, _ z: Double) -> Vec2 {
        let a = Self.turned(x, z, Vec2(p.x, p.z), p.rot)
        return world(a.x, a.z)
    }
    private func box(_ p: Piece, _ u: Double, _ v: Double, _ w: Double, _ d: Double, _ bottom: Double, _ top: Double) -> Obstacle {
        let c = place(p, u, v)
        return Obstacle(x: c.x, z: c.z, hx: w / 2, hz: d / 2, rot: p.rot + rot, bottom: p.y + bottom, top: p.y + top)
    }

    private func furnish(_ p: Piece, _ i: Int, _ foot: Obstacle) {
        func add(_ u: Double, _ v: Double, _ w: Double, _ d: Double, _ bottom: Double, _ top: Double, walk: Bool = true) {
            boxes.append(Box(body: box(p, u, v, w, d, bottom, top), stopsWalkers: walk))
        }
        func keeper(_ u: Double, _ v: Double, _ role: String, serves: Bool) {
            let c = place(p, u, v), facing = p.rot + (serves ? 0 : .pi)
            crew.append(Keeper(at: Point3(c, y: Self.surface(terrain, c)), heading: .pi - facing - rot, height: 1.63 + Double(i % 4) * 0.045,
                               role: role, palette: (i + index + 3) % 8, serves: serves))
        }
        let w = p.w, d = p.d, h = p.h, a = w * 0.5, b = d * 0.5
        switch p.kind {
        case .shed:
            let post = index == 2 ? 0.58 : 0.45
            add(0, -b + 0.21, w, 0.43, -0.43, h)
            add(0, 0, w + 0.4, d + 0.4, h - 0.27, h + 0.43, walk: false)
            for side in [-1.0, 1] {
                add(side * (a - 0.18), -0.35, 0.37, d - 0.7, -0.46, h)
                add(side * (a - 0.25), b - 0.24, post, post, -0.39, h)
            }
            for u in [-w * 0.166, w * 0.166] { add(u, b - 0.24, post, post, -0.39, h) }
            add(-a + 1.69, -b + 1.13, 2.42, 1.18, -0.35, 1.52)
            add(a - 1.68, -b + 1.11, 2.42, 1.17, -0.35, 1.42)
            if i == 1 || i == 2 { keeper(a - 1.73, -b + 2.18, i == 1 ? "cordoeiro" : "oleiro", serves: false) }
        case .shade:
            add(0, 0, w + 0.22, d + 0.23, h - 0.48, h + 0.32, walk: false)
            add(0, 0.54, 2.62, 0.83, -0.39, 0.9)
            for u in [-1.0, 1] { for v in [-1.0, 1] { add(u * (a - 0.16), v * (b - 0.16), 0.18, 0.18, -0.36, h) } }
            keeper(0, -0.43, Self.vendors[index][crew.count % 2], serves: true)
        case .hoist, .rack, .stack, .palm:
            boxes.append(Box(body: foot, stopsWalkers: true))
        }
    }

    // MARK: Walls

    /// Whether somebody, or at a height `y` a camera, touches the yard.
    func touches(_ x: Double, _ z: Double, _ r: Double, y: Double? = nil) -> Bool {
        if abs(x - at.x) > 42 || abs(z - at.z) > 42 { return false }
        return boxes.contains { b in
            if let y { return y >= b.body.bottom - r && y <= b.body.top + r && contact(x, z, b.body, r) != nil }
            return b.stopsWalkers && contact(x, z, b.body, r) != nil
        }
    }
    /// Free part of the way from `a` to `b`, 1 when nothing is between them.
    func ray(_ a: Point3, _ b: Point3, _ pad: Double) -> Double {
        if min(a.x, b.x) > at.x + 42 || max(a.x, b.x) < at.x - 42 || min(a.z, b.z) > at.z + 42 || max(a.z, b.z) < at.z - 42 { return 1 }
        return boxes.reduce(1) { min($0, impact(a, b, $1.body, pad)) }
    }

    // MARK: The windlass

    private static let axle = 1.27, handle = 0.226, hub = 0.332, grip = 0.299
    private var gantry: Piece? { pieces.first.flatMap { $0.kind == .hoist ? $0 : nil } }
    func canTurn(_ p: Vec2) -> Bool { gantry != nil && distance(anchor, p) <= 0.91 && !touches(p.x, p.z, 0.28) }

    /// Wrists at the handle, in the frame of the hero: left, then right; x right, y up, z back. Nil when he stands badly for it.
    func wrists(_ hero: Vec2, _ heading: Double) -> [Point3]? {
        guard windlass.isMoving, let p = gantry else { return nil }
        let reach = p.z + Self.hub + Self.grip, centre = Self.local(world(p.x, reach), hero, -heading)
        if centre.z > -0.13 || centre.z < -0.93 || abs(centre.x) > 0.54 { return nil }
        let turn = windlass.turn, pin = Self.local(world(p.x + Self.handle * cos(turn), reach), hero, -heading)
        let y = p.y - Self.surface(terrain, hero) + Self.axle + Self.handle * sin(turn), side = centre.x < -0.06 ? -1.0 : 1
        let hand = Point3(x: pin.x, y: y, z: max(-0.474, pin.z + 0.11)), rest = Point3(x: -0.244 * side, y: 1.099 + 0.024 * cos(turn), z: -0.225)
        return side > 0 ? [rest, hand] : [hand, rest]
    }

    /// The rope, which is baked 1 m long, the basket with its straps, and the wheel with the handle.
    public var movingParts: (rope: SceneryInstance, load: SceneryInstance, wheel: SceneryInstance)? {
        guard let p = gantry else { return nil }
        let frame = Rotation3(yaw: rot + p.rot), swing = frame * .aroundZ(windlass.tilt), beam = place(p, -1.35, 0), top = Point3(beam, y: p.y + 3.22)
        let down = swing.turning(Point3(x: 0, y: -windlass.rope, z: 0))
        return (SceneryInstance(at: top, swing, scale: Float3(1, Float(windlass.rope), 1)),
                SceneryInstance(at: Point3(x: top.x + down.x, y: top.y + down.y, z: top.z + down.z), swing),
                SceneryInstance(at: Point3(place(p, 0, Self.hub), y: p.y + Self.axle), frame * .aroundZ(windlass.turn)))
    }
}

extension LakeQuay {
    fileprivate static let sites: [[Item]] = [
        [
            .shed(7.85, -10.3, -0.29, 7.8, 4.9, 3.22), .shed(-8.13, -16, 0.16, 8.9, 5.1, 3.67), .shed(11.5, -24.1, -0.08, 8.8, 5, 3.35),
            .shade(-5.8, -5.95, 0.33), .shade(5.15, -17.6, -0.32), .rack(-6.4, -1.78, 0.13),
            .stack(-6.93, -10.2, 0.18), .stack(9.24, -4.1, -0.42), .stack(14.63, -11, 0.6),
            .palm(-9.37, -3.9, 0.45, 6), .palm(-10.81, -5.7, -0.5, 4.6), .palm(5.07, -5.71, 1.3, 6.2), .palm(4.6, -23, 0.36, 7.6), .palm(-7.81, -23.74, -1, 7.2),
        ],
        [
            .shed(1.45, -12.14, -0.14, 8.1, 4.5, 3.38), .shed(11.23, -10.41, -0.51, 8.74, 5.3, 3.92), .shed(-4.26, -22.2, 0.17, 10.13, 5.72, 3.62),
            .shade(-10.4, -2.81, 0.72), .shade(2.28, -6.26, -0.25), .rack(-14.66, -5.03, 0.7), .rack(9.7, -3.13, -0.35),
            .stack(-6.14, -0.53, 0.79), .stack(-1.3, -18.05, -0.22), .stack(6.07, -7.12, 0.03), .stack(-7.07, -16.1, 0.95),
            .palm(6.53, -15.7, 0, 6.2), .palm(-16.43, -9.45, 2, 7.4), .palm(-10.56, -22.4, 1, 6.4), .palm(5.21, -19.32, -1, 5.2),
        ],
        [
            .shed(8.74, -12.21, -0.08, 10.8, 5.1, 4.38), .shed(-8.35, -10, 0.08, 9.43, 4.75, 3.91), .shed(-10.22, -22.62, -0.01, 10.87, 5.61, 4.19),
            .shed(7.62, -24, -0.1, 8.5, 5.45, 3.66), .shade(-5.78, -3.67, 0.25), .shade(6.45, -6.38, -0.31), .rack(12.08, -5.81, -0.43),
            .stack(-5.07, -15.62, 0.53), .stack(4.72, -18.31, -0.48), .stack(9.06, -3.22, 0.1),
            .palm(-10.74, -5.23, 0.04, 6.7), .palm(13.7, -18.62, -1, 7.03), .palm(-4.41, -18, 0.76, 6.85), .palm(5.11, -16.27, 0.31, 5.89),
        ],
        [
            .shed(3.25, -12.28, -0.21, 8.72, 4.98, 3.43), .shed(-13.71, -11.68, 0.56, 7.36, 4.25, 3.12), .shed(-2.46, -23.18, 0.11, 9.64, 5.15, 3.91),
            .shade(-7.31, -3.28, 0.59), .shade(3.33, -6.51, -0.04), .rack(-5.42, -0.39, 0.05), .rack(10.31, -5.73, -0.62),
            .stack(-10.48, -6.59, 0.57), .stack(0.52, -17.35, -0.17), .stack(7.08, -6.8, 0.19), .stack(3.12, -18.31, -0.05),
            .palm(-11.26, -2.11, 0.17, 6.24), .palm(8.71, -11.9, 0.43, 7.33), .palm(8, -8.91, 0.09, 4.93), .palm(-5.58, -17.19, -1, 6.68), .palm(-18.5, -15.24, 1.89, 7.56),
        ],
    ]
}

/// The four yards together: what he can do there, what stops him and who works there.
public final class LakeQuays {
    public struct Target: Equatable, Sendable { public let id, label: String; public let at: Point3 }
    private final class Staff {
        let keeper: LakeQuay.Keeper
        let person: Resident
        let actor: PersonActor
        var isOut = false, isNear = false, last = -1.0, look = 0.0, greets = 0.0
        init(_ k: LakeQuay.Keeper, id: Int, in yard: LakeQuay, _ figure: PersonFigure) {
            keeper = k
            actor = PersonActor(figure)
            let at = Vec2(k.at.x, k.at.z), own = LakeQuay.local(at, yard.at, yard.rot), phase = 1.86 * own.x + 0.72 * own.z
            person = Resident(id: id, model: PersonCatalog.cast.firstIndex(of: k.role)!, palette: k.palette, occupation: 0, purpose: .vendor, station: nil, watch: nil,
                              deck: false, route: [at], pos: at, y: k.at.y, heading: k.heading, height: k.height, build: 1 + 0.033 * sin(phase), stride: 0,
                              phase: phase, pace: 0, wait: 0)
        }
    }
    /// Numbers of the people of the yards, far from those of `StreetCrowd`.
    public static let firstPerson = 1_000_000

    public let quays: [LakeQuay]
    private let terrain: Terrain
    private let staff: [[Staff]]
    private var hand: LakeQuay?
    private var time = 0.0
    /// Who is near enough to be drawn, in the same form as the people of the streets.
    public private(set) var people: [DrawnPerson] = []

    init(_ galilee: Galilee, _ ports: [RegionalPort], catalog: PersonCatalog, blocked: (Double, Double) -> Bool) {
        terrain = galilee.terrain
        let lanes = galilee.lanes
        quays = ports.map { LakeQuay(galilee.terrain, $0, lanes: lanes, blocked: blocked) }
        staff = quays.map { q in
            q.crew.enumerated().map { i, k in Staff(k, id: Self.firstPerson + q.index * 16 + i, in: q, PersonFigure(catalog.people[k.role]!, walks: catalog.walks)) }
        }
    }

    public func targets(_ p: Vec2) -> [Target] {
        guard let q = quays.first(where: { $0.canTurn(p) && !$0.windlass.isMoving }) else { return [] }
        return [Target(id: "ride:hoist-" + q.port.site.id, label: (q.windlass.isRaised ? "Baixar " : "Içar ") + LakeQuay.cargo[q.index],
                       at: Point3(q.anchor, y: LakeQuay.surface(terrain, q.anchor)))]
    }
    /// What the notice says after the button. `busy` when he carries something or leads an animal.
    public func use(_ id: String, _ hero: Vec2, busy: Bool) -> String {
        guard let q = quays.first(where: { "ride:hoist-" + $0.port.site.id == id }), q.canTurn(hero) else { return "Aproxime-se do guincho." }
        if busy { return "Libere as mãos para girar o guincho." }
        if !q.windlass.reverse() { return "Aguarde a parada do guincho." }
        hand = q
        return q.windlass.isRaised ? "A carga sobe pela roldana." : "Baixando a carga até o estrado."
    }
    /// Wrists of the hero at the handle: left, right. The original reaches with weight 0.67 and lifts with 0.39.
    public func wrists(_ hero: Vec2, _ heading: Double) -> [Point3]? { hand?.wrists(hero, heading) }

    public func blocked(_ x: Double, _ z: Double) -> Bool {
        if quays.contains(where: { $0.touches(x, z, 0.30) }) { return true }
        return zip(quays, staff).contains { q, all in
            abs(x - q.at.x) <= 36 && abs(z - q.at.z) <= 36 && all.contains { $0.isOut && squared($0.person.pos, Vec2(x, z)) < 0.5 * 0.5 }
        }
    }
    public func solid(_ x: Double, _ y: Double, _ z: Double, radius: Double = 0.16) -> Bool { quays.contains { $0.touches(x, z, radius, y: y) } }
    public func ray(_ a: Point3, _ b: Point3, radius: Double = 0.16) -> Double { quays.reduce(1) { min($0, $1.ray(a, b, radius)) } }

    /// Once per frame with the clock of the lake. Nobody is drawn beyond 46 m (86 m with full detail).
    public func update(_ p: Vec2, time t: Double, mobile: Bool, portraits: Set<String> = []) {
        let dt = min(0.5, max(0, t - time))
        time = t
        if let q = hand, !q.windlass.isMoving || !q.canTurn(p) { hand = nil }
        people.removeAll(keepingCapacity: true)
        for (q, all) in zip(quays, staff) {
            let d = distance(q.at, p)
            if d < 84 || q.windlass.isMoving { q.windlass.advance(dt) }
            for s in all { if d < (mobile ? 239 : 413) { attend(s, p, t, mobile, portraits) } else { s.isOut = false } }
        }
    }

    private func attend(_ s: Staff, _ p: Vec2, _ t: Double, _ mobile: Bool, _ portraits: Set<String>) {
        let k = s.keeper, r = s.person, dx = p.x - k.at.x, dz = p.z - k.at.z, d = hypot(dx, dz)
        if d > (mobile ? 46 : 86) { (s.isOut, s.isNear) = (false, false); return }
        // Nobody appears for the first time on the place where he stands.
        if s.actor.level < 0 && d < 0.58 { return }
        s.isOut = true
        let step = min(0.25, max(0, t - s.last))
        if d <= 19 || step >= (d > 41 ? 0.131 : 0.069) || s.actor.level < 0 {
            s.last = t
            let turn = k.heading - atan2(dx, -dz), yaw = atan2(sin(turn), cos(turn))
            if !s.isNear && d < 5.1 && abs(yaw) < 1.6 { s.isNear = true; s.greets = t + 1.41 }
            if d > 7.3 { s.isNear = false }
            let looks = d < 6 && abs(yaw) < 1.62, focus = looks ? clamp(yaw, -1, 1) : 0.14 * sin(t * 0.83 + r.phase)
            s.look = mix(s.look, focus, 1 - exp(-4.7 * step))
            let hello = t < s.greets && looks
            r.heading = k.heading - 0.27 * s.look
            r.look = -s.look
            r.time = t
            r.gesture = hello ? .greet : sin(0.7 * t + r.phase) > -0.32 ? (k.serves ? .serve : .work) : .idle
            r.attention = hello ? 3.76 : 0
            r.lod = d < (mobile ? 7 : 10) ? 0 : 1
            s.actor.update(r, dt: step, distance: d, portrait: portraits.contains(k.role))
        }
        people.append(DrawnPerson(id: r.id, figure: k.role, palette: k.palette, position: k.at, heading: r.heading, level: s.actor.level, root: s.actor.root, basket: nil))
    }
    /// 31 skinning matrices, as `Townspeople.joints(of:)`.
    public func joints(of id: Int) -> [Mat4] { staff.joined().first { $0.person.id == id }?.actor.joints ?? [] }
}
