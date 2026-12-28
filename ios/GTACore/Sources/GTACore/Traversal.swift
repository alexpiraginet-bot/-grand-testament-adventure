// Port of src/traversal.ts: fixed 1/120 s substeps for walking, jumping, falling, wading, swimming,
// climbing, riding a deck and the running vault (StoneVault.swift). The dive (free-dive.ts) is not
// ported yet; the original runs without it when a space offers none.
import Foundation

public enum Motion {
    public static let step = 1.0 / 120
    public static let gravity = 12.9
    public static let launch = 4.82
    public static let fallLimit = 24.0
    public static let grace = 0.104
    public static let buffer = 0.145
    public static let snap = 0.158
    public static let waterline = 1.24
    public static let swimStart = 0.96
    public static let swimEnd = 0.83
    public static let boostTime = 0.59
    public static let climbSeconds = 1.02
    public static let climbReach = 0.418
    public static let walkSpeed = 2.5
    /// How fast he runs in this game, wherever he runs. The web version runs at 5.2, which on his short stride is a scurry.
    public static let runSpeed = 4.6
    public static let swimSpeed = 1.62
    public static let swimFast = 2.48
    static let overboardSpeed = 4.25
}

public final class Walker {
    public var pos: Vec2
    public var heading: Double
    public init(pos: Vec2 = Vec2(0, 0), heading: Double = 0) { self.pos = pos; self.heading = heading }
}

public struct Drive: Equatable, Sendable {
    public var x, z: Double
    public var run, jump: Bool
    public var walkSpeed: Double?
    /// He moves as a man with a mass. Not for a walk that something leads to an exact place.
    public var hasWeight = false
    public var loaded: Bool
    /// The leap of the original rises 0.90 m. A man's rises half a metre on the spot, a little more from a run, and falls as everything does.
    var gravity: Double { hasWeight ? 9.81 : Motion.gravity }
    func launch(_ speed: Double) -> Double { hasWeight ? 3.13 + 0.25 * smoothstep(speed, 1.5, 4.5) : Motion.launch }
    public init(x: Double = 0, z: Double = 0, run: Bool = false, jump: Bool = false, walkSpeed: Double? = nil, loaded: Bool = false) {
        self.x = x; self.z = z; self.run = run; self.jump = jump; self.walkSpeed = walkSpeed; self.loaded = loaded
    }
}

/// A ledge the hero can hold: a boat, a pier or a stone.
public struct Grip: Equatable, Sendable {
    public var point: Vec2
    public var edge: Vec2
    public var top, floor, heading: Double
    public var alignment: Double?
    /// Where he goes first, along the side of the hull, when what he touches is not the rail.
    public var way: [Vec2] = []
    public var boat = false
    /// Which boat of the fleet.
    public var vessel: Int?
    /// The hands find stone instead of wood.
    public var stone = false
    /// How high the stone is above the feet that reach for it, 0 for wood.
    public var rise = 0.0
    public var helm: Double?
    public init(point: Vec2, edge: Vec2, top: Double, floor: Double, heading: Double,
                alignment: Double? = nil, boat: Bool = false, vessel: Int? = nil, helm: Double? = nil) {
        self.point = point; self.edge = edge; self.top = top; self.floor = floor; self.heading = heading
        self.alignment = alignment; self.boat = boat; self.vessel = vessel; self.helm = helm
    }
}

/// What the world answers to the controller.
public struct TravelSpace {
    public var support: (_ x: Double, _ z: Double, _ y: Double, _ standing: Bool) -> Double
    public var ceiling: (_ x: Double, _ z: Double, _ y: Double) -> Double = { _, _, _ in .infinity }
    public var move: (_ p: Vec2, _ dx: Double, _ dz: Double, _ y: Double, _ standing: Bool) -> Vec2 = { p, dx, dz, _, _ in
        Vec2(x: p.x + dx, z: p.z + dz)
    }
    public var riser: ((_ x: Double, _ z: Double, _ y: Double) -> Double)?
    public var wave: ((_ x: Double, _ z: Double) -> Double)?
    /// Height of water that holds him up as ground does, where it does.
    public var carries: ((_ x: Double, _ z: Double) -> Double?)?
    public var ledge: ((_ p: Vec2, _ y: Double, _ heading: Double, _ drive: Drive, _ speed: Double) -> Grip?)?
    public var climbEnd: ((Grip) -> Void)?
    /// Asked at a running take-off from the ground.
    public var vault: ((_ p: Vec2, _ y: Double, _ heading: Double, _ drive: Drive, _ vx: Double, _ vz: Double) -> RunningVault?)?
    public init(support: @escaping (Double, Double, Double, Bool) -> Double) { self.support = support }
}

