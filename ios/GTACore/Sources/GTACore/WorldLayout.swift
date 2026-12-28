// Port of src/world-layout.ts. The order of the random draws is part of the layout.
import Foundation

public struct Segment: Equatable, Sendable {
    public var ax, az, bx, bz, r: Double
    public init(ax: Double, az: Double, bx: Double, bz: Double, r: Double) {
        self.ax = ax; self.az = az; self.bx = bx; self.bz = bz; self.r = r
    }
    public var length: Double { hypot(bx - ax, bz - az) }
}

/// An oriented rectangle on the ground plane.
public protocol Placed {
    var x: Double { get }
    var z: Double { get }
    var rot: Double { get }
}

public struct Frame: Placed, Sendable {
    public var x, z, rot: Double
    public init(x: Double, z: Double, rot: Double) { self.x = x; self.z = z; self.rot = rot }
}

public struct Building: Placed, Equatable, Sendable {
    public var x = 0.0, z = 0.0, y = 0.0
    public var w = 0.0, d = 0.0, h = 0.0
    public var foundation = 0.0, rot = 0.0
    public var variant = 0
    public init(x: Double, z: Double, y: Double = 0, w: Double, d: Double, h: Double = 0,
                foundation: Double = 0, rot: Double, variant: Int = 0) {
        self.x = x; self.z = z; self.y = y; self.w = w; self.d = d; self.h = h
        self.foundation = foundation; self.rot = rot; self.variant = variant
    }
}

/// A reference type: the leaf of a door moves in place inside every collision grid.
/// Missing bottom or top of the original are infinities here.
public final class Obstacle: Placed {
    public var x, z, hx, hz, rot, bottom, top: Double
    /// A thing that may come to lie against somebody, and not a wall. It keeps this when it moves.
    var isLoose = false
    /// A basket or a tray. It stops nobody who goes on walking.
    var isLight = false
    /// The cloth of an awning, which hangs aslant in this box. Only the camera meets it.
    var isCloth = false
    public init(x: Double, z: Double, hx: Double, hz: Double, rot: Double,
                bottom: Double = -.infinity, top: Double = .infinity) {
        self.x = x; self.z = z; self.hx = hx; self.hz = hz; self.rot = rot
        self.bottom = bottom; self.top = top
    }
    /// The pole of an awning, a stake.
    var isPole: Bool { max(hx, hz) <= 0.13 }
    /// A trunk or a pillar, cloth and boards lying flat over somebody, or a small board that hangs beside his head.
    var isSlight: Bool { isCloth || max(hx, hz) <= 0.36 || top - bottom < 0.2 && min(hx, hz) > 0.3 || top - bottom < 0.7 && min(hx, hz) < 0.16 && max(hx, hz) < 0.6 }
    func assign(_ o: Obstacle) {
        x = o.x; z = o.z; hx = o.hx; hz = o.hz; rot = o.rot; bottom = o.bottom; top = o.top
    }
}

public struct SeededRandom {
    private var a: UInt32
    public init(_ seed: UInt32) { a = seed }
    public mutating func next() -> Double {
        a = a &+ 0x6d2b_79f5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4294967296
    }
}

public func distanceToSegment(_ x: Double, _ z: Double, _ s: Segment) -> Double {
    let dx = s.bx - s.ax, dz = s.bz - s.az
    let l2 = dx * dx + dz * dz
    let along = (x - s.ax) * dx + (z - s.az) * dz
    let u = l2 != 0 ? max(0, min(1, along / l2)) : 0
    return hypot(x - s.ax - u * dx, z - s.az - u * dz)
}

public func insideObstacle(_ x: Double, _ z: Double, _ b: Obstacle, margin: Double = 0) -> Bool {
    let p = localPoint(b, x, z)
    return abs(p.x) < b.hx + margin && abs(p.z) < b.hz + margin
}

/// Floor plan to world; +Z is the entrance.
public func buildingPoint(_ b: some Placed, _ x: Double, _ z: Double) -> Vec2 {
    let c = cos(b.rot), s = sin(b.rot)
    return Vec2(x: b.x + c * x + s * z, z: b.z - s * x + c * z)
}

