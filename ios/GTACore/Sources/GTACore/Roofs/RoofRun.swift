// The runs across an alley, from one terrace to the next: port of src/roof-run.ts and of the pairs of src/roof-crossings.ts.
import Foundation

/// One direction of a pair of terraces that has been measured and jumped.
struct RoofLane {
    let from, to: RoofLadder
    /// Metres from the end of the ladder to the far curb, along the climb.
    let lip: Double

    /// Millimetres: distance and rise between the two ends, the curb of each one, and how far each end lies to the side of the other.
    private struct Survey { let a, b: Int, span, rise, lipA, lipB, sideA, sideB: Double }
    private static let surveys = [
        Survey(a: 337, b: 338, span: 18583, rise: 189, lipA: 7955, lipB: 6830, sideA: -123, sideB: 157),
        Survey(a: 396, b: 397, span: 18854, rise: 346, lipA: 7927, lipB: 6460, sideA: -158, sideB: 635),
    ]

    /// The lanes whose houses still stand exactly where they were measured.
    static func all(_ ladders: [RoofLadder]) -> [RoofLane] {
        surveys.flatMap { s -> [RoofLane] in
            guard let a = ladders.first(where: { $0.home == s.a }), let b = ladders.first(where: { $0.home == s.b }) else { return [] }
            let x = b.end.x - a.end.x, z = b.end.z - a.end.z
            guard abs(hypot(x, z) - s.span / 1000) <= 0.025, abs(b.end.y - a.end.y - s.rise / 1000) <= 0.015,
                  x * a.dx + z * a.dz > 0, x * b.dx + z * b.dz < 0,
                  abs(x * a.dz - z * a.dx - s.sideA / 1000) <= 0.04, abs(x * b.dz - z * b.dx - s.sideB / 1000) <= 0.04 else { return [] }
            return [RoofLane(from: a, to: b, lip: s.lipA / 1000), RoofLane(from: b, to: a, lip: s.lipB / 1000)]
        }
    }
}

/// Runs, jumps and stops with the ordinary controller, only when he asks for it. The game cancels it on any command of the player.
public final class RoofRun {
    public enum Phase: String, Sendable { case run, cross, stop, retreat }
    public enum Outcome: String, Sendable { case idle, running, cancelled, blocked, lost, arrived }
    /// Moves the hero by the ordinary rules, for a part of the frame.
    public typealias Pilot = (_ dt: Double, _ drive: Drive) -> Void

    private final class Route {
        let lane: RoofLane, origin: Vec2, dx, dz: Double
        /// Metres to the far curb.
        let curb: Double
        var phase = Phase.run, onCurb: Double?, elapsed = 0.0, takeoff = 0.0, previous = 0.0

        init(_ lane: RoofLane, from p: Vec2, ahead: Double) {
            let b = lane.to.end, d = hypot(b.x - p.x, b.z - p.z)
            self.lane = lane; origin = p
            dx = (b.x - p.x) / d; dz = (b.z - p.z) / d
            curb = (lane.lip - ahead) / (dx * lane.from.dx + dz * lane.from.dz)
        }
        func along(_ p: Vec2) -> Double { (p.x - origin.x) * dx + (p.z - origin.z) * dz }
        func side(_ p: Vec2) -> Double { (p.z - origin.z) * dx - (p.x - origin.x) * dz }
    }

    private static let onStone = 0.30
    private let lanes: [RoofLane], clear: (Point3) -> Bool
    private var route: Route?
    public private(set) var outcome = Outcome.idle

    /// `clear`: a sphere of 28 cm at chest height over these feet meets nothing.
    public init(_ ladders: [RoofLadder], clear: @escaping (Point3) -> Bool) {
        lanes = RoofLane.all(ladders); self.clear = clear
    }

    public var isActive: Bool { route != nil }
    public var phase: Phase? { route?.phase }
    /// The terrace where he should land.
    public var destination: RoofLadder? { route?.lane.to }

    private func passes(_ r: Route, _ d: Double, _ y: Double) -> Bool {
        let x = r.origin.x + d * r.dx, z = r.origin.z + d * r.dz
        return [0, 0.60, -0.54].allSatisfy { clear(Point3(x: x, y: y + $0, z: z)) }
    }

    /// The whole way of the body from `d` to the braking on the other side, through the air over the alley.
    private func open(_ r: Route, _ d: Double, lift: Double? = nil, _ speed: Double) -> Bool {
        let lift = lift ?? r.curb + Self.onStone, end = lift + 6.65, n = max(1, Int(((end - d) / 0.25).rounded(.up)))
        let floor = r.lane.from.end.y, top = floor + RoofLadder.parapet
        return (0...n).allSatisfy { i in
            let k = d + (end - d) * Double(i) / Double(n), t = max(0, (k - lift) / speed)
            let flight = top + Motion.launch * t - 0.5 * Motion.gravity * t * t
            return passes(r, k, k < r.curb ? floor : t < 0.45 ? flight : max(r.lane.to.end.y, flight))
        }
    }

