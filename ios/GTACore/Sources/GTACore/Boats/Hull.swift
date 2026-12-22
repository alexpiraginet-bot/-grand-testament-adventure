// The fishing boats of the lake: port of the plans, the shape and the moored motion of src/harbor-fleet.ts,
// of src/hull-response.ts and of src/harbor-ride-buoyancy.ts.
import Foundation

public struct BoatPlan: Sendable {
    public enum Sail: String, Sendable { case full, reefed, bare }
    public let x, z, rot, scale: Double
    public let sail: Sail
    /// Half of the way it drifts at work.
    public let drift: Double
    init(_ x: Double, _ z: Double, _ rot: Double, _ scale: Double, _ sail: Sail, drift: Double = 0) {
        self.x = x; self.z = z; self.rot = rot; self.scale = scale; self.sail = sail; self.drift = drift
    }
    public var pos: Vec2 { Vec2(x, z) }
}

public enum Fleet {
    static let length = 8.3, beam = 2.3, draft = 0.365
    /// The bare working hull at the second pier, the one he can row.
    public static let skiff = 4
    public static let plans: [BoatPlan] = [
        BoatPlan(-6.78, 355.5, -1.66, 1, .reefed), BoatPlan(-0.48, 349.3, 1.61, 0.93, .bare), BoatPlan(-0.33, 358.47, -1.43, 0.91, .full),
        BoatPlan(11.5, 362.4, -0.21, 1, .full), BoatPlan(21.4, 355.7, -1.52, 0.93, .bare), BoatPlan(-22.4, 356.38, 0.49, 0.92, .reefed),
        BoatPlan(-33, 367, -0.87, 0.94, .full), BoatPlan(47, 383, 0.54, 1.02, .full, drift: 9.5), BoatPlan(6, 401, -1.95, 1.05, .full, drift: 11.5),
        BoatPlan(-10.3, 414, 2.79, 0.89, .full, drift: 15.5), BoatPlan(68, 372, 0.06, 1.02, .reefed), BoatPlan(-58, 389, -0.27, 1.03, .full, drift: 15.5),
        BoatPlan(-108, 359, -0.61, 0.96, .bare), BoatPlan(-152, 379, -1.31, 1.05, .full), BoatPlan(-118, 459, 2.74, 1, .full, drift: 14.5),
        BoatPlan(-68, 518, -0.54, 1, .full, drift: 21), BoatPlan(-229.3, 582, -2.21, 1, .full), BoatPlan(-283, 611.7, 1.23, 1.04, .full),
        BoatPlan(-427.4, 669.8, -1.4, 0.98, .full),
    ]

    /// A place on the planks: `t` from stern to bow in −1…1, `u` from keel to rail, `side` −1 or 1. +x is the bow.
    static func hull(_ t: Double, _ u: Double, _ side: Double) -> Point3 {
        let breadth = beam * 0.5 * pow(max(0, 1 - t * t), 0.66)
        return Point3(x: t * (length / 2 - 0.47 * pow(1 - u, 1.6)), y: -draft + u * 1.08 + 0.32 * pow(t, 4) + 0.082 * t,
                      z: side * breadth * (0.26 + 0.74 * pow(1 - pow(1 - u, 1.62), 0.77)))
    }
}

/// Where a boat is on the water. Roll is around its own length, pitch lifts the bow.
public struct BoatPose: Equatable, Sendable {
    public var x, y, z, yaw, pitch, roll: Double
    public typealias Wave = (_ x: Double, _ z: Double) -> Double

    public var rotation: Rotation3 { Rotation3(yaw: yaw) * .aroundX(roll) * .aroundZ(pitch) }
    public var at: Point3 { Point3(x: x, y: y, z: z) }

    /// The plane of the lake under the four ends of a hull.
    static func plane(_ x: Double, _ z: Double, _ yaw: Double, _ scale: Double, _ wave: Wave) -> (y: Double, pitch: Double, roll: Double) {
        let c = cos(yaw), s = sin(yaw), a = 2.61 * scale, b = 0.97 * scale
        func h(_ u: Double, _ v: Double) -> Double { wave(x + u * c + v * s, z - u * s + v * c) }
        let stern = h(-a, 0), bow = h(a, 0), port = h(0, -b), starboard = h(0, b)
        return ((stern + bow + port + starboard) * 0.25, atan2(bow - stern, 2 * a), atan2(port - starboard, 2 * b))
    }

