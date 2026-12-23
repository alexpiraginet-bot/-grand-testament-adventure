// What the hands of Jesus do for somebody in the open world: he walks up to him, turns to him, goes down on one knee when he
// lies on the ground, touches or raises him, and rises again. Missions and the healings of the streets use the same acts.
import Foundation

public final class Care {
    public enum Act: Equatable, Sendable {
        /// The hand rests on a part of him.
        case lay(StagedPerson.Part)
        /// Takes his hand and raises him.
        case raise
        /// The arm goes out towards him, with authority and without touching him.
        case command
        case bless, breakBread, pray
    }
    public struct Plan {
        public var act: Act
        public weak var who: StagedPerson?
        /// Seconds that the gesture stays.
        public var hold: Double
        public var isBoth = false
        /// What becomes of him after the touch. Nil: the scene decides.
        public var becomes: (posture: Posture, bearings: Bearings)?
        /// Where he looks without somebody.
        public var gaze: Point3?
        /// The moment of the touch, or of the word.
        public var onTouch: (() -> Void)?
        /// The hand is at his side again.
        public var onEnd: (() -> Void)?
        public init(_ act: Act, for who: StagedPerson? = nil, hold: Double = 2.2) { (self.act, self.who, self.hold) = (act, who, hold) }
    }
    public enum Phase: Equatable, Sendable { case off, approach, reach, hold, release }

    public private(set) var phase = Phase.off
    public private(set) var plan: Plan?
    /// How strongly the light of the moment shows, 0...1, and where: a warm glow on hands and faces.
    public private(set) var glow = 0.0
    public private(set) var glowAt = Point3(x: 0, y: 0, z: 0)
    private var spot = Vec2(0, 0), age = 0.0, weight = 0.0, kneeGoal = 0.0
    /// How far he is down on one knee, 0...1, and the point that his hand goes to.
    private(set) var knee = 0.0
    var aim: Point3 { point }
    private var point = Point3(x: 0, y: 0, z: 0), lastDistance = 9.0

    /// He is busy with it.
    public var isActive: Bool { phase != .off }
    /// He walks or stands as the act wants.
    var leads: Bool { phase == .approach || phase == .reach || phase == .hold }

    /// `free` says whether he can stand at a place, `clear` whether nothing is between two.
    func begin(_ plan: Plan, hero: Vec2, floor: Double, free: (Vec2) -> Bool, clear: (Vec2, Vec2) -> Bool) -> Bool {
        guard phase == .off else { return false }
        self.plan = plan
        (age, kneeGoal) = (0, 0)
        guard let who = plan.who else { spot = hero; phase = .reach; return true }
        let target = Self.target(plan.act, who), low = target.y - who.y < 0.98 && plan.act != .command
        kneeGoal = low ? 1 : 0
        let at = plan.act == .raise || low ? Vec2(target.x, target.z) : who.pos
        let far = plan.act == .command ? 1.9 : low ? 0.66 : 0.5
        let own = heading(from: at, to: hero)
        // At the side of who lies there, otherwise from where he comes.
        let base = who.posture == .lying || who.posture == .propped ? who.heading + (sin(own - who.heading) >= 0 ? 1 : -1) * .pi / 2 : own
        let dHero = distance(at, hero)
        if plan.act == .command, dHero > 1.2, dHero < 3.4, clear(hero, at) { spot = hero; phase = .approach; return true }
        for r in [far, far + 0.1, far - 0.06] {
            for a in [0, 0.3, -0.3, 0.6, -0.6, 0.95, -0.95, 1.4, -1.4, .pi, 1.9, -1.9, 2.5, -2.5] {
                let p = Vec2(at.x + sin(base + a) * r, at.z - cos(base + a) * r)
                if free(p), Self.isBeside(p, who), clear(p, at) {
                    spot = p
                    phase = .approach
                    lastDistance = 9
                    return true
                }
            }
        }
        // Between people or furniture he stays where he is, if his hand comes that far.
        if dHero < far + 0.35 { spot = hero; phase = .approach; return true }
        self.plan = nil
        return false
    }
    /// Not on the body of who lies there.
    private static func isBeside(_ p: Vec2, _ who: StagedPerson) -> Bool {
        guard who.posture == .lying || who.posture == .propped else { return true }
        let f = Vec2(sin(who.heading), -cos(who.heading)), dx = p.x - who.pos.x, dz = p.z - who.pos.z, along = clamp(dx * f.x + dz * f.z, -0.9, 0.9)
        return hypot(dx - f.x * along, dz - f.z * along) > 0.44
    }

