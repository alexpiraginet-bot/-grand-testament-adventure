// Every boat of the lake in one moment, with what moves around it, and the baked shapes that draw it: port of `fleet`
// and `waterlines` in src/harbor-fleet.ts, of `linesToDock` in src/harbor-pier.ts and of `gangway` in src/harbor-ride-rig.ts.
import Foundation

public struct BoatPicture {
    public var poses: [BoatPose]
    public var oars: [Oars.Oar] = []
    /// 1 when the boarding plank stands up.
    public var plank = 0.0
    /// Ropes from the cleats to the posts.
    public var ropes: [CordSegment] = []
    /// Triangles on the water: the foam of the bow, then the broken water of the blades.
    public var wake: [BoatWake.Vertex] = [], swirls: [BoatWake.Vertex] = []
    public var creel: CreelPicture?
    /// What he has in his hands at the helm of another boat, and the boards that lead to it from the first pier.
    public var gear: [HelmRig.Piece] = [], boards: [(at: Point3, turn: Rotation3, length: Double)] = []
    /// Strength of the sky, which lights the foam.
    public var light = 0.74

    public init(poses: [BoatPose]) { self.poses = poses }

    init(_ poses: [BoatPose], _ ride: BoatRide?, _ rig: HelmRig?, _ moorings: [Mooring], _ gates: [RopeGate], hero: Vec2, light: Double, wave: BoatPose.Wave) {
        self.poses = poses
        self.light = light
        if distance(hero, Vec2(7, 354)) < 78 {
            for m in moorings where poses.indices.contains(m.boat) && (m.boat != Fleet.skiff || ride?.isAway != true) {
                let hold = ride?.others.fastness(m.boat, m.section) ?? 1
                if hold >= 0.01 { ropes += m.segments(poses[m.boat], hold: hold) }
            }
        }
        let bridge = ride?.bridge
        if gates.contains(where: { hypot($0.a.x - hero.x, $0.a.z - hero.z) < 140 }) { ropes += gates.flatMap { $0.segments(open: bridge?.id == $0.boat ? bridge!.open : 0) } }
        if let bridge { boards = bridge.boards }
        guard let ride else { return }
        plank = ride.pilot.rampFold
        oars = ride.oars.pair.filter(\.isShown)
        wake = ride.wake.triangles(wave)
        swirls = ride.oars.swirls(wave).flatMap(\.triangles)
        guard let rig, rig.isShown else { return }
        gear = rig.pieces
        ropes += rig.sheet
        wake += rig.wake.triangles(wave)
        swirls += rig.eddies.compactMap { $0.patch(rig.time, wave) }.flatMap(\.triangles)
    }
}

extension WaterPatch {
    var triangles: [BoatWake.Vertex] {
        let c = cos(heading), s = sin(heading)
        return [(-1.0, -1.0), (-1, 1), (1, -1), (1, -1), (-1, 1), (1, 1)].map { u, v in
            let x = u * half.x, z = v * half.z
            return BoatWake.Vertex(place: Float4(Float(at.x + x * c + z * s), Float(at.y), Float(at.z - x * s + z * c), Float(strength)),
                                   uv: Float4(Float(u + 1) / 2, Float(1 - v) / 2, 0, 0))
        }
    }
}

/// A spring line between a post of the pier and a cleat of the boat.
struct Mooring: Sendable {
    let boat: Int
    /// Where along the hull it is tied, from -1 at the stern.
    let section: Double
    let post, cleat: Point3
    private static let parts = 9
    static let color = colorBytes(0xb89059)