/// World to floor plan.
public func localPoint(_ b: some Placed, _ x: Double, _ z: Double) -> Vec2 {
    let c = cos(b.rot), s = sin(b.rot)
    let dx = x - b.x, dz = z - b.z
    return Vec2(x: dx * c - dz * s, z: dx * s + dz * c)
}

struct Footprint: Placed {
    var x, z, hx, hz, rot: Double
}

func pathIntersects(_ s: Segment, _ b: Footprint) -> Bool {
    let p = localPoint(b, s.ax, s.az), q = localPoint(b, s.bx, s.bz)
    var lo = 0.0, hi = 1.0
    func cut(_ a: Double, _ end: Double, _ half: Double) -> Bool {
        let d = end - a
        if abs(d) < 1e-8 { return abs(a) <= half }
        let t0 = (-half - a) / d, t1 = (half - a) / d
        lo = max(lo, min(t0, t1))
        hi = min(hi, max(t0, t1))
        return lo <= hi
    }
    return cut(p.x, q.x, b.hx + s.r + 0.35) && cut(p.z, q.z, b.hz + s.r + 0.35)
}

func buildingsOverlap(_ a: Building, _ b: Building) -> Bool {
    typealias Axis = (x: Double, z: Double)
    func axes(_ rot: Double) -> (Axis, Axis) { ((cos(rot), -sin(rot)), (sin(rot), cos(rot))) }
    let aa = axes(a.rot), bb = axes(b.rot)
    func projection(_ axis: Axis, _ basis: (Axis, Axis), _ w: Double, _ d: Double) -> Double {
        let across = abs(axis.x * basis.0.x + axis.z * basis.0.z) * w / 2
        let along = abs(axis.x * basis.1.x + axis.z * basis.1.z) * d / 2
        return across + along
    }
    for axis in [aa.0, aa.1, bb.0, bb.1] {
        let gap = abs((a.x - b.x) * axis.x + (a.z - b.z) * axis.z)
        let reach = projection(axis, aa, a.w, a.d) + projection(axis, bb, b.w, b.d) + 1.2
        if gap >= reach { return false }
    }
    return true
}

public func missionRoutes(_ t: Terrain) throws -> [Segment] {
    let p = t.meta.points
    let start = WorldMeta.point(p.start), beach = WorldMeta.point(p.beach)
    let dx = beach.x - start.x, dz = beach.z - start.z
    let length = hypot(dx, dz)
    var lane = [start]
    for (u, offset) in [(0.24, 10.0), (0.51, -9.0), (0.77, 6.0)] {
        lane.append(Vec2(x: start.x + dx * u + dz / length * offset, z: start.z + dz * u - dx / length * offset))
    }
    lane.append(beach)
    var out: [Segment] = []
    for i in 1..<lane.count { out += try landRoute(t, lane[i - 1], lane[i]) }
    let simao = WorldMeta.point(p.simao)
    out += try landRoute(t, beach, simao)
    out += try landRoute(t, simao, WorldMeta.point(p.barco_margem))
    return out
}

