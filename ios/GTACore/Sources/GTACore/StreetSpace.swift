// Where people may stand and walk: src/street-space.ts and src/street-neighbours.ts.
import Foundation

public let residentRadius = 0.335
/// The body of the hero as the crowd sees it.
public let heroRadius = 0.26

@inline(__always) func squared(_ a: Vec2, _ b: Vec2) -> Double { (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z) }
@inline(__always) func segmentDistance2(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
    let x = b.x - a.x, z = b.z - a.z, n = x * x + z * z
    let u = n != 0 ? max(0, min(1, ((p.x - a.x) * x + (p.z - a.z) * z) / n)) : 0
    let dx = p.x - a.x - x * u, dz = p.z - a.z - z * u
    return dx * dx + dz * dz
}

final class StreetSpace {
    private struct Bound { var x, z, hx, hz, c, s, radius2: Double; var reserved: Bool }
    let terrain: Terrain
    private let floors: [Obstacle]
    private var bounds: [Bound] = []
    private var seen: [UInt32] = []
    private var grid: [Int: [Int32]] = [:]
    private var query: UInt32 = 0

    @inline(__always) private static func cell(_ n: Double) -> Int { Int((n / 6).rounded(.down)) }
    @inline(__always) private static func key(_ x: Int, _ z: Int) -> Int { x + 8192 * z }

    init(_ plan: StreetPlan) {
        (terrain, floors) = (plan.terrain, plan.floors)
        for o in plan.obstacles { box(o.x, o.z, o.hx + residentRadius, o.hz + residentRadius, o.rot, reserved: false) }
        // Room to stand in front of the door after the last step.
        for h in plan.homes { disk(buildingPoint(h.plan, h.gate.x, h.plan.d / 2 + 1.06), 0.83) }
        for s in plan.market {
            disk(s.approach, s.merchant != nil ? 1.66 : 1.06)
            guard let merchant = s.merchant else { continue }
            // The exchange point and the actor's hands stay clear.
            let first = s.id == 0, front = first ? 9.35 : 2.8
            let a = buildingPoint(s, 0, front * 0.5)
            box(a.x, a.z, first ? 0.95 : 0.84, front * 0.5, s.rot, reserved: true)
            if !first {
                let b = buildingPoint(s, 0, 4.3)
                box(b.x, b.z, 0.54, 1.5, s.rot, reserved: true)
            }
            disk(merchant, 0.94)
        }
        for w in plan.work { disk(w, 1.08) }
        for s in plan.routes { lane(s) }
        for s in plan.story { lane(s) }
        for s in districtStreets where s.ax != s.bx || s.az != s.bz { lane(s) }
        let p = terrain.meta.points, start = WorldMeta.point(p.start)
        disk(start, 3.2)
        box(start.x, start.z - 3.88, 0.94, 1.16, 0, reserved: true)
        disk(WorldMeta.point(p.simao), 2.8)
        disk(WorldMeta.point(p.beach), 2.5)
        // The two animal yards beside the first market street (src/animal-care.ts).
        disk(Vec2(x: start.x - 3.2, z: start.z + 6.8), 1.2 + 0.52)
        disk(Vec2(x: start.x - 4.3, z: start.z + 9.9), 1.7 + 0.52)
        seen = [UInt32](repeating: 0, count: bounds.count)
    }

    private func store(_ b: Bound, _ extent: Double) {
        let id = Int32(bounds.count)
        bounds.append(b)
        for z in Self.cell(b.z - extent)...Self.cell(b.z + extent) {
            for x in Self.cell(b.x - extent)...Self.cell(b.x + extent) { grid[Self.key(x, z), default: []].append(id) }
        }
    }
    private func box(_ x: Double, _ z: Double, _ hx: Double, _ hz: Double, _ rot: Double, reserved: Bool) {
        store(Bound(x: x, z: z, hx: hx, hz: hz, c: cos(rot), s: sin(rot), radius2: 0, reserved: reserved), hypot(hx, hz))
    }
    private func disk(_ p: Vec2, _ r: Double) { store(Bound(x: p.x, z: p.z, hx: r, hz: r, c: 1, s: 0, radius2: r * r, reserved: true), r) }
    private func lane(_ s: Segment) {
        let d = hypot(s.bx - s.ax, s.bz - s.az)
        if d < 0.02 { disk(Vec2(x: s.ax, z: s.az), max(0.85, s.r)); return }
        box((s.ax + s.bx) * 0.5, (s.az + s.bz) * 0.5, d * 0.5 + 0.66, 0.795, atan2(s.az - s.bz, s.bx - s.ax), reserved: true)
    }