    private static func target(_ act: Act, _ who: StagedPerson) -> Point3 {
        switch act {
        case .lay(let part): return who.point(part)
        case .raise:
            let c = who.point(.chest)
            return Point3(x: c.x, y: min(c.y, who.y + 0.6), z: c.z)
        default: return who.point(.chest)
        }
    }

    /// The stick ends it before the touch; afterwards his hand comes back first.
    func interrupt() {
        if phase == .approach { end() } else if phase == .hold, age > 0.8, plan?.act != .raise { (phase, age) = (.release, 0) }
    }
    func reset() { plan = nil; (phase, weight, knee, glow) = (.off, 0, 0, 0) }
    private func end() {
        let done = plan?.onEnd
        phase = .off
        plan = nil
        done?()
    }

    /// Where the stick would have to be for him to come to the place.
    func drive(_ hero: Vec2) -> Drive {
        guard phase == .approach else { return Drive() }
        let d = distance(hero, spot)
        guard d > 0.03 else { return Drive() }
        return Drive(x: (spot.x - hero.x) / d, z: (spot.z - hero.z) / d, walkSpeed: clamp(d * 2.6, 0.35, 1.35))
    }

    /// After he has moved.
    func update(_ dt: Double, hero: Walker, y: Double, pace: Double) {
        guard phase != .off, let plan else {
            glow.approach(0, 2, dt)
            weight.approach(0, 9, dt)
            return
        }
        age += dt
        let who = plan.who
        if let who { point = Self.target(plan.act, who) }
        if phase != .release, let who, plan.act != .pray {
            let want = heading(from: hero.pos, to: Vec2(point.x, point.z))
            if phase != .approach || distance(hero.pos, spot) < 0.35 { hero.heading += turnBetween(hero.heading, want) * (1 - exp(-7 * dt)) }
            if who.faces == .nobody, !who.posture.isLow { who.faces = .hero }
        }
        switch phase {
        case .approach:
            let d = distance(hero.pos, spot), faces = who == nil || abs(turnBetween(hero.heading, heading(from: hero.pos, to: Vec2(point.x, point.z)))) < 0.16
            if d < 0.05 && faces || age > 5 || age > 1 && pace < 0.05 && d < 0.4 && faces {
                if d > 0.75 { end(); return }
                (phase, age) = (.reach, 0)
            }
        case .reach:
            weight = clamp(age / (kneeGoal > 0 ? 1.15 : 0.85))
            knee = kneeGoal * clamp(age / 1.05)
            if weight >= 1 {
                (phase, age) = (.hold, 0)
                plan.onTouch?()
                if let who, let b = plan.becomes { who.watches = .hero; who.take(b.posture, plan.act == .raise ? .rest : b.bearings) }
            }
        case .hold:
            if plan.act == .raise, let who {
                // They rise together. As long as her hand is low he stays on his knee, or his own would not come down to it.
                knee = max(min(knee, 1 - smoothstep(hand.y - y, 0.62, 0.9)), knee - 1.5 * dt)
                if who.isSettled && age > 0.9 || age > 7 {
                    (phase, age) = (.release, 0)
                    who.letGo()
                    if let b = plan.becomes { who.hold(b.bearings) }
                }
            } else if age > plan.hold { (phase, age) = (.release, 0) }
        case .release:
            weight = 1 - clamp(age / 0.8)
            knee = max(0, min(knee - 0.9 * dt, kneeGoal * (1 - clamp(age / 1.0))))
            if weight <= 0 && knee <= 0 { end() }
        case .off: break
        }
        glow.approach(phase == .hold ? 1 : 0, phase == .hold ? 1.6 : 1.1, dt)
        if plan.act == .raise, let who, phase == .reach || phase == .hold { meet(hero.pos, y, who) }
        glowAt = plan.who == nil ? Point3(x: hero.pos.x + sin(hero.heading) * 0.4, y: y + 1.3, z: hero.pos.z - cos(hero.heading) * 0.4) : hand
    }