private func landRoute(_ t: Terrain, _ a: Vec2, _ b: Vec2) throws -> [Segment] {
    func dry(_ x: Double, _ z: Double) -> Bool {
        t.heightAt(x - 1, z) > -0.35 && t.heightAt(x + 1, z) > -0.35 && t.heightAt(x, z - 1) > -0.35 &&
            t.heightAt(x, z + 1) > -0.35 && t.heightAt(x, z) > -0.35
    }
    func visible(_ a: Vec2, _ b: Vec2) -> Bool {
        let n = Int(ceil(hypot(b.x - a.x, b.z - a.z)))
        let count = Double(max(n, 1))
        for i in 0...n {
            let k = Double(i)
            if !dry(a.x + (b.x - a.x) * k / count, a.z + (b.z - a.z) * k / count) { return false }
        }
        return true
    }
    func segment(_ a: Vec2, _ b: Vec2) -> Segment { Segment(ax: a.x, az: a.z, bx: b.x, bz: b.z, r: 1.35) }
    if visible(a, b) { return [segment(a, b)] }

    // A* over the height field. It changes the footpath, never the shoreline.
    let step = 4.0
    let x0 = floor((min(a.x, b.x) - 120) / step) * step
    let z0 = floor((min(a.z, b.z) - 120) / step) * step
    let nx = Int(ceil((max(a.x, b.x) + 120 - x0) / step))
    let nz = Int(ceil((max(a.z, b.z) + 120 - z0) / step))
    func at(_ i: Int) -> Vec2 { Vec2(x: x0 + Double(i % nx) * step, z: z0 + Double(i / nx) * step) }
    func nearest(_ p: Vec2) throws -> Int {
        var best = -1
        var d = Double.infinity
        for i in 0..<(nx * nz) {
            let q = at(i)
            let dd = distance(q, p)
            if dd < d && dd < 20 && dry(q.x, q.z) && visible(p, q) { best = i; d = dd }
        }
        if best < 0 { throw WorldError.noRoute("endpoint") }
        return best
    }
    let start = try nearest(a), end = try nearest(b)
    var score = [Double](repeating: .infinity, count: nx * nz)
    var from = [Int](repeating: -1, count: nx * nz)
    var closed = [Bool](repeating: false, count: nx * nz)
    var open = [start]
    score[start] = 0
    while !open.isEmpty {
        var best = 0
        var bestCost = Double.infinity
        for i in open.indices {
            let cost = score[open[i]] + distance(at(open[i]), b)
            if cost < bestCost { best = i; bestCost = cost }
        }
        let cur = open.remove(at: best)
        if cur == end { break }
        if closed[cur] { continue }
        closed[cur] = true
        let ix = cur % nx, iz = cur / nx
        let p = at(cur)
        for dz in -1...1 {
            for dx in -1...1 {
                if dx == 0 && dz == 0 { continue }
                if ix + dx < 0 || ix + dx >= nx || iz + dz < 0 || iz + dz >= nz { continue }
                let next = (iz + dz) * nx + ix + dx
                let q = at(next)
                if closed[next] || !visible(p, q) { continue }
                let wade = t.heightAt(q) < 0.35 ? 1.2 : 1.0
                let cost = score[cur] + hypot(Double(dx), Double(dz)) * step * wade
                if cost < score[next] { score[next] = cost; from[next] = cur; open.append(next) }
            }
        }
    }
    guard score[end].isFinite else { throw WorldError.noRoute("mission") }
    var back = [b]
    var i = end
    while i != -1 { back.append(at(i)); i = from[i] }
    back.append(a)
    let points = Array(back.reversed())
    var out: [Segment] = []
    i = 0
    while i < points.count - 1 {
        var j = points.count - 1
        while j > i + 1 && !visible(points[i], points[j]) { j -= 1 }
        out.append(segment(points[i], points[j]))
        i = j
    }
    return out
}

