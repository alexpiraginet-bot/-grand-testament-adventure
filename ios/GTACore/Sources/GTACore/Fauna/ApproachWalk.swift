// Walks the hero to a mark beside something and turns him to it: port of src/pat-approach.ts.
import Foundation

/// It only orders steps. `Traversal` moves the body, so walls and slopes keep their say.
struct ApproachWalk {
    enum Phase { case walking, turning, arrived, blocked }
    typealias Clear = (_ from: Vec2, _ to: Vec2) -> Bool
    /// `tracking` allows for the last millimetres of a leg that was already checked.
    typealias Sweep = (_ from: Vec2, _ to: Vec2, _ tracking: Bool) -> Bool
    private static let tolerance = 0.0006, turnTolerance = 0.001

    private(set) var path: [Vec2], heading: Double
    /// To the right of the animal 1, to its left -1.
    private(set) var side: Double
    private(set) var phase = Phase.walking
    private var index = 1, last: Vec2, pace = 0.0, dt = 0.0, isBraking = true, elapsed = 0.0, stalled = 0.0

    init(path: [Vec2], heading: Double, side: Double) { (self.path, self.heading, self.side, last) = (path, heading, side, path[0]) }

    /// The drive of this frame, nil at the end: then `phase` says how it ended.
    mutating func step(_ hero: Walker, _ delta: Double, free: Sweep, replan: () -> ApproachWalk?, isValid: (ApproachWalk) -> Bool) -> Drive? {
        if phase == .arrived || phase == .blocked { return nil }
        guard delta > 0, delta.isFinite else { return Drive() }
        let p = hero.pos, goal = path.last!, h = min(delta, 0.25)
        elapsed += h
        if elapsed > 8 || !hero.heading.isFinite || !isValid(self) || !free(goal, goal, false) { phase = .blocked; return nil }
        let moved = distance(p, last)
        last = p
        if isBraking {
            // He may have been in mid-stride: first he comes to rest, then the way starts from there.
            if dt == 0 || moved > 0.0001 { dt = h; return Drive() }
            if distance(p, path[0]) > Self.tolerance {
                guard var next = replan() else { phase = .blocked; return nil }
                next.elapsed = elapsed
                self = next
            }
            isBraking = false
        }
        stalled = pace > 0.03 && moved < dt * pace * 0.15 ? stalled + dt : 0
        if stalled > 0.40 { phase = .blocked; return nil }
        let speed = max(pace, dt != 0 ? moved / dt : 0)
        dt = h
        let isThere = distance(p, path.last!) <= Self.tolerance
        guard let target = isThere ? p : aim(p, free), isThere || distance(p, target) >= Self.tolerance else { phase = .blocked; return nil }
        phase = isThere ? .turning : .walking
        let turn = turnBetween(hero.heading, isThere ? heading : atan2(target.x - p.x, p.z - target.z))
        if isThere && abs(turn) <= Self.turnTolerance && pace == 0 && moved < 0.0001 {
            phase = free(p, path.last!, false) ? .arrived : .blocked
            return nil
        }
        // The exponential turn of the walk, undone, so that the visible turn has a limit.
        let limit = 4.6 * h / (1 - exp(-15.5 * h)), way = hero.heading + clamp(turn, -limit, limit), d = distance(p, target)
        var next = min(1.38, pace + 4.4 * h, (7.6 * d).squareRoot(), d / h)
        // Room to stop at 24 m/s².
        let fastest = max(speed, next), reserve = fastest * fastest / 48, x = sin(way), z = -cos(way)
        if abs(turn) > limit {
            next = pace != 0 && d > 0.08 && abs(turn) < 1.25 ? min(next, max(0.36, speed - h * 4.5)) : 0
            let ahead = next * h + reserve
            if next != 0 && !free(p, Vec2(p.x + x * ahead, p.z + z * ahead), false) { next = 0 }
        }
        pace = isThere ? 0 : min(next, max(0, (d - reserve) * 0.99 / h))
        return Drive(x: x, z: z, walkSpeed: pace)
    }

    /// Looks ahead into the next leg and cuts the corner only where the whole chord is free.
    private mutating func aim(_ p: Vec2, _ free: Sweep) -> Vec2? {
        while index + 1 < path.count {
            let b = path[index], c = path[index + 1], d = distance(p, b), dx = c.x - b.x, dz = c.z - b.z
            let length = distance(b, c), span = length == 0 ? 1 : length
            let along = max(0, ((p.x - b.x) * dx + (p.z - b.z) * dz) / span)
            if d > 0.36 && along <= 0 { break }
            if (d < 0.095 || along > 0) && free(p, c, false) { index += 1; continue }
            let cross = max(0, d * d - along * along).squareRoot(), t = min(1, (max(0, 0.36 - cross) + along) / span)
            let q = Vec2(b.x + dx * t, b.z + dz * t)
            if free(p, q, false) { return q }
            guard free(p, b, true) else { return nil }
            var lo = 0.0, hi = t
            for _ in 0..<5 {
                let mid = (lo + hi) / 2
                if free(p, Vec2(b.x + dx * mid, b.z + dz * mid), false) { lo = mid } else { hi = mid }
            }
            let lead = Vec2(b.x + dx * lo, b.z + dz * lo)
            if distance(p, lead) < 0.005 && free(p, c, true) { index += 1; return c }
            return lead
        }
        let q = path[index]
        return free(p, q, true) ? q : nil
    }

    // MARK: To the neck of a donkey

