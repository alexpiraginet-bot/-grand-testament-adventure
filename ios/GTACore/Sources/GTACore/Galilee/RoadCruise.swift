// The walk by itself along a route of the map, up to four times as fast between towns: port of src/galilee-cruise.ts.
import Foundation

/// Why the walk by itself is not allowed now. The map and a running walk ask the same.
public func walkingRestriction(visiting: Bool, aboard: Bool, carrying: Bool, delivery: Bool, talking: Bool, leading: Bool) -> String? {
    if !visiting { return "Disponível na exploração livre" }
    if aboard { return "Desembarque para seguir" }
    if delivery { return "Entregue o jarro para seguir" }
    if carrying { return "Apoie o objeto para seguir" }
    if talking { return "Conclua a conversa para seguir" }
    if leading { return "Solte o animal para seguir" }
    return nil
}

public final class RoadCruise {
    public enum Status: String { case idle, moving, arrived, blocked, invalid }

    private static let wait = 1.6, fast = 4.0, minRoute = 200.0, walkIn = 90.0, ramp = 24.0, eps = 1e-6

    /// The plan is made backwards from the end. At constant acceleration the square of the pace is linear in the distance.
    /// `normal` is the distance that he would cover in the same time without haste.
    private struct Key { var remaining, normal, pace: Double }

    public private(set) var status = Status.idle
    /// Metres left.
    public private(set) var remaining = 0.0
    /// How often he has walked around someone.
    public private(set) var passes = 0
    private var path: [Vec2] = [], suffix: [Double] = [], clock: [Key] = []
    private var target = 0, best = 0.0, stalled = 0.0, speed: Double, pending = 0.0, retry = 0.0, initial = 0.0
    private var wide = false

    /// The pace that he does not exceed.
    private let run: Double

    public init(run: Double = Motion.runSpeed) { (self.run, speed) = (run, run) }

    public var isActive: Bool { status == .moving }
    public var isWaiting: Bool { isActive && pending > 0 }
    /// Long enough to be accelerated.
    public var isEligible: Bool { isActive && initial > Self.minRoute && remaining > Self.walkIn }
    public var isAccelerated: Bool { isEligible && !clock.isEmpty }
    public var pace: Double { isAccelerated ? Self.lookup(clock, remaining, \.remaining).pace : 1 }
    public var etaSeconds: Double {
        guard isActive else { return 0 }
        return (isAccelerated ? Self.lookup(clock, remaining, \.remaining).normal : remaining) / speed
    }

    @discardableResult
    public func togglePace() -> Bool {
        clock = isEligible && !isAccelerated ? timetable() : []
        return isAccelerated
    }

    public func cancel() {
        (status, path, suffix, clock) = (.idle, [], [], [])
        (speed, pending, passes, retry, initial, target, remaining, best, stalled, wide) = (run, 0, 0, 0, 0, 0, 0, 0, 0, false)
    }

    /// The first point is normally where he stands. If it is not, that approach obeys the same collisions as the road.
    @discardableResult
    public func start(_ points: [Vec2]) -> Bool {
        cancel()
        status = .invalid
        guard !points.isEmpty else { return false }
        for p in points {
            guard p.isFinite else { return false }
            if path.last.map({ distance($0, p) > Self.eps }) ?? true { path.append(p) }
        }
        if path.count == 1 { status = .arrived; return false }
        measure()
        guard suffix[0].isFinite else { return false }
        (initial, remaining, best, status) = (suffix[0], suffix[0], .infinity, .moving)
        return true
    }

    private func measure() {
        suffix = [Double](repeating: 0, count: path.count)
        for i in (0..<(path.count - 1)).reversed() { suffix[i] = suffix[i + 1] + distance(path[i], path[i + 1]) }
    }

    /// One frame: ends a segment and goes on around the corner. Each displacement, even the last centimetre, comes from `move`.
    public func step(_ pos: Vec2, dt: Double, speed asked: Double, move: CruiseMove, people: [Vec2] = [], yard: YardBlock? = nil) -> Vec2 {
        var p = pos
        guard isActive else { return p }
        guard p.isFinite else { status = .invalid; return p }
        guard dt.isFinite, dt > 0, asked.isFinite, asked > 0 else { return p }
        let seconds = min(0.1, dt)
        speed = min(run, asked)
        let slice = speed * seconds
        var budget = slice
        if isAccelerated {
            let now = Self.lookup(clock, remaining, \.remaining), next = Self.lookup(clock, now.normal - slice, \.normal)
            budget = min(Self.fast * slice, max(slice, remaining - next.remaining))
        }
        for _ in 0..<16 {
            let goal = path[target], gap = distance(p, goal)
            if gap > Self.eps {
                if budget <= 0 { break }
                let d = min(gap, budget, slice), k = d / gap
                let dx = (goal.x - p.x) * k, dz = (goal.z - p.z) * k
                let q = move(p, dx, dz)
                guard q.isFinite, distance(q, p) <= d + Self.eps else { status = .invalid; return p }
                let diverted = hypot(q.x - p.x - dx, q.z - p.z - dz) > Self.eps
                p = q
                budget -= d
                // Time passes also when a wall stops him: the same step is not tried again in this frame.
                if distance(p, goal) > Self.eps {
                    if diverted || budget <= Self.eps { break }
                    continue
                }
            }
            target += 1
            if target == path.count {
                (remaining, status) = (0, .arrived)
                return p
            }
        }
        remaining = distance(p, path[target]) + suffix[target]
        if remaining <= Self.walkIn { clock = [] }
        retry = max(0, retry - seconds)
        // Progress counts, not the distance walked: sliding to and fro before a gate must come to an end.
        if best - remaining >= min(0.08, asked * 0.2) {
            (best, stalled, pending, wide) = (remaining, 0, 0, false)
            return p
        }
        stalled += seconds
        if stalled >= 0.21 && (!people.isEmpty || yard != nil) && retry <= 0 { goAround(p, people, move, yard) }
        if stalled >= (pending > 0 ? 6 : Self.wait) { status = .blocked }
        return p
    }

