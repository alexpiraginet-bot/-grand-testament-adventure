// Port of src/swim-wake.ts: the foam and the drops around someone who wades, swims, dives in or skips a stone. Every touch
// leaves a broken ring, moving leaves two strips behind, and both follow the lake. The same touches make its rings of light.
import Foundation

public struct SwimWake {
    /// How the hero meets the water in a frame.
    struct State {
        var at: Vec2, heading, speed: Double
        /// How deep his feet are, and whether he is in the water at all: not on a pier, on a boat or in the air.
        var depth: Double, wet: Bool
        var swim = 0.0, stroke = 0.0, splash = 0.0, kick = false, walkTime = 0.0
    }
    /// The fingers and toes of the drawn body, left and right.
    struct Limbs { var fingers, toes: [Point3] }

    enum Contact { case entry, step, hand, kick, stone }

    private struct Ring {
        var at = Vec2(0, 0), dir = 0.0, span = 0.0, birth = 0.0, life = 0.0, power = 0.0, seed = 0.0, entry = false, stone = false
    }
    private struct Mark { var x, z, fx, fz, power, time, distance: Double }
    private struct Drop { var birth = 0.0, x = 0.0, y = 0.0, z = 0.0, vx = 0.0, vy = 0.0, vz = 0.0, r = 0.0, drag = 1.0 }

    static let segments = 24, history = 26, drops = 66, beads = 44, life = 1.52
    /// Rows of three vertices at most, and so the most vertices of its triangles.
    static let mostRows = (segments + 1) * 10 + 2 * history
    public static let mostVertices = mostRows * 12

    private let terrain: Terrain
    /// Height of the lake at a moment.
    var wave: (_ x: Double, _ z: Double, _ time: Double) -> Double
    /// The rings that the surface itself shows: a place, how hard and how long ago.
    var strike: (_ x: Double, _ z: Double, _ power: Double, _ age: Double) -> Void = { _, _, _, _ in }

    private var random = SeededRandom(7139), chance = SeededRandom(10431)
    private var rings = [Ring](repeating: Ring(), count: 10), ring = 0
    /// The newest first.
    private var trail: [Mark] = []
    private var air = [Drop](repeating: Drop(), count: drops + beads), nextDrop = 0, nextBead = 0
    private var limbs: (now: Limbs, before: Limbs)?
    /// What the feet of a drawn body do, which the web version does not have.
    private var feet = FootSplash()
    private var last: (at: Vec2, heading: Double, wet: Bool, swimming: Bool, stroke: Double, foot: Double, power: Double)?
    private var now = 0.0, clock = 0.0, lastEntry = -10.0, nextSample = 0.0, travelled = 0.0

    public private(set) var steps = 0, strokes = 0, kicks = 0, splashes = 0, skips = 0
    /// Triangles of the foam and the drops in the air, ready to draw.
    public private(set) var foam: [BoatWake.Vertex] = []
    public private(set) var droplets: [SceneryInstance] = []
    /// Foam that lies where his feet struck, and the fine spray over it.
    public var lace: [BoatWake.Vertex] { feet.foam }
    public var spray: [WaterPuff] { feet.spray }
    var splashed: Int { feet.entries }

    init(_ terrain: Terrain, wave: @escaping (Double, Double, Double) -> Double) {
        self.terrain = terrain
        self.wave = wave
    }

    mutating func clear() {
        for i in rings.indices { rings[i].life = 0 }
        for i in air.indices { air[i].r = 0 }
        (trail, foam, droplets, last, limbs) = ([], [], [], nil, nil)
        (lastEntry, travelled) = (-10, 0)
        feet.clear()
    }

    private static func phase(_ v: Double) -> Double { v - v.rounded(.down) }

    /// Seconds since a limb passed a moment of its cycle within this frame, or nil.
    private static func crossing(_ a: Double, _ b: Double, _ at: Double, _ dt: Double) -> Double? {
        let tiny = 1e-8, travel = phase(b - a), past = phase(b - at + tiny)
        return travel < 0.72 && past < travel ? dt * max(0, past - tiny) / travel : nil
    }

