// The steps of whoever is so near that they are seen one by one: a recording that goes on and on (MotionWalk), on his own bones, held as his manner holds
// itself. Farther off the harmonics of Stride do. Who comes nearer goes on with the same foot, and what the two bodies differ by fades away.
import Foundation

final class NearWalk {
    /// What one foot does.
    struct Sole {
        var isDown = true
        /// What carries: 0 the heel, 1 the ball under the joint of the toes, 2 the tip.
        var pivot = 1
    }
    /// What is his own, whoever else walks in the same manner.
    private struct Habit {
        let quick, arms, lean, elbows, aside, toes, look: Double
        init(_ seed: UInt32) {
            func own(_ salt: UInt32) -> Double {
                var x = (seed &+ salt &* 2_654_435_761) ^ 0x9E37_79B9
                x = (x ^ x >> 15) &* 2_246_822_519
                x = (x ^ x >> 13) &* 3_266_489_917
                return Double((x ^ x >> 16) >> 8) / Double(1 << 24) * 2 - 1
            }
            (quick, arms, lean, elbows) = (1 + 0.055 * own(1), 1 + 0.2 * own(2), 2.2 * own(3), 8 * own(4))
            (aside, toes, look) = (2.5 * own(5), 5 * own(6), 3 * own(7))
        }
    }

    let manner: Manner, isLoaded: Bool
    /// The recordings lead. Otherwise the harmonics do again, and only what is left of the change to them is added here.
    private(set) var leads = false
    private(set) var walk: MotionWalk
    /// The body as it is to be drawn, legs and soles on the ground.
    private(set) var body: WalkFit.Body
    private(set) var soles = [Sole(), Sole()]
    /// From the ankle to the ground under the heel, and from the joint of the toes to the ground under it and to the tip.
    let heel: Triple, ball: [Triple], tip: [Triple]
    /// His ankles are nearer to the ground than those of who was recorded in shoes, and the hips come down with them.
    private let low: Double

    private let library: WalkLibrary, fit: WalkFit, me: Habit
    private var pose = WalkPose(), shown: WalkMoment, last: WalkMoment, plain: WalkMoment, soon: WalkMoment, seconds = 1 / 60.0
    private var seam: Seam
    /// How he holds each part on the mean, where that is on its way to, and by what the recorded turns are multiplied for it.
    private var held: [SIMD4<Double>], goal: [SIMD4<Double>], turns: [SIMD4<Double>], asked = -1.0, way = 1.0, choice = -1
    private var posture: Stride
    private var toesUp = [1.0, 1.0]
    /// Where each foot points against where the recorded one does: on the ground it does not turn.
    private var askew = [0.0, 0.0]
    /// 1 right after he set off: then the steps are shorter.
    private var fresh = 0.0, since = 1.0, long = 1.0
    private var yaws = [0.0, 0.0]
    /// Where the ankles were drawn last, and what `stand` changed at once when the recordings took over or left him: it fades.
    private var drawn = [Triple(), Triple()], gap = [Triple(), Triple()], opens = false
    /// Metres that the body is ahead of its place in the street, and the same on his bones.
    private var ahead = 0.0, shift = 0.0

    init?(_ library: WalkLibrary, _ fit: WalkFit, _ manner: Manner, seed: Double, isLoaded: Bool) {
        let number = UInt32(truncatingIfNeeded: Int((seed * 7919).rounded())) &* 31 &+ 17
        guard let motions = library.motions, let choices = manner.steps(isLoaded: isLoaded), let walk = MotionWalk(motions, choices, seed: number) else { return nil }
        (self.library, self.fit, self.manner, self.isLoaded, self.walk) = (library, fit, manner, isLoaded, walk)
        me = Habit(number)
        posture = Stride(manner)
        let still = WalkMoment(body: fit.body(WalkPose()), feet: [Triple(), Triple()]), size = fit.leg / WalkPose.leg
        (shown, last, plain, soon, body) = (still, still, still, still, still.body)
        seam = Seam(parts: still.body.turns.count)
        held = still.body.turns; goal = held; turns = held
        heel = Triple(0, -fit.ankle, -0.055 * size)
        ball = fit.ball.map { Triple(0, -fit.ankle - $0.y, 0) }
        tip = ball.map { $0 + Triple(0, 0, 0.065 * size) }
        low = 0.012 * size
    }

