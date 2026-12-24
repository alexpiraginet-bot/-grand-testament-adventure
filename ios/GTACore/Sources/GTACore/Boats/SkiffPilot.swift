// The rowed skiff: port of src/harbor-ride-pilot.ts, 1/120 s substeps. With the ports of the region in its chart it also has a
// sail, crosses the lake by itself and lies at the piers of the other towns; without them it only knows its own pier.
import Foundation

public struct Helm: Equatable, Sendable {
    /// Right and forward, −1…1, relative to the hull.
    public var x, y: Double
    public var run: Bool
    public init(x: Double = 0, y: Double = 0, run: Bool = false) { self.x = x; self.y = y; self.run = run }
}

public final class SkiffPilot: MovingHull {
    public enum Phase: String, Sendable {
        case tied, board, launch, free, floating, brake, `return`, dock, moored, land
        /// To a port, backwards to its pier, his steps to the land, on land, back on board, and out of the channel.
        case voyage, anchor, quay, ashore, reboard, depart
    }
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
    /// Strength of the wind of the lake, 1 in the breeze.
    var blow = 1.0
    public private(set) var travelled = 0.0, trips = 0
    public private(set) var alert: Alert?
    /// The port where it lies or to which it goes, and how often he arrived at one.
    public private(set) var port: RegionalPort?
    public private(set) var landings = 0
    /// The sail is wanted, how much of it is hauled in, and how the wind heels the hull.
    public private(set) var canvas = false
    public private(set) var hoist = 0.0, windHeel = 0.0
    /// How much faster the time of a passage runs, up to 4.
    public private(set) var pace = 1.0
    var chart: LakeChart { didSet { chart.fleet = fleet } }
    /// The boats that he took and left on the lake.
    var fleet: SkiffGuard? { didSet { chart.fleet = fleet } }
    /// The way home, the gate first; to a port the way ahead, the port first.
    private var path = [Leg(gate)], ahead: [Leg] = []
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

    public var isActive: Bool { phase != .tied && phase != .floating && phase != .ashore }
    public var isAuto: Bool { phase == .return || phase == .voyage }
    public var isSecured: Bool { [.board, .land, .moored, .tied].contains(phase) }
    /// He walks between the boat and the pier of a port.
    var isBoardingAway: Bool { phase == .quay || phase == .reboard }
    public var isOnPier: Bool { phase == .ashore || isBoardingAway }
    public var isCrossing: Bool { phase == .board || phase == .land || isBoardingAway }
    public var isFlying: Bool { hoist > 0.12 }
    public var isRowing: Bool { isActive && !isSecured && !isBoardingAway && !isFlying }
    public var isRolling: Bool { phase == .free || isAuto || phase == .brake }
    public var canHop: Bool { phase == .free || phase == .moored || isAuto }
    public var canSwim: Bool { clearSide(1) || clearSide(-1) }
    public var isShallow: Bool { alert == .edge && !chart.atLimit(x, z) }
    var deckLoad: Double {
        if phase == .ashore || phase == .floating { return 0 }
        if !isBoardingAway { return 1 }
        return 1 - Self.blend(clamp((phase == .quay ? elapsed : crossingSeconds - elapsed) / 0.92))
    }
    /// Far from the pier, in deep water with room to turn.
    public var canHoist: Bool {
        !chart.ports.isEmpty && phase == .free && distance(pos, Self.gate) > 114 && chart.terrain.heightAt(x, z) < -2.2 && chart.margin(x, z) > 6
    }
    public var velocity: Vec2 {
        let s = sin(heading), c = -cos(heading)
        return Vec2(s * speed - c * sway, c * speed + s * sway)
    }
    /// 0 on the pier, 1 at the oars.
    public var progress: Double {
        let k = clamp(elapsed / crossingSeconds)
        return phase == .land || phase == .quay ? 1 - k : isCrossing ? k : isActive ? 1 : 0
    }
    /// The oar on the side of the pier only opens outside of the channel.
    public var reach: Double {
        if isSecured || isOnPier { return 0 }
        if let port, phase == .anchor || phase == .depart { return Self.blend(clamp((distance(pos, port.berth) - 4) / 2)) }
        return phase == .launch || phase == .dock ? Self.blend(clamp((z - Self.warp) / 1.85)) : 1
    }
    /// 1 when the boarding plank stands up.
    public var rampFold: Double {
        if phase == .launch { return Self.blend(clamp(elapsed / 0.82)) }
        if phase == .moored || phase == .land { return 1 - Self.blend(clamp((time - dockedAt) / 0.57)) }
        return isSecured ? 0 : 1
    }
    /// The corners of the way, its end first.
    public var waypoints: [Vec2] { (phase == .voyage ? ahead : path).map(\.at) }

