// How the animals make room for the hero: port of src/fauna-avoidance.ts.
import Foundation

/// The hero on foot in the street, as the animals see him.
public struct Passerby {
    public var pos: Vec2
    /// Soles of his feet.
    public var y, vx, vz: Double
    /// The donkey that waits for his hand, and the one that is on its way to him.
    public var reserved: Animal?, called: Animal?
    public init(pos: Vec2, y: Double, vx: Double, vz: Double, reserved: Animal? = nil, called: Animal? = nil) {
        (self.pos, self.y, self.vx, self.vz, self.reserved, self.called) = (pos, y, vx, vz, reserved, called)
    }
    var pace: Double { hypot(vx, vz) }
}

struct AnimalManners {
    /// Where to go in this step, in metres from here, and how fast it may turn.
    struct Intent { var dx = 0.0, dz = 0.0, speed = 0.0; var turn: Double? }
    typealias Free = (_ x: Double, _ z: Double) -> Bool

    let ground: AnimalGround

    /// A bird below him while he jumps, or on another floor, is safe.
    static func notices(_ a: Animal, _ p: Passerby) -> Bool {
        if squared(p.pos, a.pos) < 4.38 * 4.38, p.y < a.y + AnimalBody(a).top, p.y + 1.76 > a.y { return true }
        guard a.kind == .chicken, let donkey = p.called else { return false }
        return squared(a.pos, donkey.pos) < 3.8 * 3.8 && abs(a.y - donkey.y) < 0.82
    }

    /// He comes first, unless the animal has something better to do.
    func intent(_ a: Animal, _ p: Passerby, _ dt: Double, _ isFree: Free) -> Intent? {
        if let c = a.cue, c.isLeading || c.offeredFrom != nil || c.response != .quiet { a.sideStep = nil; return nil }
        return a.kind == .donkey ? donkey(a, p, dt, isFree) : hen(a, p, dt, isFree)
    }

    private func donkey(_ a: Animal, _ p: Passerby, _ dt: Double, _ isFree: Free) -> Intent? {
        let d = distance(a.pos, p.pos), pace = p.pace
        if p.called != nil || (a.cue?.settled ?? 0) != 0 || a.cue?.isAccompanied == true { a.sideStep = nil }
        else if a.sideStep == nil && pace > 3.55 && d > 1.4 + a.radius { a.sideStep = stepAside(a, p, pace, isFree) }
        if var plan = a.sideStep {
            let dx = plan.goal.x - a.pos.x, dz = plan.goal.z - a.pos.z, left = hypot(dx, dz)
            if a.time < plan.until && left > 0.035 && pace > 0.65 {
                return Intent(dx: dx, dz: dz, speed: min(1.45 * a.scale, a.speed + 4.2 * dt, (5 * left).squareRoot()), turn: 2.6)
            }
            plan.until = min(plan.until, a.time)
            a.sideStep = plan
            if a.time < plan.until + 0.5 { return Intent() }
            a.sideStep = nil
        }
        if a.cue?.isAttentive != true && d > a.radius + 1.34 { return nil }
        let speed = a.speed - 2.2 * dt
        return speed > 0.02 && d > a.radius + 0.55 ? Intent(dx: sin(a.heading), dz: -cos(a.heading), speed: speed) : Intent()
    }

    private func hen(_ a: Animal, _ p: Passerby, _ dt: Double, _ isFree: Free) -> Intent? {
        if p.called != nil || a.sideStep?.donkey != nil {
            if let passage = roomForTheSaddle(a, p, dt, isFree) { return passage }
            if a.sideStep?.donkey != nil { a.sideStep = nil }
        }
        let d = distance(a.pos, p.pos), pace = p.pace
        if a.sideStep == nil && pace > 1.02 && (a.cue?.settled ?? 0) == 0 { a.sideStep = stepAside(a, p, pace, isFree) }
        if var plan = a.sideStep {
            let x = plan.goal.x - a.pos.x, z = plan.goal.z - a.pos.z, left = hypot(x, z)
            if a.time < plan.until {
                if left > 0.035 && (pace > 0.48 || d < 1.1) {
                    return Intent(dx: x, dz: z, speed: min(0.675 * a.scale, a.speed + 2.65 * dt, (4.8 * left).squareRoot()))
                }
                plan.until = a.time
                a.sideStep = plan
            }
            if a.time < plan.until + 0.48 { return Intent() }
            a.sideStep = nil
        }
        // Not into a passing boot, for all the grain in his bag.
        return d < a.radius + 0.63 || pace > 1.02 && d < a.radius + 1.45 ? Intent() : nil
    }

