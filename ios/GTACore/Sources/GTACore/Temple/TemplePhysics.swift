// Tables, seats, stools, cages, money boxes and coins as rigid bodies: port of src/templo/physics.ts from Rapier to Jolt
// (CourtJolt.h). Same sizes, densities, frictions, launch speeds and rules; only the solver differs, so a table comes to
// rest a little elsewhere than on the web. People are not bodies here: they keep away by themselves. The feet of the
// player touch nothing but coins.
import CJolt
import Foundation

/// Double outside, Float inside.
private final class CourtWorld {
    enum Shape { case box(Double, Double, Double), drum(radius: Double, height: Double) }
    struct Part { let shape: Shape, at: Point3, density: Double }

    private let court: OpaquePointer
    init(step: Double) {
        guard let c = cc_create(1024, -9.81, Float(step)) else { fatalError("Out of memory for the court") }
        court = c
    }
    deinit { cc_destroy(court) }

    private static func vec(_ p: Point3) -> cj_vec3 { cj_vec3(x: Float(p.x), y: Float(p.y), z: Float(p.z)) }
    private static func quat(_ q: Rotation3) -> cj_quat { cj_quat(x: Float(q.x), y: Float(q.y), z: Float(q.z), w: Float(q.w)) }
    private static func point(_ v: cj_vec3) -> Point3 { Point3(x: Double(v.x), y: Double(v.y), z: Double(v.z)) }
    private static func plain(_ p: Part) -> cc_part {
        switch p.shape {
        case .box(let x, let y, let z):
            return cc_part(round: false, half: vec(Point3(x: x / 2, y: y / 2, z: z / 2)), at: vec(p.at), density: Float(p.density))
        case .drum(let radius, let height):
            return cc_part(round: true, half: vec(Point3(x: radius, y: height / 2, z: radius)), at: vec(p.at), density: Float(p.density))
        }
    }

    func step() {
        let whole = cc_step(court)
        assert(whole, "The court dropped contacts")
    }
    func stone(_ shape: Shape, at p: Point3) { cc_add_stone(court, Self.plain(Part(shape: shape, at: p, density: 1)), 0.85) }
    func body(_ layer: cc_layer, _ parts: [Part], at p: Point3, yaw: Double, _ material: cc_material) -> cj_body {
        let made = cc_add_body(court, layer, parts.map(Self.plain), UInt32(parts.count), Self.vec(p), Self.quat(Rotation3(yaw: -yaw)), material)
        precondition(made != CJ_NO_BODY)
        return made
    }
    func feet(radius: Double, at p: Point3) -> cj_body { cc_add_feet(court, Float(radius), Self.vec(p), 0.3) }
    func moveFeet(_ b: cj_body, to p: Point3) { cc_move_feet(court, b, Self.vec(p)) }
    func centre(_ b: cj_body) -> Point3 { Self.point(cc_centre_of_mass(court, b)) }
    func place(_ b: cj_body, _ p: Point3, _ q: Rotation3) { cc_place(court, b, Self.vec(p), Self.quat(q)) }
    func push(_ b: cj_body, _ v: Point3, spin: Point3) { cc_push(court, b, Self.vec(v), Self.vec(spin)) }
    func damp(_ b: cj_body, _ linear: Double, _ angular: Double) { cc_set_damping(court, b, Float(linear), Float(angular)) }
    subscript(_ b: cj_body) -> SolidWorld.State {
        let s = cc_get(court, b)
        return SolidWorld.State(position: Self.point(s.position), velocity: Self.point(s.velocity), spin: Self.point(s.spin),
                                rotation: Rotation3(x: Double(s.rotation.x), y: Double(s.rotation.y), z: Double(s.rotation.z), w: Double(s.rotation.w)),
                                awake: s.awake)
    }
}

/// A circle on the ground that people walk round.
struct TempleObstacle { var at: Vec2, radius: Double }

