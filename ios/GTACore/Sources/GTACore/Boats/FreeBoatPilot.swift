// A boat steered by hand, under oars or sail: port of src/free-boat-pilot.ts and of src/lake-wind.ts. It has no way home of
// its own: it stays where he leaves it.
import Foundation

enum LakeWind {
    /// A breeze from the west with slow gusts, the same for every sail: where it blows to, clockwise from north.
    static func at(_ time: Double) -> (direction: Double, gust: Double) { (.pi * 0.5 + 0.23 * sin(0.053 * time), 0.94 + 0.06 * sin(time * 0.27)) }

    /// `blow` is how much stronger than the breeze it is today.
    static func drive(_ time: Double, _ heading: Double, _ trim: Double, _ blow: Double = 1) -> (heel: Double, speed: Double) {
        let w = at(time), relative = w.direction - heading, s = sin(relative)
        return (0.038 * trim * w.gust * s * blow * blow, (5.95 + 1.18 * cos(relative) + 0.64 * s * s) * w.gust * blow)
    }
}

public final class FreeBoatPilot: MovingHull {
    public let id: Int
    public let plan: BoatPlan
    let water: FreeBoatWater
    let response: HullResponse
    public internal(set) var x, z, heading: Double
    public internal(set) var speed = 0.0, sway = 0.0, turn = 0.0
    /// Angle and strength of the oars, and how much of the sail is hauled in.
    public internal(set) var stroke = 0.0, effort = 0.0, trim = 0.0
    var windHeel = 0.0, blow = 1.0
    public internal(set) var time: Double
    public internal(set) var travelled = 0.0
    var hit: HullContact?
    /// He let it go: it stays there.
    public private(set) var anchored: Bool
    private var list = 0.0, pitch = 0.0, rock = 0.0, rocking = 0.0
    private var tether: Vec2?

    private static let trimPerAcceleration = 0.24 * Floatation.skiff.volume / (9.81 * Floatation.skiff.pitchMoment)
    private static let heelPerAcceleration = -0.064 * Floatation.skiff.volume / (9.81 * Floatation.skiff.rollMoment)

    init(_ id: Int, _ water: FreeBoatWater, at: Vec2, yaw: Double, time: Double, anchored: Bool = false) {
        self.id = id
        self.water = water
        self.time = time
        self.anchored = anchored
        plan = Fleet.plans[id]
        response = HullResponse(scale: plan.scale, sail: plan.sail)
        (x, z, heading) = (at.x, at.z, Self.angle(.pi / 2 - yaw))
    }

    private static func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    private static func near(_ v: Double, _ w: Double, _ rate: Double, _ dt: Double) -> Double { w + (v - w) * exp(-rate * dt) }

    var place: HullPlace { HullPlace(x: x, z: z, heading: heading) }
    public var yaw: Double { .pi / 2 - heading }
    public var velocity: Vec2 {
        let s = sin(heading), c = cos(heading)
        return Vec2(s * speed + c * sway, s * sway - c * speed)
    }
    func move(to p: Vec2, by way: Double) {
        (x, z) = (p.x, p.z)
        travelled += way
    }

    // MARK: Letting go

    func landing(_ seat: Point3, side: Double = 0) -> SideLanding? { anchored ? nil : water.release(id, place, seat: seat, side: side, way: velocity) }

    func dropAnchor(_ side: Double, _ seat: Point3) -> Bool {
        guard abs(side) == 1, landing(seat, side: side) != nil else { return false }
        anchored = true
        // At rest the anchor falls right here and its rope pulls the boat back.
        tether = hypot(speed, sway) < 0.015 ? Vec2(x, z) : nil
        sway += HullResponse.recoil(side, response.massKg)
        (turn, effort) = (0, 0)
        return true
    }
    func takeHelm(_ t: Double) -> Bool {
        guard anchored else { return false }
        (tether, time, anchored) = (nil, t, false)
        return true
    }
    func anchor() {
        stop()
        anchored = true
    }
    func stop() {
        tether = nil
        (speed, sway, turn, effort) = (0, 0, 0, 0)
        (windHeel, trim, list, pitch) = (0, 0, 0, 0)
        hit = nil
    }
    /// A push on its side makes it roll.
    func heel(_ impulse: Double) { rocking = clamp(rocking + impulse * 0.14 / response.massKg, -0.32, 0.32) }

    func drift(_ delta: Double) {
        guard anchored, delta > 0, delta.isFinite else { return }
        let frame = min(0.5, delta), steps = Int(ceil(frame * 120)), dt = frame / Double(steps)
        separate(frame)
        for _ in 0..<steps {
            rocking -= dt * (36 * rock + 6.4 * rocking)
            rock += dt * rocking
            if let t = tether {
                let dx = t.x - x, dz = t.z - z, s = sin(heading), c = cos(heading)
                speed += ((s * dx - c * dz) * 23 - 3.9 * speed) * dt
                sway += ((c * dx + s * dz) * 23 - 3.9 * sway) * dt
                if hypot(dx, dz) < 0.0005 && hypot(speed, sway) < 0.002 { tether = nil }
            }
            if tether == nil && hypot(speed, sway) < 0.015 {
                stop()
                if abs(rock) + abs(rocking) < 1e-5 { (rock, rocking) = (0, 0); break }
                continue
            }
            let prior = speed
            speed *= exp(-2.84 * dt)
            sway *= exp(-3.15 * dt)
            windHeel *= exp(-4.1 * dt)
            trim *= exp(-4.1 * dt)
            let v = velocity
            advance(v.x * dt, v.z * dt, heading, dt)
            balance(prior, dt)
        }
        water.track(id, place)
    }

