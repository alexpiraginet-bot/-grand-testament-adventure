// The hero walks behind somebody in their own footsteps: port of src/walk-in-step.ts and src/share-path.ts.
import Foundation

private func range(_ a: Vec2, _ b: Vec2) -> Double { squared(a, b).squareRoot() }
private func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

/// It only says what the stick would say. `clear` sweeps a segment for the hero, without the person he follows.
struct WalkInStep {
    typealias Clear = (Vec2, Vec2) -> Bool
    private struct Mark { var p: Vec2; var s: Double }
    private static let gap = 1.82, fastest = 2.32, patience = 2.7

    private var trail: [Mark] = [], last = Vec2(0, 0), cursor = 0.0, visible = 0.0, previousTime = 0.0
    private var speed = 0.0, yaw = 0.0, pace = 0.0, side = 0.0, until = -Double.infinity, retry = 0.0, held = 0.0, rest = 0.0
    private var stuck = 0.0, apart = 0.0

    init() {}
    init(hero: Vec2, guide: Vec2) {
        guard hero.isKnown, guide.isKnown else { stuck = Self.patience; return }
        apart = range(hero, guide)
        yaw = atan2(guide.x - hero.x, hero.z - guide.z)
        last = hero
        trail = [Mark(p: hero, s: 0), Mark(p: guide, s: apart)]
    }

    var hasArrived: Bool { rest >= 0.1 }
    var isBlocked: Bool { stuck >= Self.patience }

    /// Keeps a turn also between two samples.
    private mutating func record(_ guide: Vec2, _ moved: Double) {
        let a = trail[trail.count - 2], b = trail[trail.count - 1], d = b.s - a.s
        let along = (b.p.x - a.p.x) * (guide.x - b.p.x) + (b.p.z - a.p.z) * (guide.z - b.p.z)
        if d > 0.10 || d > 0.002 && along < 0.997 * d * moved { trail.append(Mark(p: guide, s: b.s + moved)) }
        else { trail[trail.count - 1] = Mark(p: guide, s: a.s + range(a.p, guide)) }
    }

    /// Stays on the present leg unless he really walked a clear chord.
    private mutating func follow(_ hero: Vec2, _ moved: Double) {
        let end = max(visible, cursor + 1.7 * moved)
        var best = Double.infinity, next = cursor
        for (a, b) in zip(trail, trail.dropFirst()) {
            if a.s > end { break }
            let d = b.s - a.s
            if d < 1e-7 { continue }
            let x = (b.p.x - a.p.x) / d, z = (b.p.z - a.p.z) / d
            let u = max(max(0, cursor - a.s), min(min(d, end - a.s), (hero.x - a.p.x) * x + (hero.z - a.p.z) * z))
            let ex = hero.x - a.p.x - u * x, ez = hero.z - a.p.z - u * z, e = ex * ex + ez * ez
            if e < best { best = e; next = a.s + u }
        }
        cursor = max(cursor, next)
        while trail.count > 2 && trail[1].s <= cursor + 1e-6 { trail.removeFirst() }
    }

    private func sample(_ s: Double) -> Vec2 {
        for (a, b) in zip(trail, trail.dropFirst()) where b.s >= s {
            let u = clamp((s - a.s) / max(1e-7, b.s - a.s))
            return Vec2(a.p.x + (b.p.x - a.p.x) * u, a.p.z + (b.p.z - a.p.z) * u)
        }
        return trail[trail.count - 1].p
    }