    private func choose(_ p: Vec2, _ m: Traversal, id: Int? = nil) -> Route? {
        guard route == nil, m.standing, !m.wet, m.land <= 0.01, hypot(m.vx, m.vz) <= 0.04, m.vy == 0,
              (p.x + p.z + m.y + m.ground).isFinite else { return nil }
        for lane in lanes where id == nil || lane.from.id == id {
            let a = lane.from.end, x = p.x - a.x, z = p.z - a.z
            guard hypot(x, z) <= 0.42, abs(m.y - a.y) <= 0.01, abs(m.ground - a.y) <= 0.01 else { continue }
            let ahead = x * lane.from.dx + z * lane.from.dz
            if ahead < -0.13 { continue }
            let r = Route(lane, from: p, ahead: ahead)
            if open(r, 0, m.runSpeed) { return r }
        }
        return nil
    }

    /// The ladder at whose top he stands, when the way across is free.
    public func available(_ p: Vec2, _ m: Traversal) -> RoofLadder? { choose(p, m)?.lane.from }

    public func begin(_ p: Vec2, _ m: Traversal, id: Int) -> Bool {
        guard let r = choose(p, m, id: id) else { return false }
        route = r; outcome = .running
        return true
    }

    public func cancel() { if isActive { finish(.cancelled) } }
    private func finish(_ result: Outcome) { route = nil; outcome = result }

    /// One frame. Everything reaches the hero through `pilot`, which may be called several times.
    public func update(_ dt: Double, _ hero: Walker, _ m: Traversal, _ pilot: Pilot) {
        guard let r = route, dt > 0, dt.isFinite else { return }
        var left = min(0.25, dt)
        func speed() -> Double { hypot(m.vx, m.vz) }
        func abort(_ reason: Outcome) {
            finish(reason)
            if left > 1e-9 { pilot(left, Drive()) }
        }
        // Somebody came in at the last moment. The brake may leave only a heel on the stone: ordinary steps back to the first terrace.
        func retreat() {
            let d = r.along(hero.pos), home = r.curb - 0.48
            var back = d > home && m.vx * r.dx + m.vz * r.dz <= 0.01 && r.elapsed < 1.65, k = d - 0.1
            while back && k >= home - 0.45 {
                if !passes(r, k, r.lane.from.end.y + (k >= r.curb ? RoofLadder.parapet : 0)) { back = false }
                k -= 0.12
            }
            pilot(left, back ? Drive(x: -r.dx, z: -r.dz, walkSpeed: 1.4) : Drive())
            r.previous = r.along(hero.pos)
            r.elapsed += left
            if !back && m.standing && speed() < 0.04 && r.previous <= home || r.elapsed >= 2 { finish(.blocked) }
        }
        func blocked() {
            guard m.standing, r.along(hero.pos) >= r.curb - 0.84 else { return abort(.blocked) }
            r.phase = .retreat; r.elapsed = 0
            if left > 1e-9 { retreat() }
        }

        var drive = Drive(x: r.dx, z: r.dz, run: true)
        let start = r.along(hero.pos), floor = r.lane.from.end.y
        guard (start + m.y + m.vx + m.vz).isFinite, abs(r.side(hero.pos)) <= 0.055, abs(start - r.previous) <= 0.02,
              start <= r.curb + 7.1 else { return abort(.lost) }
        if r.phase == .retreat { return retreat() }
        if r.phase == .run, !open(r, start, m.runSpeed) { return blocked() }

        // The take-off is decided at the rate of the physics. From the jump on, the rest of the frame goes in a single call.
        while r.phase == .run && left > 1e-9 {
            let d = r.along(hero.pos), rise = m.y - floor, onCurb = abs(rise - RoofLadder.parapet) < 0.01
            if !m.standing || m.wet || abs(r.side(hero.pos)) > 0.055 || abs(m.ground - m.y) > 0.01 { return abort(.lost) }
            if d > 0.92, abs(m.vx * r.dx + m.vz * r.dz - m.runSpeed) > 0.08 { return abort(.lost) }
            if !onCurb, abs(rise) > 0.01 || r.onCurb != nil || d > r.curb + 0.07 { return abort(.lost) }
            if onCurb {
                if r.onCurb == nil {
                    if abs(d - r.curb) > 0.07 { return abort(.lost) }
                    r.onCurb = d
                }
                // He can still brake on the stone.
                let lift = r.onCurb! + Self.onStone
                if !open(r, d, lift: max(d, lift), m.runSpeed) { return blocked() }
                if d - r.onCurb! >= Self.onStone {
                    r.phase = .cross; r.takeoff = d
                    drive.jump = true
                    break
                }
            }
            let h = min(left, Motion.step)
            pilot(h, drive)
            left -= h
            r.previous = r.along(hero.pos)
            if m.leap || m.landed > 0 { return finish(.lost) }
            if r.previous - d <= 1e-9, h > 0.0001 { return blocked() }
        }
        if left <= 1e-9 { return }
        pilot(left, r.phase == .stop ? Drive() : drive)
        r.previous = r.along(hero.pos)
        if drive.jump, !m.leap { return finish(.lost) }
        r.elapsed += left
        if r.elapsed > 1.95 || m.y < min(floor, r.lane.to.end.y) - 0.10 { return finish(.lost) }
        if r.elapsed >= 0.92 { r.phase = .stop }
        if r.phase == .stop, m.standing, speed() < 0.04 {
            let landed = r.along(hero.pos) - r.takeoff
            finish(landed > 4.1 && landed < 6.7 && abs(m.y - r.lane.to.end.y) < 0.01 ? .arrived : .lost)
        }
    }
}