public final class TemplePhysics {
    public enum Kind: String, CaseIterable, Sendable { case table = "mesa", chair = "cadeira", stool = "banco", cage = "gaiola", box = "caixa" }
    public struct Piece {
        public let id: String
        public let kind: Kind
        /// The table or the seat it belongs to.
        public let owner: String?
        /// The origin of a table and of a seat is on the ground between its feet; that of the others is their middle.
        public fileprivate(set) var position: Point3
        public fileprivate(set) var rotation: Rotation3
        public fileprivate(set) var isAwake = true
        fileprivate let body: cj_body
        fileprivate var speed = 0.0
        fileprivate var velocity = Point3(x: 0, y: 0, z: 0)
    }
    public struct Coin {
        public fileprivate(set) var position: Point3
        public fileprivate(set) var rotation: Rotation3
        public fileprivate(set) var isAwake = true
        fileprivate let body: cj_body
        fileprivate(set) var speed = 0.0
    }
    /// Something landed. Only heard: nobody is there.
    public struct Thud: Sendable { public let at: Vec2, strength: Double, kind: Kind }

    static let step = 1.0 / 120
    /// A large silver piece, a little over life size.
    enum Money { static let radius = 0.0165, half = 0.0026 }
    enum Cage { static let radius = 0.27, height = 0.42 }
    enum Stool { static let radius = 0.17, height = 0.42 }
    enum Box { static let x = 0.22, y = 0.1, z = 0.16 }

    public private(set) var pieces: [Piece] = []
    public private(set) var coins: [Coin] = []
    /// What landed since the simulation last emptied it.
    var thuds: [Thud] = []
    private let world = CourtWorld(step: TemplePhysics.step)
    private var index: [String: Int] = [:]
    private var money: [String: Range<Int>] = [:]
    /// Where a table and its goods are about to fall. Only the crowd avoids it; it never bars the player.
    private var sweeps: [(circle: TempleObstacle, until: Int)] = []
    private let feet: cj_body
    private var feetAt = Point3(TempleCourt.start, y: 0.16)
    private var remainder = 0.0, ticks = 0

    init(_ court: TempleCourt, coinsPerTable: Int) {
        feet = world.feet(radius: 0.16, at: feetAt)
        build(court)
        furnish(court, coinsPerTable)
        // The stacks and the furniture come to rest and fall asleep before anyone walks in.
        for _ in 0..<300 { world.step() }
        read()
    }

    // MARK: Building

    private func build(_ court: TempleCourt) {
        typealias C = TempleCourt
        func block(_ x: Double, _ y: Double, _ z: Double, _ hx: Double, _ hy: Double, _ hz: Double) {
            world.stone(.box(2 * hx, 2 * hy, 2 * hz), at: Point3(x: x, y: y, z: z))
        }
        let hx = C.hx, hz = C.hz, t = 0.5, up = C.wall / 2, gate = C.gate.half, exit = C.exit
        block(0, -0.5, 0, 60, 0.5, 60)
        block(0, up, -hz - t, hx + t, up, t)
        block(-hx - t, up, 0, t, up, hz + t)
        let span = (hx - gate) / 2, north = (exit.at.z - exit.half + hz) / 2, south = (hz - exit.at.z - exit.half) / 2
        for s in [-1.0, 1] { block(s * (gate + span), up, hz + t, span, up, t) }
        block(hx + t, up, -hz + north, t, up, north)
        block(hx + t, up, hz - south, t, up, south)
        for c in court.columns {
            world.stone(.drum(radius: c.radius, height: 6.4), at: Point3(c.at, y: 3.2))
            world.stone(.drum(radius: 0.6, height: 0.16), at: Point3(c.at, y: 0.08))
        }
        // Copings and sills also keep loose things on the two ways.
        let long = (C.southStop - hz - 1) / 2, wide = (C.eastStop - hx - 1) / 2
        for s in [-1.0, 1] {
            block(s * (gate + 0.24), 0.34, hz + 1 + long, 0.24, 0.34, long)
            block(hx + 1 + wide, 0.34, exit.at.z + s * (exit.half + 0.24), wide, 0.34, 0.24)
        }
        block(0, 0.34, C.southStop + 0.28, gate, 0.34, 0.28)
    }

