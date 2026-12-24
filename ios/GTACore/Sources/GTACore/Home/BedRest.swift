// The bed of his house. He walks to its edge, turns around, sits down, lies back and draws the blanket over himself. Then the night
// passes and he gets up in the first light. Only his drawn body leaves the floor: his feet keep the place where he sat down.
import Foundation

/// How his body lies, for the last layer of the pose.
public struct Lying: Equatable, Sendable {
    /// From sitting on the edge, 0, to lying on his back, 1.
    public var weight: Double
    /// Where his hips come to rest on the straw, and the heading from there to his head.
    public var place: Point3, heading: Double
    /// How far his hand has drawn the blanket up, and how deep he sleeps.
    public var cover: Double, sleep: Double
}

public final class BedRest {
    public enum Stage: String, Sendable { case walk, turn, lower, sit, recline, cover, sleep, uncover, rouse, rise }

    /// Seconds to lie down, to draw the blanket, and of the night: what is seen of it, and the moments beside the bed before and after.
    static let reclining = 2.7, drawing = 1.7, falling = 2.0, night = 7.6, waking = 1.9

    private let physics: VillagePhysics
    public let house: Dwelling
    /// Somebody or the end of the map is there.
    var busy: (Double, Double) -> Bool = { _, _ in false }
    public private(set) var stage: Stage?
    /// He wants to sleep, and does not only sit down.
    private(set) var wantsNight = false
    private var via: [Vec2] = [], time = 0.0, from = 0.0, turn = 0.0
    private var seated = 0.0, lain = 0.0, drawn = 0.0, jump = false
    /// The night has begun in this frame. Whoever keeps the clock takes it.
    var hasFallenAsleep = false

    init(_ house: Dwelling, _ physics: VillagePhysics) { (self.house, self.physics) = (house, physics) }

    // MARK: Places

    private typealias B = HomeHouse.Bed
    private var plan: Building { house.plan }
    /// Before the edge, where his feet stay.
    public var feet: Vec2 { buildingPoint(plan, B.feet.x, B.feet.z) }
    /// The middle of the edge, for the button.
    var edge: Vec2 { buildingPoint(plan, (B.foot + B.head) / 2, B.z + B.half) }
    /// Where he looks while he sits, and from his feet to his head while he lies.
    private var facing: Double { heading(from: buildingPoint(plan, B.feet.x, B.z), to: feet) }
    private var headwards: Double { heading(from: buildingPoint(plan, B.foot, B.z), to: buildingPoint(plan, B.head, B.z)) }
    static let hips = 2.27

    // MARK: What the others see

    public var isActive: Bool { stage != nil }
    public var isAsleep: Bool { stage == .sleep }
    public var isSitting: Bool { stage == .sit }
    /// How far he is down on the edge of the bed.
    public var pose: BenchRest.Pose? {
        seated > 0 ? .init(weight: ease(seated), surface: plan.y + B.top - physics.heightAt(feet.x, feet.z), inset: B.feet.z - (B.z + B.half) + 0.13, padded: true) : nil
    }
    public var lying: Lying? {
        guard lain > 0 else { return nil }
        return Lying(weight: lain, place: Point3(buildingPoint(plan, Self.hips, B.z + 0.02), y: plan.y + B.top), heading: headwards, cover: ease(drawn), sleep: slumber)
    }
    /// How far the blanket is drawn, also while nobody lies there.
    public var cover: Double { ease(drawn) }
    /// 0 awake, 1 deep in the night.
    public var slumber: Double {
        switch stage {
        case .cover: return 0.35 * smoothstep(time, 0.9, Self.drawing)
        case .sleep:
            let dawn = Self.falling + Self.night
            return mix(0.35, 1, smoothstep(time, 0, 1.2)) * (1 - smoothstep(time, dawn + 0.6, dawn + Self.waking))
        default: return 0
        }
    }
    /// The picture has left the room and shows the sky over the village.
    public var isUnderTheSky: Bool { stage == .sleep && time > Self.falling && time < Self.falling + Self.night }
    /// How far the night over the village has gone, from 0 to 1.
    public var night: Double { stage == .sleep ? clamp((time - Self.falling) / Self.night) : 0 }
    /// Darkness between the room and the sky, and back.
    public var veil: Double {
        guard stage == .sleep else { return 0 }
        func near(_ t: Double) -> Double { 1 - smoothstep(abs(time - t), 0.12, 0.62) }
        return max(near(Self.falling), near(Self.falling + Self.night))
    }
    /// How much the camera beside the bed has taken over.
    var framing: Double { ease(clamp(lain * 1.15)) }
    /// The flame of the lamp shrinks before he sleeps.
    public var lampLight: Double { stage == .sleep ? 1 - smoothstep(time, 0.2, 1.7) : 1 }
    public var cameraDrop: Double { ease(seated) * 0.33 }
    public var cameraTilt: Double { ease(seated) * 0.39 }

