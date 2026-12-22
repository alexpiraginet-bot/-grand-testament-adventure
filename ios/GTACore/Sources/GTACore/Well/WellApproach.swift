// The last steps to the kerb: port of src/well-edge.ts and of the walking controller it shares with the animals
// (startApproach, approachStep and aim in src/pat-approach.ts).
import Foundation

private func turnBetween(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

/// Walks him to an exact spot and turns him to an exact heading with the ordinary controller. Nothing is ever snapped.
struct ExactWalk {
    enum Phase: String, Sendable { case walking, turning, arrived, blocked }
    /// Nothing solid between two points for his body. `tracking` spends part of the reserve on a leg that was already checked.
    typealias Sweep = (_ p: Vec2, _ q: Vec2, _ tracking: Bool) -> Bool
    static let tolerance = 0.0006

    private(set) var path: [Vec2]
    let heading: Double
    private(set) var phase = Phase.walking
    private var index = 1, last: Vec2, pace = 0.0, before = 0.0, braking = true, elapsed = 0.0, stalled = 0.0

    init(path: [Vec2], heading: Double) { self.path = path; self.heading = heading; last = path[0] }

    /// What the stick would say in this frame, or nil when the walk is over: only `arrived` means that he is there.
    mutating func step(_ hero: Walker, _ dt: Double, free: Sweep, replan: () -> ExactWalk?, valid: () -> Bool) -> Drive? {
        if phase == .arrived || phase == .blocked { return nil }
        guard dt > 0, dt.isFinite else { return Drive() }
        let p = hero.pos, h = min(dt, 0.25)
        var goal: Vec2 { path[path.count - 1] }
        func fail() -> Drive? { phase = .blocked; return nil }
        elapsed += h
        if elapsed > 8 || !hero.heading.isFinite || !valid() || !free(goal, goal, false) { return fail() }
        let moved = distance(p, last)
        last = p
        if braking {
            // He may have asked in mid-stride: first he stops, then the way starts from where he really is.
            if before == 0 || moved > 0.0001 { before = h; return Drive() }
            if distance(p, path[0]) > Self.tolerance {
                guard var next = replan() else { return fail() }
                next.elapsed = elapsed
                self = next
            }
            braking = false
        }
        stalled = pace > 0.03 && moved < before * pace * 0.15 ? stalled + before : 0
        if stalled > 0.40 { return fail() }
        let speed = max(pace, before != 0 ? moved / before : 0)
        before = h
        let finish = distance(p, goal) <= Self.tolerance
        guard let target = finish ? p : aim(p, free), finish || distance(p, target) >= Self.tolerance else { return fail() }
        phase = finish ? .turning : .walking
        let turn = turnBetween((finish ? heading : atan2(target.x - p.x, p.z - target.z)) - hero.heading)
        if finish && abs(turn) <= 0.001 && pace == 0 && moved < 0.0001 {
            if !free(p, goal, false) { return fail() }
            phase = .arrived
            return nil
        }
        // The controller turns by an exponential gain: undo it, so that what one sees never turns faster than 4.6 rad/s.
        let limit = 4.6 * h / (1 - exp(-15.5 * h)), yaw = hero.heading + clamp(turn, -limit, limit), d = distance(p, target)
        var next = min(1.38, pace + 4.4 * h, (7.6 * d).squareRoot(), d / h)
        let fastest = max(speed, next), reserve = fastest * fastest / 48, x = sin(yaw), z = -cos(yaw)
        if abs(turn) > limit {
            next = pace != 0 && d > 0.08 && abs(turn) < 1.25 ? min(next, max(0.36, speed - h * 4.5)) : 0
            let ahead = next * h + reserve
            if next != 0 && !free(p, Vec2(p.x + x * ahead, p.z + z * ahead), false) { next = 0 }
        }
        pace = finish ? 0 : min(next, max(0, (d - reserve) * 0.99 / h))
        return Drive(x: x, z: z, walkSpeed: pace)
    }

    /// Looks into the next leg and cuts the corner only where the whole chord is free.
    private mutating func aim(_ p: Vec2, _ free: Sweep) -> Vec2? {
        while index + 1 < path.count {
            let b = path[index], c = path[index + 1], d = distance(p, b), dx = c.x - b.x, dz = c.z - b.z
            let length = distance(b, c), span = length == 0 ? 1 : length
            let along = max(0, ((p.x - b.x) * dx + (p.z - b.z) * dz) / span)
            if d > 0.36 && along <= 0 { break }
            if (d < 0.095 || along > 0) && free(p, c, false) { index += 1; continue }
            let across = max(0, d * d - along * along).squareRoot(), t = min(1, (max(0, 0.36 - across) + along) / span)
            func at(_ u: Double) -> Vec2 { Vec2(b.x + dx * u, b.z + dz * u) }
            if free(p, at(t), false) { return at(t) }
            if !free(p, b, true) { return nil }
            var low = 0.0, high = t
            for _ in 0..<5 {
                let mid = (low + high) / 2
                if free(p, at(mid), false) { low = mid } else { high = mid }
            }
            if distance(p, at(low)) < 0.005 && free(p, c, true) { index += 1; return c }
            return at(low)
        }
        return free(p, path[index], true) ? path[index] : nil
    }
}

/// Swept body against a rectangle (`npcCrossesBox` in src/npc-navigation.ts).
private func crosses(_ a: Vec2, _ b: Vec2, _ box: Obstacle, _ radius: Double) -> Bool {
    let p = localPoint(box, a.x, a.z), q = localPoint(box, b.x, b.z)
    var near = 0.0, far = 1.0
    for (start, delta, limit) in [(p.x, q.x - p.x, box.hx + radius), (p.z, q.z - p.z, box.hz + radius)] {
        if abs(delta) < 1e-12 {
            if abs(start) > limit { return false }
            continue
        }
        let t1 = (-limit - start) / delta, t2 = (limit - start) / delta
        near = max(near, min(t1, t2)); far = min(far, max(t1, t2))
        if near > far { return false }
    }
    return true
}

/// From within reach of the well to the place where he stands to draw, on one side or the other.
struct WellPlan {
    typealias Clear = (_ p: Vec2, _ q: Vec2) -> Bool
    /// Distance from the middle of the well to his feet.
    static let edge = 1.185
    let station: Station
    let goal: Vec2
    /// 1 in front, -1 behind.
    let side: Double
    private(set) var walk: ExactWalk

    /// `clear` has to sweep dry ground, the village and everybody else.
    init?(from hero: Vec2, to s: Station, clear: Clear) {
        guard Self.near(s, hero), Self.open(s, hero, hero, clear) else { return nil }
        let front = buildingPoint(s, 0, Self.edge), back = buildingPoint(s, 0, -Self.edge)
        var goals = [front, back].filter { Self.open(s, $0, $0, clear) }
        if goals.count == 2, squared(goals[1], hero) < squared(goals[0], hero) { goals.reverse() }
        if goals.isEmpty { return nil }
        let direct = goals.first { Self.open(s, hero, $0, clear) }
        guard let path = direct.map({ [hero, $0] }) ?? Self.around(s, hero, goals, clear, wide: false)
                ?? Self.around(s, hero, goals, clear, wide: true) else { return nil }
        station = s
        goal = path[path.count - 1]
        side = goal == front ? 1 : -1
        walk = ExactWalk(path: path, heading: -s.rot - (side < 0 ? .pi : 0))
    }

    var phase: ExactWalk.Phase { walk.phase }

    mutating func step(_ hero: Walker, _ dt: Double, clear: Clear) -> Drive? {
        let s = station
        var other: WellPlan?
        let drive = walk.step(hero, dt, free: { Self.open(s, $0, $1, clear, tracking: $2) },
                              replan: { other = WellPlan(from: hero.pos, to: s, clear: clear); return other?.walk },
                              valid: { Self.near(s, hero.pos) })
        if let other {
            let now = walk
            self = other
            walk = now
        }
        return drive
    }

    /// Reach counts from the stone and not from the middle of the pail.
    private static func near(_ s: Station, _ p: Vec2) -> Bool {
        guard s.kind == .well, let b = s.colliders.first, (s.y + s.rot + s.x + s.z + p.x + p.z).isFinite else { return false }
        let q = localPoint(b, p.x, p.z)
        return hypot(max(0, abs(q.x) - b.hx), max(0, abs(q.z) - b.hz)) <= ActionTarget.reach(.act) + 1e-8
    }

    /// His round body against a post or the stone, round corners included.
    private static func passes(_ p: Vec2, _ q: Vec2, _ b: Obstacle, _ margin: Double) -> Bool {
        if !crosses(p, q, b, bodyRadius + margin) { return true }
        if contact(p.x, p.z, b, bodyRadius) != nil || contact(q.x, q.z, b, bodyRadius) != nil { return false }
        if p == q { return true }
        if crosses(p, q, b, 0) { return false }
        for x in [-b.hx, b.hx] { for z in [-b.hz, b.hz] {
            let c = buildingPoint(b, x, z), reach = bodyRadius + margin
            if segmentDistance2(c, p, q) < min(reach * reach, squared(p, c), squared(q, c)) - 1e-10 { return false }
        } }
        return true
    }

    private static func open(_ s: Station, _ p: Vec2, _ q: Vec2, _ clear: Clear, tracking: Bool = false) -> Bool {
        s.colliders.allSatisfy { passes(p, q, $0, tracking ? 0.008 : 0.012) } && clear(p, q)
    }

    /// The shortest way round the posts and corners. Fewer turns win when the difference is less than a step.
    private static func around(_ s: Station, _ start: Vec2, _ goals: [Vec2], _ clear: Clear, wide: Bool) -> [Vec2]? {
        var points = [start] + goals
        func add(_ x: Double, _ z: Double) {
            let p = buildingPoint(s, x, z)
            if open(s, p, p, clear) { points.append(p) }
        }
        for i in [1.0, -1] {
            add(1.3 * i, 0)
            if wide { add(1.9 * i, 0); add(0, 1.96 * i) }
            for j in [1.0, -1] {
                add(1.22 * i, 1.19 * j); add(1.045 * i, 1.19 * j); add(1.185 * i, 0.998 * j)
                if wide {
                    add(1.145 * i, 0.935 * j); add(1.30 * i, 0.40 * j); add(1.6 * i, 0.232 * j)
                    add(1.62 * i, 1.7 * j); add(0.69 * i, 1.85 * j); add(1.85 * i, 0.61 * j)
                }
            }
        }
        var cost = points.map { _ in Double.infinity }, parent = points.map { _ in -1 }, closed = points.map { _ in false }
        let left = points.map { p in goals.map { squared(p, $0).squareRoot() }.min()! }
        cost[0] = 0
        while true {
            var i = -1, best = 6.3
            for j in points.indices where !closed[j] && cost[j] + left[j] < best { i = j; best = cost[j] + left[j] }
            if i < 0 { return nil }
            if i > 0 && i <= goals.count {
                var path: [Vec2] = []
                while i >= 0 { path.append(points[i]); i = parent[i] }
                return path.reversed()
            }
            closed[i] = true
            for j in points.indices.dropFirst() where !closed[j] {
                let total = cost[i] + squared(points[i], points[j]).squareRoot() + 0.03
                if total >= cost[j] || total + left[j] >= 6.3 || !open(s, points[i], points[j], clear) { continue }
                cost[j] = total
                parent[j] = i
            }
        }
    }
}

extension VillagePhysics {
    /// Dry and almost level ground, free of walls, for the last steps to something at height `y` and for the release: the first half
    /// of the question that src/main.ts asks for `WellDraw.World.clear`. `taken` adds people (radius 0.306), piers and quays.
    public func levelGround(_ p: Vec2, _ q: Vec2, y level: Double, taken: (_ x: Double, _ z: Double) -> Bool) -> Bool {
        let n = max(1, Int((distance(p, q) / 0.085).rounded(.up)))
        var last = heightAt(p.x, p.z)
        for i in 0...n {
            let k = Double(i), x = p.x + (q.x - p.x) * k / Double(n), z = p.z + (q.z - p.z) * k / Double(n), y = heightAt(x, z)
            if y < 0.25 || abs(y - last) > 0.032 || abs(y - level) > ActionTarget.rise || terrain.slopeAt(x, z) > 0.26 { return false }
            if blocked(x, z) || home(at: Vec2(x, z)) != nil || taken(x, z) { return false }
            last = y
        }
        return true
    }
}