    private func add(_ kind: Kind, _ id: String, owner: String? = nil, at p: Point3, yaw: Double, turning: Double = 0.25, friction: Double = 0.62,
                     _ parts: [CourtWorld.Part]) {
        let body = world.body(CC_FURNITURE, parts, at: p, yaw: yaw, cc_material(friction: Float(friction), restitution: 0.08, linear_damping: 0.05,
                                                                                angular_damping: Float(turning), swept: kind != .cage))
        index[id] = pieces.count
        pieces.append(Piece(id: id, kind: kind, owner: owner, position: p, rotation: Rotation3(yaw: -yaw), body: body))
    }

    private func furnish(_ court: TempleCourt, _ coinsPerTable: Int) {
        var random = SeededRandom(2112)
        for t in court.tables {
            // Light planks on denser legs and rails keep the weight inside its support when it lies on a side.
            add(.table, t.id, at: Point3(t.at, y: 0), yaw: t.yaw, turning: 2, Self.table)
            let stool = court.stools.first { $0.owner == t.id }!.at
            let end = (stool.x - t.at.x) * cos(t.yaw) + (stool.z - t.at.z) * sin(t.yaw) < 0 ? -1.0 : 1, high = TempleCourt.Table.height
            add(.box, "caixa-\(t.id)", owner: t.id, at: Point3(t.point(end * 0.47, 0.12), y: high + Box.y / 2), yaw: t.yaw + 0.2,
                [.init(shape: .box(Box.x, Box.y, Box.z), at: Point3(x: 0, y: 0, z: 0), density: 480)])
            let first = coins.count
            func coin(_ x: Double, _ z: Double, _ level: Int) {
                let p = Point3(t.point(x, z), y: high + Money.half + Double(level) * (2 * Money.half + 0.0004)), yaw = random.next() * 6.28
                let body = world.body(CC_COIN, [.init(shape: .drum(radius: Money.radius, height: 2 * Money.half), at: Point3(x: 0, y: 0, z: 0), density: 9500)],
                                      at: p, yaw: yaw, cc_material(friction: 0.42, restitution: 0.22, linear_damping: 0.3, angular_damping: 1.2, swept: true))
                coins.append(Coin(position: p, rotation: Rotation3(yaw: -yaw), body: body))
            }
            // A third in counted stacks by the changer, the rest flat across the top, as on a counting table.
            let stacks = max(1, Int((Double(coinsPerTable) / 15).rounded())), tall = 5
            var left = coinsPerTable
            for s in 0..<stacks where left >= tall {
                for n in 0..<tall { coin(end * (0.2 + Double(s) * 0.045), -0.2 + Double(s % 2) * 0.05, n) }
                left -= tall
            }
            var spots: [Vec2] = [], tries = 0
            while spots.count < left && tries < 4000 {
                tries += 1
                let x = -end * 0.05 + (random.next() - 0.5) * 1.15, z = (random.next() - 0.5) * 0.56
                if abs(x - end * 0.47) < 0.17 && abs(z - 0.12) < 0.14 { continue }
                if z < -0.1 && end * x > 0.14 && end * x < 0.2 + Double(stacks) * 0.045 + 0.05 { continue }
                if spots.contains(where: { hypot($0.x - x, $0.z - z) < 2 * Money.radius + 0.003 }) { continue }
                spots.append(Vec2(x, z))
            }
            for p in spots { coin(p.x, p.z, 0) }
            money[t.id] = first..<coins.count
        }
        func drum(_ kind: Kind, _ g: TempleCourt.Goods, _ radius: Double, _ height: Double, _ density: Double, _ friction: Double) {
            add(kind, g.id, owner: g.owner, at: Point3(g.at, y: height / 2), yaw: g.yaw, friction: friction,
                [.init(shape: .drum(radius: radius, height: height), at: Point3(x: 0, y: 0, z: 0), density: density)])
        }
        for s in court.stools { drum(.stool, s, Stool.radius, Stool.height, 300, 0.8) }
        for c in court.chairs { add(.chair, c.id, at: Point3(c.at, y: 0), yaw: c.yaw, Self.chair) }
        for g in court.cages { drum(.cage, g, Cage.radius, Cage.height, 85, 0.9) }
    }