    /// A boat on its ropes, or on the slow drift of its work.
    public static func moored(_ plan: BoatPlan, _ id: Int, time t: Double, _ wave: Wave) -> BoatPose {
        let n = Double(id), yaw = plan.rot + (plan.drift > 0 ? 0.061 : 0.016) * sin(t * 0.47 + n * 2.09)
        let path = plan.drift * sin(t * 0.047 + n), x = plan.x + cos(plan.rot) * path, z = plan.z - sin(plan.rot) * path
        let water = plane(x, z, yaw, plan.scale, wave), hull = HullResponse(scale: plan.scale, sail: plan.sail)
        return BoatPose(x: x, y: water.y - hull.sink, z: z, yaw: yaw, pitch: water.pitch * hull.wave, roll: water.roll * hull.wave)
    }
}

/// How a hull answers to oars, helm, waves and load. Every factor is 1 for the skiff with its rower. The weights are
/// assumptions of the game, not measures of an excavated boat.
public struct HullResponse: Equatable, Sendable {
    public static let crewKg = 78.0
    private static let density = 1000.0, reference = 0.93, displacement = density * 1.6892414289565783, waterplane = 7.357598314560674

    public let scale, massKg, sink, inertia, drag, row, turn, damping, wave: Double
    public let crew: Int

    public init(scale: Double, sail: BoatPlan.Sail, crew wanted: Int = 1, cargo: Double = 0) {
        let scale = clamp(scale > 0 ? scale : Self.reference, 0.75, 1.25), length = scale / Self.reference, area = length * length, kg = Self.crewKg
        // The boards stay 4.5 cm above the crest of the waves.
        let perMetre = Self.density * Self.waterplane * area, capacity = (0.107 * scale - 0.045) * perMetre
        let crew = max(0, min(wanted, 5, Int(capacity / kg))), helpers = Double(max(0, crew - 1))
        let load = helpers * kg + min(max(0, cargo), capacity - (crew > 0 ? kg : 0) - helpers * kg)
        let sink = load / perMetre, loading = sink / (0.365 * scale)
        let rig = sail == .bare ? 0 : 72 * area, windage = sail == .full ? 0.086 : sail == .reefed ? 0.022 : 0
        let mass = Self.displacement * length * area + rig + (crew > 0 ? kg : 0) + load
        self.scale = scale
        self.crew = crew
        self.sink = sink
        massKg = mass
        inertia = mass / (Self.displacement + kg)
        drag = area * (1 + 0.72 * loading + windage)
        damping = drag / inertia
        row = crew > 0 ? (1 + 0.38 * min(helpers, 2)) * length.squareRoot() / (1 + 0.36 * loading + 0.22 * windage) : 0
        turn = 1 / ((inertia * length).squareRoot() * (1 + 0.47 * windage))
        wave = clamp((area / inertia).squareRoot() / length, 0.62, 1.28)
    }

    /// `pull` is the sail.
    func acceleration(_ speed: Double, force: Double, stroke: Double, pull: Double = 0, brake: Double) -> Double {
        (force * stroke * row + pull - speed * ((0.277 + 0.179 * abs(speed)) * drag + brake)) / inertia
    }
    func turning(_ speed: Double, _ rudder: Double) -> Double { (1.17 - 0.138 * min(5.8, abs(speed))) * rudder * turn }

    /// The push that a jump over the side gives to the hull he leaves.
    static func recoil(_ side: Double, _ loaded: Double) -> Double { -side * Motion.overboardSpeed * crewKg / max(1, loaded - crewKg) }
}

/// The water that the skiff displaces, from 65 cuts of the drawn hull.
struct Floatation {
    /// The grating of the rower, forward of the middle.
    static let station = 0.475
    static let skiff = Floatation(scale: Fleet.plans[Fleet.skiff].scale)

    let volume, area, centre, pitchMoment, rollMoment, sink, trim, heaveRate, pitchRate, rollRate: Double

