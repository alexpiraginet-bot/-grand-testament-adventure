// The rowed skiff: port of src/harbor-ride-pilot.ts for the lake in front of the village, 1/120 s substeps.
// The sail and the regional ports are not ported yet.
import Foundation

public struct Helm: Equatable, Sendable {
    /// Right and forward, −1…1, relative to the hull.
    public var x, y: Double
    public var run: Bool
    public init(x: Double = 0, y: Double = 0, run: Bool = false) { self.x = x; self.y = y; self.run = run }
}

public final class SkiffPilot: MovingHull {
    public enum Phase: String, Sendable { case tied, board, launch, free, floating, brake, `return`, dock, moored, land }
    public enum Alert: Sendable { case fleet, edge }

    public static let berth = Fleet.plans[Fleet.skiff]
    public static let gate = Vec2(berth.x, 369.4)
    static let tiedHeading = Double.pi / 2 - berth.rot
    private static let hull = HullResponse(scale: berth.scale, sail: berth.sail)
    private static let legSeconds = 2.25, warp = berth.z + 6.4

    public private(set) var phase = Phase.tied
    public private(set) var x = berth.x, z = berth.z
    public internal(set) var heading = tiedHeading
    public internal(set) var speed = 0.0, turn = 0.0, sway = 0.0
    /// Angle and strength of the oars.
    public private(set) var stroke = 0.0, effort = 0.0
    public private(set) var elapsed = 0.0, time = 0.0
    public private(set) var travelled = 0.0, trips = 0
    public private(set) var alert: Alert?
    let chart: LakeChart
    /// The boats that he took and left on the lake.
    var fleet: SkiffGuard? { didSet { chart.fleet = fleet } }
    private var path = [Leg(gate)]
    private var contacts: [LakeChart.Contact] = []
    private var checked: Vec2?
    private var crossingSeconds = legSeconds, dockedAt = 0.0

    init(_ chart: LakeChart) { self.chart = chart }