    private static func hit(_ p: Vec2, _ q: Vec2, _ b: Bound) -> Bool {
        if b.radius2 != 0 { return segmentDistance2(Vec2(x: b.x, z: b.z), p, q) <= b.radius2 }
        let ox = p.x - b.x, oz = p.z - b.z
        let x = ox * b.c - oz * b.s, z = ox * b.s + oz * b.c
        if abs(x) <= b.hx && abs(z) <= b.hz { return true }
        let vx = q.x - p.x, vz = q.z - p.z
        let dx = vx * b.c - vz * b.s, dz = vx * b.s + vz * b.c
        var enter = 0.0, leave = 1.0
        if abs(dx) < 1e-10 {
            if abs(x) > b.hx { return false }
        } else {
            let a = (-b.hx - x) / dx, d = (b.hx - x) / dx
            enter = max(enter, min(a, d)); leave = min(leave, max(a, d))
            if enter > leave { return false }
        }
        if abs(dz) < 1e-10 { return abs(z) <= b.hz }
        let a = (-b.hz - z) / dz, d = (b.hz - z) / dz
        return max(enter, min(a, d)) <= min(leave, max(a, d))
    }

    func height(_ p: Vec2) -> Double { floor(p) ?? renderedGroundHeight(terrain, p.x, p.z) }

    /// The top of a quay under the feet.
    private func floor(_ p: Vec2) -> Double? {
        for o in floors where abs(p.x - o.x) + abs(p.z - o.z) < 60 {
            let dx = p.x - o.x, dz = p.z - o.z, c = cos(o.rot), s = sin(o.rot)
            if abs(dx * c - dz * s) < o.hx, abs(dx * s + dz * c) < o.hz { return o.top }
        }
        return nil
    }

    /// `vendor` ignores the places kept free for conversations, doors and the story.
    func blocked(_ a: Vec2, _ b: Vec2, vendor: Bool = false) -> Bool {
        query &+= 1
        let stamp = query
        for z in Self.cell(min(a.z, b.z))...Self.cell(max(a.z, b.z)) {
            for x in Self.cell(min(a.x, b.x))...Self.cell(max(a.x, b.x)) {
                guard let bins = grid[Self.key(x, z)] else { continue }
                for id in bins {
                    let i = Int(id)
                    if seen[i] == stamp || vendor && bounds[i].reserved { continue }
                    seen[i] = stamp
                    if Self.hit(a, b, bounds[i]) { return true }
                }
            }
        }
        return false
    }

    /// Nothing in the way, dry, gentle and inside the map.
    func clear(_ a: Vec2, _ b: Vec2, vendor: Bool = false) -> Bool {
        if blocked(a, b, vendor: vendor) || !terrain.inside(b.x, b.z, margin: 60) || floor(b) == nil && terrain.slopeAt(b.x, b.z) >= 0.165 { return false }
        var y = height(a)
        if !(y > 0.06) { return false }
        let n = Int((squared(a, b).squareRoot() / 0.56).rounded(.up))
        var i = 1
        while i <= n {
            let u = Double(i), k = Double(n)
            let h = height(i == n ? b : Vec2(x: a.x + (b.x - a.x) * u / k, z: a.z + (b.z - a.z) * u / k))
            if !(h > 0.06) || abs(h - y) > 0.145 { return false }
            y = h
            i += 1
        }
        return true
    }
}

/// Everybody in cells of three metres. Shared by planning, steering and the contact with the hero.
final class StreetNeighbours {
    private var bins: [Int: [Resident]] = [:]
    @inline(__always) private static func axis(_ n: Double) -> Int { Int((n / 3).rounded(.down)) }
    @inline(__always) private static func key(_ x: Int, _ z: Int) -> Int { x + z * 32768 }
    private static func cell(_ p: Vec2) -> Int { key(axis(p.x), axis(p.z)) }

    func add(_ r: Resident) { bins[Self.cell(r.pos), default: []].append(r) }
    func remove(_ r: Resident) {
        let k = Self.cell(r.pos)
        bins[k]?.removeAll { $0 === r }
        if bins[k]?.isEmpty == true { bins[k] = nil }
    }
    func move(_ r: Resident, to p: Vec2) {
        let same = Self.cell(r.pos) == Self.cell(p)
        if !same { remove(r) }
        r.pos = p
        if !same { add(r) }
    }
    func collect(_ p: Vec2, _ range: Double, except me: Resident? = nil, into result: inout [Resident]) {
        result.removeAll(keepingCapacity: true)
        for j in Self.axis(p.z - range)...Self.axis(p.z + range) {
            for i in Self.axis(p.x - range)...Self.axis(p.x + range) {
                guard let bin = bins[Self.key(i, j)] else { continue }
                for r in bin where r !== me && squared(p, r.pos) < range * range { result.append(r) }
            }
        }
    }
    func blocked(_ x: Double, _ z: Double, _ radius: Double) -> Bool {
        let d = radius + residentRadius, p = Vec2(x: x, z: z)
        for j in Self.axis(z - d)...Self.axis(z + d) {
            for i in Self.axis(x - d)...Self.axis(x + d) {
                if let bin = bins[Self.key(i, j)], bin.contains(where: { squared($0.pos, p) < d * d }) { return true }
            }
        }
        return false
    }
}
