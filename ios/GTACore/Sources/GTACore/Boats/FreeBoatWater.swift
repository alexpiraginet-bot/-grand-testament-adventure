// Where a boat steered by hand can go among moving hulls, piers, stones and shallows: port of src/free-boat-water.ts for
// the lake in front of the village. The cargo boats of the other ports are not here.
import Foundation

extension Fleet {
    /// They have no crew and no ropes: a swimmer can take them.
    static let loose = [3, 6, 10, 12, 13, 16, 17, 18]
    /// Tied to the first pier, boarded from it.
    static let tied = [0, 1, 2]
    /// Fishermen work on them and lend the helm to who asks.
    static let fishers = [5, 7, 8, 9, 11, 14, 15]
    static func isSteered(_ id: Int) -> Bool { plans.indices.contains(id) && id != skiff }
}

/// Water or ground beside the boat where he can fall.
struct SideLanding: Equatable {
    enum Mode { case swim, wade, ground }
    let at: Vec2
    let heading, side, depth: Double
    let mode: Mode
}

final class FreeBoatWater {
    static let pad = 0.077
    private static let half = Fleet.length / 2
    /// Places of the planks under the water, with how deep they go.
    private static let keel: [(x: Double, z: Double, need: Double)] = (0..<13).flatMap { i -> [(x: Double, z: Double, need: Double)] in
        let t = Double(i) / 6 - 1
        return [(0.0, 0.0), (0.16, -1), (0.16, 1), (0.4, -1), (0.4, 1)].map { u, side in
            let p = Fleet.hull(t, u, side)
            return (p.x, p.z, max(0, -p.y))
        }
    }

    let terrain: Terrain
    let boats: BoatPool
    let contacts: BoatContacts
    /// The whole lake once the region is there.
    private var limit: Double { terrain.extent * 0.5 - 60 }
    private var fixed: [HullShape] = [], slips: [HullShape] = []
    let ships: [HullShape]
    private let body = HullShape(HullShape.rim, .fleet)
    let person = HullShape(HullShape.box(0.31, 0.31), .fleet)

    /// `solids` are rails, stones and gear of the shore; `story` is the boat of the last mission.
    init(_ terrain: Terrain, _ boats: BoatPool, piers: [BoatRide.Site], solids: [Obstacle], story: BoatPose?) {
        self.terrain = terrain
        self.boats = boats
        contacts = BoatContacts(boats)
        // The whole lake is open to a lent boat as soon as the region is there.
        limit = terrain.wider != nil ? .infinity : terrain.extent * 0.5 - 60
        ships = Fleet.plans.indices.map { HullShape(HullShape.rim, .fleet, boat: $0) }
        // A lent boat never stops in the place of a tied one, even while that one is away.
        slips = ([Fleet.skiff] + Fleet.tied).map { let b = Fleet.plans[$0]; return HullShape(HullShape.rim, .pier).set(b.x, b.z, cos(b.rot), sin(b.rot), scale: b.scale) }
        fixed = piers.map { HullShape(HullShape.box($0.length / 2, $0.half + 0.06), .pier).set($0.x, $0.z + $0.length / 2, cos(-.pi / 2), sin(-.pi / 2)) }
        for b in solids where b.bottom < 1.03 && b.top > -0.44 {
            let onPier = piers.contains { abs(b.x - $0.x) <= $0.half + 0.12 && b.z >= $0.z && b.z <= $0.z + $0.length }
            fixed.append(HullShape(HullShape.box(b.hx, b.hz), onPier ? .pier : .rock).set(b.x, b.z, cos(b.rot), sin(b.rot)))
        }
        if let s = story { fixed.append(HullShape(HullShape.rim, .fleet, boat: -1).set(s.x, s.z, cos(s.yaw), sin(s.yaw))) }
        begin(0) { _ in nil }
    }

    /// All hulls where they are now. `moved` knows the boats that left their place.
    func begin(_ t: Double, _ moved: (Int) -> (at: Vec2, yaw: Double)?) {
        guard t.isFinite else { return }
        contacts.time = t
        for (id, plan) in Fleet.plans.enumerated() {
            let p = moved(id) ?? { let q = BoatPose.moored(plan, id, time: t) { _, _ in 0 }; return (Vec2(q.x, q.z), q.yaw) }()
            ships[id].set(p.at.x, p.at.z, cos(p.yaw), sin(p.yaw), scale: plan.scale)
        }
    }
    func track(_ id: Int, _ p: HullPlace) { ships[id].set(p, scale: Fleet.plans[id].scale) }

    private func obstacle(_ id: Int, _ shape: HullShape, _ pad: Double) -> HullContact? {
        var hit: HullContact?
        for s in ships where s.boat != id { if let h = shape.touch(s, pad), h.depth > hit?.depth ?? -1 { hit = h } }
        for s in fixed { if let h = shape.touch(s, pad), h.depth > hit?.depth ?? -1 { hit = h } }
        return hit
    }
    private func ground(_ x: Double, _ z: Double) -> Double { renderedGroundHeight(terrain, x, z) }

