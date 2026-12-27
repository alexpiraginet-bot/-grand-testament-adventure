// The animals as bodies in the hero's way: port of the second half of src/animal-space.ts.
import Foundation

/// Bends his steps around an animal and stops those that would cut through it. All steps are metres, not speeds.
public final class AnimalSpace {
    /// His feet: the sole, whether they stand, and the speeds of a jump.
    public struct Feet {
        public var y: Double, isStanding: Bool, vy: Double, speed: Double, gravity: Double
        public init(y: Double, isStanding: Bool = true, vy: Double = 0, speed: Double = 0, gravity: Double = Motion.gravity) {
            (self.y, self.isStanding, self.vy, self.speed, self.gravity) = (y, isStanding, vy, speed, gravity)
        }
    }

    private let isBlocked: (Vec2) -> Bool
    private var visible: [Animal] = []
    private var avoiding: Animal?, side = 1.0, last = Vec2(0, 0), stalled = 0.0
    /// The animal whose free flank was chosen, and the way he walked then.
    private var lane: (animal: Animal, x: Double, z: Double)?

    /// `isBlocked` says whether a wall, a tree or a person leaves no room for him there.
    public init(isBlocked: @escaping (Vec2) -> Bool) { self.isBlocked = isBlocked }

    func sync(_ visible: [Animal]) {
        self.visible = visible
        if let hen = under {
            if distance(hen.pos, here) > 1.1 { under = nil } else { self.visible.removeAll { $0 === hen } }
        }
        if let a = avoiding, !visible.contains(where: { $0 === a }) { avoiding = nil }
        if let l = lane, !visible.contains(where: { $0 === l.animal }) { lane = nil }
    }

    /// A hen in a passage with walls on both sides has nowhere to go either. Whoever keeps walking steps over it; over a donkey nobody does.
    func stepOver(_ p: Vec2, _ dx: Double, _ dz: Double) {
        let hen = visible.filter { $0.kind == .chicken && distance($0.pos, p) < 0.9 && ($0.pos.x - p.x) * dx + ($0.pos.z - p.z) * dz > 0 }
            .min { distance($0.pos, p) < distance($1.pos, p) }
        here = p
        if let hen { (under, visible) = (hen, visible.filter { $0 !== hen }); (avoiding, lane) = (nil, nil) }
    }
    private var under: Animal?, here = Vec2(0, 0)

    private static func isNear(_ a: Animal, _ p: Vec2, _ span: Double) -> Bool {
        let range = span + 0.3 + a.scale * (a.kind == .donkey ? 1.56 : 0.52)
        return squared(p, a.pos) < range * range
    }

    /// Whether he passes over it. A normal jump clears a hen, never a donkey.
    private func isAbove(_ a: Animal, _ body: AnimalBody, _ p: Vec2, _ dx: Double, _ dz: Double, _ feet: Feet, speed: Double, forecast: Bool = false) -> Bool {
        if feet.y + 1.78 < a.y { return true }
        let height = feet.y - a.y - body.top
        if feet.isStanding { return height > 0.025 }
        if a.kind != .chicken { return false }
        let gap = body.gap(p)
        if gap < 0 { return height >= 0.002 }
        // Where he comes down, under the gravity of `Traversal`. An unsafe landing must not be discovered at the contact.
        let travel = (dx * dx + dz * dz).squareRoot(), apex = feet.vy * feet.vy + 2 * feet.gravity * (height - 0.002)
        if travel == 0 || apex < 0 { return false }
        let crossing = apex.squareRoot()
        if height < 0.002 && (!forecast || feet.vy <= 0 || gap < speed * (feet.vy - crossing) / feet.gravity) { return false }
        let time = (feet.vy + crossing) / feet.gravity
        let landing = Vec2(p.x + speed * time * (dx / travel), p.z + speed * time * (dz / travel))
        // The whole disc in which he can still land, and how far the bird can go meanwhile.
        let drift = a.cue?.isLeading == true ? 0.82 : max(0.40, a.speed)
        let remaining = forecast && speed > 0 ? time - max(0, gap - travel) / speed : time
        let bias = forecast ? min(0.10 + 0.10 * a.speed, 0.65 * gap) : 0
        return remaining > 0 && body.gap(landing, radius: 0.34 + bias + remaining * (drift + 3.15 * remaining)) >= 0
    }

    /// The hard refusal for `VillagePhysics.moveBody`, also while he slides along a wall.
    public func blocks(_ x: Double, _ z: Double, from p: Vec2, _ feet: Feet) -> Bool {
        let dx = x - p.x, dz = z - p.z, d = (dx * dx + dz * dz).squareRoot()
        return visible.contains { a in
            guard Self.isNear(a, p, d) else { return false }
            let body = AnimalBody(a)
            return !isAbove(a, body, p, dx, dz, feet, speed: feet.speed) && !body.isClear(p, Vec2(x, z))
        }
    }