    /// Somebody may stand on a footprint after the guide has passed: a short way around, checked up to its return.
    private mutating func pass(_ hero: Vec2, _ guide: Vec2, _ end: Double, _ clear: Clear) -> Bool {
        retry = 0.28
        let at = min(cursor + 3.2, end - 0.96), join = sample(at), d = range(hero, join)
        if d < 1.48 || d > 3.8 { return false }
        let x = (join.x - hero.x) / d, z = (join.z - hero.z) / d, first = side == 0 ? 1 : side
        func open(_ a: Vec2, _ b: Vec2) -> Bool { segmentDistance2(guide, a, b) > 0.87 * 0.87 && clear(a, b) }
        for width in [0.58, 0.89, 1.15] {
            for sign in [first, -first] {
                let u = width * sign, t = width < 0.7 ? 0.35 : width < 1 ? 0.08 : -0.17
                let a = Vec2(hero.x + x * t - z * u, hero.z + z * t + x * u)
                if !open(hero, a) { continue }
                var b: Vec2?
                if !open(a, join) {
                    if width < 0.7 { continue }
                    let q = Vec2(join.x - x * t - z * u, join.z - z * t + x * u)
                    if !open(a, q) || !open(q, join) { continue }
                    b = q
                }
                while let m = trail.first, m.s <= at { trail.removeFirst() }
                let k = b.map { at - range($0, join) - range(a, $0) } ?? at - range(a, join)
                cursor = k - range(hero, a)
                visible = cursor
                trail.insert(contentsOf: [Mark(p: hero, s: cursor), Mark(p: a, s: k)] + (b.map { [Mark(p: $0, s: at - range($0, join))] } ?? []) + [Mark(p: join, s: at)], at: 0)
                until = at
                held = 0
                return true
            }
        }
        return false
    }

    /// `destination` is the place at the kerb once the guide is there.
    mutating func step(_ hero: Vec2, _ guide: Vec2, heading facing: Double, _ dt: Double, clear: Clear, destination: Vec2? = nil) -> Drive {
        guard !trail.isEmpty, !isBlocked, !hasArrived, dt > 0, dt.isFinite else { return Drive() }
        let h = min(0.25, dt), observed = previousTime, elapsed = observed == 0 ? h : observed, from = trail[trail.count - 1].p
        previousTime = h
        let travel = range(guide, from), moved = range(hero, last)
        guard hero.isKnown, guide.isKnown, destination?.isKnown ?? true, facing.isFinite, travel <= 0.8, moved <= 1.2 else { stuck = Self.patience; return Drive() }
        apart = range(hero, guide)
        let closing = (guide.x - from.x) * (guide.x - hero.x) + (guide.z - from.z) * (guide.z - hero.z)
        let approaching = closing < -0.16 * elapsed * apart
        if travel > 1e-6 { record(guide, travel) }
        // A neighbour who was facing him has to pass him first. That part is not followed.
        if travel > 0.001 && apart < 1.55 && speed < 0.16 && clear(hero, guide) {
            visible = 0; cursor = 0; until = -.infinity
            trail = [Mark(p: hero, s: 0), Mark(p: guide, s: apart)]
        }
        let prior = cursor
        follow(hero, moved)
        last = hero
        let final = destination.map { range(hero, $0) } ?? .infinity
        if final < 0.16 {
            speed = 0; held = 0; stuck = 0
            rest = moved < elapsed * 0.025 ? rest + observed : 0
            return Drive()
        }
        rest = 0
        let end = trail[trail.count - 1].s, left = end - cursor
        if left > 12 || trail.count > 192 { stuck = Self.patience; return Drive() }
        let rate = min(1.8, travel / elapsed)
        pace += (rate - pace) * (1 - exp(-(rate > pace ? 10 : 17) * h))
        retry = max(0, retry - h)
        if side == 0 && travel > 0.001 { side = (hero.x - guide.x) * cos(facing) + (hero.z - guide.z) * sin(facing) < 0 ? -1 : 1 }
        let lead = min(left, apart + 0.04) - Self.gap
        let goal = destination != nil ? min(1.42, (5.2 * max(0, final - 0.154)).squareRoot()) : clamp(pace + lead * 1.95, 0, Self.fastest)
        if destination == nil && (apart < 1.32 || left < 1.32 || approaching && apart < 2.28 || goal < 0.034 && speed < 0.09) {
            speed = 0; held = 0; stuck = 0
            return Drive()
        }
        let reach = clamp(left - 0.92, 0.15, 1.12), ahead = cursor + reach, start = sample(cursor), target = sample(ahead)
        func open(_ p: Vec2) -> Bool { segmentDistance2(guide, hero, p) > 0.84 * 0.84 && clear(hero, p) }
        visible = cursor
        var point: Vec2?, direct = false
        if let destination, final < 3.2, open(destination) { point = destination; direct = true }
        // Beside the line of the guide where the street is wide, on it in a bend or a narrow place.
        if destination == nil && side != 0 && cursor >= until && range(start, target) > 0.99 * reach {
            let shift = side * 0.34 * min(1, (reach - 0.2) / 0.71) / reach
            let q = Vec2(target.x - (target.z - start.z) * shift, target.z + (target.x - start.x) * shift)
            if open(q) { point = q; visible = ahead }
        }
        if point == nil && !(destination != nil && apart <= 1.33) {
            if open(target) { point = target; visible = ahead } else {
                var lo = cursor, hi = ahead
                for _ in 0..<6 {
                    let at = (lo + hi) * 0.5, q = sample(at)
                    if open(q) { lo = at; point = q; visible = at } else { hi = at }
                }
            }
        }
        let d = point.map { range(hero, $0) } ?? 0, waiting = d < 0.09
        held = waiting ? held + h : 0
        let stopped = speed > 0.09 && (moved < elapsed * 0.045 || destination == nil && cursor - prior < elapsed * 0.025)
        stuck = (destination != nil || apart > 2.05) && (waiting || stopped) ? stuck + h : 0
        if isBlocked { speed = 0; return Drive() }
        if waiting && held > 0.21 && retry == 0 && cursor >= until && left > 2.52 && pass(hero, guide, end, clear) { speed = 0; return Drive() }
        guard let point, d >= 0.019 else { speed = 0; return Drive() }

        // First the turn and then the walk. A speed of zero still lets the controller turn the body.
        let delta = wrap(atan2(point.x - hero.x, hero.z - point.z) - yaw), next = yaw + clamp(delta, -4.35 * h, 4.35 * h)
        let wanted = goal * max(0, cos(clamp(abs(delta) * 1.3, 0, .pi / 2)))
        var room = direct ? d - 0.154 : min(d - 0.018, apart - 1.31)
        let x = sin(next), z = -cos(next)
        if abs(delta) > 4.35 * h && room > 0 {
            let v = min(Self.fastest, speed + 3.1 * h), probe = min(room, v * h + v * v / 9.6 + 0.05)
            if !open(Vec2(hero.x + x * probe, hero.z + z * probe)) {
                let near = probe * 0.42
                room = open(Vec2(hero.x + x * near, hero.z + z * near)) ? near : 0
            }
        }
        yaw = next
        let brake = 4.8 * h, cap = (brake * brake + 9.6 * max(0, room)).squareRoot() - brake
        speed = min(cap, speed + clamp(wanted - speed, -4.8 * h, 3.1 * h))
        return Drive(x: x, z: z, walkSpeed: speed)
    }
}

