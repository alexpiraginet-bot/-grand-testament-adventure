// From the first pier to a tied boat over a plank, and back: port of src/first-pier-access.ts.
import Foundation

public final class PierGangway {
    /// The boards between the pier and the boat now.
    public struct Bridge: Sendable {
        public let id: Int
        let steps: [Point3]
        public let pose: BoatPose
        /// How far the rope is lowered and how far the plank is out.
        public let open, extended: Double
    }
    private struct Trip {
        let id: Int, isBack: Bool, start: Point3, times: [Double], duration: Double
        var pose: BoatPose, steps: [Point3], elapsed: Double, heading: Double, position: Point3
        var isBlocked = false, isReturning = false
        var towardsPier: Bool { isBack || isReturning }

        /// The times run from the pier to the boat in both directions.
        func at(_ t: Double) -> Point3 {
            if t <= PierGangway.ready { return start }
            for i in steps.indices where t <= times[i + 1] {
                let a = i == 0 ? start : steps[i - 1], b = steps[i], span = times[i + 1] - times[i], k = clamp((t - times[i]) / (span == 0 ? 1 : span))
                return Point3(x: mix(a.x, b.x, k), y: a.y + (b.y - a.y) * (0.55 * k + 0.45 * ease(k)), z: mix(a.z, b.z, k))
            }
            return steps[steps.count - 1]
        }
    }

    private static let ready = 0.72
    private let pier: BoatRide.Site
    private let boats: FreeBoats
    /// Someone stands there.
    var busy: (Double, Double) -> Bool = { _, _ in false }
    private var trip: Trip?
    public private(set) var speed = 0.0

    init(_ pier: BoatRide.Site, _ boats: FreeBoats) {
        self.pier = pier
        self.boats = boats
    }

    private static func gap(_ p: Point3, _ q: Point3) -> Double { hypot(q.x - p.x, q.z - p.z) }
    private static func facing(_ a: Point3, _ b: Point3) -> Double { atan2(b.x - a.x, a.z - b.z) }
    private static func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    private func isFree(_ p: Point3) -> Bool { !busy(p.x, p.z) }

    func spot(_ id: Int) -> Point3 {
        let g = FirstPier.gates[id]
        return Point3(x: pier.x + g.side * 0.83, y: pier.top, z: g.z)
    }
    /// The first three are on the pier, over its raised edge. The others follow the hull that floats.
    func steps(_ id: Int, _ pose: BoatPose) -> [Point3] {
        let g = FirstPier.gates[id], turn = pose.rotation, scale = Fleet.plans[id].scale
        func local(_ x: Double, _ y: Double, _ q: Double) -> Point3 {
            let p = turn.turning(Point3(x: x * scale, y: y * scale, z: q * g.v * scale))
            return Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
        }
        func dock(_ offset: Double, _ y: Double) -> Point3 { Point3(x: pier.x + g.side * offset, y: pier.top + y, z: g.z) }
        var list = [dock(0.83, 0), dock(1.08, 0.06), dock(1.45, 0.16)]
        if id == 1 {
            // He goes around the bench of the rower.
            list += [local(g.rail, 0.845, 1.07), local(g.rail, 0.68, 0.449), local(0.78, 0.592, 0.206), local(0.148, 0.542, 0), local(-0.11, 0.344, 0)]
        } else {
            list += [local(g.rail, 0.812, 1.07), local(g.rail, 0.706, 0.352), local(-0.41, 0.435, 0.142)]
        }
        let s = FreeBoats.station
        return list + [local(s.x, s.y, s.z)]
    }

    /// It moves on its ropes, but it is there.
    private func isMoored(_ id: Int, _ q: BoatPose) -> Bool {
        let plan = Fleet.plans[id]
        return hypot(q.x - plan.x, q.z - plan.z) < 0.075 && abs(Self.angle(q.yaw - plan.rot)) < 0.044 && abs(q.y) < 0.19 && abs(q.pitch) < 0.09 && abs(q.roll) < 0.09
    }
    private func plan(_ id: Int, back: Bool, _ hero: Walker, _ q: BoatPose) -> Trip {
        let steps = steps(id, q), start = back ? steps[0] : Point3(x: hero.pos.x, y: steps[0].y, z: hero.pos.z)
        var duration = Self.ready, times = [duration], a = start
        for b in steps {
            duration += max(Self.gap(a, b) / 1.39, abs(a.y - b.y) / 0.94)
            times.append(duration)
            a = b
        }
        duration += Self.ready
        return Trip(id: id, isBack: back, start: start, times: times, duration: duration, pose: q, steps: steps, elapsed: back ? duration : 0,
                    heading: hero.heading, position: back ? steps[steps.count - 1] : start)
    }
    private func isClear(_ t: Trip) -> Bool {
        if !isFree(t.start) { return false }
        var a = t.start
        for b in t.steps {
            let n = Int(ceil(Self.gap(a, b) / 0.16))
            for i in 0..<n {
                let k = Double(i + 1) / Double(n)
                if busy(mix(a.x, b.x, k), mix(a.z, b.z, k)) { return false }
            }
            a = b
        }
        return true
    }

    private func isNear(_ id: Int, _ p: Vec2) -> Bool {
        let g = FirstPier.gates[id], across = g.side * (p.x - pier.x)
        // The end of the pier is for the net.
        return abs(g.z - p.z) < 0.79 && p.z < pier.z + pier.length - 1.64 && across >= -0.41 && across < 0.95
    }
    private func isEligible(_ id: Int, _ p: Vec2) -> Bool { isNear(id, p) && boats.canBoard(id) && isMoored(id, boats.pose(id)) }