    private static func point(_ a: Animal, _ x: Double, _ z: Double) -> Vec2 {
        let c = cos(a.heading), s = sin(a.heading)
        return Vec2(a.pos.x + c * x - s * z, a.pos.z + s * x + c * z)
    }

    /// Beside the base of the neck, always at the length of his arm. On a slope the neck leans away from the hooves.
    static func neck(_ a: Animal, side: Double) -> (at: Vec2, heading: Double) {
        let pitch = a.incline.pitch, roll = a.incline.roll, height = 0.98 * cos(roll) + (side < 0 ? -0.06 : 0.13) * sin(roll)
        let x = side * (0.408 + 0.24 * a.scale) - 0.98 * a.scale * sin(roll), z = a.scale * (-0.31 * cos(pitch) + height * sin(pitch))
        let heading = a.heading - side * .pi / 2, base = point(a, x, z)
        if roll == 0 && pitch == 0 { return (base, heading) }
        var body = AnimalBody(a)
        body.drinks = false
        let extra = clamp((0.012 - body.gap(base)) * 1.1, 0, 0.02)
        return (extra > 0 ? point(a, x + side * extra, z) : base, heading)
    }

    private static func isOpen(_ body: AnimalBody, _ p: Vec2, _ q: Vec2, _ clear: Clear, _ tracking: Bool = false) -> Bool {
        let pad = min(0.01, body.gap(p), body.gap(q)) * (tracking ? 0.8 : 1)
        return pad >= -1e-7 && body.sweep(p, q) >= pad - 1e-7 && clear(p, q)
    }

    /// `clear` answers for the world and for everybody else; the donkey itself is tested here.
    static func toNeck(of a: Animal, from start: Vec2, clear: Clear) -> ApproachWalk? {
        let body = AnimalBody(a)
        guard distance(a.pos, start) <= 2.5, body.gap(start) >= -1e-7, clear(start, start) else { return nil }
        let marks = [-1.0, 1.0].map { (side: $0, mark: neck(a, side: $0)) }.filter { body.gap($0.mark.at) >= 0 && clear($0.mark.at, $0.mark.at) }
        // Sorting must keep the left one first when both are as near.
        let goals = marks.enumerated().sorted { (distance(start, $0.element.mark.at), $0.offset) < (distance(start, $1.element.mark.at), $1.offset) }.map(\.element)
        if goals.isEmpty { return nil }
        if let g = goals.first(where: { isOpen(body, start, $0.mark.at, clear) }) { return ApproachWalk(path: [start, g.mark.at], heading: g.mark.heading, side: g.side) }
        let ends = goals.map(\.mark.at)
        guard let found = around(start, a, body, ends, clear, wide: false) ?? around(start, a, body, ends, clear, wide: true) else { return nil }
        let g = goals[found.goal]
        return ApproachWalk(path: found.path, heading: g.mark.heading, side: g.side)
    }

    mutating func step(to a: Animal, _ hero: Walker, _ dt: Double, clear: Clear) -> Drive? {
        let body = AnimalBody(a)
        return step(hero, dt, free: { Self.isOpen(body, $0, $1, clear, $2) }, replan: { Self.toNeck(of: a, from: hero.pos, clear: clear) }) { plan in
            let mark = Self.neck(a, side: plan.side)
            return distance(a.pos, hero.pos) <= 2.5 && distance(mark.at, plan.path.last!) <= Self.tolerance
                && abs(turnBetween(plan.heading, mark.heading)) <= Self.turnTolerance
        }
    }

    /// When neither flank is in plain sight: the shortest way over points around the body.
    private static func around(_ p: Vec2, _ a: Animal, _ body: AnimalBody, _ goals: [Vec2], _ clear: Clear, wide: Bool) -> (path: [Vec2], goal: Int)? {
        var points = [p] + goals
        for i in 0..<20 {
            let t = Double(i) * .pi / 10, x = sin(t), z = -cos(t)
            var r = 0.44
            for _ in 0..<5 {
                let gap = body.gap(point(a, x * r, z * r))
                if gap >= 0.092 { break }
                r += 0.1 - gap
            }
            let q = point(a, x * r, z * r), isFree = clear(q, q)
            if isFree { points.append(q) }
            if !isFree || wide {
                let radius = min(2.3, r + (wide ? 0.79 : 0.4)), outer = point(a, x * radius, z * radius)
                if clear(outer, outer) { points.append(outer) }
            }
        }
        var costs = [Double](repeating: .infinity, count: points.count), parent = [Int](repeating: -1, count: points.count)
        var isClosed = [Bool](repeating: false, count: points.count)
        let rest = points.map { q in goals.map { distance(q, $0) }.min()! }
        costs[0] = 0
        while true {
            var i = -1, best = wide ? 5 : 4.6
            for k in points.indices where !isClosed[k] && costs[k] + rest[k] < best { (i, best) = (k, costs[k] + rest[k]) }
            if i == -1 { return nil }
            if i > 0 && i <= goals.count {
                let goal = i - 1
                var way: [Vec2] = []
                while i != -1 { way.append(points[i]); i = parent[i] }
                return (way.reversed(), goal)
            }
            isClosed[i] = true
            for k in points.indices.dropFirst() where !isClosed[k] {
                let score = costs[i] + distance(points[i], points[k]) + 0.04
                if score < costs[k], isOpen(body, points[i], points[k], clear) { (parent[k], costs[k]) = (i, score) }
            }
        }
    }
}