    /// 0…1 since the left foot came down; the right one comes down at a half.
    var phase: Double { walk.phase }

    // MARK: From one to the other

    /// He walks already, by the harmonics: the same feet go on from here. `leg` is his in metres, and `wide` how much broader than high he is drawn. `former`
    /// are the recordings that led him in another manner until now.
    func enter(_ stride: Stride, after former: NearWalk?, speed: Double, turning: Double, leg: Double, wide: Double) {
        let isSeen = former.map { !$0.isOver } ?? false, seen = isSeen ? (former!.shown, former!.last, former!.seconds, former!.held) : nil
        hold(speed, 1)
        let step = 1 / 60.0
        read(stride, 0, into: &shown)
        let hips = pose.hips
        read(stride, -step / max(0.3, stride.time), into: &last)
        var look = MotionLibrary.Feature()
        for (n, v) in [shown.feet[0], shown.feet[1], (shown.feet[0] - last.feet[0]) / step, (shown.feet[1] - last.feet[1]) / step, (hips - pose.hips) * fit.leg / step].enumerated() {
            for j in 0..<3 { look.body[3 * n + j] = Float(v[j] / fit.leg) }
        }
        for n in 0..<2 { look.body[3 * n + 1] += Float((WalkPose.ankle / WalkPose.leg * fit.leg - fit.ankle) / fit.leg) }
        look.body[15] = Float(stride.time / (leg / WalkPose.leg).squareRoot())
        let p = stride.phase, o = stride.other
        walk.join(phase: p < o ? p / o / 2 : 0.5 + (p - o) / (1 - o) / 2, feet: [p, p < o ? p - o + 1 : p - o].map { $0 < 0.62 ? MotionWalk.Foot(isDown: true, done: $0 / 0.62) : MotionWalk.Foot(isDown: false, done: ($0 - 0.62) / 0.38) },
                  look, speed: speed, turning: turning, leg: leg)
        (leads, seconds, long, ahead, shift, opens) = (true, step, walk.reach / wide, 0, 0, !isSeen)
        if isSeen { (drawn, gap) = (former!.drawn, former!.gap) }
        // His bearing changes within a second, as somebody rises who is healed on the way.
        if let seen { (shown, last, seconds, held, way) = (seen.0, seen.1, seen.2, seen.3, 0) }
        choose()
        hide(speed)
    }

    /// The first step from standing.
    func begin(left: Bool, speed: Double, leg: Double, wide: Double) {
        hold(max(speed, 0.6), 1)
        walk.begin(left: left, done: 0.15, speed: max(speed, 0.6), leg: leg)
        (leads, fresh, long, gap) = (true, 1, walk.reach / wide, [Triple(), Triple()])
        seam.clear()
        read(0, into: &shown)
        last = shown
    }

    /// The harmonics lead again, on the same feet. Nothing is seen of it.
    func leave(to stride: inout Stride) {
        guard leads else { if !isOver { since = -1 }; return }
        let p = walk.phase, o = stride.other
        stride.goOn(at: p < 0.5 ? 2 * p * o : o + (2 * p - 1) * (1 - o))
        (leads, since) = (false, -1)
    }
    /// Nothing is left of the recordings.
    var isOver: Bool { !leads && since > 0.9 }

    /// Not while a foot is about to come down or to leave.
    var mayLeave: Bool { walk.feet.allSatisfy { $0.done > 0.1 && $0.done < 0.85 } }

    /// The harmonics go on, and what the recordings left over fades.
    func follow(_ stride: Stride, _ dt: Double) {
        guard dt > 0 else { return }
        if since < 0 {
            for i in 0..<2 { gap[i] = drawn[i] - shown.feet[i] }
            // The stride has gone on already since what was drawn last.
            read(stride, -dt / max(0.3, stride.time), into: &plain)
            read(stride, 0, into: &soon)
            seam.hide(shown, last, seconds, plain, soon, dt)
            since = 0
        }
        since += dt
        read(stride, 0, into: &shown)
        seam.cover(&shown, dt)
        for i in body.turns.indices { body.turns[i] = shown.body.turns[i] }
        body.pelvis = shown.body.pelvis
        for i in 0..<2 {
            gap[i] = gap[i] * exp(-7 * dt)
            fit.reach(&body.turns, i, from: fit.hip(i, of: body), to: shown.feet[i] + gap[i])
        }
    }

