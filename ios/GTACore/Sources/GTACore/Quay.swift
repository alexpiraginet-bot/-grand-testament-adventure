// The piers and the stones of the shore under the hero's feet and hands: port of the parts of src/harbor-pier.ts,
// src/shore-footing.ts, src/traversal-shore.ts and src/pier-grip.ts that a walker or a swimmer needs.
import Foundation

public final class Quay {
    public struct Post: Sendable { let u, v, line, sag: Double }
    struct Hull { var x, z, yaw: Double; let half, beam: Double }

    private struct Dock { let pier: ObjectPier; let posts: [[Post]] }
    /// A face of rock looking up, with the inverse of its two sides on the ground.
    private struct Face { let x, y, z, ux, uz, vx, vz, uy, vy: Double }

    let piers: [SceneryFile.Quay.Pier]
    private static let ring = 0.13
    private let docks: [Dock]
    private var hulls: [Hull]
    private var faces: [Int: [Face]] = [:]
    private var low = Vec2(.infinity, .infinity), high = Vec2(-.infinity, -.infinity)
    /// Rails, curbs, baskets and posts, only for the walking body. Baskets that can be taken are not here.
    let bodies: [Obstacle]
    /// What hides the hero from the camera.
    let sight: [Obstacle]

    /// `rock` holds three corners a face, nine numbers.
    public init(_ q: SceneryFile.Quay, rock: [Float]) {
        piers = q.piers
        docks = q.piers.map { p in
            let pier = ObjectPier(x: p.x, z: p.z, length: p.length, half: p.half, top: p.top, base: p.base)
            return Dock(pier: pier, posts: p.knots.map { row in
                row.map { k in Post(u: k[2] - p.z, v: k[0] - p.x, line: k[1], sag: k[3]) }
            })
        }
        hulls = q.hulls.map { Hull(x: $0[0], z: $0[1], yaw: $0[2], half: $0[3], beam: $0[4]) }
        let posts = q.piers.flatMap { p in
            p.knots.enumerated().flatMap { j, row in
                row.map { k in Obstacle(x: k[0] + (j == 0 ? -0.048 : 0.048), z: k[2], hx: 0.185, hz: 0.15, rot: 0, bottom: -2, top: k[1] + 0.107) }
            }
        }
        bodies = q.walk.map(Obstacle.init(baked:)) + posts
        sight = q.sight.map(Obstacle.init(baked:))
        for i in stride(from: 0, to: rock.count - rock.count % 9, by: 9) { add(rock[i..<i + 9].map(Double.init)) }
    }

    /// The first boards of each pier.
    var entrances: [Vec2] { docks.map { Vec2($0.pier.x, $0.pier.z + 0.6) } }

    // MARK: Boards and stones

    /// Height of the boards, nil outside of them.
    public func deck(_ x: Double, _ z: Double) -> Double? {
        guard z >= 330, z <= 361 else { return nil }
        return docks.lazy.compactMap { $0.pier.deck(x, z) }.first
    }

    /// The floor of the pier or the top of a stone under the feet, −∞ where there is neither.
    public func height(_ x: Double, _ z: Double) -> Double { max(deck(x, z) ?? -.infinity, footing(x, z)) }

    /// `r` is the foot of the walking body; a sole asks for a smaller patch.
    func footing(_ x: Double, _ z: Double, ring r: Double = Quay.ring) -> Double {
        return z < low.z - r || z > high.z + r || x < low.x - r || x > high.x + r ? -.infinity : around(x, z, r)
    }

    /// On a tall face the shin reaches the stone before the sole. He may still leave a face he fell next to.
    func steep(_ x: Double, _ z: Double, from p: Vec2, limit: Double) -> Bool {
        let r = bodyRadius
        if z < low.z - r || z > high.z + r || x < low.x - r || x > high.x + r { return false }
        let face = around(x, z, r)
        return face > limit && face > around(p.x, p.z, r) + 1e-6
    }

    private static func key(_ x: Double, _ z: Double) -> Int { Int(floor(4 * x)) + 1024 * Int(floor(4 * z)) }

