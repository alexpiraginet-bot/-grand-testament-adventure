// Port of src/bench-rest.ts: sitting on a bench of the streets. A few ordinary steps bring him in front of the boards; the
// feet never enter the seat, only the hips of the drawn body go back over it. MarketPlay keeps the clock and the save.
import Foundation

public final class BenchRest {
    public enum Stage: String, Sendable { case walk, turn, lower, sit, rise }

    private struct Seat {
        let id: Int, feet: Vec2
        var via: [Vec2]
        let hip: Vec2
        var floor: Double
        let top: Double, padded: Bool, heading: Double
        var stage = Stage.walk, time = 0.0, turning = 0.0, turn = 0.0, from = 0.0, progress = 0.0, inset = 0.457, jump = false, quick = false
    }

    /// What the drawn body needs: how far he is down, how high the boards are over his feet, how far back his hips go.
    public struct Pose: Equatable, Sendable { public let weight, surface, inset: Double; public let padded: Bool }

    private let physics: VillagePhysics
    /// Somebody, an animal or the end of the map is there.
    var busy: (Double, Double) -> Bool = { _, _ in false }
    private var seat: Seat?

    init(_ physics: VillagePhysics) { self.physics = physics }

    public var isActive: Bool { seat != nil }
    public var station: Int? { seat?.id }
    public var stage: Stage? { seat?.stage }
    public var pose: Pose? {
        seat.flatMap { $0.progress > 0 ? Pose(weight: ease($0.progress), surface: $0.top - $0.floor, inset: $0.inset, padded: $0.padded) : nil }
    }
    /// The camera comes down with him.
    public var cameraDrop: Double { seat.map { ease($0.progress) * (0.78 - $0.top + $0.floor) } ?? 0 }
    public var cameraTilt: Double { seat.map { ease($0.progress) * 0.39 } ?? 0 }
    /// What the button does while he is on his way or sitting.
    var leaveLabel: String? { seat.flatMap { $0.stage == .rise ? nil : $0.progress > 0 ? "Levantar" : "Parar" } }

    private func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    func reset() { (seat, isOwn) = (nil, false) }

    func leave() {
        guard let now = seat else { return }
        if now.progress == 0 { reset() } else { seat?.stage = .rise }
    }

    private func walks(_ a: Vec2, _ b: Vec2) -> Bool {
        distance(physics.moveBody(a, dx: b.x - a.x, dz: b.z - a.z, feetY: physics.heightAt(a.x, a.z), grounded: true, other: busy), b) < 0.002
    }

    /// Two pieces of furniture in a corner: a few steps around them, at most.
    private func detour(_ p: Vec2, _ to: Vec2, inside: Bool = false) -> [Vec2]? {
        let mesh = WalkMesh(blocked: { [physics, busy] in physics.blocked($0, $1) || !inside && physics.home(at: Vec2($0, $1)) != nil || busy($0, $1) },
                            height: { [physics] in physics.heightAt($0, $1) })
        let path = FootpathSearch(mesh, from: p, to: to, budget: 10).finish().points
        var length = 0.0
        for (a, b) in zip(path, path.dropFirst()) {
            length += distance(a, b)
            if length > 3.02 || !walks(a, b) { return nil }
        }
        return path.isEmpty ? nil : Array(path.dropFirst().dropLast())
    }

    /// Between a table and its bench there is less room than a map of the floor shows: into the line of the bench first, then along it.
    private func along(_ p: Vec2, _ feet: Vec2, _ heading: Double) -> [Vec2]? {
        let side = Vec2(cos(heading), sin(heading)), off = (p.x - feet.x) * side.x + (p.z - feet.z) * side.z
        for u in [off, off + 0.3, off - 0.3, 0.9, -0.9, 1.3, -1.3, 1.7, -1.7] {
            let corner = Vec2(feet.x + side.x * u, feet.z + side.z * u)
            if distance(p, corner) + abs(u) < 3.4, walks(p, corner), walks(corner, feet) { return [corner] }
        }
        return nil
    }