    /// Free water where he would fall, with the way that the boat still has.
    public func clearSide(_ side: Double) -> Bool {
        guard phase == .free, !canvas, hoist <= 0.02, abs(side) == 1, chart.margin(x, z) >= 0.28 else { return false }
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
        (turn, effort, windHeel, pace) = (0, 0, 0, 1)
        change(.floating)
        return true
    }
    /// A swimmer has already climbed to the seat.
    func climbAboard() -> Bool {
        if phase == .floating { change(.free); return true }
        if phase == .ashore { change(.depart); return true }
        guard board() else { return false }
        change(.launch)
        return true
    }
    func returnNow() -> Bool {
        guard phase == .free || phase == .voyage, !isMoored else { return false }
        (port, canvas) = (nil, false)
        change(.brake)
        return true
    }
    func head(to p: RegionalPort) -> Bool {
        guard phase == .free || isAuto, !isMoored, p != port, chart.ports.contains(p) else { return false }
        (port, canvas) = (p, false)
        change(.brake)
        return true
    }
    func toggleSail() -> Bool {
        guard phase == .free, !isMoored, canvas || canHoist else { return false }
        canvas.toggle()
        return true
    }
    func resume() -> Bool {
        guard isAuto else { return false }
        (port, canvas) = (nil, false)
        change(.free)
        return true
    }
    func land() -> Bool {
        guard phase == .moored else { return false }
        crossingSeconds = Self.legSeconds
        change(.land)
        return true
    }
    /// From the pier of a port, `approach` metres before the boat.
    func reboard(approach: Double) -> Bool {
        guard phase == .ashore, port != nil else { return false }
        crossingSeconds = Self.legSeconds + approach / 2.24
        change(.reboard)
        return true
    }
    /// Back on its ropes at once, at home or at a port: only for a new beginning.
    func secure(at id: String? = nil) {
        (speed, turn, sway, effort, stroke, time) = (0, 0, 0, 0, 0, 0)
        (hoist, windHeel, pace, canvas, mooring, deep, waits) = (0, 0, 1, false, nil, nil, false)
        (x, z, heading, path, ahead, port) = (Self.berth.x, Self.berth.z, Self.tiedHeading, [Leg(Self.gate)], [], nil)
        change(.tied)
        if let id { _ = restore(at: id) }
        fleet?.reserve(place)
    }
    /// At the pier where an earlier visit ended. Every place comes from the chart, never from the save.
    func restore(at id: String) -> Bool {
        guard phase == .tied, time == 0, let p = chart.ports.first(where: { $0.site.id == id }) else { return false }
        (port, x, z, heading) = (p, p.berth.x, p.berth.z, p.heading)
        (speed, turn, sway, effort, hoist, windHeel, pace, canvas) = (0, 0, 0, 0, 0, 0, 1, false)
        path = [Leg(Self.gate)] + chart.course(from: Self.gate, to: p, trail: [Self.gate]).map { Leg($0.at) }
        change(.ashore)
        return true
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
        let frame = min(0.5, delta)
        // Only the clock of a passage under sail runs faster; the steps on the water stay as short.
        let hurries = input.run && input.y >= 0 && abs(input.x) < 0.08
        let isFast = canvas && (isAuto || hurries) && chart.terrain.heightAt(x, z) < -3.1
        let goal = 1 + (isFast ? 3 * Self.blend(hoist) : 0)
        pace = isAuto ? towards(pace, goal, frame * 3.8) : goal
        let steps = Int(ceil(frame * pace * 120)), dt = frame * pace / Double(steps)
        for _ in 0..<steps where isActive {
            elapsed += dt
            time += dt
            hoist = towards(hoist, canvas ? 1 : 0, (canvas ? 0.53 : 0.81) * dt)
            let before = pos
            var desired = 0.0
            switch phase {
            case .board: if elapsed >= crossingSeconds, !waits { change(.launch) }
            case .launch: desired = channel(outward: true, dt)
            case .free, .brake: desired = moor(dt) ?? manual(input, dt)
            case .return, .voyage: desired = home(dt)
            case .anchor: desired = approach(outward: false, dt)
            case .quay: if elapsed >= crossingSeconds { landings += 1; change(.ashore) }
            case .reboard: if elapsed >= crossingSeconds { change(.depart) }
            case .depart: desired = approach(outward: true, dt)
            case .dock: desired = channel(outward: false, dt)
            case .land: if elapsed >= crossingSeconds { change(.tied) }
            case .tied, .floating, .moored, .ashore: break
            }
            travelled += distance(pos, before)
            effort = Self.near(effort, desired, 4.4, dt)
            stroke = (stroke + (0.37 + 0.28 * effort + 0.05 * abs(speed)) * 2 * .pi * dt).truncatingRemainder(dividingBy: 2 * .pi)
        }
    }