    @discardableResult
    private mutating func emit(_ kind: Contact, _ x: Double, _ z: Double, dir: Double, _ strength: Double, age: Double, throwing: Bool) -> Bool {
        let entry = kind == .entry, stone = kind == .stone
        // A pebble moves a film of water too thin for a foot.
        let power = clamp(strength) * smoothstep(-terrain.heightAt(x, z), 0, stone ? 0.025 : 0.075)
        guard power >= 0.017 else { return false }
        let span: Double
        switch kind {
        case .entry, .stone: span = 2 * .pi
        case .step: span = 4.6
        case .hand: span = 3.36
        case .kick: span = 2.63
        }
        rings[ring] = Ring(at: Vec2(x, z), dir: dir, span: span, birth: now - age, life: (entry ? 1.08 : stone ? 0.39 : 0.58) + 0.59 * power,
                           power: power, seed: random.next() * 2 * .pi, entry: entry, stone: stone)
        ring = (ring + 1) % rings.count
        strike(x, z, power, age)
        // A kick below the surface moves it without throwing drops.
        if throwing && power > 0.12 { burst(x, z, angle: dir, span: stone ? 2.3 : span, power, entry: entry, age: age) }
        return true
    }

    /// A stone strikes the same water when the thrower is dry.
    @discardableResult
    mutating func skip(_ x: Double, _ z: Double, strength: Double, heading: Double) -> Bool {
        guard (x + z + strength + heading).isFinite, strength > 0, terrain.inside(x, z),
              emit(.stone, x, z, dir: heading, 0.13 + 0.45 * clamp(strength), age: 0, throwing: true) else { return false }
        skips += 1
        return true
    }

    // MARK: Drops

    private mutating func burst(_ x: Double, _ z: Double, angle: Double, span: Double, _ strength: Double, entry: Bool, age: Double) {
        let count = Int((entry ? 3 + 52 * strength : 1 + 10 * strength).rounded())
        for _ in 0..<count {
            let yaw = angle + (chance.next() - 0.5) * span, dx = sin(yaw), dz = -cos(yaw)
            let width = entry ? 0.13 + 0.16 * chance.next() : 0.025 + 0.069 * chance.next(), px = x + dx * width, pz = z + dz * width
            if terrain.heightAt(px, pz) >= 0 { continue }
            var p = Drop()
            (p.x, p.z, p.y, p.birth) = (px, pz, wave(px, pz, clock - age) + 0.014, now - age)
            let speed = (0.48 + chance.next() * 1.48) * (0.33 + strength)
            (p.vx, p.vz) = (dx * speed, dz * speed)
            p.vy = (0.61 + chance.next() * 0.55) * (0.53 + (entry ? 3.5 : 2.42) * strength)
            p.r = (0.004 + 0.011 * chance.next()) * (0.68 + 0.8 * strength)
            p.drag = 0.39 + 0.008 / p.r
            air[nextDrop] = p
            nextDrop = (nextDrop + 1) % Self.drops
        }
    }

    /// The water that his feet threw up and left behind in this frame.
    private mutating func splash(_ dt: Double, _ p: State, isWading: Bool) {
        let (wave, clock, terrain) = (wave, clock, terrain)
        feet.update(dt, balls: limbs?.now.toes ?? [], heading: p.heading, speed: p.speed, depth: p.depth, isWet: isWading, wave: { wave($0, $1, clock) }, bed: { terrain.heightAt($0, $1) })
        for f in feet.flung {
            air[Self.drops + nextBead] = Drop(birth: now, x: f.at.x, y: max(f.at.y, wave(f.at.x, f.at.z, clock) + 0.012), z: f.at.z, vx: f.way.x, vy: f.way.y, vz: f.way.z, r: f.radius, drag: 0.39 + 0.008 / f.radius)
            nextBead = (nextBead + 1) % Self.beads
        }
        // He was standing still, so that the ring goes out to all sides, as from a stone but wide.
        for r in feet.rung {
            rings[ring] = Ring(at: r.at, dir: p.heading, span: 2 * .pi, birth: now, life: 1.9, power: 0.42 + 0.3 * r.power, seed: random.next() * 2 * .pi, entry: true)
            ring = (ring + 1) % rings.count
            strike(r.at.x, r.at.z, 0.6 * r.power, 0)
        }
    }

