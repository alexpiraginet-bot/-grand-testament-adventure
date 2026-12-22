// The skiff among the boats that someone took and left on the lake: port of `skiffGuard` in src/free-boat-water.ts. When
// the skiff goes by itself its bow wave moves them out of the way, never through a pier and never one with people at work.
import Foundation

final class SkiffGuard {
    private let water: FreeBoatWater
    private let shell = HullShape(HullShape.rim, .fleet, boat: Fleet.skiff)
    private let scale = Fleet.plans[Fleet.skiff].scale, massKg = HullResponse(scale: Fleet.plans[Fleet.skiff].scale, sail: Fleet.plans[Fleet.skiff].sail).massKg
    /// The side to which each boat is being moved.
    private var chosen: [Int: Vec2] = [:]
    /// How far each one was moved in this step, and the ones that push each other now.
    private var spent: [Int: Double] = [:], chain: Set<Int> = []
    private var boats: BoatPool { water.boats }

    init(_ water: FreeBoatWater) { self.water = water }

    func isVacated(_ id: Int) -> Bool { boats[id] != nil }

    private func contact(_ shape: HullShape) -> HullContact? {
        for boat in boats.all where abs(shape.x - boat.x) <= 9 && abs(shape.z - boat.z) <= 9 {
            water.track(boat.id, boat.place)
            if let h = shape.touch(water.ships[boat.id], FreeBoatWater.pad) { return h }
        }
        return nil
    }

    func clearSide(_ p: HullPlace, _ side: Double, _ v: Vec2) -> Bool {
        if boats.all.isEmpty { return true }
        let s = sin(p.heading), c = cos(p.heading), dx = c * side * Motion.overboardSpeed + v.x, dz = s * side * Motion.overboardSpeed + v.z
        return (1...22).allSatisfy { i in
            let k = Double(i) / 24
            return contact(water.person.set(p.x + 0.442 * s + dx * k, p.z - 0.442 * c + dz * k, 1, 0)) == nil
        }
    }

    /// The part of a step that does not enter another hull; nil when it touches none.
    func slide(_ p: SkiffPilot, prior: Double, _ dx: Double, _ dz: Double) -> (dx: Double, dz: Double)? {
        if boats.all.isEmpty { return nil }
        var touched = false
        if contact(shell.set(p.place, scale: scale)) != nil {
            p.heading = prior
            p.turn = 0
            touched = true
        }
        func moved(_ dx: Double, _ dz: Double) -> HullShape { shell.set(HullPlace(x: p.x + dx, z: p.z + dz, heading: p.heading), scale: scale) }
        guard let hit = contact(moved(dx, dz)) else { return touched ? (dx, dz) : nil }
        let push = min(0, hit.nx * dx + hit.nz * dz), x = dx - hit.nx * push, z = dz - hit.nz * push
        _ = water.contacts.resolve(p, kg: massKg, hit)
        return contact(moved(x, z)) != nil ? (0, 0) : (x, z)
    }

    /// Moves one boat, and the ones it leans on, no further than `limit` in a step.
    private func shift(_ boat: FreeBoatPilot, _ mx: Double, _ mz: Double, _ limit: Double, recovery: Bool = false) -> Bool {
        if recovery && Fleet.fishers.contains(boat.id) { return false }
        let used = spent[boat.id] ?? 0
        if chain.contains(boat.id) || used >= limit - 1e-8 { return false }
        let way = hypot(mx, mz), k = min(1, (limit - used) / (way == 0 ? 1 : way))
        let goal = HullPlace(x: boat.x + mx * k, z: boat.z + mz * k, heading: boat.heading)
        var q = water.sweep(boat.id, boat.place, goal)
        if let hit = q.hit, hit.kind == .fleet, let other = hit.boat.flatMap({ boats[$0] }), other.anchored {
            chain.insert(boat.id)
            if shift(other, mx, mz, limit, recovery: recovery) { q = water.sweep(boat.id, boat.place, goal) }
            chain.remove(boat.id)
        }
        let moved = distance(q.place.at, boat.place.at)
        if moved < 1e-8 { return false }
        spent[boat.id] = used + moved
        boat.move(to: q.place.at, by: moved)
        water.track(boat.id, boat.place)
        return true
    }