    /// The deepest thing that this boat touches at a place.
    func inspect(_ id: Int, _ p: HullPlace) -> HullContact? {
        let scale = Fleet.plans[id].scale, c = sin(p.heading), s = cos(p.heading)
        body.set(p, scale: scale)
        let dx = abs(p.x) + body.radius - limit, dz = abs(p.z) + body.radius - limit
        if max(dx, dz) > 0 {
            return dx > dz ? HullContact(kind: .edge, nx: p.x > 0 ? -1 : 1, nz: 0, depth: dx) : HullContact(kind: .edge, nx: 0, nz: p.z > 0 ? -1 : 1, depth: dz)
        }
        var hit = obstacle(id, body, Self.pad)
        if Fleet.fishers.contains(id) {
            // A tied hull swings up to 7 cm at its ends.
            for berth in slips { if let h = body.touch(berth, Self.pad + 0.07), h.depth > hit?.depth ?? -1 { hit = h } }
        }
        // The bed matters only under the planks that are in the water, with 10 cm for the waves.
        var depth = 0.0, ax = 0.0, az = 0.0
        for k in Self.keel {
            let x = p.x + (c * k.x + s * k.z) * scale, z = p.z + (c * k.z - s * k.x) * scale, d = ground(x, z) + k.need * scale + 0.10
            if d > depth { (depth, ax, az) = (d, x, z) }
        }
        if depth > 0 {
            let nx = ground(ax - 0.15, az) - ground(ax + 0.15, az), nz = ground(ax, az - 0.15) - ground(ax, az + 0.15), slope = hypot(nx, nz)
            let d = depth / max(0.04, slope / 0.3), l = slope == 0 ? 1 : slope
            if d > hit?.depth ?? -1 { hit = HullContact(kind: .bed, nx: nx / l, nz: nz / l, depth: d) }
        }
        return hit
    }

    /// Moves and turns at the same time, and stops at the first touch. Leaving what it already touches is always allowed.
    func sweep(_ id: Int, _ from: HullPlace, _ to: HullPlace) -> (place: HullPlace, hit: HullContact?) {
        func norm(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        let dx = to.x - from.x, dz = to.z - from.z, a = norm(to.heading - from.heading)
        let count = max(1, Int(ceil((hypot(dx, dz) + abs(a) * Self.half * Fleet.plans[id].scale) / 0.09)))
        func place(_ u: Double) -> HullPlace { HullPlace(x: from.x + u * dx, z: from.z + u * dz, heading: norm(from.heading + u * a)) }
        for i in 1...count {
            guard let hit = inspect(id, place(Double(i) / Double(count))) else { continue }
            var lo = Double(i - 1) / Double(count), hi = Double(i) / Double(count)
            if let old = inspect(id, place(lo)), hit.kind == old.kind, hit.boat == old.boat, hit.depth < old.depth - 1e-8 { continue }
            for _ in 0..<5 {
                let mid = (lo + hi) * 0.5
                if inspect(id, place(mid)) != nil { hi = mid } else { lo = mid }
            }
            return (place(lo), hit)
        }
        return (place(1), nil)
    }

    /// Follows the fall of a jump over each side. `chosen` asks for one of them.
    func release(_ id: Int, _ p: HullPlace, seat: Point3, side chosen: Double = 0, way v: Vec2) -> SideLanding? {
        var best: SideLanding?, cost = Double.infinity
        for side in [1.0, -1] where chosen == 0 || chosen == side {
            let heading = p.heading + side * .pi / 2, u = sin(heading), w = -cos(heading)
            let vx = u * Motion.overboardSpeed + v.x, vz = w * Motion.overboardSpeed + v.z
            // A boat that slides to that side would catch him again.
            if (vx * u + vz * w) * 0.47 < Fleet.beam * 0.5 * Fleet.plans[id].scale + 0.36 { continue }
            for i in 1...43 {
                let t = Double(i) * 0.025, x = seat.x + vx * t, z = seat.z + vz * t, ground = ground(x, z), height = seat.y + 3.96 * t - 6.45 * t * t
                if max(abs(x), abs(z)) >= limit - 0.4 || ground > 0.25 || obstacle(id, person.set(x, z, 1, 0), 0.065) != nil { break }
                if height > max(ground, -1.24) { continue }
                if t > 0.49 {
                    let depth = max(0, -ground), score = min(1, depth)
                    if score < cost {
                        cost = score
                        best = SideLanding(at: Vec2(x, z), heading: heading, side: side, depth: depth, mode: depth >= 0.96 ? .swim : depth > 0 ? .wade : .ground)
                    }
                }
                break
            }
        }
        return best
    }
}