    // MARK: Steering

    private func balance(_ prior: Double, _ dt: Double) {
        let push = clamp((speed - prior) / dt, -3, 3), f = Floatation.skiff
        pitch = Self.near(pitch, Self.trimPerAcceleration * push, f.pitchRate * response.damping, dt)
        list = Self.near(list, Self.heelPerAcceleration * speed * turn, f.rollRate * response.damping, dt)
    }

    /// A fishing boat can come some centimetres closer between two frames.
    private func separate(_ frame: Double) {
        guard let h = water.inspect(id, place), h.kind == .fleet else { return }
        let gap = min(h.depth + 0.002, 2.2 * frame)
        let r = water.sweep(id, place, HullPlace(x: x + h.nx * gap, z: z + h.nz * gap, heading: heading)).place
        move(to: r.at, by: hypot(r.x - x, r.z - z))
    }

    private func advance(_ dx: Double, _ dz: Double, _ a: Double, _ dt: Double) {
        func way(_ p: HullPlace) -> Double { hypot(p.x - x, p.z - z) }
        var end = water.sweep(id, place, HullPlace(x: x + dx, z: z + dz, heading: a))
        if let h = end.hit {
            hit = h
            // It slides along what it touches; when the turn is what does not fit, it only moves.
            let prior = h.kind == .fleet ? water.inspect(id, place) : nil, v = min(0, dx * h.nx + dz * h.nz)
            let push = prior.map { min($0.depth + 0.001, dt * 2.2) } ?? 0
            var slide = HullPlace(x: x + dx + h.nx * (push - v), z: z + dz + h.nz * (push - v), heading: a), other = water.sweep(id, place, slide)
            if other.hit != nil && abs(turn) > 0.0001 {
                slide.heading = heading
                let straight = water.sweep(id, place, slide)
                if straight.hit == nil || way(straight.place) > way(other.place) {
                    other = straight
                    turn *= exp(-30 * dt)
                }
            }
            if other.hit == nil || way(other.place) > way(end.place) { end = other }
            if !water.contacts.resolve(self, kg: response.massKg, h, heading: a) {
                let f = sin(a) * h.nx - cos(a) * h.nz, r = cos(a) * h.nx + sin(a) * h.nz, impulse = min(0, speed * f + sway * r) * expm1(-62 * dt)
                speed += impulse * f
                sway += impulse * r
            }
        }
        move(to: end.place.at, by: way(end.place))
        heading = end.place.heading
    }

    func tick(_ input: Helm, _ delta: Double) {
        guard !anchored, delta > 0, delta.isFinite else { return }
        func axis(_ v: Double) -> Double { v.isFinite && abs(v) > 0.075 ? clamp(v, -1, 1) : 0 }
        let frame = min(0.5, delta), steps = Int(ceil(frame * 120)), dt = frame / Double(steps)
        let rudder = axis(input.x), power = axis(input.y), h = response
        // The sail is hauled in only while he asks to go forward. Going astern is done with the oars.
        let area = plan.sail == .full ? 1 : plan.sail == .reefed ? 0.155 : 0, desired = area * max(0, power) * (input.run ? 1 : 0.46)
        hit = nil
        separate(frame)
        for _ in 0..<steps {
            time += dt
            let prior = speed
            turn = Self.near(turn, h.turning(speed, rudder), 3.85 * h.damping, dt)
            let a = Self.angle(heading + turn * dt)
            trim = Self.near(trim, desired, desired > trim ? 1.84 : 6.9, dt)
            let wind = LakeWind.drive(time, a, trim, blow)
            windHeel = wind.heel
            let pull = power > 0 ? trim * wind.speed * (0.277 + 0.179 * wind.speed) * h.scale * h.scale : 0
            let force = power * (power > 0 ? (input.run ? 3.55 : 2.3) : 1.46) * (1 - trim), brake = power * speed < 0 ? 1.65 : power != 0 ? 0 : 0.97
            speed += h.acceleration(speed, force: force, stroke: 1 + 0.53 * sin(stroke), pull: pull, brake: brake) * dt
            sway = Self.near(sway, -0.26 * speed * turn, 3.2 * h.damping, dt)
            let s = sin(a), c = cos(a)
            advance((s * speed + c * sway) * dt, (s * sway - c * speed) * dt, a, dt)
            balance(prior, dt)
            effort = Self.near(effort, max(abs(power), abs(rudder) * 0.76), 4.4, dt)
            stroke = (stroke + 2 * .pi * dt * (0.37 + 0.28 * effort + 0.05 * abs(speed))).truncatingRemainder(dividingBy: 2 * .pi)
        }
        water.track(id, place)
    }

    func pose(_ wave: BoatPose.Wave) -> BoatPose {
        let lake = BoatPose.plane(x, z, yaw, response.scale, wave)
        return BoatPose(x: x, y: lake.y - response.sink, z: z, yaw: yaw, pitch: lake.pitch * response.wave + pitch,
                        roll: lake.roll * response.wave + windHeel + list + rock)
    }
}
