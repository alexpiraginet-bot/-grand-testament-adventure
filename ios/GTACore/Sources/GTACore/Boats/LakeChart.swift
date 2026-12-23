// Where a hull can go: port of src/lake-voyage-water.ts. Without ports it holds the lake in front of the village; with them,
// the passages to the piers around the whole lake.
import Foundation

public struct Leg: Equatable, Sendable {
    struct Arc: Equatable, Sendable { let start, end, length: Double }
    public var at: Vec2
    /// A point of a curve: it is passed without stopping.
    var through = false
    var arc: Arc?
    init(_ at: Vec2, through: Bool = false, arc: Arc? = nil) { self.at = at; self.through = through; self.arc = arc }
}

final class LakeChart {
    struct Contact { var margin, nx, nz: Double; var traffic: Bool }
    private struct Lane { let a, b: Vec2; let radius: Double; var boat: Int? }

    /// Half of the skiff and some water.
    private static let radius = Fleet.length * 0.5 * Fleet.plans[Fleet.skiff].scale + 0.27
    /// Two marks in deep water: south of the fleet, and off the headland before Genesaré.
    private static let depth = 0.74, exit = Vec2(21.4, 775), headland = Vec2(-2300, 4420)

    let terrain: Terrain
    let gate: Vec2
    private let limit: Double
    private var lanes: [Lane]
    /// The piers with a proven passage from the gate; none when only the village is open.
    private(set) var ports: [RegionalPort] = []
    /// The ones that the first mark sees, and what is known of the others from the second.
    private var direct: Set<String> = [], around: [String: Bool] = [:]
    private var hasSpine = false
    private var tile = (Int.max, Int.max), shoals: [Vec2] = [], local: [Lane] = []
    /// Boats that left their place leave their lane free.
    var fleet: SkiffGuard?
    private func isFree(_ l: Lane) -> Bool { l.boat.map { fleet?.isVacated($0) == true } ?? false }

    /// `story` is the boat of the last mission, `ports` the piers that stand on this ground.
    init(_ terrain: Terrain, gate: Vec2, piers: [(x: Double, z: Double, length: Double, half: Double)], story: Vec2?, ports plans: [RegionalPort] = []) {
        self.terrain = terrain
        self.gate = gate
        // Where the land goes on, only the shore ends the water.
        limit = terrain.wider != nil ? .infinity : terrain.extent * 0.5 - 65
        // The whole drift of a boat at work is kept free, with its length and its beam.
        var lanes = Fleet.plans.enumerated().filter { $0.offset != Fleet.skiff }.map { id, plan in
            let along = plan.drift + 3.08 * plan.scale
            func tip(_ d: Double) -> Vec2 { Vec2(plan.x + cos(plan.rot) * d, plan.z - sin(plan.rot) * d) }
            return Lane(a: tip(-along), b: tip(along), radius: Self.radius + 1.58 * plan.scale, boat: id)
        }
        lanes += piers.map { Lane(a: Vec2($0.x, $0.z), b: Vec2($0.x, $0.z + $0.length), radius: Self.radius + $0.half + 0.15) }
        if let story { lanes.append(Lane(a: story, b: story, radius: 9.5)) }
        for p in plans {
            lanes.append(Lane(a: p.site.at, b: p.point(p.length + RegionalPort.end), radius: Self.radius + 1))
            let m = p.mooring, half = 3.08 * m.scale
            lanes.append(Lane(a: p.point(m.u - half, m.v), b: p.point(m.u + half, m.v), radius: Self.radius + 1.58 * m.scale, boat: CargoBoat.ids[p.site.id]))
        }
        self.lanes = lanes
        let leaves = !plans.isEmpty && clear(gate, Self.exit)
        hasSpine = leaves && clear(Self.exit, Self.headland)
        ports = plans.filter { p in
            if leaves && clear(Self.exit, p.approach) { direct.insert(p.site.id); return true }
            return passesHeadland(p)
        }
    }

    private func passesHeadland(_ p: RegionalPort) -> Bool {
        guard hasSpine else { return false }
        if let known = around[p.site.id] { return known }
        let open = clear(Self.headland, p.approach)
        around[p.site.id] = open
        return open
    }

    func atLimit(_ x: Double, _ z: Double) -> Bool { max(abs(x), abs(z)) > limit - 4 }

