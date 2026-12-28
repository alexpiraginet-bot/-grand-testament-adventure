// The edge of a pier as hands and feet meet it: port of src/pier-grip.ts. The village has its two piers in Quay.swift, the ports of
// the region have theirs here. A rope between two posts stops him; where none hangs, beside the boat and at the end, nothing does,
// and he falls into the lake.
import Foundation

struct PierDock {
    struct Post { let u, v, line, sag: Double }
    /// The boarding plank, a wall while it is raised.
    struct Plank { let u, v, radius: Double }

    /// The entrance, the way out over the water and what lies to the right of it.
    let origin, forward, right: Vec2
    let end, half: Double
    /// What the hands find above the boards at the end and at the side, and how far the posts lean outwards under water.
    let lip, curb, lean: Double
    let posts: [[Post]]
    var plank: Plank?

    func point(_ u: Double, _ v: Double) -> Vec2 { Vec2(origin.x + u * forward.x + v * right.x, origin.z + u * forward.z + v * right.z) }

    /// Projection onto a swept capsule, in coordinates along and across the pier.
    private static func crosses(_ u: Double, _ v: Double, _ f: Double, _ l: Double, _ x: Double, _ z: Double, _ r: Double) -> Bool {
        let a = f - u, b = l - v, d = a * a + b * b
        let k = clamp(((x - u) * a + (z - v) * b) / (d == 0 ? 1 : d))
        return pow(u + k * a - x, 2) + pow(v + k * b - z, 2) < r * r
    }

    private func rope(_ posts: [Post], _ u: Double, _ floor: Double) -> Double {
        for i in 1..<max(1, posts.count) {
            let a = posts[i - 1], b = posts[i]
            if b.sag == 0 || u < a.u || u > b.u { continue }
            let k = (u - a.u) / (b.u - a.u)
            return a.line + (b.line - a.line) * k - 4 * k * (1 - k) * b.sag + 0.022
        }
        return floor + curb
    }

    /// A clear span of the edge that a swimmer can pull himself onto, nearer than `limit`.
    func hold(_ p: Vec2, _ y: Double, _ heading: Double, _ limit: Double, raised: Bool = false, deck: (Double, Double) -> Double?, busy: (Double, Double) -> Bool) -> (grip: Grip, score: Double)? {
        let postMargin = 0.665, plankMargin = 0.57, dx = p.x - origin.x, dz = p.z - origin.z
        let u = dx * forward.x + dz * forward.z, v = dx * right.x + dz * right.z
        if u < 2 || u > end + 1.25 || abs(v) > half + 1.25 { return nil }
        let front = u >= end - 0.05 && u - end >= abs(v) - half
        if !front && abs(v) < half - 0.055 { return nil }
        let side: Double = v < 0 ? -1 : 1, posts = posts[side < 0 ? 0 : 1], board = raised ? plank : nil
        guard let first = posts.first, let last = posts.last else { return nil }
        let angle = front ? atan2(-forward.x, forward.z) : atan2(-side * right.x, side * right.z)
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
                // Leaning piles are tested at both ends.
                if Self.crosses(u, v, x, z, pole.u, pole.v, bodyRadius + (lean > 0 ? 0.135 : 0.125)) { return }
                if lean > 0, Self.crosses(u, v, x, z, pole.u, pole.v + lean * side, bodyRadius + 0.131) { return }
            }
            if let b = board {
                let inWay = front ? abs(l - b.v) < 0.43 && abs(f - b.u) < 1.52 : abs(f - b.u) < b.radius + plankMargin - 1e-5 && abs(l - b.v) < 1
                if inWay { return }
            }
            let q = point(front ? f - 0.69 : f, front ? l : side * (half - 0.67))
            guard let floor = deck(q.x, q.z), floor - y >= 0.15, !busy(q.x, q.z) else { return }
            let top = front ? floor + lip : rope(posts, f, floor)
            grip = Grip(point: q, edge: point(f, l), top: top, floor: floor, heading: angle, alignment: max(0, hypot(x - u, z - v) * 0.42 - 0.04))
            best = score
        }
        let along = front ? v : u
        attempt(along)
        if grip == nil {
            if !front {
                for pole in posts where abs(u - pole.u) < 1.66 { attempt(pole.u - postMargin); attempt(pole.u + postMargin) }
                if let b = board { attempt(b.u - b.radius - plankMargin); attempt(b.u + b.radius + plankMargin) }
            }
            for offset in [0.34, -0.34, 0.62, -0.62, 0.96, -0.96, 1.1, -1.1] { attempt(along + offset) }
        }
        return grip.map { ($0, best) }
    }
}