    /// Somebody else is still on his way into the boat: the ropes stay on until he is in it.
    var waits = false
    /// Where a scene wants the boat to lie, nearer to the land than he may row. Without it the boat goes back to deep water by itself.
    var mooring: (at: Vec2, heading: Double)?
    /// The last place in deep water on that way.
    private var deep: Vec2?
    /// It is on such a way, or lies there.
    public var isMoored: Bool { phase == .free && deep != nil }
    /// It lies still where it was meant to.
    public var isThere: Bool { mooring.map { distance($0.at, pos) < 0.12 && abs(Self.angle($0.heading - heading)) < 0.04 } ?? false }

    /// Slow strokes to the place of a scene or back from it; nil when he has the boat for himself.
    private func moor(_ dt: Double) -> Double? {
        guard phase == .free, mooring != nil || deep != nil else { return nil }
        if deep == nil { deep = pos }
        guard let goal = mooring?.at ?? deep else { return nil }
        let left = distance(pos, goal), pace = min(0.85, 0.05 + left * 0.55), dx = goal.x - pos.x, dz = goal.z - pos.z
        // Into the shallows over the bow, and out again astern.
        let facing = mooring?.heading ?? heading, turned = Self.angle(facing - heading)
        turn = clamp(turned * 0.8, -0.3, 0.3)
        heading = Self.angle(heading + turn * dt)
        canvas = false
        let ready = abs(turned) < 0.5 ? 1.0 : 0.25, way = left > 0.02 ? min(left, pace * ready * dt) : 0
        if left > 0.02 { x += dx / left * way; z += dz / left * way }
        speed = Self.near(speed, left > 0.02 ? (dx * sin(heading) - dz * cos(heading)) / left * pace * ready : 0, 3, dt)
        sway = 0
        alert = nil
        if mooring == nil, left <= 0.05 { deep = nil }
        return left > 0.25 ? 0.42 : abs(turn) > 0.03 ? 0.25 : 0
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
        if canvas && (power < 0 || distance(pos, Self.gate) < 82 || chart.atLimit(x, z) || chart.terrain.heightAt(x, z) > -1.7) { canvas = false }
        turn = Self.near(turn, hull.turning(speed, rudder), 3.85 * hull.damping, dt)
        heading = Self.angle(heading + turn * dt)
        // Pulling against the way brakes before the oars drive the hull astern.
        let force = power * (power > 0 ? (input.run ? 3.55 : 2.3) : 1.46) * (1 - hoist), brake = force * speed < 0 || phase == .brake ? 1.65 : 0
        let wind = windSpeed(), pull = canvas ? hoist * wind * (0.277 + 0.179 * wind) : 0
        speed += hull.acceleration(speed, force: force, stroke: 1 + 0.53 * sin(stroke), pull: pull, brake: brake) * dt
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
            let route: [Leg] = chart.course(from: pos, to: port, trail: path.map(\.at)).reversed()
            if port == nil {
                path = route
            } else {
                ahead = route
                if distance(pos, path[path.count - 1].at) > 1e-6 { path.append(Leg(pos)) }
            }
            change(port == nil ? .return : .voyage)
        }
        return max(abs(power), abs(rudder) * 0.76)
    }

    /// The speed that the wind gives on this bearing. Who steers trims the yard; tacking is part of the number.
    private func windSpeed() -> Double {
        if !canvas && hoist == 0 { windHeel = 0; return 0 }
        let w = LakeWind.drive(time, heading, hoist, blow)
        windHeel = w.heel
        return w.speed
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
        let next = phase == .voyage ? ahead[ahead.count - 1] : path[path.count - 1], d = distance(pos, next.at), prior = heading
        var bearing = atan2(next.at.x - x, z - next.at.z)
        if let arc = next.arc { bearing = arc.start + Self.angle(arc.end - arc.start) * clamp(1 - d / arc.length) }
        let error = d > 0.03 ? point(bearing, dt) : 0
        if !chart.ports.isEmpty {
            canvas = (next.through || d > 45) && distance(pos, Self.gate) > 114 && error < 0.22 && chart.terrain.heightAt(x, z) < -2
        }
        let cruise = 3.55 + hoist * (windSpeed() - 3.55)
        let aim = error > 0.71 ? 0 : next.through ? cruise : min(cruise, (2 * 1.6 * d).squareRoot())
        speed = towards(speed, aim, dt * (speed > aim ? 1.75 : 1.28))
        let step = min(speed * dt, d), k = d < 1e-8 ? 1 : step / d
        guard advance(prior, (next.at.x - x) * k, (next.at.z - z) * k, next.at, dt) else { return 0 }
        if step >= d {
            if !next.through { speed = 0 }
            if phase == .voyage {
                path.append(Leg(next.at))
                if ahead.count > 1 { ahead.removeLast() } else { change(.anchor) }
            } else if path.count > 1 {
                path.removeLast()
            } else {
                change(.dock)
            }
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

    /// Between the last mark of a port and its pier, always with the bow to the lake.
    private func approach(outward: Bool, _ dt: Double) -> Double {
        guard let p = port else { return 0 }
        let goal = outward ? p.approach : p.berth, prior = heading, d = distance(pos, goal), error = point(p.heading, dt)
        let target = error > 0.04 ? 0 : min(1.78, (2 * 1.16 * d).squareRoot())
        speed = towards(speed, outward ? target : -target, 1.27 * dt)
        let step = min(abs(speed) * dt, d), k = d < 1e-8 ? 1 : step / d
        guard advance(prior, (goal.x - x) * k, (goal.z - z) * k, goal, dt) else { return 0 }
        if step >= d {
            (heading, turn, speed, sway) = (p.heading, 0, 0, 0)
            if outward {
                // From here only the way home counts, not the visits before.
                path = chart.course(from: pos, trail: path.map(\.at)).reversed()
                port = nil
                change(.free)
            } else {
                crossingSeconds = Self.legSeconds + distance(p.site.at, p.gate) / 2.24
                change(.quay)
            }
        }
        return 0.57
    }
}