    private static func along(_ x: Double, _ z: Double, _ a: Vec2, _ b: Vec2) -> Double {
        let dx = b.x - a.x, dz = b.z - a.z, d = dx * dx + dz * dz
        return clamp(((x - a.x) * dx + (z - a.z) * dz) / (d == 0 ? 1 : d))
    }
    private static func dist2(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
        let t = along(p.x, p.z, a, b), x = p.x - a.x - (b.x - a.x) * t, z = p.z - a.z - (b.z - a.z) * t
        return x * x + z * z
    }
    private static func turn(_ a: Vec2, _ b: Vec2, _ c: Vec2) -> Double { (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x) }

    private func refresh(_ i: Int, _ j: Int) {
        tile = (i, j)
        let x0 = Double(i) * 8 - 10, x1 = Double(i) * 8 + 18, z0 = Double(j) * 8 - 10, z1 = Double(j) * 8 + 18
        local = lanes.filter { l in
            max(l.a.x, l.b.x) + l.radius >= x0 && min(l.a.x, l.b.x) - l.radius <= x1 && max(l.a.z, l.b.z) + l.radius >= z0 && min(l.a.z, l.b.z) - l.radius <= z1
        }
        shoals.removeAll(keepingCapacity: true)
        for u in stride(from: x0, through: x1, by: 2) {
            for v in stride(from: z0, through: z1, by: 2) where !(terrain.heightAt(u, v) < -Self.depth) { shoals.append(Vec2(u, v)) }
        }
    }

    /// Free water around a place and the way out of the nearest obstacle. `contacts` receives all that is within 3.8 m.
    func margin(_ x: Double, _ z: Double, _ contacts: inout [Contact]) -> Contact {
        let i = Int(floor(x / 8)), j = Int(floor(z / 8))
        if tile != (i, j) { refresh(i, j) }
        var best = Contact(margin: .infinity, nx: 0, nz: 0, traffic: false)
        func inspect(_ room: Double, _ u: Double, _ v: Double, _ lane: Bool) {
            let c = Contact(margin: room, nx: u, nz: v, traffic: lane)
            if room < 3.8 { contacts.append(c) }
            if room < best.margin { best = c }
        }
        inspect(x + limit, 1, 0, false)
        inspect(limit - x, -1, 0, false)
        inspect(z + limit, 0, 1, false)
        inspect(limit - z, 0, -1, false)
        for l in local where !isFree(l) {
            let t = Self.along(x, z, l.a, l.b), dx = x - l.a.x - (l.b.x - l.a.x) * t, dz = z - l.a.z - (l.b.z - l.a.z) * t, d = hypot(dx, dz)
            inspect(d - l.radius, dx / (d == 0 ? 1 : d), dz / (d == 0 ? 1 : d), true)
        }
        // Points every 2 m hold every corner of the ground; half of their diagonal is added.
        for p in shoals {
            let dx = x - p.x, dz = z - p.z
            if dx * dx + dz * dz > 100 { continue }
            let d = hypot(dx, dz)
            inspect(d - Self.radius - 2.0.squareRoot(), dx / (d == 0 ? 1 : d), dz / (d == 0 ? 1 : d), false)
        }
        return best
    }
    func margin(_ x: Double, _ z: Double) -> Double {
        var none: [Contact] = []
        return margin(x, z, &none).margin
    }

    /// A straight way with room for the hull all along.
    func clear(_ a: Vec2, _ b: Vec2) -> Bool {
        guard max(abs(a.x), abs(a.z), abs(b.x), abs(b.z)) <= limit else { return false }
        for l in lanes where !isFree(l) {
            let r = l.radius * l.radius
            if Self.dist2(a, l.a, l.b) < r || Self.dist2(b, l.a, l.b) < r || Self.dist2(l.a, a, b) < r || Self.dist2(l.b, a, b) < r { return false }
            if Self.turn(a, b, l.a) * Self.turn(a, b, l.b) < 0 && Self.turn(l.a, l.b, a) * Self.turn(l.a, l.b, b) < 0 { return false }
        }
        let dx = b.x - a.x, dz = b.z - a.z, d = hypot(dx, dz), n = max(1, Int(ceil(d / 3)))
        let px = -dz / (d == 0 ? 1 : d) * 5.5, pz = dx / (d == 0 ? 1 : d) * 5.5
        return (0...n).allSatisfy { i in
            let k = Double(i), x = a.x + dx * k / Double(n), z = a.z + dz * k / Double(n)
            return [(x, z), (x + px, z + pz), (x - px, z - pz)].allSatisfy { terrain.heightAt($0.0, $0.1) < -Self.depth }
        }
    }