    /// Exact solution of a fall with drag, so the arcs do not depend on the frame rate.
    private mutating func fall() {
        droplets.removeAll(keepingCapacity: true)
        for i in air.indices where air[i].r > 0 {
            let p = air[i], age = now - p.birth, decay = exp(-age * p.drag), travel = (1 - decay) / p.drag, g = 9.81 / p.drag
            let x = p.x + p.vx * travel, z = p.z + p.vz * travel, y = p.y + (p.vy + g) * travel - g * age
            if y <= wave(x, z, clock) || y <= terrain.heightAt(x, z) || age >= 1 { air[i].r = 0; continue }
            let v = Point3(x: p.vx * decay, y: (p.vy + g) * decay - g, z: p.vz * decay), speed = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
            let stretch = 1 + min(2.4, speed * 0.54), r = p.r / stretch.squareRoot()
            // The baked drop is long in z.
            let turn = speed > 1e-6 ? Rotation3.fromForward(Point3(x: v.x / speed, y: v.y / speed, z: v.z / speed)) : Rotation3(yaw: 0)
            droplets.append(SceneryInstance(at: Point3(x: x, y: y, z: z), turn, scale: Float3(Float(r), Float(r), Float(p.r * stretch))))
        }
    }

    // MARK: Foam

    /// Three vertices across: the edges follow the lake and the middle may lift.
    private func row(_ x: Double, _ z: Double, _ dx: Double, _ dz: Double, rise: Double, _ opacity: Double, _ v: Double) -> [BoatWake.Vertex] {
        [-1.0, 0, 1].map { k in
            let px = x + dx * k, pz = z + dz * k, y = wave(px, pz, clock), wet = smoothstep(min(y, 0) - terrain.heightAt(px, pz), 0.002, 0.055)
            return BoatWake.Vertex(place: Float4(Float(px), Float(y + 0.009 + (k == 0 ? rise * wet : 0)), Float(pz), Float(clamp(opacity * wet))),
                                   uv: Float4(Float((k + 1) * 0.5), Float(v), k == 0 ? 0 : 0.28, 0))
        }
    }

    private mutating func join(_ a: [BoatWake.Vertex], _ b: [BoatWake.Vertex]) {
        for j in 0..<2 { foam += [a[j], a[j + 1], b[j], b[j], a[j + 1], b[j + 1]] }
    }

    private mutating func drawRings() {
        for r in rings {
            let age = now - r.birth
            if age >= r.life { continue }
            let k = age / r.life, radius = (r.entry ? 0.23 : r.stone ? 0.035 : 0.074) + age * (0.87 + 0.65 * r.power) / (1 + 0.37 * age)
            let alpha = min(1, 1.48 * r.power * pow(1 - k, 1.42)), width = (r.entry ? 0.23 : r.stone ? 0.064 : 0.115) + 0.15 * k
            let crown = max(0, ((r.entry ? 1.88 : 0.74) * r.power - 4.905 * age) * age)
            var before: [BoatWake.Vertex]?
            for j in 0...Self.segments {
                let u = Double(j) / Double(Self.segments), a = r.dir + r.span * (u - 0.5)
                let chop = 0.58 * sin(a * 4 + r.seed) + 0.28 * cos(a * 7 - r.seed) + 0.14 * sin(a * 10 + 2 * k)
                let rough = radius * (1 + chop * 0.153), dx = sin(a), dz = -cos(a)
                let fade = r.entry || r.stone ? 1 : smoothstep(min(u, 1 - u), 0, 0.17), lift = (0.009 * r.power + crown) * (0.91 + 0.86 * chop), band = min(width, rough * 0.96)
                let next = row(r.at.x + rough * dx, r.at.z + rough * dz, dx * band, dz * band, rise: lift, alpha * fade, r.seed + u * (r.entry ? 4 : 2) + 0.13 * age)
                if let before { join(before, next) }
                before = next
            }
        }
    }

    private static let interval = life / Double(history - 1)