public final class Traversal {
    public enum Mode: String, Sendable { case ground, wade, swim, jump, fall, climb }
    public enum Button: String, Sendable { case jump, swim, climb }
    public enum Catch: String, Sendable { case step, load }
    public struct Totals: Equatable, Sendable {
        public var jumps = 0, falls = 0, landings = 0, entries = 0, climbs = 0, kicks = 0, vaults = 0
        public var swum = 0.0
    }
    private struct Climb { var grip: Grip; var start: Vec2; var fromY, fromHeading, time: Double; var patience = 0.0 }

    public private(set) var y = 0.0, vy = 0.0, vx = 0.0, vz = 0.0
    public private(set) var ground = 0.0, depth = 0.0
    public private(set) var wet = false, swimming = false, airborne = false
    /// He stands on the water.
    public private(set) var onLake = false
    public private(set) var swim = 0.0, air = 0.0, land = 0.0, stroke = 0.0
    /// Impulses of the last update.
    public private(set) var leap = false, kick = false, grabbed = false, tripped = false
    public private(set) var landed = 0.0, splash = 0.0
    public private(set) var totals = Totals()
    public private(set) var stumbles = 0
    public private(set) var caughtOn: Catch?
    /// Height of the last fall and knee flexion after it.
    public private(set) var impactHeight = 0.0
    public private(set) var recovery = 0.0
    public private(set) var boost = 0.0

    /// How fast he runs without weight. Whoever compares him with the web version gives him its speed.
    public var runSpeed = Motion.runSpeed
    /// How he starts, brakes and turns when his steps have weight, and the turn of his body now in radians a second.
    public var weight = Weight()
    public private(set) var turnRate = 0.0
    /// The speed and the heading that the stick asks for, while he is on his own feet.
    /// How fast the stick wants him to go, 0 when it is let go.
    private(set) var aim: Double?
    private var goal: Double?
    private var grade = 0.0
    /// What pulls him down in this flight, the same from the ground to the ground.
    public private(set) var gravity = Motion.gravity

    private var cooldown = 0.0, dismount = 0.0, launchHeading = 0.0
    private var aboard = false, platformY = 0.0, platformSpeed = 0.0
    private var buffer = 0.0, grace = 0.0, sinceWet = 0.0, clock = 0.0
    private var initialized = false, last = Vec2(0, 0)
    private var grip: Grip?
    private var climb: Climb?
    private var vault: RunningVault?
    /// The last landing, timed at the contact inside the frame. Only the knees follow it.
    private var impactAt = -Double.infinity, impactPower = 0.0
    private var fallFrom = 0.0
    private var running = false, catchAt = -Double.infinity, catchPower = 0.0

    public init() {}

    public var standing: Bool { !airborne && !swimming && climb == nil }
    public var climbing: Bool { climb != nil }
    public var vaulting: Bool { vault != nil }
    /// Nothing carries his feet: he is in the air, swims or pulls himself up.
    public var inMotion: Bool { airborne || swimming || climbing }
    /// Jumping from a boat over its side.
    public var isClearingBoat: Bool { dismount > 0 }
    public var onStone: Bool { (grip ?? climb?.grip)?.stone ?? false }
    /// What he can hold is the side of a boat.
    public var atBoat: Bool { grip?.boat ?? false }
    /// Camera datum. It differs from y only while he passes over a wall.
    public var followY: Double { vault?.followY ?? y }