    var leaveLabel: String? {
        switch stage {
        case .walk, .turn: return "Parar"
        case .lower, .sit, .recline, .cover: return "Levantar"
        default: return nil
        }
    }

    // MARK: Going to bed and getting up

    func reset() { (stage, seated, lain, drawn, wantsNight, hasFallenAsleep, jump) = (nil, 0, 0, 0, false, false, false) }

    func leave() {
        switch stage {
        case .walk, .turn: reset()
        case .lower, .sit: enter(.rise)
        case .recline: enter(.rouse)
        case .cover: enter(.uncover)
        default: break
        }
    }

    private func enter(_ next: Stage) { (stage, time) = (next, 0) }

    private func walks(_ a: Vec2, _ b: Vec2) -> Bool {
        distance(physics.moveBody(a, dx: b.x - a.x, dz: b.z - a.z, feetY: physics.heightAt(a.x, a.z), grounded: true, other: busy), b) < 0.002
    }

    /// A few steps around the furniture of the room.
    private func path(_ p: Vec2) -> [Vec2]? {
        if walks(p, feet) { return [] }
        let mesh = WalkMesh(blocked: { [physics, busy] in physics.blocked($0, $1) || busy($0, $1) }, height: { [physics] in physics.heightAt($0, $1) })
        let steps = FootpathSearch(mesh, from: p, to: feet, budget: 24).finish().points
        var length = 0.0
        for (a, b) in zip(steps, steps.dropFirst()) {
            length += distance(a, b)
            if length > 6 || !walks(a, b) { return nil }
        }
        return steps.isEmpty ? nil : Array(steps.dropFirst().dropLast())
    }

    /// He is in this room, on its floor.
    func isNear(_ p: Vec2) -> Bool {
        let q = localPoint(plan, p.x, p.z)
        return q.z < house.partition && abs(q.x) < plan.w / 2 && abs(q.z) < plan.d / 2
    }

    func begin(sleeping: Bool, _ body: Walker, _ m: Traversal) -> Bool {
        if stage == .sit {
            if sleeping { wantsNight = true; enter(.recline) }
            return sleeping
        }
        guard stage == nil, m.standing, isNear(body.pos), !busy(feet.x, feet.z), let way = path(body.pos) else { return false }
        reset()
        (via, wantsNight) = (way, sleeping)
        enter(.walk)
        return true
    }

    /// The steps he takes instead of the stick. A push of the stick gets him up again, from the bed in his own time.
    func guide(_ body: Walker, _ m: Traversal, _ drive: Drive, _ dt: Double) -> Drive {
        guard let now = stage, dt > 0 else { return drive }
        let p = body.pos, away = distance(p, feet), manual = drive.jump || hypot(drive.x, drive.z) > 0.08
        if !m.standing || m.wet || drive.loaded || !away.isFinite || away > (now == .walk ? 7 : 0.04) {
            reset()
            return drive
        }
        time += dt
        if manual {
            if now == .walk || now == .turn { reset(); return drive }
            jump = jump || drive.jump
            leave()
        }
        switch stage! {
        case .walk:
            if time > 7 { reset(); return drive }
            if let next = via.first, distance(p, next) < 0.055 { via.removeFirst() }
            let target = via.first ?? feet, left = distance(p, target)
            if left > 0.006 {
                return Drive(x: (target.x - p.x) / left, z: (target.z - p.z) / left, walkSpeed: min(1.35, left / (dt + 0.028), (18 * left).squareRoot()))
            }
            if hypot(m.vx, m.vz) > 0.02 { return Drive() }
            enter(.turn)
            from = body.heading
            turn = atan2(sin(facing - from), cos(facing - from))
        case .turn:
            let u = min(1, time / (0.22 + 0.62 * abs(turn) / .pi))
            body.heading = from + turn * ease(u)
            if u >= 1 { enter(.lower) }
        case .lower:
            seated = min(1, seated + dt / 0.95)
            if seated == 1 { enter(wantsNight ? .recline : .sit) }
        case .sit: break
        case .recline:
            // A breath on the edge first.
            if time > 0.35 { lain = min(1, lain + dt / Self.reclining) }
            if lain == 1 { enter(.cover) }
        case .cover:
            drawn = min(1, drawn + dt / Self.drawing)
            if time > Self.drawing + 0.5 { enter(.sleep); hasFallenAsleep = true }
        case .sleep:
            if time > Self.falling + Self.night + Self.waking { enter(.uncover) }
        case .uncover:
            drawn = max(0, drawn - dt / 1.2)
            if drawn < 0.25 { lain = max(0.001, lain - dt / Self.reclining) }
            if drawn == 0 { enter(.rouse) }
        case .rouse:
            lain = max(0, lain - dt / 2.3)
            if lain == 0 { enter(.rise) }
        case .rise:
            seated = max(0, seated - dt / 0.7)
            if seated == 0 { reset() }
        }
        return Drive()
    }

    private func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}