extension RegionalPort {
    /// The posts and ropes of a pier of the region, as they are drawn: the last bay on the side of the boat has no rope.
    var dock: PierDock {
        let end = length + Self.end - 0.14, half = Self.width / 2, n = Int(((end + 0.14) / 3.36).rounded()), step = (end - 0.28) / Double(n), opening = mooring.u - 1.45
        let posts = [-1.0, 1].map { side in
            (0...n).map { i -> PierDock.Post in
                let u = 0.28 + Double(i) * step, isOpen = i == n || side > 0 && i == n - 1, isGap = side < 0 && u - step < opening && u > opening
                return PierDock.Post(u: u, v: side * (half + 0.03), line: top(u) + 0.61, sag: isOpen ? 0 : isGap ? 0.135 : 0.113)
            }
        }
        return PierDock(origin: site.at, forward: forward, right: right, end: end, half: half, lip: 0.118, curb: 0, lean: 0, posts: posts,
                        plank: .init(u: coords(gate.x, gate.z).u, v: 0.83, radius: 0.413))
    }

    /// The posts and the ropes that hang, for the walking body.
    var bodies: [Obstacle] {
        let d = dock, rot = atan2(-forward.z, forward.x)
        func part(_ u: Double, _ v: Double, _ hx: Double, _ hz: Double, _ top: Double) -> Obstacle {
            let p = d.point(u, v)
            return Obstacle(x: p.x, z: p.z, hx: hx, hz: hz, rot: rot, bottom: -2.43, top: top)
        }
        var list: [Obstacle] = []
        for (side, row) in zip([-1.0, 1], d.posts) {
            for (i, p) in row.enumerated() {
                list.append(part(p.u, p.v + side * 0.034, 0.13, 0.154, top(p.u) + (p.sag == 0 && i > 0 ? 0.22 : 0.79)))
                guard i > 0, p.sag > 0 else { continue }
                let from = row[i - 1].u, middle = (from + p.u) / 2
                list.append(part(middle, p.v, (p.u - from) / 2, 0.046, top(middle) + 0.56))
            }
        }
        return list
    }

    /// From the water he does not swim in between the piles; from below the boards he always comes out.
    func shelters(_ x: Double, _ z: Double, from p: Vec2, feet y: Double) -> Bool {
        guard isNear(x, z) else { return false }
        func depth(_ x: Double, _ z: Double) -> (Double, u: Double) {
            let (u, v) = coords(x, z)
            return (min(Self.width / 2 + 0.35 - abs(v), length + Self.end + 0.21 - u), u)
        }
        let d = depth(x, z)
        return d.0 > 0 && d.u > 0 && y + bodyStep < top(d.u) && depth(p.x, p.z).0 <= d.0
    }

    /// The boarding plank stands upright until the boat lies here. Whoever stands where it rises comes out from under it.
    func plankHolds(_ x: Double, _ z: Double, from p: Vec2, feet y: Double) -> Bool {
        guard isNear(x, z), y < 1.258 - 1e-5, y + bodyHeight > 0.53 else { return false }
        let board = coords(gate.x, gate.z)
        func away(_ x: Double, _ z: Double) -> Double {
            let (u, v) = coords(x, z), a = abs(u - board.u) - 0.413, b = abs(v - 0.83) - 0.057
            return hypot(max(0, a), max(0, b)) + min(0, max(a, b))
        }
        let d = away(x, z)
        return d < bodyRadius && d < away(p.x, p.z) - 1e-9
    }
}