    /// What the body needs to know about water, air, walls and landings.
    public var pose: HeroMotion {
        var m = HeroMotion()
        (m.swim, m.stroke, m.depth) = (swim, stroke, depth)
        (m.air, m.vy, m.land, m.stumble) = (air, vy, land, stumble)
        (m.aim, m.goal) = (aim, goal)
        m.gravity = gravity
        if let vault { m.vault = vault.pose; return m }
        if let c = climb, c.grip.way.isEmpty {
            m.climb = max(0, c.time) / Motion.climbSeconds
            m.isAtPier = c.grip.alignment != nil
            m.stone = c.grip.rise
            m.ledgeY = c.grip.top - y
            m.ledgeZ = (c.grip.edge.x - last.x) * sin(c.grip.heading) - (c.grip.edge.z - last.z) * cos(c.grip.heading)
            return m
        }
        if grip?.alignment != nil { m.isAtPier = true; return m }
        if airborne { m.clearance = max(0, y - ground); return m }
        let age = clock - impactAt
        if age < 0.53 && depth < 0.61 { m.impact = .init(age: age, power: impactPower) }
        return m
    }
    public var button: Button { grip != nil ? .climb : swimming ? .swim : .jump }
    public var mode: Mode {
        if let climb, climb.grip.way.isEmpty { return .climb }
        if airborne { return vy > 0 ? .jump : .fall }
        return swimming ? .swim : wet ? .wade : .ground
    }
    public var stumble: Double {
        if !standing || wet || aboard { return 0 }
        let elapsed = clock - catchAt
        return elapsed >= 0.29 ? 0 : catchPower * ease(elapsed / 0.064) * (1 - ease((elapsed - 0.064) / 0.226))
    }

    /// Losing one stride never takes control of the feet or consumes a jump.
    @discardableResult
    public func catchStep(_ reason: Catch, speed: Double) -> Bool {
        if !running || !standing || aboard || wet || recovery != 0 || !(speed > 3.04) || clock - catchAt < 0.74 { return false }
        catchAt = clock
        caughtOn = reason
        tripped = true
        catchPower = (0.56 + 0.44 * clamp((speed - 3.04) / 2.16)) * (reason == .step ? 0.88 : 1)
        stumbles += 1
        let brake = 1 - 0.265 * catchPower
        vx *= brake
        vz *= brake
        return true
    }

    private func clearEvents() {
        tripped = false; leap = false; kick = false; grabbed = false
        landed = 0; splash = 0
    }

    /// For an explicit cut, restore or a separately driven pose.
    public func reset(_ p: Vec2, floor: Double, free: Bool = true) {
        catchAt = -.infinity; impactAt = -.infinity; caughtOn = nil; running = false
        clearEvents()
        initialized = true; aboard = false; platformSpeed = 0
        buffer = 0; grace = 0; boost = 0; cooldown = 0; sinceWet = 0; dismount = 0
        vx = 0; vz = 0; vy = 0; air = 0; land = 0; recovery = 0
        climb = nil; grip = nil; vault = nil
        ground = floor
        depth = free ? max(0, -floor) : 0
        y = free ? max(floor, -Motion.waterline) : floor
        airborne = false
        wet = depth > 0.025
        onLake = false
        swimming = depth >= Motion.swimStart
        swim = swimming ? 1 : 0
        last = p
        fallFrom = y
    }

    /// What is under his feet: ground, or water that carries him.
    private func under(_ world: TravelSpace, _ x: Double, _ z: Double, _ y: Double, _ standing: Bool) -> (floor: Double, isLake: Bool) {
        let bed = world.support(x, z, y, standing)
        guard let lake = world.carries?(x, z), lake > bed else { return (bed, false) }
        return (lake, true)
    }

    /// A moving deck: the pilot supplies the horizontal displacement.
    public func ride(_ dt: Double, _ body: Walker, floor: Double, jump: Bool) {
        if !aboard {
            reset(body.pos, floor: floor, free: false)
            aboard = true
            platformY = floor
        }
        if dt > 0 {
            platformSpeed = mix(platformSpeed, clamp((floor - platformY) / dt, -0.78, 0.78), 1 - exp(-12 * dt))
        }
        platformY = floor
        last = body.pos
        var deck = TravelSpace { _, _, _, _ in floor }
        deck.move = { p, _, _, _, _ in p }
        update(dt, body, Drive(jump: jump), deck)
    }

    /// Keeps the velocity of the boat and clears the gunwale.
    public func jumpOverboard(_ body: Walker, seat: Double, heading: Double, inertia: Vec2 = Vec2(0, 0)) {
        let up = aboard ? platformSpeed : 0
        reset(body.pos, floor: seat, free: false)
        airborne = true
        dismount = 0.47
        vy = 3.96 + up
        launchHeading = heading
        vx = Motion.overboardSpeed * sin(heading) + inertia.x
        vz = -Motion.overboardSpeed * cos(heading) + inertia.z
    }