    /// A step of the skiff that goes by itself. False when it has to wait.
    func pass(_ p: HullPlace, prior: Double, _ dx: Double, _ dz: Double, goal: Vec2, _ dt: Double) -> Bool {
        if boats.all.isEmpty { return true }
        spent.removeAll(keepingCapacity: true)
        let d = hypot(goal.x - p.x, goal.z - p.z)
        let ux = d > 0.01 ? (goal.x - p.x) / d : sin(p.heading), uz = d > 0.01 ? (goal.z - p.z) / d : -cos(p.heading)
        let nx = -uz, nz = ux, reach = 8.5 + min(d, 4.8 + hypot(dx, dz) / dt * 3.35)
        let proposed = shell.set(HullPlace(x: p.x + dx, z: p.z + dz, heading: p.heading), scale: scale)
        water.track(Fleet.skiff, HullPlace(x: p.x, z: p.z, heading: prior))
        for boat in boats.all where boat.anchored {
            let x = boat.x - p.x, z = boat.z - p.z
            if x * x + z * z > reach * reach { chosen[boat.id] = nil; continue }
            water.track(boat.id, boat.place)
            let hull = water.ships[boat.id], along = x * ux + z * uz, across = x * nx + z * nz
            let collision = proposed.touch(hull, FreeBoatWater.pad), clear = hull.extent(nx, nz) + proposed.extent(nx, nz) + 0.16
            if collision == nil && (along < 0 || abs(across) >= clear) { chosen[boat.id] = nil; continue }
            let limit = 2.16 * dt
            // Turning on the spot can touch a boat behind it.
            if let c = collision, along < 0, shift(boat, -c.nx * limit, -c.nz * limit, limit) { continue }
            var side: Double = across < 0 ? -1 : 1
            let kept = chosen[boat.id].map { nx * $0.x + nz * $0.z } ?? 0
            if abs(kept) > 0.75 {
                side = kept < 0 ? -1 : 1
            } else {
                // The nearer side can be a wall of piles.
                func isBlocked(_ sign: Double) -> Bool {
                    let gap = sign * clear - across
                    return water.sweep(boat.id, boat.place, HullPlace(x: boat.x + nx * gap, z: boat.z + nz * gap, heading: boat.heading)).hit != nil
                }
                if isBlocked(side) && !isBlocked(-side) { side = -side }
                chosen[boat.id] = Vec2(nx * side, nz * side)
            }
            let step = min(limit, max(0, clear - side * across))
            if !shift(boat, nx * side * step, nz * side * step, limit), let c = collision, !shift(boat, -c.nx * step, -c.nz * step, limit) {
                chosen[boat.id] = Vec2(-nx * side, -nz * side)
            }
        }
        if contact(proposed) != nil { return false }
        water.track(Fleet.skiff, HullPlace(x: p.x + dx, z: p.z + dz, heading: p.heading))
        return true
    }

    /// Frees the place at the pier before the skiff is put there.
    func reserve(_ p: HullPlace) {
        let berth = shell.set(p, scale: scale), s = sin(p.heading), c = cos(p.heading)
        for _ in 0..<boats.all.count * 3 {
            guard let h = contact(berth), let boat = h.boat.flatMap({ boats[$0] }), boat.anchored else { break }
            let hull = water.ships[boat.id]
            let around = (0..<16).map { (sin(Double($0) * .pi / 8), cos(Double($0) * .pi / 8)) }
            let ways = ([(-h.nx, -h.nz), (h.nx, h.nz), (s, -c), (-s, c), (c, s), (-c, -s)] + around).map { nx, nz -> (place: HullPlace, d: Double) in
                let d = berth.extent(nx, nz) + hull.extent(nx, nz) + FreeBoatWater.pad + 0.03 - (boat.x - p.x) * nx - (boat.z - p.z) * nz
                return (HullPlace(x: boat.x + d * nx, z: boat.z + d * nz, heading: boat.heading), d)
            }.enumerated().sorted { ($0.element.d, $0.offset) < ($1.element.d, $1.offset) }.map(\.element)
            let q = ways.first { water.sweep(boat.id, boat.place, $0.place).hit == nil } ?? ways.first {
                water.sweep(boat.id, boat.place, $0.place).hit?.boat.flatMap { boats[$0] }?.anchored == true
            }
            spent.removeAll()
            guard let q, shift(boat, q.place.x - boat.x, q.place.z - boat.z, q.d, recovery: true) else { break }
        }
        water.track(Fleet.skiff, p)
    }

    /// A lent boat lies across this way.
    func isOccupied(_ a: Vec2, _ b: Vec2) -> Bool {
        let dx = b.x - a.x, dz = b.z - a.z, length = dx * dx + dz * dz
        return boats.all.contains { p in
            guard p.anchored, Fleet.fishers.contains(p.id) else { return false }
            let x = p.x - a.x, z = p.z - a.z, t = clamp((x * dx + z * dz) / (length == 0 ? 1 : length))
            return pow(x - dx * t, 2) + pow(z - dz * t, 2) < 8.5 * 8.5
        }
    }
}