    // MARK: Every frame

    /// `speed` in metres a second over the ground, `turning` in radians a second to the left, `turned` the radians since the last time. `tempo` keeps him out of
    /// step with who walks beside him.
    func advance(_ dt: Double, speed: Double, turning: Double, turned: Double, leg: Double, wide: Double, tempo: Double) {
        guard dt > 0 else { return }
        hold(speed, dt)
        fresh.approach(0, 1.2 * min(1, speed / 0.9), dt)
        if speed > 0.05 {
            let rate = manner.quickStep * me.quick * MotionWalk.cadence(max(speed, 0.8 * fresh), leg: leg) / (1 - 0.24 * fresh)
            if walk.seek(dt, speed: speed, turning: turning, leg: leg) { hide(speed) }
            // Nobody goes as evenly as the point that the street moves: he hurries with every push and falls back a little before the next. The body does that
            // and not the foot on the ground, and the steps grow or shrink by what he is ahead or behind.
            walk.advance(dt, speed: max(0.05, speed - 1.6 * ahead), strideRate: rate, leg: leg, fresh: fresh, tempo: tempo)
            ahead = clamp(ahead + (walk.going * leg - speed) * dt, -0.09, 0.09)
        } else {
            ahead *= exp(-3 * dt)
        }
        shift = ahead * fit.leg / leg / wide
        long = walk.reach / wide
        swap(&shown, &last)
        seconds = dt
        read(0, into: &shown)
        seam.cover(&shown, dt)
        stand(dt, turned)
    }

    private func hide(_ speed: Double) {
        if choice != walk.choice { choose() }
        let step = 1 / MotionLibrary.rate
        read(0, into: &plain)
        read(step, into: &soon)
        seam.hide(shown, last, seconds, plain, soon, step, rate: walk.rate)
    }

    /// His own bearing at this speed, which changes slowly.
    private func hold(_ speed: Double, _ dt: Double) {
        if abs(speed - asked) > 0.04 {
            asked = speed
            posture.advance(0, speed: speed, leg: fit.leg, in: library)
            let world = posture.middle.world
            func own(_ part: WalkPose.Part, _ turn: Rotation3) -> SIMD4<Double> { times(turn.part, world[part.rawValue]) }
            for part in WalkPose.Part.allCases { goal[part.rawValue] = world[part.rawValue] }
            goal[WalkPose.Part.waist.rawValue] = own(.waist, .aroundX((0.5 * me.lean).radians))
            goal[WalkPose.Part.chest.rawValue] = own(.chest, .aroundX(me.lean.radians))
            goal[WalkPose.Part.neck.rawValue] = own(.neck, .aroundX((0.6 * me.lean).radians))
            goal[WalkPose.Part.head.rawValue] = own(.head, .aroundX((0.3 * me.lean + me.look).radians))
            for (arm, side) in [(WalkPose.Part.leftArm.rawValue, 1.0), (WalkPose.Part.rightArm.rawValue, -1)] {
                let out = Rotation3.aroundZ(side * me.aside.radians)
                goal[arm] = times(out.part, goal[arm])
                for k in 1...2 { goal[arm + k] = times((out * .aroundX(-me.elbows.radians)).part, goal[arm + k]) }
            }
            if way >= 1, dt < 1 { way = 0 }
        }
        if dt >= 1 { for i in held.indices { held[i] = goal[i] }; way = 1; choose(); return }
        guard way < 1 else { return }
        way = min(1, way + dt / 1.2)
        let share = way >= 1 ? 1 : 1 - exp(-4 * dt)
        for i in held.indices {
            let q = goal[i], m = held[i] * (1 - share) + ((q * held[i]).sum() < 0 ? -q : q) * share
            held[i] = m / (m * m).sum().squareRoot()
        }
        choose()
    }
    /// What brings the mean of the present recording to his own. The legs stay as they were recorded.
    private func choose() {
        choice = walk.choice
        let mean = walk.mean
        for part in WalkPose.Part.allCases {
            let i = part.rawValue, rest = fit.atRest(part).part, m = mean[i]
            turns[i] = i >= WalkPose.Part.leftThigh.rawValue ? rest : times(SIMD4(-m.x, -m.y, -m.z, m.w), times(held[i], rest))
        }
    }