    /// Two for each boat that lies at a pier.
    static func lines(_ piers: [SceneryFile.Quay.Pier]) -> [Mooring] {
        zip(piers, [[0, 1, 2], [Fleet.skiff]]).flatMap { pier, boats in
            zip([-1.0, 1.0], pier.knots).flatMap { side, posts in
                boats.filter { (Fleet.plans[$0].x > pier.x ? 1 : -1) == side }.flatMap { boat in
                    [-0.366, 0.366].compactMap { section -> Mooring? in
                        let plan = Fleet.plans[boat]
                        var cleat = Fleet.hull(section, 1, -side * (sin(plan.rot) < 0 ? -1 : 1))
                        cleat.y += 0.089
                        let z = plan.z + plan.scale * (cleat.z * cos(plan.rot) - cleat.x * sin(plan.rot))
                        return posts.min { abs($0[2] - z) < abs($1[2] - z) }.map { Mooring(boat: boat, section: section, post: Point3(x: $0[0], y: $0[1], z: $0[2]), cleat: cleat) }
                    }
                }
            }
        }
    }

    /// `hold` goes to 0 while the rope is taken in.
    func segments(_ pose: BoatPose, hold: Double = 1) -> [CordSegment] {
        let s = Fleet.plans[boat].scale, p = pose.rotation.turning(Point3(x: cleat.x * s, y: cleat.y * s, z: cleat.z * s))
        let end = Point3(x: pose.x + p.x, y: pose.y + p.y, z: pose.z + p.z)
        var last = post
        return (1...Self.parts).map { i in
            let k = Double(i) / Double(Self.parts), way = k * hold, sag = 4 * (0.105 + 0.33 * (1 - hold)) * hold
            let next = Point3(x: mix(post.x, end.x, way), y: mix(post.y, end.y, way) - sag * k * (1 - k), z: mix(post.z, end.z, way))
            defer { last = next }
            return CordSegment(last, next, 0.019, color: Self.color)
        }
    }
}

/// The rope between two posts of the first pier, which comes down where a boat is boarded: `cords` in src/first-pier-bridges.ts.
struct RopeGate: Sendable {
    let boat: Int, a, b: Point3
    private static let links = 16, floor = 0.665

    static func all(_ pier: SceneryFile.Quay.Pier) -> [RopeGate] {
        zip([-1.0, 1.0], pier.knots).flatMap { side, posts in
            posts.indices.dropFirst().compactMap { i -> RopeGate? in
                guard let boat = FirstPier.opening(side: side, post: i) else { return nil }
                let p = posts[i - 1], q = posts[i]
                return RopeGate(boat: boat, a: Point3(x: p[0], y: p[1], z: p[2]), b: Point3(x: q[0], y: q[1], z: q[2]))
            }
        }
    }
    func segments(open: Double) -> [CordSegment] {
        let points = (0...Self.links).map { i -> Point3 in
            let k = Double(i) / Double(Self.links)
            var p = a.toward(b, k)
            p.y -= 4 * k * (1 - k) * 0.135
            p.y += (Self.floor - p.y) * open * min(1, 12 * k, 12 * (1 - k))
            return p
        }
        return zip(points, points.dropFirst()).map { CordSegment($0, $1, 0.023, color: Mooring.color) }
    }
}

extension PierGangway.Bridge {
    /// One hinged board between two steps, the last one still on its way out.
    var boards: [(at: Point3, turn: Rotation3, length: Double)] {
        let spans = steps.count - 1
        return (0..<max(0, spans)).compactMap { i in
            let amount = min(1, extended * Double(spans) - Double(i))
            if amount <= 0.005 { return nil }
            let a = steps[i], d = steps[i + 1] - a
            return (a.toward(steps[i + 1], 0.5 * amount), Rotation3(yaw: atan2(d.x, d.z)) * .aroundX(-atan2(d.y, hypot(d.x, d.z))), (d.size + 0.035) * amount)
        }
    }
}

extension FreeBoats {
    /// How firmly the rope that is tied at `section` still holds a boat of the first pier.
    func fastness(_ id: Int, _ section: Double) -> Double {
        guard Fleet.tied.contains(id) else { return 1 }
        let state = state(id)
        if state == .tied || state == .landing { return 1 }
        guard let way = channel, way.id == id else { return 0 }
        return way.tackle.isAttached ? 1 : way.tackle.spring == section ? way.tackle.hold : 0
    }
}

/// The baked shapes of the boats, and the lists of the renderer in every frame.
public final class BoatShapes {
    private let near, far: [[Int]]
    private let plank, water, creel, plainCreel, straps, board: Int
    private let gear: [HelmRig.Shape: Int]