    /// The short way out of his path, always with steps forward.
    private func stepAside(_ a: Animal, _ p: Passerby, _ speed: Double, _ isFree: Free) -> SideStep? {
        let ux = p.vx / speed, uz = p.vz / speed, dx = a.pos.x - p.pos.x, dz = a.pos.z - p.pos.z
        let along = dx * ux + dz * uz, side = dz * ux - dx * uz, large = a.kind == .donkey
        if along <= 0.03 || along > max(2.33, speed * 1.08 + 0.52) || abs(side) > (large ? a.radius + 0.26 : 0.75) { return nil }
        if AnimalBody(a).sweep(p.pos, Vec2(p.pos.x + ux * along, p.pos.z + uz * along)) > 0.11 { return nil }
        // Behind a wall he frightens nobody.
        let n = Int((hypot(dx, dz) / 0.24).rounded(.up))
        for i in stride(from: 1, to: n, by: 1) {
            let u = Double(i), k = Double(n)
            if ground.isBlocked(p.pos.x + dx * u / k, p.pos.z + dz * u / k) { return nil }
        }
        let facing = sin(a.heading) * ux - cos(a.heading) * uz, right = -sin(a.heading) * uz - cos(a.heading) * ux
        let sign: Double = abs(side) > 0.1 ? (side < 0 ? -1 : 1) : right < 0 ? -1 : 1
        for dir in abs(side) > 0.1 ? [sign] : [sign, -sign] {
            let width = min(large ? 1.4 : 0.78, max(0.23, 0.36 + a.radius - side * dir)), forward = max(-0.12, 0.22 * facing) + 0.17
            let x = ux * forward - uz * width * dir, z = uz * forward + ux * width * dir
            for part in [1, 0.55] where isFree(a.pos.x + x * part, a.pos.z + z * part) && isFree(a.pos.x + x * part * 0.5, a.pos.z + z * part * 0.5) {
                return SideStep(goal: Vec2(a.pos.x + x * part, a.pos.z + z * part), until: a.time + 2.05)
            }
        }
        return SideStep(goal: a.pos, until: a.time)
    }