/// One step out of the way of the guide, diagonally backwards, so that they can pass in front.
struct SideStep {
    private let to, dir: Vec2
    private var time = 0.0

    init?(_ p: Vec2, from guide: Vec2, free: WalkInStep.Clear) {
        let yaw = heading(from: p, to: guide)
        for d in [1, 0.82] {
            for degrees in [120.0, -120, 108, -108, 132, -132, 96, -96] {
                let a = yaw + degrees * .pi / 180, dir = Vec2(sin(a), -cos(a)), to = Vec2(p.x + dir.x * d, p.z + dir.z * d)
                if segmentDistance2(guide, p, to) < 0.64 || !free(p, to) { continue }
                (self.to, self.dir) = (to, dir)
                return
            }
        }
        return nil
    }

    /// Nil when it is done or no longer possible.
    mutating func step(_ p: Vec2, _ guide: Vec2, _ dt: Double, free: WalkInStep.Clear) -> Drive? {
        guard dt > 0, dt.isFinite, time < 1.6, squared(p, to) >= 0.018 * 0.018, segmentDistance2(guide, p, to) >= 0.77 * 0.77, free(p, to) else { return nil }
        let left = (to.x - p.x) * dir.x + (to.z - p.z) * dir.z
        let speed = min(1.35, (7 * max(0, left - 0.01)).squareRoot(), max(0, left / dt))
        time += dt
        return speed > 0.04 ? Drive(x: dir.x, z: dir.z, walkSpeed: speed) : nil
    }
}