    private func goAround(_ p: Vec2, _ people: [Vec2], _ move: CruiseMove, _ yard: YardBlock?) {
        let close = people.contains { squared($0, p) < 1.08 * 1.08 } || yard?(p, p, 0.58) == true
        pending = close ? stalled : 0
        retry = 0.34
        guard close else { return }
        guard let detour = PassingPath.find(p, path, next: target, near: people, move: move, wide: wide, yard: yard) else { wide.toggle(); return }
        wide = false
        let fast = isAccelerated
        path = [p] + detour.points + path[detour.join...]
        measure()
        (best, remaining, target, stalled, pending) = (suffix[0], suffix[0], 1, 0, 0)
        passes += 1
        clock = fast ? timetable() : []
    }

    private func timetable() -> [Key] {
        let top = Self.fast * Self.fast, slope = (top - 1) / Self.ramp
        var caps = [(at: Self.walkIn, square: 1.0)]
        var i = path.count - 2
        while i > 0 && suffix[i] < remaining {
            defer { i -= 1 }
            if suffix[i] <= Self.walkIn { continue }
            let a = path[i - 1], b = path[i], c = path[i + 1], u = distance(a, b), v = distance(b, c)
            let turn = (b.x - a.x) / u * ((c.x - b.x) / v) + (b.z - a.z) / u * ((c.z - b.z) / v)
            // Gentle bends keep the full pace; before a right angle or a hairpin he walks, so that camera and stride can follow.
            let pace = max(1, 1 + 4 * turn)
            if pace < Self.fast { caps.append((suffix[i], pace * pace)) }
        }
        caps.append((remaining, 1))
        for i in 1..<caps.count { caps[i].square = min(caps[i].square, caps[i - 1].square + (caps[i].at - caps[i - 1].at) * slope) }
        for i in (0..<(caps.count - 1)).reversed() { caps[i].square = min(caps[i].square, caps[i + 1].square + (caps[i + 1].at - caps[i].at) * slope) }
        var keys = [Key(remaining: Self.walkIn, normal: Self.walkIn, pace: 1)]
        func add(_ at: Double, _ square: Double) {
            let prev = keys[keys.count - 1], pace = square.squareRoot()
            if at <= prev.remaining + Self.eps { return }
            keys.append(Key(remaining: at, normal: prev.normal + 2 * (at - prev.remaining) / (prev.pace + pace), pace: pace))
        }
        for (a, b) in zip(caps, caps.dropFirst()) {
            let peak = min(top, (a.square + b.square + (b.at - a.at) * slope) / 2)
            add(a.at + (peak - a.square) / slope, peak)
            add(b.at - (peak - b.square) / slope, peak)
            add(b.at, b.square)
        }
        return keys
    }

    private static func lookup(_ keys: [Key], _ value: Double, _ axis: KeyPath<Key, Double>) -> Key {
        if value <= walkIn { return Key(remaining: value, normal: value, pace: 1) }
        var lo = 0, hi = keys.count - 1
        let last = keys[hi]
        if value >= last[keyPath: axis] {
            // Also after he slid away from the route.
            let extra = value - last[keyPath: axis]
            return Key(remaining: last.remaining + extra, normal: last.normal + extra, pace: 1)
        }
        while hi - lo > 1 {
            let mid = (hi + lo) / 2
            if keys[mid][keyPath: axis] < value { lo = mid } else { hi = mid }
        }
        let a = keys[lo], b = keys[hi], t = (value - a[keyPath: axis]) / (b[keyPath: axis] - a[keyPath: axis])
        if axis == \Key.normal {
            let pace = a.pace + (b.pace - a.pace) * t
            return Key(remaining: a.remaining + (value - a.normal) * (a.pace + pace) / 2, normal: value, pace: pace)
        }
        let pace = (a.pace * a.pace * (1 - t) + b.pace * b.pace * t).squareRoot()
        return Key(remaining: value, normal: a.normal + 2 * (value - a.remaining) / (a.pace + pace), pace: pace)
    }
}