    /// Samples at fixed times, so foam already on the lake stays when he turns away.
    private mutating func trace(_ p: State, _ power: Double, _ dt: Double, _ travel: Double) {
        guard let last else { return }
        if !last.wet { nextSample = now }
        let turn = atan2(sin(p.heading - last.heading), cos(p.heading - last.heading))
        while nextSample <= now {
            let k = clamp(1 - (now - nextSample) / dt), yaw = last.heading + turn * k
            trail.insert(Mark(x: last.at.x + (p.at.x - last.at.x) * k, z: last.at.z + (p.at.z - last.at.z) * k, fx: sin(yaw), fz: -cos(yaw),
                              power: last.power + (power - last.power) * k, time: nextSample, distance: travelled + k * travel), at: 0)
            if trail.count > Self.history { trail.removeLast() }
            nextSample += Self.interval
        }
        travelled += travel
    }

    private mutating func drawTrail() {
        if let first = trail.first, now - first.time >= Self.life { trail = [] }
        for sign in [-1.0, 1] {
            var before: (mark: Mark, row: [BoatWake.Vertex])?
            for q in trail {
                let age = now - q.time
                if age >= Self.life { break }
                let opacity = q.power * pow(1 - age / Self.life, 1.48) * smoothstep(age, 0, 0.13)
                let spread = sign * (0.16 + 0.47 * age + 0.032 * sin(9 * q.distance + sign + age)), width = min(0.139 + 0.127 * q.power + 0.13 * age, abs(spread))
                let next = row(q.x - q.fz * spread, q.z + q.fx * spread, -q.fz * width, q.fx * width, rise: 0.011 * opacity, opacity, q.distance * 1.16 + 0.14 * age + sign * 0.28)
                if let b = before, b.mark.time - q.time <= 1.5 * Self.interval, b.mark.fx * q.fx + b.mark.fz * q.fz >= 0.3 { join(b.row, next) }
                before = (q, next)
            }
        }
    }

    // MARK: Touches