    private func rise(_ body: Walker, _ world: TravelSpace, _ h: Double) {
        guard var c = climb else { return }
        c.time = min(c.time + h, Motion.climbSeconds)
        climb = c
        let g = c.grip
        let u = max(0, c.time) / Motion.climbSeconds
        let shift = g.alignment ?? 0
        let share = g.alignment == nil ? 0.25 : 0.15
        let reach = ease((c.time + shift) / (shift + Motion.climbSeconds * share))
        let advance = ease((u - 0.36) / 0.64)
        let gap = min(Motion.climbReach, distance(c.start, g.edge))
        let x = g.edge.x - sin(g.heading) * gap
        let z = g.edge.z + cos(g.heading) * gap
        body.pos.x = mix(mix(c.start.x, x, reach), g.point.x, advance)
        body.pos.z = mix(mix(c.start.z, z, reach), g.point.z, advance)
        body.heading = lerpAngle(c.fromHeading, g.heading, reach)
        if let helm = g.helm { body.heading = lerpAngle(body.heading, helm, ease((u - 0.69) / 0.31)) }
        let half = max(g.floor - 0.78, c.fromY)
        y = mix(mix(c.fromY, half, ease((u - 0.06) / 0.46)), max(g.floor, g.top + 0.012), ease((u - 0.41) / 0.465))
        y = mix(y, g.floor, ease((u - 0.88) / 0.12))
        wet = y < -0.02
        swim = min(swim, 1 - ease(u / 0.28))
        if u < 1 { return }
        reset(body.pos, floor: g.floor, free: false)
        totals.climbs += 1
        world.climbEnd?(g)
    }

    public func update(_ dt: Double, _ body: Walker, _ drive: Drive, _ world: TravelSpace) {
        clearEvents()
        if !initialized || distance(last, body.pos) > 0.002 {
            reset(body.pos, floor: under(world, body.pos.x, body.pos.z, -.infinity, false).floor)
        }
        guard dt > 0, dt.isFinite else { return }
        if dismount == 0.47 { leap = true; totals.jumps += 1 }
        let elapsed = min(0.25, dt)
        let n = Int(ceil(elapsed / Motion.step))
        let h = elapsed / Double(n)
        let mag = hypot(drive.x, drive.z)
        let moving = mag > 0.08
        let ux = moving ? drive.x / mag : 0, uz = moving ? drive.z / mag : 0
        let intent = moving ? min(1, mag) : 0
        running = drive.run && moving
        if !airborne { gravity = drive.gravity }
        if drive.jump && climb == nil { press(body, drive, world) }
        if drive.hasWeight, standing, hypot(vx, vz) > 0.1 || moving {
            let p = body.pos, wx = moving ? ux : vx / hypot(vx, vz), wz = moving ? uz : vz / hypot(vx, vz)
            let slope = (under(world, p.x + wx * 0.45, p.z + wz * 0.45, y, true).floor - under(world, p.x - wx * 0.45, p.z - wz * 0.45, y, true).floor) / 0.9
            grade = mix(grade, abs(slope) < 0.6 ? slope : 0, 1 - exp(-8 * elapsed))
        } else { grade = 0 }
        if !drive.hasWeight { turnRate = 0 }

        for i in 0..<n {
            clock += h
            if let c = climb {
                if !c.grip.way.isEmpty { goAlong(body, world, h); continue }
                rise(body, world, h)
                // Ownership has just changed to a moving platform: end the shore update on the seat.
                if c.grip.boat && climb == nil {
                    clock += Double(n - i - 1) * h
                    return
                }
                continue
            }
            cooldown = max(0, cooldown - h)
            recovery = max(0, recovery - h / 0.516)
            land = max(recovery, land - 3.45 * h)
            if standing { grace = Motion.grace }
            if buffer > 0 && grace > 0 && !swimming && recovery < 0.52 { takeOff(body, drive, world) }
            grace = max(0, grace - h)
            buffer = max(0, buffer - h)
            if vault != nil && passOver(body, world, h, check: i == 0) { continue }
            let push = swimming ? sin(Double.pi * boost / Motion.boostTime) : 0
            boost = max(0, boost - h)
            steer(body, drive, ux, uz, intent, moving, push, h)

            let x = body.pos.x, z = body.pos.z
            if abs(vx) + abs(vz) > 1e-7 {
                let step = standing || swimming && ground >= y - 0.11
                body.pos = world.move(body.pos, vx * h, vz * h, y, step)
                // Discard momentum perpendicular to the wall.
                let rvx = (body.pos.x - x) / h, rvz = (body.pos.z - z) / h
                if hypot(rvx, rvz) < hypot(vx, vz) { vx = rvx; vz = rvz }
            }
            let beforeY = y
            let onFoot = running && standing
            vertical(world, body.pos, h)
            if onFoot { trip(world, body.pos, beforeY) }
            dismount = max(0, dismount - h)
            let d = hypot(body.pos.x - x, body.pos.z - z)
            if swimming { totals.swum += d }
            stroke += 2 * Double.pi * (swimming ? 0.29 * h + 0.326 * d + 0.25 * h * push : 0)
            swim = towards(swim, swimming ? 1 : 0, h * (swimming ? 3.9 : 4.6))
            air = towards(air, airborne && !wet ? 1 : 0, h * 9.5)
        }
        grip = !airborne && climb == nil ? world.ledge?(body.pos, y, body.heading, drive, hypot(vx, vz)) : nil
        last = body.pos
    }