    // MARK: What he can do

    /// The boat that he can board from here.
    func target(_ p: Vec2) -> Int? {
        guard trip == nil, p.z >= 347, p.z <= 359, abs(p.x - pier.x) <= 1, let id = Fleet.tied.first(where: { isNear($0, p) }), isEligible(id, p), isFree(spot(id)) else { return nil }
        return id
    }
    func board(_ id: Int, _ hero: Walker, loaded: Bool) -> String? {
        guard trip == nil, Fleet.tied.contains(id) else { return nil }
        if loaded { return "Deixe a carga ou o animal em segurança antes de embarcar." }
        guard isEligible(id, hero.pos) else { return "Aproxime-se do barco amarrado pelo lado do cais." }
        let t = plan(id, back: false, hero, boats.pose(id))
        guard isClear(t) else { return "Aguarde a passagem ficar livre." }
        trip = t
        return "Passarela baixando. As amarras só serão soltas a bordo."
    }

    // MARK: Time

    private func land(_ hero: Walker) {
        guard let id = Fleet.tied.first(where: { boats.state($0) == .landing }) else { return }
        let q = boats.pose(id)
        guard isMoored(id, q) else { return }
        let t = plan(id, back: true, hero, q)
        if hypot(t.position.x - hero.pos.x, t.position.z - hero.pos.z) < 0.24 && isClear(t) { trip = t }
    }

    func tick(_ hero: Walker, _ dt: Double) {
        guard dt > 0, dt.isFinite else { return }
        if trip == nil { land(hero) }
        guard var t = trip else { return }
        let id = t.id, q = boats.pose(id)
        guard boats.state(id) == (t.isBack ? .landing : .tied), isMoored(id, q) else {
            let safe = isFree(t.start) ? t.start : t.steps[0]
            hero.pos = Vec2(safe.x, safe.z)
            reset()
            return
        }
        t.pose = q
        t.steps = steps(id, q)
        let sign: Double = t.towardsPier ? -1 : 1, before = t.elapsed
        var left = min(dt, 0.15)
        while left > 1e-7 {
            let d = min(left, 1.0 / 60), next = clamp(t.elapsed + sign * d, 0, t.duration)
            t.isBlocked = !isFree(t.at(next)) || !isFree(t.at(next + sign * 0.17))
            if t.isBlocked { break }
            t.elapsed = next
            left -= d
        }
        let v = t.at(t.elapsed), look = t.at(t.elapsed + sign * 0.18), n = t.steps.count
        let face: Double
        if Self.gap(v, look) > 0.003 {
            face = Self.facing(v, look)
        } else if t.elapsed <= Self.ready {
            face = t.towardsPier ? 0 : Self.facing(t.start, Self.gap(t.start, t.steps[0]) > 0.05 ? t.steps[0] : t.steps[1])
        } else {
            face = t.towardsPier ? Self.facing(t.steps[n - 1], t.steps[n - 2]) : .pi / 2 - q.yaw
        }
        let turn = min(dt, 0.15) * 5.4
        t.heading += clamp(Self.angle(face - t.heading), -turn, turn)
        speed = before == t.elapsed ? 0 : Self.gap(v, t.at(before)) / dt
        t.position = v
        hero.heading = t.heading
        hero.pos = Vec2(v.x, v.z)
        defer { if trip != nil { trip = t } }
        if t.isBlocked { return }
        if t.elapsed == 0 && t.towardsPier {
            if t.isBack && (!isFree(t.start) || !boats.complete(id)) { return }
        } else if t.elapsed == t.duration && !t.towardsPier {
            if !boats.canBoard(id) || !boats.launch(id) { t.isReturning = true; return }
        } else {
            return
        }
        reset()
    }

    /// The boards under his feet during the way.
    func floor(_ x: Double, _ z: Double) -> Double? {
        guard let t = trip else { return nil }
        let d = hypot(x - t.position.x, z - t.position.z)
        if d < 0.025 { return t.position.y }
        if min(t.elapsed, t.duration - t.elapsed) < Self.ready { return d < 0.34 ? t.position.y : nil }
        var a = t.start, best = 0.28 * 0.28, y: Double?
        for b in t.steps {
            let dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz, k = clamp(((x - a.x) * dx + (z - a.z) * dz) / (l == 0 ? 1 : l))
            let d = pow(x - a.x - k * dx, 2) + pow(z - a.z - k * dz, 2)
            if d < best { (best, y) = (d, a.y + k * (b.y - a.y)) }
            a = b
        }
        return y
    }

    public var bridge: Bridge? {
        guard let t = trip else { return nil }
        let edge = min(t.elapsed, t.duration - t.elapsed)
        return Bridge(id: t.id, steps: t.steps, pose: t.pose, open: ease(edge / 0.26), extended: ease((edge - 0.26) / (Self.ready - 0.26)))
    }
    func reset() {
        trip = nil
        speed = 0
    }
    public var isActive: Bool { trip != nil }
    public var vessel: Int? { trip?.id }
    /// He waits for someone who stands on the way; he goes back to the pier.
    var progress: (isBlocked: Bool, isBack: Bool)? { trip.map { ($0.isBlocked, $0.towardsPier) } }
}