/// Courtyard blocks near Capernaum and a settlement edge along the walk to the shore.
public func settlementLayout(_ t: Terrain, _ routes: [Segment], cx: Double = 0, cz: Double = 0) -> [Building] {
    var random = SeededRandom(611)
    func r() -> Double { random.next() }
    var out: [Building] = []

    func add(_ x: Double, _ z: Double, _ w: Double, _ d: Double, _ rot: Double) {
        if t.heightAt(x, z) < 0.05 || t.slopeAt(x, z) > 0.26 { return }
        let print = Footprint(x: x, z: z, hx: w / 2 + 0.35, hz: d / 2 + 0.35, rot: rot)
        if routes.contains(where: { pathIntersects($0, print) }) { return }
        var lot = Building(x: x, z: z, w: w, d: d, rot: rot)
        if out.contains(where: { buildingsOverlap($0, lot) }) { return }
        // A level foundation meets the highest footprint corner.
        let c = cos(rot), s = sin(rot)
        var low = Double.infinity, high = -Double.infinity
        for sx in [-1.0, 1.0] {
            for sz in [-1.0, 1.0] {
                let px = x + c * sx * w / 2 + s * sz * d / 2
                let pz = z - s * sx * w / 2 + c * sz * d / 2
                let y = t.heightAt(px, pz)
                low = min(low, y)
                high = max(high, y)
            }
        }
        if low < 0.015 { return }
        lot.y = max(0.28, high + 0.02)
        lot.h = 2.45 + r() * 0.95
        lot.foundation = lot.y - low + 0.25
        lot.variant = Int(r() * 3)
        out.append(lot)
    }

    let beach = t.meta.points.beach
    let beachIndex = routes.firstIndex { hypot($0.bx - beach[0], $0.bz - beach[1]) < 0.01 } ?? -1
    let village = Array(routes[0..<(beachIndex + 1)])
    let lengths = village.map(\.length)
    let total = lengths.reduce(0, +)
    func alongLane(_ distance: Double) -> (x: Double, z: Double, ux: Double, uz: Double) {
        var at = distance
        var i = 0
        while i < village.count - 1 && at > lengths[i] { at -= lengths[i]; i += 1 }
        let s = village[i]
        let ux = (s.bx - s.ax) / lengths[i], uz = (s.bz - s.az) / lengths[i]
        return (s.ax + ux * at, s.az + uz * at, ux, uz)
    }

    for side in [-1.0, 1.0] {
        var at = -34 + (side == 1 ? 6.0 : 0.0)
        var index = 0
        while at < total - 13 {
            let (x, z, ux, uz) = alongLane(at)
            let w = 5.8 + r() * 3.0
            let d = 4.8 + r() * 2.0
            let offset = (d / 2 + 2.4 + r() * 0.85) * side
            let rot = atan2(ux, uz) - side * Double.pi / 2 + (r() - 0.5) * 0.13
            add(x + uz * offset, z - ux * offset, w, d, rot)
            if index % 3 != 1 {
                let outer = (15 + r() * 6) * side
                let px = x + ux * (3 + r() * 5) + uz * outer
                let pz = z + uz * (3 + r() * 5) - ux * outer
                let pw = 6 + r() * 3
                let pd = 5 + r() * 2
                add(px, pz, pw, pd, rot + (r() - 0.5) * 0.2)
            }
            at += w + 2.4 + r() * 4.4 + (index % 5 == 3 ? 5 : 0)
            index += 1
        }
    }
    // Small fishing workshops on the inland side of the shore route.
    for s in routes[(beachIndex + 1)...] {
        let dx = s.bx - s.ax, dz = s.bz - s.az
        let length = hypot(dx, dz)
        let nx = -dz / length, nz = dx / length
        var dist = 8.0
        while dist < length {
            let u = dist / length
            let x = s.ax + dx * u, z = s.az + dz * u
            let side = t.heightAt(x + nx * 10, z + nz * 10) > t.heightAt(x - nx * 10, z - nz * 10) ? 1.0 : -1.0
            let off = 6.8 + r() * 2
            let w = 5.8 + r() * 2.4
            let d = 4.8 + r() * 1.2
            let rot = atan2(-nx * side, -nz * side) + (r() - 0.5) * 0.10
            add(x + nx * side * off, z + nz * side * off, w, d, rot)
            dist += 12 + r() * 7
        }
    }
    // Compact blocks around the geocoded settlement.
    for iz in -4...4 {
        for ix in -4...4 {
            if abs(ix) < 2 && iz > 1 { continue }
            let x = cx + Double(ix) * 16 + (r() - 0.5) * 5
            let z = cz + Double(iz) * 16 + (r() - 0.5) * 5
            let w = 6 + r() * 3
            let d = 5 + r() * 2.5
            add(x, z, w, d, (ix % 2 != 0 ? Double.pi / 2 : 0) + (r() - 0.5) * 0.22)
        }
    }
    return out
}
