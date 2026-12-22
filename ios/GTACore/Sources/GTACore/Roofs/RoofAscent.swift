// He climbs and comes down by himself: port of the class of src/roof-ascent.ts.
import Foundation

/// Owns only the clock of the route. The game carries the body to each pose that `update` returns.
public final class RoofAscent {
    public struct Choice: Equatable, Sendable {
        public let ladder: RoofLadder
        public let up: Bool
        public let distance: Double
    }

    private struct Trip {
        let ladder: RoofLadder, up: Bool
        /// The walk to the first step: from where, the turn of the body, its seconds, and how many of them step down from the curb.
        let origin: Point3, heading, turn, approach, drop: Double
        var elapsed = 0.0, direction = 1.0, rate = 1.0
        /// He has reached the ladder.
        var aligned: Bool
        var pose: RoofPose
        /// The place that somebody occupies while he waits.
        var blocked: Point3?

        init(_ c: Choice, from p: Point3, heading: Double) {
            let l = c.ladder, angle = l.heading - heading
            ladder = l; up = c.up; origin = p; self.heading = heading
            turn = atan2(sin(angle), cos(angle))
            drop = !up && p.y - l.end.y > 0.16 ? 0.34 : 0
            let vertical = abs(p.y - (up ? l.start.y : l.end.y))
            approach = max(c.distance / 1.47, abs(turn) / 4.33, drop > 0 ? 0.18 : vertical / 0.84) + drop
            aligned = approach < 1e-7
            pose = l.pose(0)
            pose = at(0)
        }

        func at(_ time: Double) -> RoofPose {
            let t = max(0, time - approach)
            var p = ladder.pose(up ? t : ladder.duration - t)
            p.heading = heading + turn
            if time < approach {
                // On the curb he first steps back inside, and then down.
                let anchor = up ? ladder.start : ladder.end, u = ease(time / (approach - drop))
                let y = mix(origin.y, anchor.y, drop > 0 ? ease((time - approach + drop) / drop) : u)
                p.at = Point3(x: mix(origin.x, anchor.x, u), y: y, z: mix(origin.z, anchor.z, u))
                p.heading = heading + turn * ease(time / approach)
            }
            return p
        }
    }

    private let ladders: [RoofLadder], physics: VillagePhysics, clear: (Point3) -> Bool
    private var trip: Trip?

    /// `clear`: nobody and nothing that moves is at that point, which may be up on a terrace.
    public init(_ ladders: [RoofLadder], _ physics: VillagePhysics, clear: @escaping (Point3) -> Bool) {
        self.ladders = ladders; self.physics = physics; self.clear = clear
    }

    public var isActive: Bool { trip != nil }
    public var pose: RoofPose? { trip?.pose }
    /// He is going up now, after any change of mind.
    public var isGoingUp: Bool { trip.map { $0.up == ($0.direction > 0) } ?? false }
    /// He still walks to the first step.
    public var isApproaching: Bool { trip?.aligned == false }
    /// Somebody is in the way.
    public var isWaiting: Bool { trip?.blocked != nil }

    private func open(_ a: Point3, _ b: Point3) -> Bool {
        let q = physics.moveBody(Vec2(a.x, a.z), dx: b.x - a.x, dz: b.z - a.z, feetY: a.y, grounded: true)
        return hypot(q.x - b.x, q.z - b.z) < 0.001
    }

    /// The straight way to the ladder is free, step by step, and so are both of its ends.
    private func accessible(_ p: Point3, _ l: RoofLadder, up: Bool, _ distance: Double) -> Bool {
        let anchor = up ? l.start : l.end
        guard clear(p), clear(up ? l.end : l.start) else { return false }
        let n = max(1, Int((distance / 0.09).rounded(.up)))
        var a = p
        for i in 1...n {
            let u = Double(i) / Double(n), x = mix(p.x, anchor.x, u), z = mix(p.z, anchor.z, u)
            let b = Point3(x: x, y: physics.supportAt(x, z, feetY: a.y, grounded: true), z: z)
            guard abs(a.y - b.y) <= bodyStep, clear(b), open(a, b) else { return false }
            a = b
        }
        return abs(a.y - anchor.y) < 0.02
    }

    /// The nearest ladder that he can take from here, up or down.
    public func near(_ p: Point3, id: Int? = nil) -> Choice? {
        guard trip == nil, (p.x + p.y + p.z).isFinite else { return nil }
        var best: Choice?
        for l in ladders where id == nil || l.id == id {
            let up = abs(p.y - l.start.y) <= 0.17, anchor = up ? l.start : l.end
            if !up, abs(p.y - l.end.y) > 0.07, abs(p.y - l.end.y - RoofLadder.parapet) > 0.04 { continue }
            let x = p.x - anchor.x, z = p.z - anchor.z
            if abs(x) > 1.08 || abs(z) > 1.08 { continue }
            let distance = hypot(x, z), ahead = x * l.dx + z * l.dz
            if distance > 1.08 || distance >= best?.distance ?? .infinity || abs(z * l.dx - x * l.dz) > 0.88 { continue }
            if up ? ahead > RoofLadder.startBack - 0.32 : ahead < 0.13 - RoofLadder.endForward { continue }
            if accessible(p, l, up: up, distance) { best = Choice(ladder: l, up: up, distance: distance) }
        }
        return best
    }

    /// Looks again on the frame of the button. The id keeps a neighbour from taking the place of a ladder that has just been closed.
    public func start(_ p: Point3, heading: Double, id: Int) -> Bool {
        guard heading.isFinite, let choice = near(p, id: id) else { return false }
        trip = Trip(choice, from: p, heading: heading)
        return true
    }

    /// He changes his mind: a short brake, and then the same holds backwards.
    @discardableResult
    public func reverse() -> Bool {
        guard trip != nil else { return false }
        trip!.direction *= -1
        trip!.blocked = nil
        return true
    }

    /// For a cut or a return to a safe place.
    public func reset() { trip = nil }

    /// Returns the pose of this frame, also the last one, on the ground, when `isActive` ends.
    public func update(_ dt: Double) -> RoofPose? {
        guard var a = trip else { return nil }
        guard dt > 0, dt.isFinite else { return a.pose }
        if let b = a.blocked, !clear(b) || !a.aligned && !open(a.pose.at, b) { return a.pose }
        let l = a.ladder, end = l.duration + a.approach, elapsed = min(0.25, dt)
        let n = (elapsed * 30).rounded(.up), h = elapsed / n, up = isGoingUp
        for _ in 0..<Int(n) {
            // A change of direction brakes for a tenth of a second.
            let dv = a.direction - a.rate, r = min(h, abs(dv) * 0.1), rate = a.rate + (dv > 0 ? 10 : dv < 0 ? -10 : 0) * r
            let move = (a.rate + rate) * 0.5 * r + rate * (h - r), first = a.aligned ? a.approach : 0
            let t = min(end, max(first, a.elapsed + move)), p = a.at(t)
            let target = !a.aligned && a.direction < 0 ? a.origin : up ? l.end : l.start
            let landing = a.direction > 0 ? end - t : t - first
            if landing < (up ? RoofLadder.gateAbove : RoofLadder.gateBelow), !clear(target) { a.blocked = target }
            else { a.blocked = !clear(p.at) || !a.aligned && !open(a.pose.at, p.at) ? p.at : nil }
            if a.blocked != nil { a.rate = 0; break }
            a.pose = p; a.elapsed = t; a.rate = rate
            if t >= a.approach { a.aligned = true }
            if a.direction > 0 ? t >= end : t <= first {
                trip = nil
                return a.pose
            }
        }
        trip = a
        return a.pose
    }
}
