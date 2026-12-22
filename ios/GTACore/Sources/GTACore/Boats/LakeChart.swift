// Where a hull can go: port of the parts of src/lake-voyage-water.ts for the lake in front of the village.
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
    private static let depth = 0.74, exit = Vec2(21.4, 775)

    let terrain: Terrain
    let gate: Vec2
    private let limit: Double
    private let lanes: [Lane]
    private var tile = (Int.max, Int.max), shoals: [Vec2] = [], local: [Lane] = []
    /// Boats that left their place leave their lane free.
    var fleet: SkiffGuard?
    private func isFree(_ l: Lane) -> Bool { l.boat.map { fleet?.isVacated($0) == true } ?? false }

    /// `story` is the boat of the last mission.
    init(_ terrain: Terrain, gate: Vec2, piers: [(x: Double, z: Double, length: Double, half: Double)], story: Vec2?) {
        self.terrain = terrain
        self.gate = gate
        limit = terrain.size * 0.5 - 65
        // The whole drift of a boat at work is kept free, with its length and its beam.
        var lanes = Fleet.plans.enumerated().filter { $0.offset != Fleet.skiff }.map { id, plan in
            let along = plan.drift + 3.08 * plan.scale
            func tip(_ d: Double) -> Vec2 { Vec2(plan.x + cos(plan.rot) * d, plan.z - sin(plan.rot) * d) }
            return Lane(a: tip(-along), b: tip(along), radius: Self.radius + 1.58 * plan.scale, boat: id)
        }
        lanes += piers.map { Lane(a: Vec2($0.x, $0.z), b: Vec2($0.x, $0.z + $0.length), radius: Self.radius + $0.half + 0.15) }
        if let story { lanes.append(Lane(a: story, b: story, radius: 9.5)) }
        self.lanes = lanes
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

    /// The way back to the gate in sailing order. The mark in deep water is rounded with a curve where there is room.
    func course(from pos: Vec2, trail: [Vec2]) -> [Leg] {
        let raw = plan(pos, trail)
        var legs: [Leg] = []
        for (i, b) in raw.enumerated() {
            let a = i > 0 ? raw[i - 1] : pos
            guard i + 1 < raw.count, b == Self.exit else { legs.append(Leg(b)); continue }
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

    private func plan(_ pos: Vec2, _ trail: [Vec2]) -> [Vec2] {
        let direct = clear(pos, gate)
        if direct { return [gate] }
        if let near = nearDock(pos, trail) { return near }
        if clear(pos, Self.exit) { return [Self.exit, gate] }
        return trail.reversed()
    }

    /// A short way over the last marks, when a moored hull hides the gate.
    private func nearDock(_ pos: Vec2, _ trail: [Vec2]) -> [Vec2]? {
        if distance(pos, gate) > 240 { return nil }
        var best: [Vec2]?, budget = 600.0, last = pos, travelled = 0.0
        for i in trail.indices.suffix(32).reversed() {
            let mark = trail[i]
            travelled += distance(last, mark)
            if travelled >= budget || !clear(last, mark) || fleet?.isOccupied(last, mark) == true { break }
            let rest = distance(mark, gate)
            if travelled + rest < budget && clear(mark, gate) && fleet?.isOccupied(mark, gate) != true {
                best = trail[i...].reversed() + (rest > 1e-6 ? [gate] : [])
                budget = travelled + rest
            }
            last = mark
        }
        return best
    }
}