    /// The grain in his bag also draws the hens when he whistles for the donkey. They leave it a track, and him a way from
    /// the muzzle around either shoulder to the blanket.
    private func roomForTheSaddle(_ a: Animal, _ p: Passerby, _ dt: Double, _ isFree: Free) -> Intent? {
        guard let mount = p.called, mount.kind == .donkey else {
            guard let plan = a.sideStep, plan.donkey != nil else { return nil }
            if a.time < plan.until && p.pace <= 1.02 { return Intent() }
            a.sideStep = nil
            return nil
        }
        let x = mount.pos.x - p.pos.x, z = mount.pos.z - p.pos.z, d = hypot(x, z)
        guard d > 0.45 && d < 16 else { return nil }
        let ux = x / d, uz = z / d, dx = a.pos.x - p.pos.x, dz = a.pos.z - p.pos.z
        let along = dx * ux + dz * uz, side = dx * uz - dz * ux, past = along - d
        // Half the donkey, his body, the gap for mounting and air around the bird.
        let body = 0.30 + 0.314 * mount.scale, edge = a.radius + 0.10
        let flank = body + 0.30 + 0.18 + 0.30 + edge, tail = body + 0.57 * mount.scale + edge
        if along < -1.4 || past > tail + 0.5 || abs(side) > flank + 0.66 { return nil }
        var plan = a.sideStep?.donkey == mount.id ? a.sideStep! : SideStep(goal: a.pos, until: 0, donkey: mount.id)
        defer { a.sideStep = plan }
        plan.until = a.time + 2.5
        let limit = along < 2.58 ? flank : mount.radius + a.radius + 0.12
        let escape = min(along + 0.75, limit - abs(side), past > 0 ? tail - hypot(past, side) : .infinity)
        if escape <= 0 {
            (plan.goal, plan.retry) = (a.pos, a.time + 0.24)
            return Intent()
        }
        if plan.retry == nil || a.time >= plan.retry! && (!a.isMoving || distance(plan.goal, a.pos) < 0.06) {
            let right = sin(a.heading) * uz + cos(a.heading) * ux
            let sign: Double = abs(side) > 0.07 ? (side < 0 ? -1 : 1) : right < 0 ? -1 : 1
            let safe = min(hypot(dx, dz), a.radius + 0.33)
            func tries(_ forward: Double, _ out: Double) -> Bool {
                let k = min(1, 1.12 / hypot(forward, out)), sx = k * (forward * ux + out * uz), sz = k * (forward * uz - out * ux)
                for i in 1...3 {
                    let u = Double(i) / 3
                    if hypot(dx + sx * u, dz + sz * u) < safe || !isFree(a.pos.x + sx * u, a.pos.z + sz * u) { return false }
                }
                plan.goal = Vec2(a.pos.x + sx, a.pos.z + sz)
                return true
            }
            let shift = sign * (limit + 0.13) - side
            var found = along < 0.18 && tries(-0.88 - along, sign * 0.24) || past > 0.5 && tries(tail + 0.1 - past, sign * 0.18)
            found = found || tries(0.12, shift) || tries(-0.42, shift) || tries(0.62, shift)
            found = found || abs(side) < 0.24 && tries(0.18, -sign * (limit + 0.13) - side) || tries(-0.08, 0.49 * shift)
            if !found { plan.goal = a.pos }
            plan.retry = a.time + 0.42
        }
        let vx = plan.goal.x - a.pos.x, vz = plan.goal.z - a.pos.z, left = hypot(vx, vz)
        if left < 0.04 { return Intent() }
        let brake = (2.9 * min(left - 0.03, escape + 0.008)).squareRoot()
        return Intent(dx: vx, dz: vz, speed: min(0.535 * a.scale, a.speed + 1.6 * dt, brake), turn: 2.6)
    }

    // MARK: Turning beside him

    /// Whether the body can go to `heading` and move by (sx, sz) without touching him. Seen from the animal he moves on an
    /// arc, which is tested in short straight pieces.
    func canTurn(_ a: Animal, _ p: Passerby, to heading: Double, _ sx: Double = 0, _ sz: Double = 0) -> Bool {
        let turn = turnBetween(a.heading, heading), x = p.pos.x - a.pos.x, z = p.pos.z - a.pos.z
        if x * x + z * z > (a.radius + 0.99) * (a.radius + 0.99) { return true }
        let body = AnimalBody(a), parts = max(1, Int((abs(turn) / 0.08).rounded(.up))), least = min(0.022, body.gap(p.pos)) - 1e-7
        let slopes = sx != 0 || sz != 0 || a.incline != Incline()
        var last = p.pos, moved = body
        for i in 1...parts {
            let f = Double(i) / Double(parts), c = cos(turn * f), s = sin(turn * f), u = x - sx * f, v = z - sz * f
            let q = Vec2(a.pos.x + u * c + v * s, a.pos.z + v * c - u * s)
            if body.sweep(last, q) < least { return false }
            if slopes {
                moved.pos = Vec2(a.pos.x + sx * f, a.pos.z + sz * f)
                moved.heading = a.heading + turn * f
                moved.incline = ground.incline(moved.pos, heading: moved.heading, radius: a.radius)
                if moved.gap(p.pos) < least { return false }
            }
            last = q
        }
        return true
    }

    /// He may offer water right beside a hoof. If the bowl would touch his boot, the donkey first makes room the other way.
    func offerHeading(_ a: Animal, _ p: Passerby, _ heading: Double, _ dt: Double) -> Double {
        if canTurn(a, p, to: heading) { return heading }
        if a.cue?.response == .water {
            let body = AnimalBody(a), gap = body.gap(p.pos), side = sin(heading - a.heading)
            if gap < 0.005 {
                let away = a.heading - (side > 0 ? 1.8 : side < 0 ? -1.8 : 0) * dt
                if body.gap(p.pos, heading: away) > gap && canTurn(a, p, to: away) { return atan2(sin(away), cos(away)) }
            }
        }
        return a.heading
    }
}