    public init(_ s: SceneryFile) throws {
        var named: [String: Int] = [:]
        for (i, c) in s.chunks.enumerated() where c.isPlaced { named[c.name] = i }
        func find(_ name: String) throws -> Int {
            guard let i = named["Barco / " + name] else { throw SceneryError.damaged("Barco / " + name) }
            return i
        }
        // The hulls themselves are in Shipwright.swift.
        func parts(_ name: String, _ plan: BoatPlan) throws -> [Int] { plan.sail == .bare ? [] : [try find(name + " mastro"), try find(name + " vela")] }
        guard s.quay.far.count == Fleet.plans.count else { throw SceneryError.damaged("frota") }
        near = try Fleet.plans.enumerated().map { try parts("\($0)", $1) }
        far = try zip(Fleet.plans, s.quay.far).map { try parts("longe \($1)", $0) }
        (plank, water, board) = (try find("prancha"), try find("água"), try find("tábua"))
        gear = Dictionary(uniqueKeysWithValues: try HelmRig.Shape.allCases.map { ($0, try find($0.rawValue)) })
        (creel, plainCreel, straps) = (try find("cesto"), try find("cesto ao longe"), try find("alças"))
    }

    /// `landed` are the boats of the four, which are not of the fleet.
    public func drawn(_ b: BoatPicture, landed: [BoatPose] = [], hero: Vec2, detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Int: [SceneryInstance]] = [:]
        let bright = UInt32((min(1, 0.018 + 1.23 * pow(b.light, 1.49)).squareRoot() * 255).rounded()), foam = bright | bright << 8 | bright << 16
        for (i, p) in b.poses.enumerated() {
            let away = hypot(p.x - hero.x, p.z - hero.z), s = Float(Fleet.plans[i].scale), turn = p.rotation, size = Float3(s, s, s)
            if away > 286 * max(1, detail) { continue }
            for shape in away < 34 * detail ? near[i] : far[i] { lists[shape, default: []].append(SceneryInstance(at: p.at, turn, scale: size)) }
            if away < 152 * detail {
                var wash = SceneryInstance(at: Point3(x: p.x, y: p.y + 0.029, z: p.z), turn, scale: size)
                wash.color = foam
                lists[water, default: []].append(wash)
            }
        }
        for p in landed {
            let s = Float(ZebedeeBoat.scale), near = hypot(p.x - hero.x, p.z - hero.z) < 34 * detail
            for shape in near ? self.near[ZebedeeBoat.plan] : far[ZebedeeBoat.plan] { lists[shape, default: []].append(SceneryInstance(at: p.at, p.rotation, scale: Float3(s, s, s))) }
        }
        for o in b.oars { lists[gear[.oar]!, default: []].append(SceneryInstance(at: o.palm, o.turn)) }
        for p in b.gear { lists[gear[p.shape]!, default: []].append(SceneryInstance(at: p.at, p.turn, scale: p.scale)) }
        for p in b.boards { lists[board, default: []].append(SceneryInstance(at: p.at, p.turn, scale: Float3(1, 1, Float(p.length)))) }
        if let c = b.creel {
            let away = hypot(c.at.x - hero.x, c.at.z - hero.z)
            if away < 115 * max(1, detail) { lists[away < (c.isHome ? 15 : 11) * detail ? creel : plainCreel] = [SceneryInstance(at: c.at, c.turn)] }
            if c.hasStraps { lists[straps] = [SceneryInstance(at: c.at, c.turn)] }
        }
        let berth = SkiffPilot.berth
        if distance(hero, berth.pos) < 62 {
            let turn = Rotation3.aroundZ(-0.118 - 1.425 * b.plank), out = turn.turning(Point3(x: -0.61, y: 0, z: 0))
            lists[plank] = [SceneryInstance(at: Point3(x: 23.51 + out.x, y: 0.56 + out.y, z: berth.z + 0.44 + out.z), turn)]
        }
        return LoosePieces.runs(lists, limit: limit)
    }
}