    private mutating func touch(_ p: State, side: Int, _ kind: Contact, age: Double, _ dt: Double, from before: Vec2) -> Bool {
        let s = side == 0 ? -1.0 : 1, gain = smoothstep(p.speed, 0.05, 1.73), hand = kind == .hand, kick = kind == .kick
        let ahead = hand ? 0.43 + 0.19 * gain : kick ? -0.89 : 0.13, across = s * (hand ? 0.49 : kick ? 0.23 : 0.12)
        let fx = sin(p.heading), fz = -cos(p.heading), k = age / dt, px = p.at.x + (before.x - p.at.x) * k, pz = p.at.z + (before.z - p.at.z) * k
        var x = px + ahead * fx - across * fz, z = pz + ahead * fz + across * fx
        var throwing = hand && gain > 0.045 || kind == .step && p.depth < 0.47
        if let limbs {
            // The hands may already be below the water in this frame: where they were at the moment of the touch.
            let a = (hand ? limbs.now.fingers : limbs.now.toes)[side], b = (hand ? limbs.before.fingers : limbs.before.toes)[side]
            let tip = Point3(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k), z: mix(a.z, b.z, k)), dx = tip.x - px, dz = tip.z - pz
            if dx * dx + dz * dz < 2.25 {
                let along = kind == .step ? 1 - 0.61 * smoothstep(p.depth, 0.15, 0.9) : 1
                (x, z) = (px + along * dx, pz + along * dz)
                if hand && tip.y < wave(x, z, clock - age) - 0.24 { throwing = false }
            }
        }
        let yaw = p.heading + (hand ? s * 1.64 : kick ? .pi - s * 0.59 : s * 0.64)
        let force = hand ? (0.15 + 0.49 * gain) * p.swim : kick ? 0.34 * gain * p.swim : (0.17 + 0.48 * gain) * (1 - 0.44 * smoothstep(p.depth, 0.43, 1.03))
        return emit(kind, x, z, dir: yaw, force, age: age, throwing: throwing)
    }

    /// `limbs` from the drawn body when there is one.
    mutating func update(_ dt: Double, _ p: State, time: Double, limbs body: Limbs? = nil) {
        guard (dt + p.at.x + p.at.z + p.heading + p.speed + p.depth + p.swim + p.stroke + p.splash + p.walkTime).isFinite, dt <= 0.35 else { return clear() }
        if dt <= 0 { return }
        now += dt
        var travel = last.map { distance(p.at, $0.at) } ?? 0
        if travel > max(1.8, dt * 10) || time < clock { clear(); travel = 0 }
        clock = time
        let wet = p.wet && p.depth > 0 && terrain.heightAt(p.at) < 0, swimming = wet && p.swim > 0.45
        limbs = body.map { ($0, limbs?.now ?? $0) }
        if limbs != nil { splash(dt, p, isWading: wet && !swimming) }
        let foot = Self.phase((p.walkTime - 0.256) / (7.0 / 6)), stroke = Self.phase(p.stroke / (2 * .pi))
        if p.splash > 0 && now - lastEntry > 0.23 {
            if wet && p.kick {
                // A push of the legs goes backwards, without the crown of a fall.
                let back = p.heading + .pi
                if emit(.kick, p.at.x + 0.58 * sin(back), p.at.z - 0.58 * cos(back), dir: back, 0.68, age: 0, throwing: true) { lastEntry = now; kicks += 1 }
            } else if emit(.entry, p.at.x, p.at.z, dir: p.heading, 0.1 + 0.9 * p.splash, age: 0, throwing: true) { lastEntry = now; splashes += 1 }
        }
        let moving = travel > dt * 0.08 && p.speed > 0.08
        if let last, wet, last.wet, now - lastEntry > 0.12 {
            if swimming && last.swimming {
                // Hands meet the water just before the arms are fully stretched.
                if let age = Self.crossing(last.stroke, stroke, 0.22, dt), [0, 1].map({ touch(p, side: $0, .hand, age: age, dt, from: last.at) }).contains(true) { strokes += 1 }
                if moving, let age = Self.crossing(last.stroke, stroke, 0.75, dt), [0, 1].map({ touch(p, side: $0, .kick, age: age, dt, from: last.at) }).contains(true) { kicks += 1 }
            } else if !swimming && !last.swimming && moving {
                for side in 0..<2 {
                    if let age = Self.crossing(last.foot, foot, side == 0 ? 0.5 : 0, dt), touch(p, side: side, .step, age: age, dt, from: last.at) { steps += 1 }
                }
            }
        }
        let power = wet && moving ? smoothstep(p.speed, 0.06, 1.61) * smoothstep(p.depth, 0.21, 0.83) * (0.38 + 0.62 * p.swim) : 0
        if power > 0 || last?.power ?? 0 > 0 {
            if last?.power ?? 0 == 0 { nextSample = now }
            trace(p, power, dt, travel)
        }
        last = (p.at, p.heading, wet, swimming, stroke, foot, power)
        foam.removeAll(keepingCapacity: true)
        drawRings()
        drawTrail()
        fall()
    }

    /// A narrow, broken ridge that repeats along the strip: RGBA8 in sRGB, 64 by 128.
    public static func texels() -> [UInt8] {
        let w = 64, h = 128, tau = 2 * Double.pi
        var data = [UInt8](repeating: 0, count: w * h * 4), random = SeededRandom(2397)
        for j in 0..<h {
            let v = (Double(j) + 0.5) / Double(h) * tau, offset = 0.081 * sin(v * 3) + 0.049 * cos(v * 7) + 0.021 * sin(v * 17)
            for i in 0..<w {
                let u = (Double(i) + 0.5) / Double(w), d = u - 0.5 + offset + 0.027 * sin(22 * u + 11 * v)
                let near = 0.5 + 0.24 * sin(7 * v + 9 * u) + 0.15 * sin(12 * v - 23 * u), island = near + 0.11 * cos(31 * v + u)
                let bubbles = 0.29 + 0.71 * pow(random.next(), 1.65)
                let ridge = 0.46 * (1 - smoothstep(abs(d), 0.015, 0.25)), thin = 0.34 * (1 - smoothstep(abs(d - 0.16), 0.005, 0.058))
                let edge = ridge + thin + 0.18 * (1 - smoothstep(abs(d + 0.21), 0.01, 0.16))
                let dense = (0.35 + island) * (0.33 + bubbles) * edge * sin(.pi * u), k = 4 * (j * w + i)
                data[k] = UInt8(170 + 72 * bubbles)
                data[k + 1] = UInt8(206 + 48 * bubbles)
                data[k + 2] = UInt8(203 + 43 * bubbles)
                data[k + 3] = UInt8((clamp(dense) * 255).rounded())
            }
        }
        return data
    }
}
