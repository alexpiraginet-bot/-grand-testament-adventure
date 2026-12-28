// One of the four that he calls. His body is the private model of src/npc-assets.ts and src/cast-assets.ts on the pose layers of
// the hero, so his steps, his run and his hands come from the same code. Without his model he is not there, and nobody takes
// his place.
import Foundation

public final class Disciple {
    public enum Name: String, CaseIterable, Sendable {
        case simao, andre, tiago, joao
        /// The walk in his file.
        public var clip: String { self == .simao ? "simao-walk-r11" : "walk" }
        /// How he walks: Simon with weight, his brother without anything to notice, James as if he were late, John light on his feet.
        var manner: Manner {
            switch self {
            case .simao: return .heavy
            case .andre: return .common
            case .tiago: return .hurried
            case .joao: return .cheerful
            }
        }
        /// His face while nothing moves it, each his own: Simon rough, his brother mild, James with the scowl of his file let go, John open.
        var rest: Face.Rest {
            switch self {
            case .simao: return Face.Rest(lids: 3, follow: 1, brows: 1.5, turn: 4, corners: 1)
            case .andre: return Face.Rest(lids: 4, follow: 1, brows: 1.5, turn: 3, corners: 2)
            case .tiago: return Face.Rest(lids: 4, follow: 1, brows: 4, turn: 12, corners: 1)
            case .joao: return Face.Rest(lids: 3, follow: 1)
            }
        }
    }
    enum Duty: Equatable {
        /// At his work, before he is called.
        case working
        /// He heard it: seconds since then.
        case called(Double)
        /// Over the rail of the boat, seconds since he left the boards.
        case leaping(Double)
        case coming, following
    }

    public let name: Name
    let body: HeroBody
    public internal(set) var pos = Vec2(0, 0), y = 0.0, heading = 0.0
    /// The way his feet go now.
    var velocity = Vec2(0, 0)
    var speed: Double { hypot(velocity.x, velocity.z) }
    var duty = Duty.working
    var gesture: HandGesture?
    /// 0…1 how far he bends over his work, and whether he looks up from it.
    var stoop = 0.0, looksUp = false
    /// Something that a scene has him do instead of following.
    public internal(set) var errand: Errand?
    /// His way out of a corner where he could not follow any more, the point of the trail where it ends, and how long he has pressed on there.
    var detour: Errand?, mark = 0, held = 0.0
    /// He is somewhere else in this scene, and nobody sees him.
    public internal(set) var isAway = false
    var air = (weight: 0.0, vy: 0.0, land: 0.0)
    /// The speed that he is after.
    private var after = 0.0
    /// The water over his soles. Up to the knee it takes a third of his speed.
    var water = 0.0
    /// The leap from the boat.
    var leap: (from: Point3, to: Vec2, floor: Double)?
    /// How long he has been standing, and how far along the way of the hero he is.
    var rest = 0.0, crumb = 0, nextLook = 0.0, aim: Vec2?
    var wake: SwimWake
    public private(set) var joints: [Mat4] = []
    private let beat: Double
    private var sinceDrawn = 0.0

    init?(_ name: Name, _ model: SkinnedModel, walks: WalkLibrary? = nil, wake: SwimWake, ground: @escaping (Double, Double) -> Double) {
        guard let body = HeroBody(model, hasWeight: true, walks: walks, manner: name.manner, rest: name.rest, ground: ground) else { return nil }
        (self.name, self.body, self.wake) = (name, body, wake)
        beat = [0.0, 0.41, 0.77, 0.19][Name.allCases.firstIndex(of: name)!]
    }

    var place: Point3 { Point3(pos, y: y) }
    var ahead: Vec2 { Vec2(sin(heading), -cos(heading)) }

    func turn(to goal: Double, rate: Double, _ dt: Double) { heading += turnBetween(heading, goal) * (1 - exp(-rate * dt)) }

    /// Changes the way of his feet no faster than a body can, and turns him along it.
    func steer(_ goal: Vec2, grip: Double, _ dt: Double) {
        let free = 1 - 0.52 * ease(clamp(water * 1.25)), dx = goal.x * free - velocity.x, dz = goal.z * free - velocity.z, d = hypot(dx, dz)
        // Who only walks off does not leap forward like a runner.
        let wanted = hypot(goal.x, goal.z) * free, push = wanted < 2.3 && wanted > speed ? min(grip, 3.2) : grip, k = d > 1e-9 ? min(1, push * dt / d) : 1
        after = wanted
        velocity = Vec2(velocity.x + dx * k, velocity.z + dz * k)
        if speed < 0.05 && hypot(goal.x, goal.z) < 0.01 { velocity = Vec2(0, 0) }
        if speed > 0.18 { turn(to: atan2(velocity.x, -velocity.z), rate: 7.5, dt) }
    }

    /// `depth` of the water over his soles. Far away the body moves less often.
    func animate(_ dt: Double, depth: Double, distance: Double) {
        sinceDrawn += dt
        if distance > 26 && sinceDrawn < 1.0 / 20 || distance > 55 && sinceDrawn < 1.0 / 9 { return }
        var s = HeroPoseState()
        s.position = place
        s.heading = heading
        s.motion.speed = air.weight > 0 ? 0 : speed
        s.motion.aim = after
        s.motion.depth = depth
        (s.motion.stoop, s.motion.looksUp) = (duty == .following || duty == .coming ? 0 : stoop, looksUp)
        (s.motion.air, s.motion.vy, s.motion.land) = (air.weight, air.vy, air.land)
        if air.weight > 0 { s.motion.clearance = 0.4 }
        s.gesture = speed < 0.2 ? errand?.gesture ?? gesture : nil
        if let errand { (s.motion.seat, s.care, s.gaze) = (errand.seat, errand.care, errand.gaze) }
        joints = body.pose(min(sinceDrawn, 0.1), s)
        sinceDrawn = 0
    }

    /// The first step of each one falls at another moment.
    func start() { for _ in 0..<6 { _ = body.pose(beat / 6, { var s = HeroPoseState(); (s.position, s.heading) = (place, heading); s.motion.speed = 1.1; return s }()) } }
}

/// The way the hero went: always free, because he walked it.
struct HeroTrail {
    static let step = 0.4, most = 900
    private(set) var points: [Vec2] = []
    /// Number of the first point that is still kept.
    private(set) var first = 0
    var last: Int { first + points.count - 1 }

    mutating func clear() { (points, first) = ([], 0) }
    mutating func note(_ p: Vec2) {
        if let q = points.last, distance(p, q) < Self.step { return }
        points.append(p)
        if points.count > Self.most { points.removeFirst(Self.most / 4); first += Self.most / 4 }
    }
    subscript(_ i: Int) -> Vec2 { points[max(0, min(points.count - 1, i - first))] }

    /// A place `d` metres behind the newest point, and the direction there.
    func behind(_ d: Double) -> (at: Vec2, way: Vec2)? {
        guard points.count > 1 else { return nil }
        var left = d
        for i in stride(from: points.count - 1, to: 0, by: -1) {
            let a = points[i], b = points[i - 1], l = distance(a, b)
            if l < 1e-6 { continue }
            if left <= l || i == 1 {
                let k = min(1, left / l)
                return (Vec2(mix(a.x, b.x, k), mix(a.z, b.z, k)), Vec2((a.x - b.x) / l, (a.z - b.z) / l))
            }
            left -= l
        }
        return nil
    }
}
