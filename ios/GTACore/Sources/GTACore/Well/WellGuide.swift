// The neighbour who shows the way to the well and goes back alone: port of src/guiding-neighbour.ts and of the guide in src/residents.ts.
import Foundation

private func range(_ a: Vec2, _ b: Vec2) -> Double { squared(a, b).squareRoot() }
/// Somebody who already brushes a shoulder may still move away.
private func touches(_ p: Vec2, _ a: Vec2, _ b: Vec2, _ r: Double) -> Bool {
    let gap = r * r, from = squared(a, p), nearest = segmentDistance2(p, a, b)
    return from < gap ? squared(b, p) <= from || nearest < from - 1e-9 : nearest < gap
}

/// `StreetCrowd` owns one. Its walk takes the place of the ordinary errand of one person, who keeps their own route, partner and post.
public final class WellGuide {
    public enum Phase: String, Sendable { case idle, greet, out, wait, there, back }
    public enum Reason: String, Sendable { case arrived, cancelled, blocked, left }
    public enum Wait: String, Sendable { case hero, path }
    /// For the gesture of the guide: seconds in this phase, what the hand points at and whom the eyes look for.
    public struct Pose: Equatable, Sendable { public let phase: Phase; public let t: Double; public let hero, target: Vec2 }

    private static let pace = 1.32, person = 0.745, room = 0.79

    let space: StreetSpace, market: [Station]
    private let bodies: StreetNeighbours, isNear: (Resident) -> Bool
    private var nearby: [Resident] = []
    /// Whom something else leads already.
    var isLed: (Resident) -> Bool = { _ in false }
    public private(set) var actor: Resident?
    private(set) var path: WellPath?
    public private(set) var phase = Phase.idle
    public private(set) var time = 0.0
    public private(set) var waiting: Wait?
    public private(set) var reason: Reason?
    public private(set) var pose: Pose?
    private(set) var travelled = 0.0, reroutes = 0
    private var heroAhead = false, stayUntil = 10.0, stuck = 0.0, retry = 0.0
    private var goals: [Vec2] = [], trail: [Vec2] = []

    init(_ space: StreetSpace, _ bodies: StreetNeighbours, _ market: [Station], isNear: @escaping (Resident) -> Bool) {
        self.space = space; self.bodies = bodies; self.market = market; self.isNear = isNear
    }

    public var well: Station? { path?.well }
    public var isBlockedByHero: Bool { waiting == .path && heroAhead }

    // MARK: Asking

    /// Whether this person could show the way: on foot, with empty hands and nobody waiting for them.
    public func canGuide(_ r: Resident) -> Bool {
        actor == nil && !isLed(r) && r.station == nil && !r.deck && r.partner == nil && r.purpose != .vendor && r.y > 0.06 && cargo(for: r) == nil && market.contains {
            let d = squared(Vec2($0.x, $0.z), r.pos)
            return $0.kind == .well && d >= 16 && d <= 65 * 65
        }
    }

    /// False when no well can be reached now.
    public func lead(_ r: Resident, from hero: Vec2) -> Bool {
        guard isNear(r), canGuide(r), squared(r.pos, hero) <= 6.25, hero.isKnown, !space.blocked(r.pos, hero, vendor: true),
              let path = WellPath(from: r.pos, market, space, avoid: { [unowned self] in self.occupied($0, $1, except: r) }) else { return false }
        (self.path, actor) = (path, r)
        trail = [path.points[0]]
        goals = Array(path.points.dropFirst())
        (travelled, stuck, reroutes, reason) = (0, 0, 0, nil)
        set(.greet)
        r.attention = 0.1; r.speed = 0; r.gesture = .idle; r.reaction = nil; r.passing = nil
        point(r, hero)
        return true
    }