    /// Top, legs, four aprons and three low stretchers.
    private static let table: [CourtWorld.Part] = {
        let l = TempleCourt.Table.length, d = TempleCourt.Table.depth, top = TempleCourt.Table.top, leg = TempleCourt.Table.leg
        let high = TempleCourt.Table.height - top, x = l / 2 - 0.1, z = d / 2 - 0.08, across = d - 0.16 - leg
        var parts: [CourtWorld.Part] = [.init(shape: .box(l, top, d), at: Point3(x: 0, y: high + top / 2, z: 0), density: 340)]
        for sx in [-x, x] { for sz in [-z, z] { parts.append(.init(shape: .box(leg, high, leg), at: Point3(x: sx, y: high / 2, z: sz), density: 920)) } }
        for sz in [-z, z] { parts.append(.init(shape: .box(l - 0.2 - leg, 0.1, 0.028), at: Point3(x: 0, y: high - 0.05, z: sz), density: 390)) }
        for sx in [-x, x] {
            parts.append(.init(shape: .box(0.028, 0.1, across), at: Point3(x: sx, y: high - 0.05, z: 0), density: 390))
            parts.append(.init(shape: .box(0.03, 0.05, across), at: Point3(x: sx, y: 0.2, z: 0), density: 950))
        }
        return parts + [.init(shape: .box(l - 0.2, 0.04, 0.03), at: Point3(x: 0, y: 0.2, z: 0), density: 950)]
    }()

    private static let chair: [CourtWorld.Part] = {
        let w = TempleCourt.Chair.width, d = TempleCourt.Chair.depth, seat = TempleCourt.Chair.seat, back = TempleCourt.Chair.back
        var parts: [CourtWorld.Part] = [
            .init(shape: .box(w, 0.04, d), at: Point3(x: 0, y: seat - 0.02, z: 0), density: 560),
            .init(shape: .box(w, back - seat, 0.04), at: Point3(x: 0, y: (seat + back) / 2, z: d / 2 - 0.02), density: 560),
        ]
        for sx in [-1.0, 1] { for sz in [-1.0, 1] {
            parts.append(.init(shape: .box(0.044, seat - 0.04, 0.044), at: Point3(x: sx * (w / 2 - 0.03), y: (seat - 0.04) / 2, z: sz * (d / 2 - 0.03)), density: 620))
        } }
        return parts
    }()

    // MARK: Turning over

    func piece(_ id: String) -> Piece { pieces[index[id]!] }
    /// Height of the centre of mass now.
    func balance(_ id: String) -> Double { world.centre(piece(id).body).y }

    /// Where the feet of the player are: coins on the ground wake and rattle under them.
    func setHero(_ p: Vec2) { feetAt = Point3(p, y: 0.16) }

    /// Frame of a piece on the ground as hands at `from` meet it: `across` is its own z axis, `away` the way it goes over.
    private func leverage(_ p: Piece, _ from: Vec2) -> (across: Vec2, side: Double, away: Vec2, grip: Double) {
        let axis = p.rotation.flatAcross, dx = p.position.x - from.x, dz = p.position.z - from.z
        let side = dx * axis.x + dz * axis.z < 0 ? -1.0 : 1
        return (axis, side, Vec2(axis.x * side, axis.z * side), clamp(dz * axis.x - dx * axis.z, -0.6, 0.6))
    }

    /// While he takes hold, the walkers have time to leave the path of the table and of what lies on it.
    func reserve(_ id: String, from: Vec2) {
        let p = piece(id)
        guard p.kind == .table else { return }
        let away = leverage(p, from).away, until = ticks + Int((2.4 / Self.step).rounded(.up))
        for d in [0.6, 1.35, 2.1, 2.8] {
            sweeps.append((TempleObstacle(at: Vec2(p.position.x + d * away.x, p.position.z + d * away.z), radius: 0.83), until))
        }
    }

    /// A number in 0..<1 from a name: each table is thrown a little differently, and always in the same way.
    private static func vary(_ id: String) -> Double {
        var h: UInt32 = 2166136261
        for c in id.utf16 { h = (h ^ UInt32(c)) &* 16777619 }
        return Double(h % 1000) / 1000
    }