    /// For the walk to a place on the map. The margin only helps to choose a side; it never makes a real step legal.
    public func blocksRoute(_ p: Vec2, _ q: Vec2, feetY: Double, margin: Double) -> Bool {
        let reach = hypot(q.x - p.x, q.z - p.z) + margin
        return visible.contains { a in
            guard Self.isNear(a, p, reach) else { return false }
            let body = AnimalBody(a)
            return !isAbove(a, body, p, q.x - p.x, q.z - p.z, Feet(y: feetY), speed: 0) && !body.isClear(p, q, radius: bodyRadius + margin)
        }
    }

    /// A short look ahead. Returns nil when the step (dx, dz) needs no change; the answer is never longer than the step.
    public func pass(_ p: Vec2, dx: Double, dz: Double, _ feet: Feet) -> Vec2? {
        here = p
        let d = (dx * dx + dz * dz).squareRoot()
        guard d > 1e-10, !visible.isEmpty else { return nil }
        let x = dx / d, z = dz / d, pace = feet.speed > 0 ? feet.speed : min(5.2, d * 120)
        let look = max(d, min(0.91, 0.38 + 0.145 * pace))
        if let l = lane, !Self.isNear(l.animal, p, 1.8) || l.x * x + l.z * z < -0.4 { lane = nil }
        func point(_ length: Double, _ turn: Double) -> Vec2 {
            let c = cos(turn), s = sin(turn)
            return Vec2(p.x + (x * c - z * s) * length, p.z + (z * c + x * s) * length)
        }
        var gap = look, found: (Animal, AnimalBody)?
        for b in visible where Self.isNear(b, p, look) {
            let body = AnimalBody(b)
            if isAbove(b, body, p, dx, dz, feet, speed: pace, forecast: true) { continue }
            let margin = body.gap(p)
            if margin <= gap, !body.isClear(p, point(margin < 0 ? d : look, 0)) { (gap, found) = (margin, (b, body)) }
        }
        guard let (a, body) = found else { avoiding = nil; return nil }
        if gap < 0 {
            // He may already be inside when its sector wakes up: let him out.
            for i in 1...24 {
                for sign in [-1.0, 1.0] {
                    let q = point(d, sign * Double(i) * .pi / 36)
                    if body.isClear(p, q), body.gap(q) > gap + 0.16 * d { return Vec2((q.x - p.x) * 0.98, (q.z - p.z) * 0.98) }
                }
            }
            return nil
        }
        /// The smallest turn to one side that is free.
        func arc(_ length: Double, _ side: Double) -> Double {
            for i in 1...8 where body.isClear(p, point(length, Double(i) * .pi / 16 * side)) { return Double(i) * .pi / 16 }
            return .pi
        }
        let same = avoiding === a
        avoiding = a
        stalled = same && squared(p, last) < d * d * 0.02 ? stalled + d : 0
        last = p
        if stalled > 0.12 { (side, stalled) = (-side, 0) }
        var best = arc(look, side)
        if lane?.animal !== a && (!same || best > .pi / 2) {
            let other = arc(look, -side)
            if other < best { (side, best) = (-side, other) }
        }
        if lane?.animal !== a && !same {
            let isPinched = pinched(a, body, x, z, side)
            if isPinched != pinched(a, body, x, z, -side) {
                if isPinched { side = -side; best = arc(look, side) }
                lane = (a, x, z)
            }
        }
        // It brakes instead of turning the whole momentum sideways.
        let limit = min(1.34, d * (1.65 + 31 / max(0.25, pace * pace)))
        var turn = side * min(best, limit)
        if !body.isClear(p, point(d, turn)) {
            turn = side * min(arc(d, side), .pi / 2)
            if !body.isClear(p, point(d, turn)) { turn = -turn }
            if !body.isClear(p, point(d, turn)) { return nil }
        }
        let reduced = d * max(0.65, 1 - 0.05 * turn * turn - 0.10 * d), c = cos(turn) * reduced, s = sin(turn) * reduced
        return Vec2(x * c - z * s, z * c + x * s)
    }

    /// In a doorway the shorter turn can lead into a pocket: whether that flank has no room for him.
    private func pinched(_ a: Animal, _ body: AnimalBody, _ x: Double, _ z: Double, _ side: Double) -> Bool {
        let span = a.scale * (a.kind == .donkey ? 1.36 : 0.45)
        var shift = 0.0
        func centre() -> Vec2 { Vec2(a.pos.x - z * shift * side, a.pos.z + x * shift * side) }
        for _ in 0..<5 {
            let c = centre(), gap = body.sweep(Vec2(c.x - x * span, c.z - z * span), Vec2(c.x + x * span, c.z + z * span))
            if gap >= 0.015 { break }
            shift += 0.025 - gap
        }
        let c = centre()
        return isBlocked(c) || isBlocked(Vec2(c.x - x * span * 0.4, c.z - z * span * 0.4)) || isBlocked(Vec2(c.x + x * span * 0.4, c.z + z * span * 0.4))
    }
}