    private func add(_ c: [Double]) {
        let bx = c[3] - c[0], bz = c[5] - c[2], cx = c[6] - c[0], cz = c[8] - c[2], det = bx * cz - bz * cx
        if det >= -1e-8 { return }
        let face = Face(x: c[0], y: c[1], z: c[2], ux: cz / det, uz: -cx / det, vx: -bz / det, vz: bx / det, uy: c[4] - c[1], vy: c[7] - c[1])
        let x0 = min(c[0], c[3], c[6]), x1 = max(c[0], c[3], c[6]), z0 = min(c[2], c[5], c[8]), z1 = max(c[2], c[5], c[8])
        low = Vec2(min(low.x, x0), min(low.z, z0))
        high = Vec2(max(high.x, x1), max(high.z, z1))
        for v in Int(floor(4 * z0))...Int(floor(4 * z1)) {
            for u in Int(floor(4 * x0))...Int(floor(4 * x1)) { faces[u + 1024 * v, default: []].append(face) }
        }
    }

    private func sample(_ x: Double, _ z: Double) -> Double {
        var y = -Double.infinity
        for f in faces[Self.key(x, z)] ?? [] {
            let dx = x - f.x, dz = z - f.z, u = dx * f.ux + dz * f.uz
            if u < 0 || u > 1 { continue }
            let v = dx * f.vx + dz * f.vz
            if v >= 0 && u + v <= 1 { y = max(y, f.y + u * f.uy + v * f.vy) }
        }
        return y
    }

    private func around(_ x: Double, _ z: Double, _ r: Double) -> Double {
        let d = r * 0.5.squareRoot()
        var y = sample(x, z)
        for (dx, dz) in [(-r, 0), (r, 0), (0, -r), (0, r), (-d, -d), (-d, d), (d, -d), (d, d)] { y = max(y, sample(x + dx, z + dz)) }
        return y
    }

    // MARK: Boats

    /// Where the boats of the fleet are now.
    func moor(_ poses: [BoatPose]) {
        for (i, p) in poses.enumerated() where hulls.indices.contains(i) { (hulls[i].x, hulls[i].z, hulls[i].yaw) = (p.x, p.z, p.yaw) }
    }

    /// How deep the body is inside a hull that narrows towards the bow; not positive outside.
    private func inset(_ f: Hull, _ x: Double, _ z: Double) -> Double {
        let c = cos(f.yaw), s = sin(f.yaw)
        let u = abs((x - f.x) * c - (z - f.z) * s), v = abs((z - f.z) * c + (x - f.x) * s)
        let k = min(1, u / f.half)
        return min(f.half + 0.31 - u, f.beam * pow(1 - k * k, 0.66) + 0.34 - v)
    }

    /// Room for something wider than a swimmer.
    func canFloat(_ x: Double, _ z: Double) -> Bool {
        deck(x, z) == nil && !occupied(x, z) && !hulls.contains { abs(x - $0.x) < 5.8 && abs(z - $0.z) < 5.8 && inset($0, x, z) > -0.16 }
    }

    /// The boat beside a swimmer, less than 4.3 m from its side.
    func nearestHull(_ p: Vec2) -> Int? {
        var best = -4.3, found: Int?
        for (i, f) in hulls.enumerated() where abs(p.x - f.x) <= 10 && abs(p.z - f.z) <= 10 {
            let d = inset(f, p.x, p.z)
            if d > best { (best, found) = (d, i) }
        }
        return found
    }

    /// Moving away from a hull is always allowed.
    func hull(_ x: Double, _ z: Double, from p: Vec2) -> Bool {
        hulls.contains {
            guard abs(x - $0.x) <= 5.5, abs(z - $0.z) <= 5.5 else { return false }
            let depth = inset($0, x, z)
            return depth > 0 && inset($0, p.x, p.z) <= depth
        }
    }

    // MARK: Hands

    func occupied(_ x: Double, _ z: Double) -> Bool { bodies.contains { abs($0.x - x) < $0.hx + $0.hz + 0.3 && contact(x, z, $0, 0.3) != nil } }

    /// A clear span of the edge that a swimmer can pull himself onto.
    func ledge(_ p: Vec2, _ y: Double, _ heading: Double, busy: (Double, Double) -> Bool) -> Grip? {
        if y > 0.04 || deck(p.x, p.z) != nil { return nil }
        var best = 1.64, grip: Grip?
        for d in docks where abs(p.x - d.pier.x) <= d.pier.length + 2 && abs(p.z - d.pier.z) <= d.pier.length + 2 {
            if let pick = hold(d, p, y, heading, best, busy) { best = pick.score; grip = pick.grip }
        }
        return grip
    }