    /// Hands lift the near edge and the piece goes over its far feet, away from `from`. A grip off the middle twists it.
    func flip(_ id: String, from: Vec2) {
        let p = piece(id), table = p.kind == .table, h = Self.vary(id)
        let (across, side, away, grip) = leverage(p, from)
        // Off the centre, part of the effort raises one end and twists it. Only the first speeds change.
        let oblique = ease((abs(grip) - 0.24) / 0.16)
        let omega = table ? 3.9 + 0.55 * h - (1.54 + 0.24 * h) * oblique : 3.6 + 1.6 * h
        let corner = table ? grip * omega * 0.31 : 0, pivot = table ? TempleCourt.Table.depth / 2 - 0.08 : TempleCourt.Chair.depth / 2 - 0.03
        let rise = omega * balance(id)
        world.push(p.body, Point3(x: away.x * rise, y: omega * pivot, z: away.z * rise),
                   spin: Point3(x: away.z * omega + corner * across.x, y: -grip * side * (table ? 1.6 : 2.2), z: -away.x * omega + corner * across.z))
        // The money is poured out ahead of the table, not buried under it.
        for box in pieces where box.owner == id && box.kind == .box {
            world.push(box.body, Point3(x: away.x * 1.5, y: 1.7, z: away.z * 1.5), spin: Point3(x: away.z * 4, y: 1.5 - 3 * h, z: -away.x * 4))
        }
        for (i, k) in (money[id] ?? 0..<0).enumerated() {
            let a = Self.vary("\(id)/\(i)/a"), u = Self.vary("\(id)/\(i)/u"), w = Self.vary("\(id)/\(i)/w") * 2 - 1
            let out = 2.7 + 1.25 * a, wide = 0.55 * w
            world.push(coins[k].body, Point3(x: away.x * out + away.z * wide, y: 0.95 + 0.85 * u, z: away.z * out - away.x * wide),
                       spin: Point3(x: 18 * (a - 0.5), y: 9 * w, z: 18 * (u - 0.5)))
        }
    }

    // MARK: Time

    func update(_ dt: Double) {
        remainder = min(remainder + dt, 0.1)
        while remainder >= Self.step {
            remainder -= Self.step
            world.moveFeet(feet, to: feetAt)
            world.step()
            read()
            listen()
            ticks += 1
            if let first = sweeps.first, first.until < ticks { sweeps.removeAll { $0.until < ticks } }
            settleCoins(drag: ticks % 6 == 0)
        }
    }

    private func read() {
        for i in pieces.indices {
            let s = world[pieces[i].body]
            (pieces[i].position, pieces[i].rotation, pieces[i].isAwake, pieces[i].velocity) = (s.position, s.rotation, s.awake, s.velocity)
        }
        for i in coins.indices {
            let s = world[coins[i].body]
            (coins[i].position, coins[i].rotation, coins[i].isAwake, coins[i].speed) = (s.position, s.rotation, s.awake, s.velocity.length)
        }
    }

    /// A sharp loss of speed is something landing.
    private func listen() {
        for i in pieces.indices {
            let p = pieces[i], speed = p.isAwake ? p.velocity.length : 0
            // A box on rough paving loses its bounce quickly, instead of skating into the next aisle.
            if p.isAwake && p.kind == .box && p.position.y < 0.15 { world.damp(p.body, 9, 4) }
            if p.isAwake && p.speed - speed > 0.9 && p.kind != .box {
                thuds.append(Thud(at: Vec2(p.position.x, p.position.z), strength: min(1, (p.speed - speed) / 3.5), kind: p.kind))
            }
            pieces[i].speed = speed
        }
    }