    /// The way to a port, or back to the gate, in sailing order. The marks in deep water are rounded with a curve where there
    /// is room.
    func course(from pos: Vec2, to port: RegionalPort? = nil, trail: [Vec2]) -> [Leg] {
        let raw = plan(pos, port, trail)
        var legs: [Leg] = []
        for (i, b) in raw.enumerated() {
            let a = i > 0 ? raw[i - 1] : pos
            guard i + 1 < raw.count, b == Self.exit || b == Self.headland else { legs.append(Leg(b)); continue }
            let c = raw[i + 1], incoming = distance(a, b), outgoing = distance(b, c), reach = min(122, incoming * 0.29, outgoing * 0.29)
            let u = (a.x - b.x) / incoming, v = (a.z - b.z) / incoming, r = (c.x - b.x) / outgoing, s = (c.z - b.z) / outgoing
            if reach < 48 || u * r + v * s > 0.73 { legs.append(Leg(b)); continue }
            var curve: [Leg] = [], open = true, tangent = 0.0
            for j in 0...18 {
                let t = Double(j) / 18, left = (1 - t) * (1 - t) * reach, right = t * t * reach
                let q = Vec2(b.x + u * left + r * right, b.z + v * left + s * right)
                if let last = curve.last, !clear(last.at, q) { open = false; break }
                let end = atan2(r * t - u * (1 - t), v * (1 - t) - s * t)
                curve.append(Leg(q, through: true, arc: curve.last.map { Leg.Arc(start: tangent, end: end, length: distance($0.at, q)) }))
                tangent = end
            }
            if open { legs += curve } else { legs.append(Leg(b)) }
        }
        return legs
    }

    /// In coves that no mark sees the way he came is the way out. The channel of the pier at home is never cut short.
    private func plan(_ pos: Vec2, _ port: RegionalPort?, _ trail: [Vec2]) -> [Vec2] {
        let goal = port?.approach ?? gate
        let suffix = port.map { direct.contains($0.site.id) } ?? true ? [goal] : [Self.headland, goal]
        if port != nil && distance(pos, gate) < 1e-6 { return [Self.exit] + suffix }
        if port == nil, let from = ports.first(where: { distance(pos, $0.approach) < 1e-6 }) {
            return direct.contains(from.site.id) ? [Self.exit, goal] : [Self.headland, Self.exit, goal]
        }
        let straight = clear(pos, goal)
        if straight && (port == nil || distance(pos, goal) > 240 || fleet?.isOccupied(pos, goal) != true) { return [goal] }
        if let near = nearDock(pos, port, trail) { return near }
        if straight { return [goal] }
        let via = port.map(passesHeadland) ?? false
        if via && distance(pos, Self.headland) < distance(pos, Self.exit) && clear(pos, Self.headland) { return [Self.headland, goal] }
        if clear(pos, Self.exit) { return [Self.exit] + suffix }
        if (via || port == nil && hasSpine) && clear(pos, Self.headland) { return via ? [Self.headland, goal] : [Self.headland, Self.exit, goal] }
        return trail.reversed() + (port == nil ? [] : [Self.exit] + suffix)
    }

    /// A short way when a moored hull or the piles hide the pier: around its end, or over the last marks.
    private func nearDock(_ pos: Vec2, _ port: RegionalPort?, _ trail: [Vec2]) -> [Vec2]? {
        let goal = port?.approach ?? gate
        if distance(pos, goal) > 240 { return nil }
        var best: [Vec2]?, budget = 600.0, last = pos, travelled = 0.0
        /// Used only when a lent boat lies across every other way.
        var fallback: [Vec2]?, cost = 600.0
        if let port {
            let side: Double = port.coords(pos.x, pos.z).v < 0 ? -1 : 1
            for lateral in [8.0, 12, 24, 32, 46] {
                let corner = port.point(port.length + RegionalPort.channel, side * lateral), way = distance(pos, corner) + distance(corner, goal)
                guard way < budget, clear(pos, corner), clear(corner, goal) else { continue }
                if fleet?.isOccupied(pos, corner) == true || fleet?.isOccupied(corner, goal) == true {
                    if way < cost { (fallback, cost) = ([corner, goal], way) }
                } else {
                    (best, budget) = ([corner, goal], way)
                }
            }
        }
        for i in trail.indices.suffix(32).reversed() {
            let mark = trail[i]
            travelled += distance(last, mark)
            if travelled >= budget || !clear(last, mark) || fleet?.isOccupied(last, mark) == true { break }
            let rest = distance(mark, goal)
            if travelled + rest < budget && clear(mark, goal) && fleet?.isOccupied(mark, goal) != true {
                best = trail[i...].reversed() + (rest > 1e-6 ? [goal] : [])
                budget = travelled + rest
            }
            last = mark
        }
        return best ?? fallback
    }
}