    private var hand = Point3(x: 0, y: 0, z: 0)
    /// The place where both hands are, between them and as high as he has come.
    private func meet(_ hero: Vec2, _ y: Double, _ who: StagedPerson) {
        let c = who.point(.chest), d = max(0.1, distance(hero, Vec2(c.x, c.z))), way = Vec2((c.x - hero.x) / d, (c.z - hero.z) / d)
        let far = clamp(d - 0.3, 0.3, 0.5), up = clamp(c.y - who.y - 0.14, 0.46, 1.06)
        hand = Point3(x: hero.x + way.x * far, y: y + up, z: hero.z + way.z * far)
        // Her hand lies on his.
        who.reach(isLeftNearer(hero, who), to: Point3(x: hand.x, y: hand.y + 0.012, z: hand.z), fingers: SIMD3(-way.x, 0.1, -way.z), palm: SIMD3(0, -1, 0), elbow: SIMD3(0, -1, 0))
    }
    private var side: Bool?
    private func isLeftNearer(_ hero: Vec2, _ who: StagedPerson) -> Bool {
        if phase == .hold, let side { return side }
        let isLeft = sin(turnBetween(who.heading, heading(from: who.pos, to: hero))) < 0
        side = isLeft
        return isLeft
    }

    /// For the pose of his body.
    func pose(_ hero: Walker, y: Double) -> CareHold? {
        guard let plan, weight > 0 || knee > 0 else { return nil }
        let who = plan.who, back = Vec2(-sin(hero.heading), cos(hero.heading))
        var c: CareHold
        switch plan.act {
        case .lay(let part):
            guard let who else { return nil }
            var p = who.point(part), n = Point3(x: back.x * 0.94, y: 0.34, z: back.z * 0.94), f = Point3(x: -back.x, y: 0.6, z: -back.z)
            switch part {
            case .head: (n, f) = (Point3(x: back.x * 0.12, y: 1, z: back.z * 0.12), Point3(x: -back.x, y: 0.05, z: -back.z))
            case .shoulder: (n, f) = (Point3(x: back.x * 0.3, y: 1, z: back.z * 0.3), Point3(x: -back.x, y: 0.1, z: -back.z))
            case .brow, .eyes:
                if who.posture == .lying || who.posture == .propped { (n, f) = (Point3(x: back.x * 0.35, y: 1, z: back.z * 0.35), Point3(x: -back.x, y: 0, z: -back.z)) }
            case .ear: (n, f) = (Point3(x: back.x, y: 0.1, z: back.z), Point3(x: -back.x * 0.3, y: 1, z: -back.z * 0.3))
            case .leftHand, .rightHand, .chest: (n, f) = (Point3(x: back.x * 0.6, y: 0.8, z: back.z * 0.6), Point3(x: -back.x, y: -0.1, z: -back.z))
            }
            hand = p
            // The skin is a finger thick over the joint.
            p = Point3(x: p.x + n.x * 0.012, y: p.y + n.y * 0.012, z: p.z + n.z * 0.012)
            c = CareHold(.lay, weight: weight, point: p, normal: n, fingers: f, isBoth: plan.isBoth, gaze: who.point(.eyes))
        case .raise:
            c = CareHold(.lift, weight: weight, point: hand, normal: Point3(x: 0, y: -1, z: 0), fingers: Point3(x: -back.x, y: 0.12, z: -back.z), gaze: who?.point(.eyes))
        case .command: c = CareHold(.command, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        case .bless: c = CareHold(.bless, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        case .breakBread:
            c = CareHold(.breakBread, weight: weight, gaze: nil)
            c.progress = phase == .hold ? clamp(age / max(0.1, plan.hold)) : phase == .release ? 1 : 0
        case .pray: c = CareHold(.pray, weight: weight)
        }
        c.knee = knee
        if plan.act == .command || plan.act == .bless { hand = Point3(x: hero.pos.x - back.x * 0.55, y: y + 1.38, z: hero.pos.z - back.z * 0.55) }
        return c
    }
}