    private func press(_ body: Walker, _ drive: Drive, _ world: TravelSpace) {
        // Test again on the activation frame: a boat may have moved since the icon was painted.
        if !airborne, let ledge = world.ledge?(body.pos, y, body.heading, drive, hypot(vx, vz)) {
            grip = nil
            climb = Climb(grip: ledge, start: body.pos, fromY: y, fromHeading: body.heading, time: -(ledge.alignment ?? 0))
            buffer = 0; grace = 0; boost = 0
            if !ledge.way.isEmpty {
                let length = zip([body.pos] + ledge.way, ledge.way).reduce(0) { $0 + distance($1.0, $1.1) }
                climb!.patience = 1.5 + length / 1.1
                return
            }
            vx = 0; vy = 0; vz = 0
            swimming = false
            grabbed = true
        } else if swimming {
            if cooldown <= 0 {
                cooldown = 1.02
                boost = Motion.boostTime
                kick = true
                splash = 0.31
                totals.kicks += 1
            }
        } else { buffer = Motion.buffer }
    }

    /// With a hand on the hull, along its side to where the rail is low enough. Whoever finds the way closed is free again.
    private func goAlong(_ body: Walker, _ world: TravelSpace, _ h: Double) {
        guard var c = climb, let next = c.grip.way.first else { return }
        let from = body.pos, d = distance(from, next), pace = min(Motion.swimSpeed, hypot(vx, vz) + 2.6 * h), k = d > 1e-6 ? min(pace * h, d) / d : 0
        if d > 0.1 { body.heading = lerpAngle(body.heading, heading(from: from, to: next), 1 - exp(-6 * h)) }
        body.pos = world.move(from, (next.x - from.x) * k, (next.z - from.z) * k, y, !swimming)
        let moved = distance(from, body.pos)
        (vx, vz) = ((body.pos.x - from.x) / h, (body.pos.z - from.z) / h)
        vertical(world, body.pos, h)
        if swimming { totals.swum += moved }
        stroke += 2 * Double.pi * (swimming ? 0.29 * h + 0.326 * moved : 0)
        swim = towards(swim, swimming ? 1 : 0, h * (swimming ? 3.9 : 4.6))
        c.patience -= h
        if airborne || c.patience <= 0 { climb = nil; return }
        if distance(body.pos, next) < 0.05 {
            c.grip.way.removeFirst()
            if c.grip.way.isEmpty {
                (c.start, c.fromY, c.fromHeading, c.time) = (body.pos, y, body.heading, 0)
                vx = 0; vy = 0; vz = 0
                swimming = false
                grabbed = true
            }
        }
        climb = c
    }