    init(scale: Double) {
        let g = 9.81, density = 1000.0, mass = HullResponse.crewKg, levels = 20
        let sections = (0..<65).map { i -> (t: Double, keel: Double, rail: Double) in
            let t = Double(i) / 32 - 1
            return (t, Fleet.hull(t, 0, 1).y, Fleet.hull(t, 1, 1).y)
        }
        let dy = -sections.map(\.keel).min()! / Double(levels)
        var volume = 0.0, first = 0.0, roll = 0.0, pitch = 0.0, area = 0.0
        for j in 0...levels {
            let y = j == 0 ? 0 : -(Double(j) - 0.5) * dy
            var lastX = 0.0, lastWidth = 0.0
            for (i, s) in sections.enumerated() {
                let u = max(0, (y - s.keel) / (s.rail - s.keel)), p = Fleet.hull(s.t, u, 1)
                let x = p.x * scale, w = u > 0 ? 2 * p.z * scale : 0
                if i > 0 {
                    let dx = x - lastX, slice = dx * (w + lastWidth) * 0.5
                    if j == 0 {
                        area += slice
                        first += dx * (w * x + lastWidth * lastX) * 0.5
                        pitch += dx * (w * x * x + lastWidth * lastX * lastX) * 0.5
                        roll += dx * (pow(w, 3) + pow(lastWidth, 3)) / 24
                    } else {
                        volume += slice * dy * scale
                    }
                }
                (lastX, lastWidth) = (x, w)
            }
        }
        let centre = first / area
        pitch -= area * centre * centre
        self.volume = volume
        self.area = area
        self.centre = centre
        pitchMoment = pitch
        rollMoment = roll
        sink = mass / (density * area)
        trim = -mass * (Self.station * scale - centre) / (density * pitch)
        heaveRate = (g * area / volume).squareRoot()
        pitchRate = (12 * g * pitch / volume).squareRoot() / (Fleet.length * scale)
        rollRate = (12 * g * roll / volume).squareRoot() / (Fleet.beam * scale)
    }
}

/// Heave, pitch and roll of the rowed hull. The lake gives the plane it wants to lie on.
struct SkiffBuoyancy {
    private struct Response {
        let rate: Double
        var value = 0.0, speed = 0.0, last = 0.0
        init(_ rate: Double) { self.rate = rate }
        mutating func follow(_ target: Double, _ dt: Double, _ reset: Bool) -> Double {
            if reset { (last, value, speed) = (target, target, 0); return value }
            let steps = Int(ceil(dt * 120)), h = steps > 0 ? dt / Double(steps) : 0
            for i in 0..<max(0, steps) {
                let goal = last + (target - last) * Double(i + 1) / Double(steps)
                speed += h * (rate * rate * (goal - value) - 2 * 0.72 * rate * speed)
                value += h * speed
            }
            last = target
            return value
        }
    }
    private let water = Floatation.skiff
    private var heave = Response(Floatation.skiff.heaveRate), pitch = Response(Floatation.skiff.pitchRate), roll = Response(Floatation.skiff.rollRate)
    private var previousSpeed = 0.0, started = false

    /// `open` is 0 on the ropes and 1 on open water.
    mutating func update(_ p: SkiffPilot, _ dt: Double, y: Double, tilt: Double, bank: Double, open: Double) -> (y: Double, pitch: Double, roll: Double) {
        let g = 9.81, reset = !started || open == 0 || (p.phase == .launch && p.elapsed <= dt)
        started = true
        let push = reset || dt <= 0 ? 0 : clamp((p.speed - previousSpeed) / dt, -3, 3)
        previousSpeed = p.speed
        let drive = 0.24 * water.volume * push / (g * water.pitchMoment), heel = -0.064 * water.volume * p.turn * p.speed / (g * water.rollMoment)
        let rocker = 0.003 * sin(p.stroke) * p.effort * (1 - p.hoist)
        let deck = heave.follow(y + water.centre * tilt - water.sink * p.deckLoad, dt, reset)
        let trim = pitch.follow(tilt + water.trim * p.deckLoad + drive + rocker, dt, reset), list = roll.follow(bank + heel + p.windHeel, dt, reset)
        return (y + open * (deck - water.centre * trim - y), tilt + open * (trim - tilt), bank + open * (list - bank))
    }
}