    /// Projection onto a swept capsule, in coordinates along and across the pier.
    private static func crosses(_ u: Double, _ v: Double, _ f: Double, _ l: Double, _ x: Double, _ z: Double, _ r: Double) -> Bool {
        let a = f - u, b = l - v, d = a * a + b * b
        let k = clamp(((x - u) * a + (z - v) * b) / (d == 0 ? 1 : d))
        return pow(u + k * a - x, 2) + pow(v + k * b - z, 2) < r * r
    }

    private static func lip(_ posts: [Post], _ u: Double, _ floor: Double) -> Double {
        for i in 1..<max(1, posts.count) {
            let a = posts[i - 1], b = posts[i]
            if b.sag == 0 || u < a.u || u > b.u { continue }
            let k = (u - a.u) / (b.u - a.u)
            return a.line + (b.line - a.line) * k - 4 * k * (1 - k) * b.sag + 0.022
        }
        return floor + 0.088
    }

    private func hold(_ d: Dock, _ p: Vec2, _ y: Double, _ heading: Double, _ limit: Double, _ busy: (Double, Double) -> Bool) -> (grip: Grip, score: Double)? {
        let postMargin = 0.665, end = d.pier.length, half = d.pier.half
        let u = p.z - d.pier.z, v = p.x - d.pier.x
        if u < 2 || u > end + 1.25 || abs(v) > half + 1.25 { return nil }
        let front = u >= end - 0.05 && u - end >= abs(v) - half
        if !front && abs(v) < half - 0.055 { return nil }
        let side: Double = v < 0 ? -1 : 1, posts = d.posts[side < 0 ? 0 : 1]
        guard let first = posts.first, let last = posts.last else { return nil }
        // Along the pier is +z, across it is +x.
        let angle = front ? 0 : side < 0 ? Double.pi / 2 : -Double.pi / 2
        let cost = 0.13 * (1 - cos(angle - heading))
        var best = limit, grip: Grip?
        func attempt(_ along: Double) {
            let f = front ? end : clamp(along, 1.5, end - 0.62)
            let rail = f < first.u - 0.13 ? side * half : last.v
            let l = front ? clamp(along, -half + 0.72, half - 0.72) : rail
            let gap = hypot(f - u, l - v), score = gap + cost
            if score >= best || gap > 1.14 { return }
            let reach = min(Motion.climbReach, gap), x = f + (front ? reach : 0), z = l + (front ? 0 : reach * side)
            for (i, pole) in posts.enumerated() where abs(pole.u - f) <= 1.7 {
                if front ? i == posts.count - 1 && abs(pole.v - l) < postMargin - 1e-5 : abs(pole.u - f) < postMargin - 1e-5 { return }
                // The piles lean outwards below the water, so both ends are tested.
                if Self.crosses(u, v, x, z, pole.u, pole.v, bodyRadius + 0.135) || Self.crosses(u, v, x, z, pole.u, pole.v + 0.095 * side, bodyRadius + 0.131) { return }
            }
            func point(_ u: Double, _ v: Double) -> Vec2 { Vec2(d.pier.x + v, d.pier.z + u) }
            let q = point(front ? f - 0.69 : f, front ? l : side * (half - 0.67))
            guard let floor = deck(q.x, q.z), floor - y >= 0.15, !busy(q.x, q.z), !occupied(q.x, q.z) else { return }
            let top = front ? floor + 0.153 : Self.lip(posts, f, floor)
            grip = Grip(point: q, edge: point(f, l), top: top, floor: floor, heading: angle, alignment: max(0, hypot(x - u, z - v) * 0.42 - 0.04))
            best = score
        }
        let along = front ? v : u
        attempt(along)
        if grip == nil {
            if !front { for pole in posts where abs(u - pole.u) < 1.66 { attempt(pole.u - postMargin); attempt(pole.u + postMargin) } }
            for offset in [0.34, -0.34, 0.62, -0.62, 0.96, -0.96, 1.1, -1.1] { attempt(along + offset) }
        }
        guard var found = grip else { return nil }
        // Hands find the basalt cap, not the taller timber rail.
        let cap = footing(found.edge.x, found.edge.z)
        if cap > found.floor + 0.03 { found.top = cap }
        return (found, best)
    }
}

/// Pulling himself onto the dry-stone walls of the courtyards: port of `ledge` in src/traversal-stone.ts. The pass on one
/// hand over them is in StoneVault.swift.
public struct StoneWalls {
    private static let facing = cos(24 * Double.pi / 180), reach = 0.615, rises = 0.6...1.6
    /// A man leaps half a metre, so his hands begin where his leap ends.
    private static let reachable = 0.44...1.6
    let walls: [Obstacle]

