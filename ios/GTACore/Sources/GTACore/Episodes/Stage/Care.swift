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
        /// The open hand towards somebody, who may come.
        case invite
        case bless, breakBread, pray
        /// He speaks to them from where he stands, and his open hand goes with the words.
        case teach
        /// He only looks at somebody, in silence and long enough to be understood.
        case look
    }
    public struct Plan {
        public var act: Act
        public weak var who: StagedPerson?
        /// Seconds that the gesture stays.
        public var hold: Double
        public var isBoth = false
        /// He does it from a step or two away, as a command, and does not come near enough to touch.
        public var isFromAfar = false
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
    /// The corners on his way there, the place itself last.
    private var route: [Vec2] = []
    private var spot = Vec2(0, 0), age = 0.0, kneeGoal = 0.0
    /// How far his arms are in the gesture, 0...1.
    private(set) var weight = 0.0
    /// How far he has taken the bread out of the fold of his mantle, 0...1.
    private(set) var fetch = 0.0
    /// How far he is down on one knee, 0...1, and the point that his hand goes to.
    private(set) var knee = 0.0
    var aim: Point3 { point }
    private var point = Point3(x: 0, y: 0, z: 0)

    /// Whom he leads by the hand while he walks. His arm stays low at his side, and the other one gives him the nearer hand.
    public weak var led: StagedPerson?
    private var grip = 0.0
    /// Where the two hands are on the way: at his right side, a little behind him.
    public static func hands(of hero: Walker, y: Double) -> Point3 {
        let f = Vec2(sin(hero.heading), -cos(hero.heading)), r = Vec2(cos(hero.heading), sin(hero.heading))
        return Point3(x: hero.pos.x + r.x * 0.33 - f.x * 0.1, y: y + 0.88, z: hero.pos.z + r.z * 0.33 - f.z * 0.1)
    }

    /// Seconds to take the loaf out of the mantle, and to put it back.
    static let fetching = 0.9, stowing = 0.55
    /// He is busy with it.
    public var isActive: Bool { phase != .off }
    /// How far the gesture itself has gone on.
    var progress: Double { phase == .hold ? clamp(age / max(0.1, plan?.hold ?? 1)) : phase == .release ? 1 : 0 }
    /// There is bread in his hands: always when he breaks it, and in a prayer when the scene says so.
    public var hasBread = false
    /// He walks or stands as the act wants.
    var leads: Bool { phase == .approach || phase == .reach || phase == .hold }

    /// What it has to know of the street. `free` says whether he can stand at a place, `isTaken` whether a neighbour is there,
    /// `mayYield` whether somebody of the scene is there, who steps aside for him, and `clear` whether nothing is between two.
    struct Street {
        var free, isTaken, mayYield: (Vec2) -> Bool
        var clear: (Vec2, Vec2) -> Bool
    }
    func begin(_ plan: Plan, hero: Vec2, _ street: Street) -> Bool {
        guard phase == .off else { return false }
        self.plan = plan
        hasBread = plan.act == .breakBread
        (age, fetch, kneeGoal, tries, nearest, still, ask, calls) = (0, 0, 0, 0, 99, 0, street, plan.act == .command || plan.act == .invite || plan.isFromAfar)
        route = []
        guard let who = plan.who, plan.act != .teach, plan.act != .look else { spot = hero; phase = .reach; return true }
        who.isHeldClose = plan.isBoth && plan.act == .lay(.ear)
        who.awaitsHand = !calls
        let target = Self.target(plan.act, who), low = target.y - who.y < 0.98 && !calls
        kneeGoal = low ? 1 : 0
        let at = plan.act == .raise || low ? Vec2(target.x, target.z) : who.pos, far = reach(plan.act)
        // A command needs no touch: he comes face to face, and where nobody lets him he gives it from where he is.
        if calls, distance(at, hero) < (plan.act == .invite ? 3.3 : 1.75), isInCall(hero, at) { stay(hero); return true }
        if go(plan.act, who, at, hero, but: nil) { phase = .approach; return true }
        if calls, isInCall(hero, at) { stay(hero); return true }
        // Between people or furniture he stays where he is, if his hand comes that far.
        if distance(at, hero) < far + 0.35 { stay(hero); return true }
        who.isHeldClose = false; who.awaitsHand = false
        self.plan = nil
        return false
    }
    private func stay(_ hero: Vec2) { (spot, route, phase) = (hero, [], .approach) }
    private func isInCall(_ hero: Vec2, _ at: Vec2) -> Bool { let d = distance(at, hero); return d > 1.2 && d < 3.4 && ask?.clear(hero, at) == true }
    private var ask: Street?, tries = 0, calls = false
    /// The nearest that he has come to the place, and how long ago.
    private var nearest = 99.0, still = 0.0
    private func reach(_ act: Act) -> Double { calls ? 1.55 : kneeGoal > 0 ? 0.66 : 0.5 }

    /// Where he stands for it, and how he comes there. First where nobody is in his way, then around those who are. In a throng
    /// he goes straight, and they step aside. Not where he has just failed.
    private func go(_ act: Act, _ who: StagedPerson, _ at: Vec2, _ hero: Vec2, but failed: Vec2?) -> Bool {
        guard let ask else { return false }
        let far = reach(act), own = heading(from: at, to: hero)
        // At the side of who lies there, otherwise from where he comes.
        let base = who.posture == .lying || who.posture == .propped ? who.heading + (sin(own - who.heading) >= 0 ? 1 : -1) * .pi / 2 : own
        var others: [Vec2] = []
        for r in [far, far + 0.1, far - 0.06] {
            for a in [0, 0.3, -0.3, 0.6, -0.6, 0.95, -0.95, 1.4, -1.4, .pi, 1.9, -1.9, 2.5, -2.5] {
                let p = Vec2(at.x + sin(base + a) * r, at.z - cos(base + a) * r)
                guard ask.free(p), Self.isBeside(p, who), ask.clear(p, at), failed.map({ distance($0, p) > 0.3 }) ?? true else { continue }
                if !ask.isTaken(p), !ask.mayYield(p), isOpen(hero, p, who) { (spot, route) = (p, []); return true }
                others.append(p)
            }
        }
        others.removeAll { ask.isTaken($0) }
        for yields in [false, true] {
            let steps = field(from: hero, around: at, who, yields)
            for p in others where yields || !ask.mayYield(p) {
                if let way = way(steps, from: hero, to: p, who, yields) { (spot, route) = (p, way); return true }
            }
        }
        guard failed == nil, !calls, let p = others.first else { return false }
        (spot, route) = (p, [])
        return true
    }

    /// The short way around people, jars and corners: a small grid around the two, laid out from him.
    private static let cell = 0.2, half = 14
    private func field(from hero: Vec2, around at: Vec2, _ who: StagedPerson, _ yields: Bool) -> [Int: Int] {
        guard let ask else { return [:] }
        let far = max(2.6, distance(hero, at) + 0.3)
        var before = [Self.key(0, 0): Self.key(0, 0)], front = [(0, 0)]
        while !front.isEmpty {
            var next: [(Int, Int)] = []
            for (i, j) in front {
                for (di, dj) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let a = i + di, b = j + dj, k = Self.key(a, b)
                    guard abs(a) <= Self.half, abs(b) <= Self.half, before[k] == nil else { continue }
                    let p = Self.point(k, hero)
                    guard distance(p, at) < far, distance(p, who.pos) > 0.42, Self.isBeside(p, who), ask.free(p), !ask.isTaken(p), yields || !ask.mayYield(p), ask.clear(Self.point(Self.key(i, j), hero), p) else { continue }
                    before[k] = Self.key(i, j)
                    next.append((a, b))
                }
            }
            front = next
        }
        return before
    }
    private static func key(_ i: Int, _ j: Int) -> Int { (i + 64) * 128 + j + 64 }
    private static func point(_ k: Int, _ o: Vec2) -> Vec2 { Vec2(o.x + Double(k / 128 - 64) * cell, o.z + Double(k % 128 - 64) * cell) }
    private func way(_ steps: [Int: Int], from hero: Vec2, to p: Vec2, _ who: StagedPerson, _ yields: Bool) -> [Vec2]? {
        let i = Int(((p.x - hero.x) / Self.cell).rounded()), j = Int(((p.z - hero.z) / Self.cell).rounded())
        guard var k = [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)].map({ Self.key(i + $0.0, j + $0.1) }).first(where: { steps[$0] != nil }) else { return nil }
        var all = [p]
        while let b = steps[k], b != k { all.insert(Self.point(k, hero), at: 0); k = b }
        // Straight over every corner that nobody stands in.
        var out: [Vec2] = [], from = hero, n = 0
        while n < all.count {
            var m = all.count - 1
            while m > n, !isOpen(from, all[m], who, yields) { m -= 1 }
            out.append(all[m])
            from = all[m]
            n = m + 1
        }
        out.removeLast()
        return out
    }
    /// Nobody and nothing stands on the straight way there. He himself may touch somebody where he begins.
    private func isOpen(_ a: Vec2, _ b: Vec2, _ who: StagedPerson, _ yields: Bool = false) -> Bool {
        guard let ask, ask.clear(a, b) else { return false }
        let d = distance(a, b), dx = (b.x - a.x) / max(d, 0.01), dz = (b.z - a.z) / max(d, 0.01)
        var s = 0.3
        while s < d {
            let p = Vec2(a.x + dx * s, a.z + dz * s)
            if !ask.free(p) || ask.isTaken(p) || !yields && ask.mayYield(p) || distance(p, who.pos) < 0.42 || !Self.isBeside(p, who) { return false }
            s += 0.18
        }
        return true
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
    func reset() { plan?.who?.isHeldClose = false; plan?.who?.awaitsHand = false; plan = nil; led = nil; grip = 0; (phase, weight, fetch, knee, glow) = (.off, 0, 0, 0, 0) }
    /// The gesture ends now, for a scene that holds it as long as the player does (`Plan.hold` without end).
    public func finish() { if phase == .hold, plan?.act != .raise { (phase, age) = (.release, 0) } }
    /// He touches him, or his word is heard: the gesture is there and stays.
    public var isHolding: Bool { phase == .hold }
    /// He could not come near enough.
    var onGiveUp: (() -> Void)?
    private func giveUp(_ hero: Vec2) {
        // His word carries as far as he can be seen.
        if calls, let who = plan?.who, isInCall(hero, who.pos) { stay(hero); age = 0; return }
        end()
        onGiveUp?()
    }
    private func end() {
        let done = plan?.onEnd
        plan?.who?.isHeldClose = false; plan?.who?.awaitsHand = false
        phase = .off
        plan = nil
        done?()
    }

    /// Where the stick would have to be for him to come to the place.
    func drive(_ hero: Vec2) -> Drive {
        guard phase == .approach else { return Drive() }
        let to = route.first ?? spot, d = distance(hero, to)
        // Once he is there he stands still and turns to her.
        guard d > 0.03, !isThere(hero) else { return Drive() }
        return Drive(x: (to.x - hero.x) / d, z: (to.z - hero.z) / d, walkSpeed: route.isEmpty ? clamp(d * 2.6, 0.35, 1.35) : 1.2)
    }

    /// Between shoulders he is there as soon as he comes no nearer.
    private func isThere(_ hero: Vec2) -> Bool {
        let d = distance(hero, spot)
        return d < 0.05 || still > 0.4 && d < 0.35
    }

    /// Somebody stands before him on his way to her: into that direction.
    func heldUp(_ hero: Vec2) -> Vec2? {
        guard phase == .approach, still > 0.3, !isThere(hero) else { return nil }
        let to = route.first ?? spot, d = distance(hero, to)
        return d > 0.05 ? Vec2((to.x - hero.x) / d, (to.z - hero.z) / d) : nil
    }

    /// After he has moved.
    func update(_ dt: Double, hero: Walker, y: Double, pace: Double) {
        grip.approach(led != nil && phase == .off ? 1 : 0, 4, dt)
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
            if let corner = route.first, distance(hero.pos, corner) < 0.12 { route.removeFirst() }
            let d = distance(hero.pos, spot), faces = who == nil || abs(turnBetween(hero.heading, heading(from: hero.pos, to: Vec2(point.x, point.z)))) < 0.16
            let left = zip([hero.pos] + route, route + [spot]).reduce(0) { $0 + distance($1.0, $1.1) }
            if left < nearest - 0.03 { (nearest, still) = (left, 0) } else { still += dt }
            if faces, isThere(hero.pos) {
                (phase, age) = (.reach, 0)
            } else if age > 9, still > 0.8 || age > 18 {
                // Not while he still comes nearer: the way around a stretcher and the four who carry it is long.
                giveUp(hero.pos)
                return
            } else if still > 1.2, d >= 0.35 {
                // Somebody stood in his way and has stepped aside: he looks again, then at another side, and gives up after that.
                let at = kneeGoal > 0 ? Vec2(point.x, point.z) : who?.pos ?? hero.pos
                tries += 1
                (nearest, still) = (99, 0)
                guard tries < 4, let who, go(plan.act, who, at, hero.pos, but: tries == 1 ? nil : spot) else { giveUp(hero.pos); return }
            }
        case .reach:
            weight = clamp(age / (kneeGoal > 0 ? 1.15 : 0.85))
            knee = kneeGoal * clamp(age / 1.05)
            if hasBread { fetch = clamp((age - 0.85) / Self.fetching) }
            if weight >= 1, !hasBread || fetch >= 1 {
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
            // The bread goes back where it was, and then the hands come down.
            if fetch > 0 { fetch = max(0, fetch - dt / Self.stowing); age = 0; break }
            weight = 1 - clamp(age / 0.8)
            knee = max(0, min(knee - 0.9 * dt, kneeGoal * (1 - clamp(age / 1.0))))
            if weight <= 0 && knee <= 0 { end() }
        case .off: break
        }
        // Teaching and a look are no healing: nothing shines.
        let shines = phase == .hold && plan.act != .teach && plan.act != .look
        glow.approach(shines ? 1 : 0, shines ? 1.6 : 1.1, dt)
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
        guard let plan, weight > 0 || knee > 0 else {
            guard grip > 0.01 else { return nil }
            let f = Vec2(sin(hero.heading), -cos(hero.heading))
            return CareHold(.lift, weight: grip, point: Self.hands(of: hero, y: y), normal: Point3(x: 0, y: -1, z: 0), fingers: Point3(x: -f.x * 0.35, y: -0.9, z: -f.z * 0.35),
                            gaze: Point3(x: hero.pos.x + f.x * 7, y: y + 1.45, z: hero.pos.z + f.z * 7))
        }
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
            // The tips of his fingers on the lips, and not the palm before the face.
            case .mouth:
                (n, f) = (Point3(x: back.x * 0.25, y: 1, z: back.z * 0.25), Point3(x: -back.x, y: 0.12, z: -back.z))
                p = Point3(x: p.x + back.x * 0.105, y: p.y - 0.012, z: p.z + back.z * 0.105)
            case .leftHand, .rightHand, .chest: (n, f) = (Point3(x: back.x * 0.6, y: 0.8, z: back.z * 0.6), Point3(x: -back.x, y: -0.1, z: -back.z))
            }
            hand = p
            // The skin is a finger thick over the joint.
            p = Point3(x: p.x + n.x * 0.012, y: p.y + n.y * 0.012, z: p.z + n.z * 0.012)
            c = CareHold(.lay, weight: weight, point: p, normal: n, fingers: f, isBoth: plan.isBoth, gaze: who.point(.eyes))
            if part == .ear, plan.isBoth { c.spread = 0.074 }
        case .raise:
            c = CareHold(.lift, weight: weight, point: hand, normal: Point3(x: 0, y: -1, z: 0), fingers: Point3(x: -back.x, y: 0.12, z: -back.z), gaze: who?.point(.eyes))
        case .command: c = CareHold(.command, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        case .invite: c = CareHold(.invite, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        case .bless: c = CareHold(.bless, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        case .breakBread:
            c = CareHold(.breakBread, weight: weight, gaze: nil)
            (c.progress, c.fetch) = (progress, fetch)
        case .pray:
            // Over the bread he prays with the loaf in both hands, and his eyes are lifted up.
            c = CareHold(hasBread ? .breakBread : .pray, weight: weight)
            c.fetch = fetch
        case .teach:
            c = CareHold(.teach, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
            c.progress = phase == .hold ? age : phase == .release ? plan.hold : 0
        case .look: c = CareHold(.look, weight: weight, gaze: who?.point(.eyes) ?? plan.gaze)
        }
        c.knee = knee
        if [.command, .invite, .bless].contains(plan.act) { hand = Point3(x: hero.pos.x - back.x * 0.55, y: y + 1.38, z: hero.pos.z - back.z * 0.55) }
        return c
    }
}