    /// A coin rolling slowly on its rim would roll for minutes, which a solver allows and paving does not.
    private func settleCoins(drag: Bool) {
        for i in coins.indices where coins[i].isAwake {
            let c = coins[i], q = c.rotation, up = min(1, abs(1 - 2 * (q.x * q.x + q.z * q.z)))
            var p = c.position
            // A heavy rim can squeeze it through the floor: give it back its height and nothing else.
            if p.y < 0.0005 {
                p.y = Money.half * up + Money.radius * (1 - up * up).squareRoot()
                world.place(c.body, p, q)
                let s = world[c.body]
                if s.velocity.y < 0 { world.push(c.body, Point3(x: s.velocity.x, y: 0, z: s.velocity.z), spin: s.spin) }
                coins[i].position = p
            }
            guard drag else { continue }
            let slow = c.speed * c.speed < 0.16
            // Dry friction stops the rocking of nearly flat piles.
            world.damp(c.body, slow ? 2.4 : p.y < 0.025 ? 1.7 : 0.3, p.y < 0.009 && c.speed * c.speed < 0.001 ? 2 / Self.step : slow ? 6 : 1.2)
            if !slow || up > 0.75 || p.y > Money.radius + 0.004 { continue }
            // On its rim and nearly still: it falls flat where it is.
            let flat = Rotation3(yaw: atan2(2 * (q.w * q.y + q.x * q.z), 1 - 2 * (q.y * q.y + q.z * q.z)))
            p.y = Money.half + 0.0005
            world.place(c.body, p, flat)
            world.push(c.body, Point3(x: 0, y: 0, z: 0), spin: Point3(x: 0, y: 0, z: 0))
            (coins[i].position, coins[i].rotation, coins[i].speed) = (p, flat, 0)
        }
    }

    // MARK: Answers

    /// Degrees between its own up and the sky: 0 standing, 90 on a side, 180 with the legs in the air.
    func tilt(_ id: String) -> Double {
        let q = piece(id).rotation
        return acos(clamp(1 - 2 * (q.x * q.x + q.z * q.z), -1, 1)) * 180 / .pi
    }

    /// Where the furniture is now. The crowd also keeps away from where a table is about to fall.
    func obstacles(crowd: Bool = false) -> [TempleObstacle] {
        var out: [TempleObstacle] = []
        for p in pieces where p.kind != .box {
            let at = Vec2(p.position.x, p.position.z), q = p.rotation
            guard p.kind == .table else {
                out.append(TempleObstacle(at: at, radius: p.kind == .cage ? Cage.radius + 0.04 : p.kind == .stool ? Stool.radius + 0.03 : 0.3))
                continue
            }
            // The long axis on the ground.
            let ax = 1 - 2 * (q.y * q.y + q.z * q.z), az = 2 * (q.x * q.z - q.w * q.y), long = hypot(ax, az)
            if long < 0.3 { out.append(TempleObstacle(at: at, radius: 0.45)); continue }
            // The origin is between the feet: the footprint of a fallen table is around half its height.
            let high = TempleCourt.Table.height, x = at.x + high * (q.x * q.y - q.w * q.z), z = at.z + high * (q.z * q.y + q.w * q.x)
            let up = min(1, abs(1 - 2 * (q.x * q.x + q.z * q.z)))
            let width = TempleCourt.Table.depth / 2 * up + high / 2 * (1 - up * up).squareRoot()
            let radius = max(0.4, width) + (crowd && up < 0.2 ? 0.08 : 0)
            for k in [-0.53, 0, 0.53] { out.append(TempleObstacle(at: Vec2(x + ax / long * k, z + az / long * k), radius: radius)) }
        }
        return crowd ? out + sweeps.map(\.circle) : out
    }

    /// How much money is moving, 0...1.
    var coinNoise: Double { min(1, coins.reduce(0) { $0 + ($1.isAwake ? min(1.5, $1.speed) : 0) } / 30) }
    var awake: Int { pieces.filter(\.isAwake).count + coins.filter(\.isAwake).count }
}

private extension Point3 {
    var length: Double { (x * x + y * y + z * z).squareRoot() }
}

extension Rotation3 {
    /// The z axis of a body on the ground, with length 1.
    var flatAcross: Vec2 {
        let x = 2 * (self.x * z + w * y), z = 1 - 2 * (self.x * self.x + y * y), l = hypot(x, z)
        return l > 0 ? Vec2(x / l, z / l) : Vec2(0, 1)
    }
}