    private static let arms = [WalkPose.Part.leftArm, .leftFore, .leftHand, .rightArm, .rightFore, .rightHand]
    /// The recorded body `ahead` seconds of the recording from now.
    private func read(_ ahead: Double, into m: inout WalkMoment) {
        walk.sample(ahead: ahead, into: &pose)
        fit.put(pose, turns, long: long, into: &m)
        // One lets his arms hang, the other one swings them.
        for part in Self.arms {
            let i = part.rawValue, home = times(held[i], fit.atRest(part).part)
            let off = Rotation3(part: times(m.body.turns[i], SIMD4(-home.x, -home.y, -home.z, home.w))).spin * me.arms
            // Now and then the recorded person threw an arm up before him, as nobody does who only goes to the well.
            let isUpper = part == .leftArm || part == .rightArm, usual: Double = isUpper ? 0.36 : 0.44, more: Double = isUpper ? 0.20 : 0.22, far = off.length
            let least = far > usual ? (usual + more * tanh((far - usual) / more)) / far : 1
            m.body.turns[i] = times(Rotation3(spin: off * least).part, home)
        }
        m.body.pelvis += Triple(0, -low, shift)
        for i in 0..<2 { m.feet[i].z += shift }
    }
    /// The body of the harmonics.
    private func read(_ stride: Stride, _ later: Double, into m: inout WalkMoment) {
        pose = stride.pose(later: later)
        fit.put(pose, into: &m.body)
        for i in 0..<2 {
            let p = i == 0 ? pose.left : pose.right
            m.feet[i] = Triple(p.x * fit.leg, fit.ankle + p.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, p.z * fit.leg)
        }
    }

    /// Puts the soles on the ground. The recorded ones come to it within some millimetres and degrees, which is as much as an eye needs to see them slide.
    private func stand(_ dt: Double, _ bend: Double) {
        for i in body.turns.indices { body.turns[i] = shown.body.turns[i] }
        body.pelvis = shown.body.pelvis
        for i in 0..<2 {
            let foot = WalkPose.Part.leftFoot.rawValue + 4 * i, own = walk.feet[i]
            let across = turned(shown.body.turns[foot], Triple.right), before = yaws[i], now = atan2(-across.z, across.x) + (i == 0 ? me.toes : -me.toes).radians * 0.5
            yaws[i] = now
            askew[i] = own.isDown && soles[i].isDown ? clamp(askew[i] + before - now - bend, -0.75, 0.75) : askew[i] * exp(-9 * dt)
            let yaw = now + askew[i], onward = Triple(sin(now), 0, cos(now))
            func steep(_ v: Triple) -> Double { atan2(v.y, v.dot(onward)) }
            let ahead = turned(shown.body.turns[foot], .back), front = turned(shown.body.turns[foot + 1], .back)
            var pitch = max(-1.3, steep(ahead)), toes = max(-1.4, steep(front))
            toesUp[i] = own.isDown ? min(toesUp[i], max(0, pitch)) : 1
            let over = smoothstep(-pitch, 0.6, 0.95)
            if own.isDown {
                // A foot that carries lies flat until it rolls over the ball, and the toes that came down do not rise again.
                pitch = min(pitch * smoothstep(abs(pitch), 0.01, 0.13), toesUp[i])
                toes = pitch > 0 ? pitch : mix(0, toes, over)
            } else {
                toes = mix(max(0, toes), toes, max(over, ease(own.done / 0.3)))
            }
            let turn = Rotation3(yaw: yaw) * .aroundX(-pitch), bent = Rotation3(yaw: yaw) * .aroundX(-toes)
            // Heel, ball and tip against the ankle.
            let h = turn.turning(heel).y, joint = turn.turning(fit.ball[i]).y, b = joint + bent.turning(ball[i]).y, t = joint + bent.turning(tip[i]).y, low = min(h, b, t)
            soles[i] = Sole(isDown: own.isDown, pivot: pitch > 0.015 ? 0 : t < b - 0.002 ? 2 : 1)
            // Over the same point of the ground a lower ankle does not swing as far ahead or back as the recorded one.
            var ankle = shown.feet[i]
            ankle.z += (WalkPose.ankle / WalkPose.leg * fit.leg - fit.ankle) * sin(pitch)
            var y = -low
            if !own.isDown {
                // Shoes and cloth of the recording leave a gap of some millimetres. Slow as he may be, the sole goes clear of the ground until the heel comes down.
                let recorded = max(0, ankle.y + low - 0.012) * smoothstep(own.done, 0, 0.08) * (1 - smoothstep(own.done, 0.9, 1)), clear = 0.018 * smoothstep(own.done, 0, 0.12) * (1 - smoothstep(own.done, 0.85, 1))
                y += 0.5 * (recorded + clear + ((recorded - clear) * (recorded - clear) + 0.00003 * clear / 0.016).squareRoot())
            }
            // Where the leg ahead of him ends he puts the foot down, and does not sink after it.
            let hip = fit.hip(i, of: body), high = hip.y - y, reach = 0.997 * fit.leg, room = hip.z + max(0.05, reach * reach - high * high).squareRoot()
            let far = 0.5 * (ankle.z + room - ((ankle.z - room) * (ankle.z - room) + 0.0002).squareRoot())
            let to = Triple(ankle.x, y, far)
            if opens { gap[i] = shown.feet[i] - to }
            gap[i] = gap[i] * exp(-7 * dt)
            drawn[i] = Triple(to.x + gap[i].x, max(-low, y + gap[i].y), far + gap[i].z)
            fit.reach(&body.turns, i, from: hip, to: drawn[i])
            (body.turns[foot], body.turns[foot + 1]) = (turn.part, bent.part)
        }
        opens = false
    }
}