    /// Somebody other than `except` stands on this segment.
    func occupied(_ a: Vec2, _ b: Vec2, except: Resident) -> Bool {
        bodies.collect(Vec2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5), range(a, b) * 0.5 + Self.person, except: except, into: &nearby)
        return nearby.contains { touches($0.pos, a, b, Self.person) }
    }

    /// The hero can follow over this segment.
    public func followClear(_ a: Vec2, _ b: Vec2) -> Bool { actor.map { space.clear(a, b, vendor: true) && !occupied(a, b, except: $0) } ?? false }

    /// He draws water: the neighbour stays a little longer.
    public func stayForWater(_ id: Int) { if phase == .there && well?.id == id { stayUntil = max(stayUntil, time + 7) } }

    public func cancel() { leave(.cancelled) }

    // MARK: Walking

    private func set(_ phase: Phase, _ waiting: Wait? = nil) {
        self.phase = phase; self.waiting = waiting
        time = 0; retry = 0; stayUntil = 10
    }
    private func clear(_ a: Vec2, _ b: Vec2) -> Bool { space.clear(a, b, vendor: true) && space.clear(b, a, vendor: true) }

    private func finish(_ r: Resident) {
        r.speed = 0; r.attention = 0; r.passing = nil
        actor = nil; path = nil; pose = nil; goals = []; trail = []
        set(.idle)
    }
    private func leave(_ why: Reason) {
        guard let r = actor, phase != .back else { return }
        reason = phase == .there ? .arrived : why
        goals = trail.reversed()
        trail = []
        stuck = 0
        pose = nil
        set(.back)
        if goals.count == 1 && squared(r.pos, goals[0]) < 1e-12 { finish(r) }
    }
    private func point(_ r: Resident, _ hero: Vec2) {
        guard phase != .back, phase != .idle, let path else { pose = nil; return }
        pose = Pose(phase: phase, t: time, hero: hero, target: phase == .there ? Vec2(path.well.x, path.well.z) : goals[0])
    }

    /// Joins the way again beyond an obstacle and remembers the change for the way back.
    private func detour(_ r: Resident, _ free: (Vec2, Vec2) -> Bool) -> Bool {
        var origin = r.pos, along = 0.0
        let step = Int(stuck / 0.56) % 2 == 1 ? 0.32 : 0.5
        for (i, to) in goals.enumerated() where along < 6 {
            along += range(origin, to)
            if (along >= 2.55 || i == goals.count - 1) && free(to, to) {
                guard let via = Self.skirt(r.pos, to, step, { free($0, $1) && self.clear($0, $1) }) else { return false }
                if phase != .back { trail.append(r.pos) }
                goals.replaceSubrange(0...i, with: via)
                reroutes += 1
                return true
            }
            origin = to
        }
        return false
    }

    private final class Node {
        let p: Vec2, i, j: Int, cost, score: Double, parent: Node?
        init(_ p: Vec2, _ i: Int, _ j: Int, _ cost: Double, _ score: Double, _ parent: Node?) { self.p = p; self.i = i; self.j = j; self.cost = cost; self.score = score; self.parent = parent }
    }
    /// A small search around something that stands still.
    private static func skirt(_ a: Vec2, _ b: Vec2, _ step: Double, _ clear: (Vec2, Vec2) -> Bool) -> [Vec2]? {
        var costs = [0: 0.0], open = [Node(a, 0, 0, 0, range(a, b), nil)], visits = 0
        while !open.isEmpty && visits < 100 {
            visits += 1
            var k = 0
            for j in 1..<max(1, open.count) where open[j].score < open[k].score { k = j }
            let p = open.remove(at: k)
            if p.cost > costs[p.i + p.j * 32]! { continue }
            if clear(p.p, b) {
                var chain = [b], q = p
                while let parent = q.parent { chain.append(q.p); q = parent }
                chain.reverse()
                var path: [Vec2] = [], last = a, j = 0
                while j < chain.count {
                    while j + 1 < chain.count && clear(last, chain[j + 1]) { j += 1 }
                    last = chain[j]
                    path.append(last)
                    j += 1
                }
                return path
            }
            for u in -1...1 {
                for v in -1...1 {
                    let i = p.i + u, j = p.j + v, key = i + j * 32
                    if i * i + j * j > 64 || u == 0 && v == 0 { continue }
                    let cost = p.cost + step * (u != 0 && v != 0 ? 2.0.squareRoot() : 1)
                    if cost + 1e-8 >= costs[key] ?? .infinity { continue }
                    let q = Vec2(a.x + Double(i) * step, a.z + Double(j) * step)
                    if !clear(p.p, q) { continue }
                    costs[key] = cost
                    open.append(Node(q, i, j, cost, cost + range(q, b), p))
                }
            }
        }
        return nil
    }

    private func turn(_ r: Resident, _ yaw: Double, _ h: Double) {
        let d = yaw - r.heading
        r.heading += clamp(atan2(sin(d), cos(d)), -3.86 * h, 3.86 * h)
    }

    private func step(_ r: Resident, _ hero: Vec2, _ h: Double, _ others: [Companion], _ inLane: Bool) {
        r.time += h; time += h
        retry = max(0, retry - h)
        r.look *= exp(-7 * h)
        r.attention = 0.1; r.gesture = .idle; r.passing = nil
        let gap = range(r.pos, hero), back = phase == .back
        if !back && (!inLane || gap > 12) { return leave(.left) }
        if phase == .greet || phase == .there {
            let there = phase == .there, person = heading(from: r.pos, to: hero), s = path!.well, well = heading(from: r.pos, to: Vec2(s.x, s.z))
            turn(r, there ? well + clamp(0.48 * atan2(sin(person - well), cos(person - well)), -0.85, 0.85) : person, h)
            if there && time >= stayUntil { leave(.arrived) } else if !there && time >= 2.13 { set(.out) }
            return
        }
        if !back && gap > 4.5 && waiting != .hero { set(.wait, .hero) }
        if waiting == .hero {
            r.speed = 0
            turn(r, heading(from: r.pos, to: hero), h)
            if gap <= 2.75 && time >= 0.5 { set(.out) } else if time >= 12 { leave(.left) }
            return
        }
        while let q = goals.first, squared(r.pos, q) < 1e-12 {
            goals.removeFirst()
            if !back { trail.append(q) }
        }
        guard let q = goals.first else {
            r.speed = 0
            if back { finish(r) } else { set(.there) }
            return
        }
        let free = { [self] (a: Vec2, b: Vec2) -> Bool in
            !(inLane && touches(hero, a, b, Self.room)) && !occupied(a, b, except: r) && !others.contains { touches($0.pos, a, b, residentRadius + $0.radius + 0.055) }
        }
        let d = range(r.pos, q), from = r.pos
        func at(_ v: Double) -> Vec2 { v >= d ? q : Vec2(from.x + (q.x - from.x) * v / d, from.z + (q.z - from.z) * v / d) }
        let ahead = at(0.49)
        if !free(r.pos, ahead) {
            heroAhead = inLane && touches(hero, r.pos, ahead, Self.room)
            r.speed = 0
            stuck += h
            if !back {
                if waiting != .path { set(.wait, .path) }
                turn(r, heading(from: r.pos, to: hero), h)
                if stuck >= 0.55 && goals.count == 1 && d <= 1.1 && !heroAhead && squared(q, path!.points.last!) < 1e-10 && !free(q, q) && stopShort(r, d, at, free) { return }
                if stuck >= 7 || reroutes > 28 { return leave(.blocked) }
            }
            if stuck >= 0.52 && retry == 0 {
                retry = 0.56
                if detour(r, free) {
                    stuck = 0
                    if !back { set(.out) }
                } else if back && stuck > 4 && goals.count == 1 && d < 1.9 && space.clear(r.pos, r.pos) && space.clear(r.pos, r.detour?.at ?? r.route[r.next]) {
                    // Somebody took the old post. The routine goes on when its next step can be reached from here.
                    finish(r)
                }
            }
            return
        }
        if waiting == .path { set(.out) }
        stuck = 0
        let yaw = heading(from: r.pos, to: q)
        turn(r, yaw, h)
        let pace = back ? 1.16 : Self.pace * clamp(1 - (gap - 3.35) * 0.38, 0.55, 1), align = max(0, cos(yaw - r.heading))
        let desired = min(pace, (5.8 * d).squareRoot()) * align
        r.speed = min(pace * align, r.speed + clamp(desired - r.speed, -h * 5.5, 3.55 * h))
        let v = min(d, r.speed * h)
        if v < 1e-10 { return }
        let p = at(v), y = space.height(p)
        bodies.move(r, to: p)
        r.y = y
        r.stride += v * 2 * .pi / (1.03 * r.height / 1.73)
        travelled += v
    }

    /// A customer took the last place beside the well: he shows it from where he is and leaves the kerb free.
    private func stopShort(_ r: Resident, _ d: Double, _ at: (Double) -> Vec2, _ free: (Vec2, Vec2) -> Bool) -> Bool {
        let stop = path!.points[path!.points.count - 2], rim = path!.well.approach
        for j in stride(from: 7, through: 0, by: -1) {
            let near = at(d * Double(j) / 8)
            if squared(near, stop) < 1.21 || squared(near, rim) < 1.21 || !free(r.pos, near) || !free(near, near) || !space.clear(near, near) || !clear(stop, near) || !clear(rim, near) { continue }
            goals[0] = near
            stuck = 0
            set(.out)
            return true
        }
        return false
    }

    /// Before `StreetMotion.frame`, and `StreetMotion.update` leaves this person out. `inLane` is false while the hero is on a roof.
    func tick(_ hero: Vec2, _ dt: Double, others: [Companion] = [], inLane: Bool = true) {
        guard actor != nil, dt > 0, dt.isFinite, hero.isKnown else { return }
        let span = min(dt, 0.25), n = Int((span / 0.05).rounded(.up))
        for _ in 0..<n { if let r = actor { step(r, hero, span / Double(n), others, inLane) } }
        if let r = actor { point(r, hero) }
    }
}