    /// One step over the wall. False when the way closed: he falls from where he is, never through it.
    private func passOver(_ body: Walker, _ world: TravelSpace, _ h: Double, check: Bool) -> Bool {
        guard var v = vault else { return false }
        guard let q = v.step(body.pos, y, h, world, check: check) else {
            vault = nil
            if v.elapsed > 0 { vx = 0; vz = 0; vy = min(vy, 0.4) }
            return false
        }
        vault = v
        body.pos = Vec2(q.at.x, q.at.z)
        body.heading = lerpAngle(body.heading, atan2(v.ux, -v.uz), 1 - exp(-15.5 * h))
        (y, vy, vx, vz) = (q.at.y, q.vy, v.ux * v.speed, v.uz * v.speed)
        ground = world.support(body.pos.x, body.pos.z, y, false)
        fallFrom = max(fallFrom, y)
        if q.done {
            vault = nil
            totals.vaults += 1
            vertical(world, body.pos, 0)
        }
        air = towards(air, airborne ? 1 : 0, h * 9.5)
        return true
    }

    private func takeOff(_ body: Walker, _ drive: Drive, _ world: TravelSpace) {
        let p = body.pos
        grace = 0
        buffer = 0
        let room = world.ceiling(p.x, p.z, y) - bodyHeight - y
        guard room > 0.065 else { return }
        let load = drive.loaded ? 0.77 : 1
        vy = drive.launch(hypot(vx, vz)) * load * (1 - 0.46 * ease(depth / Motion.swimStart)) + (aboard ? platformSpeed : 0)
        vault = standing && !wet && !aboard && recovery == 0 && drive.jump ? world.vault?(p, y, body.heading, drive, vx, vz) : nil
        airborne = true
        fallFrom = y
        leap = true
        totals.jumps += 1
    }

    private func steer(_ body: Walker, _ drive: Drive, _ ux: Double, _ uz: Double, _ intent: Double,
                       _ moving: Bool, _ push: Double, _ h: Double) {
        (aim, goal) = (nil, nil)
        if drive.hasWeight && !swimming && !airborne && dismount <= 0 { return stepWithWeight(body, drive, ux, uz, intent, moving, h) }
        let slow = drive.walkSpeed ?? (drive.hasWeight ? weight.walk : Motion.walkSpeed)
        let lost = running && vx * ux + vz * uz > 0 ? stumble : 0
        let walking = (drive.run ? runSpeed : slow) * (1 - 0.69 * ease(recovery)) * (1 - 0.46 * lost)
        let rate = drive.run ? Motion.swimFast : Motion.swimSpeed
        let drag = 1 - 0.49 * ease(clamp(-y))
        let stride = swimming ? rate * (1 + 0.095 * cos(stroke)) : walking * drag
        let tx = ux * intent * stride + sin(body.heading) * push * 1.78
        let tz = uz * intent * stride - cos(body.heading) * push * 1.78
        let dvx = tx - vx, dvz = tz - vz
        let accel: Double
        if swimming { accel = push > 0 ? 10 : moving ? 5.5 : 4.4 }
        else if airborne && !wet { accel = moving ? 6.3 : 1.9 }
        else { accel = moving ? 24 : 31 }
        let clearing = dismount > 0
        let change = hypot(dvx, dvz)
        let scale = clearing ? 0 : min(1, accel * h / (change == 0 ? 1 : change))
        vx += dvx * scale
        vz += dvz * scale
        if clearing {
            body.heading = lerpAngle(body.heading, launchHeading, 1 - exp(-16 * h))
        } else if moving {
            body.heading = lerpAngle(body.heading, atan2(ux, -uz), 1 - exp(-(swimming ? 7.2 : 15.5) * h))
        }
    }

    private func stepWithWeight(_ body: Walker, _ drive: Drive, _ ux: Double, _ uz: Double, _ intent: Double, _ moving: Bool, _ h: Double) {
        let lost = running && vx * ux + vz * uz > 0 ? stumble : 0
        let deep = 1 - 0.49 * ease(clamp(-y))
        var top = (drive.run ? weight.run * intent : weight.walking(intent)) * Weight.pace(grade: grade) * deep
        top *= (1 - 0.69 * ease(recovery)) * (1 - 0.46 * lost) * (drive.loaded ? 0.86 : 1)
        (vx, vz) = weight.step(vx, vz, to: ux * top, uz * top, heading: body.heading, runs: drive.run, h)
        let speed = hypot(vx, vz)
        // He looks where he wants to go; at speed the body follows the way it really takes.
        var goal: Double?
        if moving {
            let k = smoothstep(speed, 0.6, 3), ax = mix(ux, speed > 0 ? vx / speed : ux, k * 0.7), az = mix(uz, speed > 0 ? vz / speed : uz, k * 0.7)
            goal = hypot(ax, az) > 0.05 ? atan2(ax, -az) : atan2(ux, -uz)
        }
        (body.heading, turnRate) = weight.turn(body.heading, turnRate, towards: goal, speed: speed, h)
        (aim, self.goal) = (moving ? top : 0, goal)
    }