extension Manner {
    /// The recordings of the people of the street, from slow to fast, each where it was recorded. Nil for who walks as only the harmonics have it.
    func steps(isLoaded: Bool) -> [MotionChoice]? {
        func then(_ first: MotionChoice...) -> [MotionChoice] {
            let from = first.last!.to
            return first + (from < 1.56 ? [MotionChoice(take: "passeio", from: from, to: 1.56)] : []) + [MotionChoice(take: "ligeiro", from: max(1.56, from), to: 9)]
        }
        switch self {
        case .lame, .dragging, .groping, .staff: return nil
        // Both arms hold the basket, and the shoulders turn with it.
        case .common where isLoaded, .quiet where isLoaded, .cheerful where isLoaded, .broad where isLoaded: return then(MotionChoice(take: "cesto", from: 0, to: 1.25))
        case .heavy: return then(MotionChoice(take: "largo", from: 0, to: 1.12))
        case .bent: return then(MotionChoice(take: "curvado", from: 0, to: 1.15))
        case .old: return then(MotionChoice(take: "abatido", from: 0, to: 0.8), MotionChoice(take: "largo", from: 0.8, to: 1.12))
        case .bowed: return then(MotionChoice(take: "abatido", from: 0, to: 0.8), MotionChoice(take: "calmo", from: 0.8, to: 1))
        case .quiet: return then(MotionChoice(take: "recolhido", from: 0, to: 0.72), MotionChoice(take: "calmo", from: 0.72, to: 1))
        case .cheerful: return then(MotionChoice(take: "calmo", from: 0, to: 0.95), MotionChoice(take: "alegre", from: 0.95, to: 1.62))
        case .broad: return then(MotionChoice(take: "ombros", from: 0, to: 1))
        case .upright, .hurried: return then(MotionChoice(take: "firme", from: 0, to: 1.12))
        case .common: return then(MotionChoice(take: "calmo", from: 0, to: 1))
        }
    }
    /// Steps in a second against those of others of his size at the same speed: the old take short ones, who is in a hurry many, a strong man few.
    var quickStep: Double {
        switch self {
        case .old, .bent: return 1.14
        case .hurried: return 1.1
        case .quiet: return 1.05
        case .heavy, .broad: return 0.96
        default: return 1
        }
    }
}