    var pos: Vec2 { Vec2(x, z) }
    var place: HullPlace { HullPlace(x: x, z: z, heading: heading) }
    private static func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    private static func blend(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    private static func near(_ x: Double, _ y: Double, _ k: Double, _ dt: Double) -> Double { y + (x - y) * exp(-k * dt) }

    private func change(_ p: Phase) {
        phase = p
        elapsed = 0
        alert = nil
        if p != .brake { checked = nil }
    }

    // MARK: What others ask

    public var isActive: Bool { phase != .tied && phase != .floating }
    public var isAuto: Bool { phase == .return }
    public var isSecured: Bool { [.board, .land, .moored, .tied].contains(phase) }
    public var isCrossing: Bool { phase == .board || phase == .land }
    public var isRowing: Bool { isActive && !isSecured }
    public var isRolling: Bool { phase == .free || isAuto || phase == .brake }
    public var canHop: Bool { phase == .free || phase == .moored || isAuto }
    public var canSwim: Bool { clearSide(1) || clearSide(-1) }
    public var isShallow: Bool { alert == .edge && !chart.atLimit(x, z) }
    var deckLoad: Double { phase == .floating ? 0 : 1 }
    public var velocity: Vec2 {
        let s = sin(heading), c = -cos(heading)
        return Vec2(s * speed - c * sway, c * speed + s * sway)
    }
    /// 0 on the pier, 1 at the oars.
    public var progress: Double {
        let k = clamp(elapsed / crossingSeconds)
        return phase == .land ? 1 - k : phase == .board ? k : isActive ? 1 : 0
    }
    /// The oar on the side of the pier only opens outside of the channel.
    public var reach: Double {
        if isSecured { return 0 }
        return phase == .launch || phase == .dock ? Self.blend(clamp((z - Self.warp) / 1.85)) : 1
    }
    /// 1 when the boarding plank stands up.
    public var rampFold: Double {
        if phase == .launch { return Self.blend(clamp(elapsed / 0.82)) }
        if phase == .moored || phase == .land { return 1 - Self.blend(clamp((time - dockedAt) / 0.57)) }
        return isSecured ? 0 : 1
    }
    /// The corners of the way back, the gate first.
    public var waypoints: [Vec2] { path.map(\.at) }

    /// Free water where he would fall, with the way that the boat still has.
    public func clearSide(_ side: Double) -> Bool {
        guard phase == .free, abs(side) == 1, chart.margin(x, z) >= 0.28 else { return false }
        let v = velocity
        if fleet?.clearSide(place, side, v) == false { return false }
        let dx = cos(heading) * side * 3.85 + v.x * 0.81, dz = sin(heading) * side * 3.85 + v.z * 0.81
        return [0.52, 0.8, 1].allSatisfy { k in
            let p = Vec2(x + k * dx, z + k * dz)
            return !(chart.terrain.heightAt(p) > -1.36) && !(chart.margin(p.x, p.z) < -2.23)
        }
    }

    // MARK: What he can do

    func board(approach: Double = 0) -> Bool {
        guard phase == .tied else { return false }
        crossingSeconds = Self.legSeconds + clamp(approach, 0, 4) * 0.52
        change(.board)
        (time, travelled, path) = (0, 0, [Leg(Self.gate)])
        return true
    }
    func dropAnchor(_ side: Double) -> Bool {
        guard clearSide(side) else { return false }
        sway += HullResponse.recoil(side, Self.hull.massKg)
        (turn, effort) = (0, 0)
        change(.floating)
        return true
    }
    /// A swimmer has already climbed to the seat.
    func climbAboard() -> Bool {
        if phase == .floating { change(.free); return true }
        guard board() else { return false }
        change(.launch)
        return true
    }
    func returnNow() -> Bool {
        guard phase == .free else { return false }
        change(.brake)
        return true
    }
    func resume() -> Bool {
        guard isAuto else { return false }
        change(.free)
        return true
    }
    func land() -> Bool {
        guard phase == .moored else { return false }
        crossingSeconds = Self.legSeconds
        change(.land)
        return true
    }
    /// Back on its ropes at once: only for a new beginning.
    func secure() {
        (speed, turn, sway, effort, stroke, time) = (0, 0, 0, 0, 0, 0)
        (x, z, heading, path) = (Self.berth.x, Self.berth.z, Self.tiedHeading, [Leg(Self.gate)])
        change(.tied)
        fleet?.reserve(place)
    }

    // MARK: Movement

    /// The anchor bites over a short distance.
    func drift(_ delta: Double) {
        guard phase == .floating, delta > 0, delta.isFinite, speed != 0 || sway != 0 else { return }
        let frame = min(0.25, delta), n = Int(ceil(frame * 120)), dt = frame / Double(n)
        for _ in 0..<n {
            let before = pos
            speed *= exp(-2.45 * dt)
            sway *= exp(-3.15 * dt)
            _ = manual(Helm(), dt)
            travelled += distance(pos, before)
            if hypot(speed, sway) < 0.015 { (speed, sway) = (0, 0); break }
        }
    }

    func tick(_ input: Helm, _ delta: Double) {
        guard isActive, delta.isFinite, delta > 0 else { return }
        let frame = min(0.5, delta), steps = Int(ceil(frame * 120)), dt = frame / Double(steps)
        for _ in 0..<steps where isActive {
            elapsed += dt
            time += dt
            let before = pos
            var desired = 0.0
            switch phase {
            case .board: if elapsed >= crossingSeconds { change(.launch) }
            case .launch: desired = channel(outward: true, dt)
            case .free, .brake: desired = manual(input, dt)
            case .return: desired = home(dt)
            case .dock: desired = channel(outward: false, dt)
            case .land: if elapsed >= crossingSeconds { change(.tied) }
            case .tied, .floating, .moored: break
            }
            travelled += distance(pos, before)
            effort = Self.near(effort, desired, 4.4, dt)
            stroke = (stroke + (0.37 + 0.28 * effort + 0.05 * abs(speed)) * 2 * .pi * dt).truncatingRemainder(dividingBy: 2 * .pi)
        }
    }

    /// Keeps only the corners of the way out that a straight way back would cut.
    private func trail(_ before: Vec2) {
        let last = path[path.count - 1].at, probe = checked ?? before
        checked = probe
        // More than 3.8 m from everything a check every 1.25 m is enough; closer, every 12 cm.
        if phase == .free && distance(probe, pos) < (contacts.isEmpty ? 1.25 : 0.12) { return }
        if (distance(pos, last) >= 96 || !chart.clear(last, pos)) && distance(probe, last) > 1e-5 {
            if path.count > 1 {
                let prev = path[path.count - 2].at, ax = last.x - prev.x, az = last.z - prev.z, bx = probe.x - last.x, bz = probe.z - last.z
                if ax * bx + az * bz > 0 && abs(ax * bz - az * bx) < 1e-9 * hypot(ax, az) { path.removeLast() }
            }
            path.append(Leg(probe))
        }
        checked = pos
    }

    private func manual(_ input: Helm, _ dt: Double) -> Double {
        let steering = phase == .free ? clamp(input.x, -1, 1) : 0, thrust = phase == .free ? clamp(input.y, -1, 1) : 0
        let power = abs(thrust) > 0.075 ? thrust : 0, rudder = abs(steering) > 0.075 ? steering : 0, hull = Self.hull, prior = heading
        turn = Self.near(turn, hull.turning(speed, rudder), 3.85 * hull.damping, dt)
        heading = Self.angle(heading + turn * dt)
        // Pulling against the way brakes before the oars drive the hull astern.
        let force = power * (power > 0 ? (input.run ? 3.55 : 2.3) : 1.46), brake = force * speed < 0 || phase == .brake ? 1.65 : 0
        speed += hull.acceleration(speed, force: force, stroke: 1 + 0.53 * sin(stroke), brake: brake) * dt
        sway = Self.near(sway, -0.26 * speed * turn, 3.2 * hull.damping, dt)
        let sx = sin(heading), cz = cos(heading), before = pos
        var dx = (sx * speed + cz * sway) * dt, dz = (-cz * speed + sx * sway) * dt
        contacts.removeAll(keepingCapacity: true)
        alert = nil
        let edge = chart.margin(x, z, &contacts).margin
        for c in contacts {
            let push = dx * c.nx + dz * c.nz
            if push >= -1e-6 * dt { continue }
            alert = c.traffic ? .fleet : .edge
            let soften = 1 - Self.blend(clamp((c.margin - 0.55) / 2.3))
            if soften == 0 { continue }
            dx -= push * soften * c.nx
            dz -= push * soften * c.nz
            // Only the speed towards the obstacle is lost.
            let along = sx * c.nx - cz * c.nz, across = cz * c.nx + sx * c.nz, into = speed * along + sway * across
            if into < 0 {
                let impulse = into * expm1(-58 * soften * dt)
                speed += impulse * along
                sway += impulse * across
            }
        }
        if let slide = fleet?.slide(self, prior: prior, dx, dz) {
            (dx, dz) = slide
            alert = .fleet
        }
        let room = chart.margin(x + dx, z + dz)
        if room > 0.39 || room > edge {
            x += dx
            z += dz
            if dx * dx + dz * dz > 1e-12 { trail(before) }
        } else {
            (speed, sway) = (0, 0)
        }
        if phase == .brake && hypot(speed, sway) < 0.11 {
            (speed, sway) = (0, 0)
            trail(before)
            path = chart.course(from: pos, trail: waypoints).reversed()
            change(.return)
        }
        return max(abs(power), abs(rudder) * 0.76)
    }

    private func point(_ goal: Double, _ dt: Double) -> Double {
        let old = heading
        heading = Self.angle(heading + clamp(Self.angle(goal - heading), -1.24 * dt, 1.24 * dt))
        turn = Self.near(turn, Self.angle(heading - old) / dt, 7.3, dt)
        return abs(Self.angle(goal - heading))
    }

    /// A step on a way of its own. The boats that he left there make room; until then it waits.
    private func advance(_ prior: Double, _ dx: Double, _ dz: Double, _ goal: Vec2, _ dt: Double) -> Bool {
        if fleet?.pass(place, prior: prior, dx, dz, goal: goal, dt) == false {
            (heading, speed, turn, alert) = (prior, 0, 0, .fleet)
            return false
        }
        x += dx
        z += dz
        alert = nil
        return true
    }

    private func home(_ dt: Double) -> Double {
        let next = path[path.count - 1], d = distance(pos, next.at), prior = heading
        var bearing = atan2(next.at.x - x, z - next.at.z)
        if let arc = next.arc { bearing = arc.start + Self.angle(arc.end - arc.start) * clamp(1 - d / arc.length) }
        let error = d > 0.03 ? point(bearing, dt) : 0, cruise = 3.55
        let aim = error > 0.71 ? 0 : next.through ? cruise : min(cruise, (2 * 1.6 * d).squareRoot())
        speed = towards(speed, aim, dt * (speed > aim ? 1.75 : 1.28))
        let step = min(speed * dt, d), k = d < 1e-8 ? 1 : step / d
        guard advance(prior, (next.at.x - x) * k, (next.at.z - z) * k, next.at, dt) else { return 0 }
        if step >= d {
            if !next.through { speed = 0 }
            if path.count > 1 { path.removeLast() } else { change(.dock) }
        }
        return min(1, 0.39 + speed * 0.18)
    }

    /// The protected water between the ropes and the gate. It comes back stern first, so it never sweeps over the pier.
    private func channel(outward: Bool, _ dt: Double) -> Double {
        let goal = outward ? Self.gate.z : Self.berth.z, d = abs(goal - z), tied = Self.tiedHeading, prior = heading
        let error = point(tied + Self.angle(.pi - tied) * Self.blend(clamp((z - Self.berth.z) / 5)), dt)
        let target = error > 0.15 ? 0 : min(outward ? 2.17 : 1.85, (2 * 1.12 * d).squareRoot())
        speed = towards(speed, outward ? target : -target, 1.23 * dt)
        let step = min(abs(speed) * dt, d)
        guard advance(prior, 0, outward ? step : -step, outward ? Self.gate : Self.berth.pos, dt) else { return 0 }
        if step >= d {
            (z, speed, turn, sway, heading) = (goal, 0, 0, 0, outward ? .pi : tied)
            change(outward ? .free : .moored)
            if !outward { dockedAt = time; trips += 1 }
        }
        return 0.63
    }
}