    func begin(_ s: Station, _ body: Walker, _ m: Traversal) -> Bool {
        guard seat == nil, s.kind == .seat, m.standing, !m.wet, m.air <= 0.02, (m.y + body.heading).isFinite,
              abs(m.y - physics.heightAt(body.pos.x, body.pos.z)) <= 0.025 else { return false }
        let p = body.pos, q = localPoint(s, p.x, p.z), near: Double = q.z >= 0 ? 1 : -1, box = s.colliders[0]
        guard (q.x + q.z).isFinite, box.top.isFinite, physics.home(at: p) == nil, !busy(p.x, p.z) else { return false }
        if hypot(max(0, abs(q.x) - box.hx), max(0, abs(q.z) - box.hz)) > ActionTarget.reach(.act) { return false }
        // From the short end a straight line would cut the boards: around the corner, on either side if he is already past the end.
        let edge = box.hx + bodyRadius + 0.016
        for side in abs(q.x) > box.hx + bodyRadius - 0.08 ? [near, -near] : [near] {
            let end: Double = q.x > 0 ? 1 : q.x < 0 ? -1 : 0
            let corner = side * q.z < box.hz + bodyRadius ? buildingPoint(s, end * (side == near ? min(abs(q.x), edge) : edge), side * 0.567) : nil
            let easy = corner.map { walks(p, $0) } ?? true
            // Three boards, and a folded cloth over one half: the hips stay on one level.
            for x in q.x < 0.025 ? [-0.26, 0.31] : [0.31, -0.26] {
                let feet = buildingPoint(s, x, side * 0.552), hip = buildingPoint(s, x, side * 0.095)
                let floor = physics.heightAt(feet.x, feet.z), top = s.y + (x < 0 ? 0.5065 : 0.466)
                if floor < 0.08 || top - floor < 0.43 || top - floor > 0.646 || busy(feet.x, feet.z) || busy(hip.x, hip.z) || physics.blocked(feet.x, feet.z) { continue }
                if abs(physics.supportAt(hip.x, hip.z, feetY: box.top, grounded: false) - box.top) > 0.002 { continue }
                if physics.ceilingAt(feet.x, feet.z, feetY: floor) < floor + bodyHeight + 0.02 { continue }
                let short = corner.map { distance(p, $0) + distance($0, feet) < 2.8 } ?? true
                let direct = easy && short && walks(corner ?? p, feet)
                guard let via = direct ? (corner.map { [$0] } ?? []) : detour(p, feet) else { continue }
                let lean = physics.moveBody(feet, dx: hip.x - feet.x, dz: hip.z - feet.z, feetY: box.top, grounded: false, other: busy)
                if distance(lean, hip) > 0.002 { continue }
                seat = Seat(id: s.id, feet: feet, via: via, hip: hip, floor: floor, top: top, padded: x < 0, heading: atan2(side * sin(s.rot), -side * cos(s.rot)))
                return true
            }
        }
        return false
    }

    /// It belongs to a scene: a bench in a house, a stone. He stays on it while his hands do something.
    public private(set) var isOwn = false
    /// A seat of a scene. `feet` is where he stands before it, `hip` the middle of the seat, 0.42 to 0.49 m behind them, and `top` its height in the world.
    func begin(feet: Vec2, hip: Vec2, top: Double, heading: Double, _ body: Walker, _ m: Traversal) -> Bool {
        let floor = physics.heightAt(feet.x, feet.z)
        guard seat == nil, m.standing, !m.wet, (0.4...0.66).contains(top - floor), !busy(feet.x, feet.z), !physics.blocked(feet.x, feet.z), distance(body.pos, feet) < 2.8 else { return false }
        guard let via = walks(body.pos, feet) ? [] : along(body.pos, feet, heading) ?? detour(body.pos, feet, inside: true) else { return false }
        seat = Seat(id: -1, feet: feet, via: via, hip: hip, floor: floor, top: top, padded: false, heading: heading)
        isOwn = true
        return true
    }

    /// The steps he takes instead of the stick; any push of the stick or a jump gives him back at once.
    func guide(_ body: Walker, _ m: Traversal, _ drive: Drive, _ dt: Double) -> Drive {
        guard var a = seat, dt > 0 else { return drive }
        defer { if seat != nil { seat = a } }
        let p = body.pos, away = distance(p, a.feet)
        if !m.standing || m.wet || drive.loaded || drive.walkSpeed != nil || !(away + dt).isFinite || away > (a.stage == .walk ? 2.85 : 0.035)
            || abs(m.y - physics.heightAt(p.x, p.z)) > 0.03 {
            reset()
            return drive
        }
        let manual = drive.jump || hypot(drive.x, drive.z) > 0.08
        if manual || busy(a.feet.x, a.feet.z) || busy(a.hip.x, a.hip.z) {
            if a.progress == 0 { reset(); return drive }
            a.jump = a.jump || drive.jump
            a.quick = true
            a.stage = .rise
        }
        if a.stage == .rise {
            a.progress = max(0, a.progress - dt / (a.quick ? 0.195 : 0.48))
            if a.progress > 1e-8 { return Drive() }
            reset()
            var free = drive
            free.jump = drive.jump || a.jump
            return free
        }
        if a.stage == .walk {
            if let next = a.via.first, distance(p, next) < 0.055 { a.via.removeFirst() }
            let target = a.via.first ?? a.feet, left = distance(p, target)
            // The time that he needs to turn his body around is not the time of the way.
            if left > 0.25, hypot(m.vx, m.vz) < 0.3, abs(turnBetween(body.heading, GTACore.heading(from: p, to: target))) > 0.5 { a.turning += dt } else { a.time += dt }
            if a.time > 2.72 || a.turning > 2.5 { reset(); return drive }
            if left > 0.006 {
                return Drive(x: (target.x - p.x) / left, z: (target.z - p.z) / left, walkSpeed: min(1.55, left / (dt + 0.028), (18 * left).squareRoot()))
            }
            if hypot(m.vx, m.vz) > 0.02 { return Drive() }
            a.inset = distance(p, a.hip)
            a.floor = m.y
            (a.stage, a.time, a.from) = (.turn, 0, body.heading)
            a.turn = atan2(sin(a.heading - body.heading), cos(a.heading - body.heading))
        }
        if a.stage == .turn {
            a.time += dt
            let u = min(1, a.time / (0.18 + 0.43 * abs(a.turn) / .pi))
            body.heading = a.from + a.turn * ease(u)
            if u >= 1 { a.stage = .lower }
        } else if a.stage == .lower {
            a.progress += dt / 0.75
            if a.progress >= 1 - 1e-8 { (a.progress, a.stage) = (1, .sit) }
        }
        return Drive()
    }
}