    /// The pass over a wall asks whether anything else stands in its lane, so each wall must be the very object of the physics.
    init(_ walls: [Obstacle], in physics: VillagePhysics) {
        self.walls = walls.filter { $0.hx >= 0.4 && $0.hz >= 0.195 && $0.top > $0.bottom }.map { w in
            physics.solids(at: w.x, w.z).first { o in
                abs(o.x - w.x) + abs(o.z - w.z) < 1e-3 && abs(o.hx - w.hx) + abs(o.hz - w.hz) < 1e-3 && abs(o.rot - w.rot) + abs(o.top - w.top) < 1e-3
            } ?? w
        }
    }

    func ledge(_ physics: VillagePhysics, _ p: Vec2, _ y: Double, _ heading: Double, _ drive: Drive, _ speed: Double, busy: (Double, Double) -> Bool) -> Grip? {
        if y < 0 || drive.run || drive.loaded || speed > 1.28 { return nil }
        let rises = drive.hasWeight ? Self.reachable : Self.rises
        search: for b in walls {
            let radius = b.hx + b.hz + Self.reach
            if abs(p.x - b.x) > radius || abs(p.z - b.z) > radius { continue }
            let top = b.top, rise = top - y
            if !rises.contains(rise) || b.bottom > y + 0.24 { continue }
            let c = cos(b.rot), s = sin(b.rot), across = (p.x - b.x) * c - (p.z - b.z) * s, out = (p.x - b.x) * s + (p.z - b.z) * c
            let gap = abs(out) - b.hz
            // Two hands 51 cm apart, with room for the palms and the nearer elbow.
            if gap < bodyRadius - 0.001 || gap > Self.reach || abs(across) > b.hx - 0.395 { continue }
            let sign: Double = out > 0 ? -1 : 1, dx = sign * s, dz = sign * c
            let face = atan2(dx, -dz), amount = hypot(drive.x, drive.z)
            if cos(face - heading) < Self.facing || amount > 0.08 && drive.x * dx + drive.z * dz < amount * 0.79 { continue }
            func step(_ d: Double) -> Vec2 { Vec2(p.x + dx * d, p.z + dz * d) }
            let inside = min(0.46, b.hz - 0.03), point = step(gap + inside)
            if abs(physics.supportAt(p.x, p.z, feetY: y, grounded: false) - y) > 0.028 || physics.home(at: p) != nil
                || physics.blocked(p.x, p.z, radius: bodyRadius - 0.002) || busy(p.x, p.z) { continue }
            let advance = gap - bodyRadius - 0.004
            if advance > 0 && distance(physics.moveBody(p, dx: dx * advance, dz: dz * advance, feetY: y, grounded: true, other: busy), step(advance)) > 0.001 { continue }
            if physics.home(at: point) != nil || abs(physics.supportAt(point.x, point.z, feetY: top, grounded: false) - top) > 0.001 { continue }
            // The whole body crosses the crest, also past what only stops the hero.
            if distance(physics.moveBody(p, dx: point.x - p.x, dz: point.z - p.z, feetY: top, grounded: false, other: busy), point) > 0.0001 { continue }
            for d in [0, gap * 0.5, gap, gap + inside] {
                let q = step(d)
                if physics.ceilingAt(q.x, q.z, feetY: top) < top + bodyHeight + 0.085
                    || physics.ray(Point3(q, y: top + 0.332), Point3(q, y: top + bodyHeight - 0.24), radius: 0.326) < 1 { continue search }
            }
            // A narrow wall is only useful if the far side has a dry way down.
            if b.hz < 0.36 {
                let back = step(gap + 2 * b.hz + bodyRadius + 0.15), floor = physics.heightAt(back.x, back.z)
                if floor < 0 || top - floor > Self.rises.upperBound || floor > top || physics.home(at: back) != nil || physics.blocked(back.x, back.z)
                    || physics.supportAt(back.x, back.z, feetY: top, grounded: false) > floor + 0.04
                    || physics.ceilingAt(back.x, back.z, feetY: floor) < floor + bodyHeight || busy(back.x, back.z) { continue }
            }
            var grip = Grip(point: point, edge: step(gap), top: top, floor: top, heading: face)
            grip.stone = true
            grip.rise = rise
            return grip
        }
        return nil
    }
}