    private func trip(_ world: TravelSpace, _ p: Vec2, _ beforeY: Double) {
        let stepUp = y - beforeY
        var edge = stepUp
        if stepUp > 0.001 && stepUp < 0.067 && clock - catchAt >= 0.74 { edge = world.riser?(p.x, p.z, y) ?? stepUp }
        guard edge >= 0.067 && edge <= bodyStep + 0.001 else { return }
        // A lip before a drop is a running take-off, not a stumble.
        let speed = hypot(vx, vz)
        guard speed > 3.04 else { return }
        let ahead = world.support(p.x + 1.08 * vx / speed, p.z + 1.08 * vz / speed, y, true)
        if ahead >= beforeY - bodyStep { catchStep(.step, speed: speed) }
    }

    private func vertical(_ world: TravelSpace, _ p: Vec2, _ h: Double) {
        let old = y, wasWet = wet
        let floor: Double
        (floor, onLake) = under(world, p.x, p.z, old, standing)
        ground = floor
        depth = onLake ? 0 : max(0, -floor)
        let waves = depth > 0.65 ? world.wave?(p.x, p.z) ?? 0 : 0
        let bob = 0.017 * cos(stroke - 0.42) + 0.011 * sin(clock * 2.05)
        let upright = max(floor, -Motion.waterline + waves + bob)
        if !airborne && old - upright > Motion.snap {
            airborne = true
            fallFrom = old
            totals.falls += 1
            if swimming { grace = 0 }
        }
        if airborne {
            let headroom = world.ceiling(p.x, p.z, old) - bodyHeight
            let a = vy
            vy = max(-Motion.fallLimit, a - gravity * h)
            if old < -0.015 && vy < 0 { vy *= exp(-h * mix(0, 5.7, ease(-old / 0.62))) }
            y += 0.5 * (a + vy) * h
            if y > headroom && vy > 0 { y = max(old, headroom); vy = 0 }
            fallFrom = max(fallFrom, y)
            let uphill = !aboard && floor > old && floor == upright
            if y <= upright && (vy <= 0 || uphill) { touchDown(upright, h) }
        } else {
            y = upright
            vy = 0
        }
        wet = y < (wasWet ? -0.006 : -0.025) && floor < 0 && !onLake
        if wet && !wasWet {
            totals.entries += 1
            let rush = hypot(vx, vz)
            let hit = clamp(max(0, (old - y) / h - 1) / 5.9)
            if sinceWet <= 0 || hit > 0.4 { splash = max(splash, clamp(0.1 + 0.035 * rush + hit)) }
            sinceWet = 0.65
        }
        sinceWet = max(0, sinceWet - h)
        let wasSwimming = swimming
        swimming = !airborne && depth >= (wasSwimming ? Motion.swimEnd : Motion.swimStart)
        if swimming { buffer = 0; grace = 0; recovery = 0 } else { boost = 0 }
        if wasSwimming != swimming {
            splash = max(splash, wasSwimming ? 0.14 : 0.23)
            let tau = 2 * Double.pi
            if !wasSwimming { stroke = ceil(stroke / tau) * tau }
        }
    }

    private func touchDown(_ upright: Double, _ h: Double) {
        impactHeight = max(0, fallFrom - upright)
        impactAt = -.infinity
        if depth < 0.61 {
            let force = clamp((-vy - 1.2) / 6.6)
            impactAt = clock - min(h, (upright - y) / max(0.01, -vy))
            impactPower = force
            landed = max(landed, force)
            land = max(land, force)
            // The normal component only. Water cushions the step a long fall costs.
            let load = aboard ? 0 : ease((-vy - 5.02) / 3.9) * (1 - ease(depth / 0.61))
            if load > 0 {
                recovery = load
                vx *= 1 - 0.61 * load
                vz *= 1 - 0.61 * load
            }
        }
        totals.landings += 1
        airborne = false
        vy = 0
        y = upright
    }
}
