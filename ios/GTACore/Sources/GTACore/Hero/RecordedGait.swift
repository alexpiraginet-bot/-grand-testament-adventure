// The walk of the hero and of all who share his kind of body: recordings of a person that go on and on (Walk/MotionWalk.swift). Pelvis, trunk,
// arms and knees go to the joints, the feet to FootPlacement, which puts them on the real ground.
import Foundation

final class RecordedGait {
    /// One foot at this moment.
    struct Step {
        /// 0…1 since it came down, and for how much of that it stays on the ground.
        var phase = 0.0, duty = 0.6
        /// Metres to the right and to the rear of the body. `roll` comes on top of `back` when the foot stands on its heel or its ball.
        var side = 0.0, back = 0.0, roll = 0.0, lift = 0.0
        /// Radians: the sole and the toes upwards, and the whole foot to the left.
        var pitch = 0.0, toes = 0.0, turn = 0.0
        /// Where the knee points, in the axes of the figure.
        var knee = Triple.ahead
        var isDown: Bool { phase <= duty }
        var swing: Double { clamp((phase - duty) / (1 - duty)) }
    }

    private let library: WalkLibrary, fit: WalkFit, bearing: Bearing
    /// Degrees that the arm under the mantle swings behind him, at most.
    private let mantleArm = -2.0
    private let rig: Rig, hips: Joint
    /// The joints from the pelvis outwards, with the turn that each has when he just stands, and the recorded part that moves it.
    /// The middle of the back lies between two recorded parts.
    private let moved: [(joint: Joint, rest: Rotation3, part: Int, next: Int)]
    private var kept: KeptTurns, seat: Triple
    /// The links of the fingers without the thumbs, and how far each closes when he runs.
    private let fingers: [(joint: Joint, curl: Double)]
    private var open: KeptTurns
    /// From the ankle to the ball at rest.
    private let ball: [Triple]

    private(set) var walk: MotionWalk
    /// 0…1 since the left foot came down.
    var phase: Double { walk.phase }
    /// 0 walks, 1 runs.
    private(set) var run = 0.0
    private var isRunning: Bool { walk.kind != .walk }
    /// How far the toes of each foot on the ground may still be up.
    private var toesUp = [1.0, 1.0]
    /// 1 right after he set off, and while he brakes: then the steps are shorter.
    private var fresh = 0.0, brakes = 0.0, pace = 0.0
    /// 1 for who has just burst off into a run, until he has found his stride.
    private(set) var burst = 0.0
    /// Water over his soles, and 0…1 how much it asks of his legs and arms.
    private var deep = 0.0, wade = 0.0
    /// The turns of the parts, the pelvis and the ankles in the axes of the recordings: as they are shown, a moment ago, and those of the recording.
    struct Moment { var body: WalkFit.Body, feet: [Triple] }
    private(set) var shown: Moment
    private var last, plain, soon: Moment, seconds = 1 / 60.0
    /// What the seams between two recordings left over, on its way to nothing.
    private var turnsOff: [Settling], pelvisOff = Settling(), feetOff = [Settling(), Settling()]
    private var pose = WalkPose()
    /// The turns with the run and all that is his own.
    private var turns: [Rotation3], pelvis = Triple()
    /// How a person of his manner holds the parts, whichever recording moves them just now, and how much of that he takes over.
    private let held: [SIMD4<Double>], own: (trunk: Double, arms: Double)
    /// What is his own in how he holds each part: a turn in the axes of the way before that of the recording, and one around the line of the bone after it.
    private let ways: [(before: Rotation3, after: Rotation3)]
    /// Strides per second against those of others of his size.
    private let quick: Double
    private let running: (lean: Double, elbows: Double, low: Double)

    /// The time in the delivered walk at which it has the same foot in front, for the sound of the steps, the prints and the wake.
    var clock: Double { (0.256 + strideSeconds * (phase + 0.5 + Double(walk.strides % 2))).truncatingRemainder(dividingBy: 2 * strideSeconds) }

    /// On the figure that stands as it always stands, at the origin.
    init?(_ rig: Rig, _ library: WalkLibrary, _ manner: Manner, _ bearing: Bearing) {
        func names(_ part: WalkPose.Part) -> String {
            switch part {
            case .hips: return "Hips"
            case .waist: return "Spine"
            case .chest: return "Spine2"
            case .neck: return "Neck"
            case .head: return "Head"
            case .leftCollar: return "LeftShoulder"
            case .leftArm: return "LeftArm"
            case .leftFore: return "LeftForeArm"
            case .leftHand: return "LeftHand"
            case .rightCollar: return "RightShoulder"
            case .rightArm: return "RightArm"
            case .rightFore: return "RightForeArm"
            case .rightHand: return "RightHand"
            case .leftThigh: return "LeftUpLeg"
            case .leftShin: return "LeftLeg"
            case .leftFoot: return "LeftFoot"
            case .leftToes: return "LeftToeBase"
            case .rightThigh: return "RightUpLeg"
            case .rightShin: return "RightLeg"
            case .rightFoot: return "RightFoot"
            case .rightToes: return "RightToeBase"
            }
        }
        let found = WalkPose.Part.allCases.compactMap { rig[names($0)] }
        guard found.count == WalkPose.Part.allCases.count, let motions = library.motions,
              let walk = MotionWalk(motions, manner.recordings, seed: UInt32(truncatingIfNeeded: manner.rawValue.utf8.reduce(7) { $0 &* 31 &+ Int($1) })) else { return nil }
        self.walk = walk
        own = bearing == .command ? (0, 0.8) : (0.4, 0.8)
        held = motions.takes[motions.take(manner.bearing) ?? 0].mean
        quick = manner.quick
        running = manner.running
        // Elbows are soft and stand a little off the ribs. The arm that carries the mantle is held ahead, so that it has room to swing. The bodies stand in a T
        // with the palms down, and a turn around that line brings the thumb ahead and the palm to the thigh.
        let isHis = bearing == .command
        var ways = [(before: Rotation3, after: Rotation3)](repeating: (Rotation3(), Rotation3()), count: WalkPose.Part.allCases.count)
        for (arm, fore, side) in [(WalkPose.Part.leftArm, WalkPose.Part.leftFore, 1.0), (.rightArm, .rightFore, -1)] where isHis {
            let ahead = side > 0 ? -0.10 : 0.04
            ways[arm.rawValue].before = .aroundZ(0.12 * side) * .aroundX(ahead)
            ways[fore.rawValue] = (.aroundX(side > 0 ? -0.13 : -0.12), .aroundX(0.45))
        }
        self.ways = ways
        self.rig = rig
        self.library = library
        self.bearing = bearing
        hips = found[0]
        rig.root.refresh()
        // From the world to the axes of the recordings: x to his left, z ahead.
        let away = (rig.root.world.turn * Rotation3(yaw: .pi)).inverse, origin = rig.root.world.position
        func at(_ part: WalkPose.Part) -> Triple { away.turning(found[part.rawValue].world.position - origin) }
        fit = WalkFit(library, at)
        ball = [at(.leftToes) - at(.leftFoot), at(.rightToes) - at(.rightFoot)]
        func bone(_ j: Joint, _ part: WalkPose.Part, _ next: WalkPose.Part? = nil) -> (Joint, Rotation3, Int, Int) {
            (j, away * j.world.turn, part.rawValue, (next ?? part).rawValue)
        }
        var all = [bone(found[0], .hips), bone(found[1], .waist)]
        if let middle = rig["Spine1"] { all.append(bone(middle, .waist, .chest)) }
        for part in [WalkPose.Part.chest, .neck, .head, .leftCollar, .leftArm, .leftFore, .rightCollar, .rightArm, .rightFore, .leftThigh, .leftShin, .rightThigh, .rightShin] {
            all.append(bone(found[part.rawValue], part))
        }
        moved = all
        kept = KeptTurns(all.map(\.0))
        var links: [(Joint, Double)] = []
        // The two hands are mirrored: what closes the right one bends the fingers of the left one backwards.
        for (side, sign) in [("Left", -1.0), ("Right", 1.0)] {
            for (i, finger) in ["Index", "Middle", "Ring", "Pinky"].enumerated() {
                for (k, curl) in [46.0, 60, 38].enumerated() {
                    if let j = rig["\(side)Hand\(finger)\(k + 1)"] { links.append((j, sign * (curl + 4 * Double(i)).radians)) }
                }
            }
        }
        fingers = links
        open = KeptTurns(links.map(\.0))
        seat = hips.position
        let still = Moment(body: fit.body(pose), feet: [Triple(), Triple()])
        (shown, last, plain, soon) = (still, still, still, still)
        turnsOff = [Settling](repeating: Settling(), count: pose.turns.count)
        turns = still.body.turns.map { Rotation3(part: $0) }
    }

    /// The next moment, `speed` over the ground and `turning` to the left in radians a second.
    func advance(_ dt: Double, speed: Double, turning: Double, grade: Double, load: Double, aim: Double? = nil, depth: Double = 0) {
        guard dt > 0 else { return settle(0, speed) }
        run.approach(isRunning ? 1 : 0, 10, dt)
        burst.approach(walk.kind == .start ? 1 : 0, walk.kind == .start ? 12 : 1.6, dt)
        deep.approach(depth, 7, dt)
        wade = smoothstep(deep, 0.01, 0.16)
        // Nobody sets off with a whole step, also when he has turned on the spot before.
        fresh.approach(0, 1.2 * min(1, speed / 1.2), dt)
        if speed > pace + 0.8 * dt { fresh = max(fresh, 1 - smoothstep(speed, 0.2, 1.3)) }
        // Whoever stops or has to become much slower does it with quick steps that grow shorter, so that his feet are together when he stands.
        brakes.approach((pace - speed) / dt > 1 ? 1 : 0, 16, dt)
        pace = speed
        let steep = 1 - 0.35 * smoothstep(abs(grade), 0.2, 0.48), calm = quick * MotionWalk.cadence(max(speed, 1.1 * fresh), leg: fit.leg, runs: isRunning) / steep / (1 - 0.24 * fresh)
        if speed > 0.06 {
            if walk.seek(dt, speed: speed, turning: turning, leg: fit.leg, aim: aim) { hide(speed) }
            walk.advance(dt, speed: speed, strideRate: isRunning ? calm : mix(calm, max(calm, 1.2), brakes), leg: fit.leg, fresh: fresh)
        }
        settle(dt, speed)
    }

    /// The first step from standing: one foot is about to pass the other, which carries him. A step that he has already begun goes on.
    func begin(left: Bool, done: Double) {
        walk.begin(left: left, done: done, speed: 0.8, leg: fit.leg)
        (fresh, brakes, pace) = (1, 0, 0)
        // Until now he stood, and what he wore of the walk before is gone.
        for i in turnsOff.indices { turnsOff[i] = Settling() }
        (pelvisOff, feetOff) = (Settling(), [Settling(), Settling()])
        read(0, 0.8, into: &shown)
        last = shown
    }

    /// The recorded body `ahead` seconds from now on his bones, with his own way to hold himself.
    private func read(_ ahead: Double, _ speed: Double, into moment: inout Moment) {
        walk.sample(ahead: ahead, into: &pose)
        fit.put(pose, into: &moment.body)
        // A sole that carries has its ankle lower than the joint of who stands in the mesh. The hips come down with it, or both legs would be straight all the way.
        moment.body.pelvis.y -= max(0, fit.ankle - 0.103) + (isRunning ? running.low * smoothstep(speed, 0.5, 3) : 0)
        hold(&moment.body.turns, leaning: isRunning ? runningLean(speed) : 0.9 * min(speed, 2.2) + brakes + (bearing == .command ? 1.6 : 0) * smoothstep(speed, 0.2, 1.1))
        for i in 0..<2 {
            let p = i == 0 ? pose.left : pose.right
            moment.feet[i] = Triple(p.x * fit.leg, fit.ankle + p.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, p.z * fit.leg * walk.reach)
        }
    }

    /// Degrees. The recorded runners lean by 8 to 17 on the mean, and by 30 when they set off.
    private func runningLean(_ speed: Double) -> Double {
        let isHis = bearing == .command, steady = (isHis ? 5.8 : running.lean) * (0.35 + 0.65 * smoothstep(speed, 0.8, 3.4))
        // The others throw themselves ahead, the more so where the water holds their feet back. He stays upright.
        return steady + (isHis ? 2 * burst : 5 * burst + 3 * wade) - (walk.kind == .stop ? (isHis ? 1.5 : 3) : 0)
    }

    /// The recordings went on somewhere else. What that changes in his body settles within a moment, with the speed that it had, so that nobody sees the seam.
    private func hide(_ speed: Double) {
        let step = 1 / MotionLibrary.rate
        read(0, speed, into: &plain)
        read(step, speed, into: &soon)
        for i in turnsOff.indices {
            let now = Rotation3(part: shown.body.turns[i]), there = Rotation3(part: plain.body.turns[i])
            let was = (now * Rotation3(part: last.body.turns[i]).inverse).spin / seconds, will = (Rotation3(part: soon.body.turns[i]) * there.inverse).spin / step * walk.rate
            turnsOff[i] = Settling((now * there.inverse).spin, was - will)
        }
        pelvisOff = Settling(shown.body.pelvis - plain.body.pelvis, (shown.body.pelvis - last.body.pelvis) / seconds - (soon.body.pelvis - plain.body.pelvis) / step * walk.rate)
        for i in 0..<2 { feetOff[i] = Settling(shown.feet[i] - plain.feet[i], (shown.feet[i] - last.feet[i]) / seconds - (soon.feet[i] - plain.feet[i]) / step * walk.rate) }
    }

    private func settle(_ dt: Double, _ speed: Double) {
        if dt > 0 { swap(&shown, &last); seconds = dt }
        read(0, speed, into: &shown)
        for i in turnsOff.indices {
            turnsOff[i].fade(dt)
            shown.body.turns[i] = times(Rotation3(spin: turnsOff[i].off).part, shown.body.turns[i])
        }
        pelvisOff.fade(dt)
        shown.body.pelvis += pelvisOff.off
        for i in 0..<2 { feetOff[i].fade(dt, half: 0.09); shown.feet[i] += feetOff[i].off }
        for i in turns.indices { turns[i] = Rotation3(part: shown.body.turns[i]) }
        pelvis = shown.body.pelvis
        // The toes that came down after the heel do not rise again, whatever the recording behind a seam does.
        for i in 0..<2 {
            let ahead = Rotation3(part: shown.body.turns[WalkPose.Part.leftFoot.rawValue + 4 * i]).turning(.back)
            toesUp[i] = walk.feet[i].isDown ? min(toesUp[i], max(0, asin(clamp(ahead.y, -1, 1)))) : 1
        }
        if run > 0 { calmElbows() }
        if bearing == .command { holdMantle() }
    }

    /// Some of the recorded runners threw an elbow up behind them as high as the shoulder, and brought a hand up to the chin with every step. Both give way
    /// softly: the elbow stays under the shoulder, bends little more than a right angle, and the hand stays at the ribs.
    private func calmElbows() {
        for (arm, along) in [(WalkPose.Part.leftArm, Triple.right), (.rightArm, Triple.right * -1)] {
            let i = arm.rawValue, fore = WalkPose.Part(rawValue: i + 1)!
            let line = (turns[i] * fit.atRest(arm).inverse).turning(along), high = atan2(-line.z, -line.y) - 0.75, down = -0.4 * (high + (high * high + 0.02).squareRoot()) * run
            for k in i...i + 2 { turns[k] = .aroundX(k == i ? down : 0.8 * down) * turns[k] }
            let upper = (turns[i] * fit.atRest(arm).inverse).turning(along), lower = (turns[i + 1] * fit.atRest(fore).inverse).turning(along)
            let across = upper.cross(lower), sine = across.length
            guard sine > 0.05 else { continue }
            let over = atan2(sine, upper.dot(lower)) - 1.72, give = -0.35 * (over + (over * over + 0.01).squareRoot()) * run, back = Rotation3(spin: across * (give / sine))
            for k in i + 1...i + 2 { turns[k] = back * turns[k] }
        }
    }

    /// How much of the lean each part of the trunk takes. Written out once, because it is read in every picture.
    private static let trunk: [(WalkPose.Part, Double)] = [(WalkPose.Part.hips, 0.3), (.waist, 1), (.chest, 1), (.neck, 0.6), (.head, 0)]

    /// The recorded person held himself in his way, and now and then as an actor does. Only this mean is changed, and all that moves around it stays.
    private func hold(_ turns: inout [SIMD4<Double>], leaning degrees: Double) {
        let mean = walk.mean
        var chest = Rotation3()
        for (part, lean) in Self.trunk {
            let i = part.rawValue, rest = fit.atRest(part), m = Rotation3(part: mean[i]) * rest, goal = Rotation3.aroundX(lean * degrees.radians).slerp(to: Rotation3(part: held[i]) * rest, own.trunk)
            var off = Rotation3(part: turns[i]) * m.inverse
            // The runners were filmed without anywhere to look at. He keeps his eyes on where he goes.
            // They ran in tight suits. Under a robe as much turning of the shoulders against the hips does not show.
            if isRunning, part == .waist || part == .chest { var spin = off.spin; spin.y *= 1.3; off = Rotation3(spin: spin) }
            if part == .head, isRunning { off = off.slerp(to: Rotation3(), bearing == .command ? 0.55 : 0.35) }
            var turn = off * goal
            // The recorded men set off bent, and that is more than their mean. He stays upright also then.
            if isRunning, bearing == .command, part != .neck, part != .head {
                let up = turn.turning(.up), over = atan2(up.z, up.y) - (part == .hips ? 5 : 8.5).radians
                turn = .aroundX(-0.4 * (over + (over * over + 0.0016).squareRoot())) * turn
            }
            turns[i] = turn.normalized.part
            if part == .chest { chest = goal * m.inverse }
        }
        // The arms of who runs stay as they were recorded, bent at the elbow, each ahead with the other leg. They hang from the ribs, and by as much as
        // those are held more upright the arms come forward with them.
        if isRunning {
            for (collar, side) in [(WalkPose.Part.leftCollar.rawValue, 1.0), (WalkPose.Part.rightCollar.rawValue, -1)] {
                // The elbows stand a little off a body that wears this much cloth, but an arm that he lets down when he stops hangs at his side.
                let out = Triple.right * side, upper = (Rotation3(part: turns[collar + 1]) * fit.atRest(WalkPose.Part(rawValue: collar + 1)!).inverse).turning(out)
                let lower = (Rotation3(part: turns[collar + 2]) * fit.atRest(WalkPose.Part(rawValue: collar + 2)!).inverse).turning(out)
                let aside = mix(-0.12, running.elbows, smoothstep(acos(clamp(upper.dot(lower), -1, 1)), 0.45, 1.35)), wide = balance(side)
                for i in collar..<collar + 4 {
                    let open = i == collar ? Rotation3() : Rotation3.aroundZ(side * (aside + wide)) * Rotation3(yaw: i > collar + 1 ? side * (1.5 * wide - 0.3 * wade * (bearing == .command ? 0.35 : 1)) : 0)
                    turns[i] = (open * chest * Rotation3(part: turns[i])).normalized.part
                }
            }
            return
        }
        for i in WalkPose.Part.leftCollar.rawValue..<WalkPose.Part.leftThigh.rawValue {
            let rest = fit.atRest(WalkPose.Part(rawValue: i)!), m = Rotation3(part: mean[i]), goal = ways[i].before * Rotation3(part: library.neutral[i]).slerp(to: Rotation3(part: held[i]), own.arms) * ways[i].after
            turns[i] = (Rotation3(part: turns[i]) * rest.inverse * m.inverse * goal * rest).normalized.part
            if wade > 0, i != WalkPose.Part.leftCollar.rawValue, i != WalkPose.Part.rightCollar.rawValue {
                let side = i < WalkPose.Part.rightCollar.rawValue ? 1.0 : -1
                turns[i] = (Rotation3.aroundZ(side * 0.4 * balance(side)) * Rotation3(part: turns[i])).normalized.part
            }
        }
    }

    /// Radians that an arm goes out to the side to keep his balance, when he bursts off and in water. It is the one behind him that goes out wide, with the
    /// leg of its own side ahead; the other one comes round in front of him.
    private func balance(_ side: Double) -> Double {
        let behind = 0.5 + 0.5 * side * cos(2 * .pi * phase)
        return (0.12 * burst + (0.2 * burst + 0.32 * wade) * behind + 0.2 * wade) * (bearing == .command ? 0.35 : 1)
    }

    /// The mantle hangs from his left shoulder down his back. The arm under it swings ahead as the other one does but hardly behind him, where it
    /// would go through the cloth. When he runs the cloth streams behind him and leaves more room: there it is the same swing, smaller and farther ahead.
    private func holdMantle() {
        let arm = WalkPose.Part.leftArm.rawValue, line = (turns[arm] * fit.atRest(.leftArm).inverse).turning(.right), least = mix(mantleArm, -22, run).radians
        let was = atan2(line.z, -line.y), angle = mix(was + 0.05, 0.67 * was + 0.28, run), free = 0.5 * (angle + least + ((angle - least) * (angle - least) + 0.006).squareRoot())
        // Neither does it go ahead farther than the other one.
        let most = mix(16, 34, run).radians, over = free - most, calm = free - 0.35 * (over + (over * over + 0.006).squareRoot())
        let aside = Rotation3.aroundZ(0.05 * (1 - smoothstep(angle, least, least + 0.3))), give = calm - was
        turns[arm] = aside * .aroundX(-give) * turns[arm]
        turns[arm + 1] = aside * .aroundX(-give * mix(1, 0.45, run)) * turns[arm + 1]
    }

    /// One foot.
    func step(isLeft: Bool) -> Step {
        let i = isLeft ? 0 : 1, foot = WalkPose.Part.leftFoot.rawValue + 4 * i
        var s = Step()
        // On the ground and in the air as in the recording.
        let own = walk.feet[i]
        s.phase = own.isDown ? s.duty * min(0.9999, own.done) : s.duty + (1 - s.duty) * max(0.0001, own.done)
        let sole = Rotation3(part: shown.body.turns[foot]), ahead = sole.turning(.back), tip = Rotation3(part: shown.body.turns[foot + 1]).turning(.back)
        // Not from where the foot points, which nobody can tell while it hangs straight down.
        let across = sole.turning(.right), ankle = shown.feet[i]
        s.turn = atan2(-across.z, across.x)
        let onward = Rotation3(yaw: s.turn).turning(.back)
        // The heel of a runner goes up behind him until the toes point back.
        func steep(_ v: Triple) -> Double { let a = atan2(v.y, v.dot(onward)); return a > 1.9 ? a - 2 * .pi : a }
        // And who runs in sandals does not land hard on his heel, as one of the recorded runners did in his shoes: that foot would slide while it rolls down.
        func soft(_ a: Double) -> Double { mix(a, 0.5 * (a + 0.2 - ((a - 0.2) * (a - 0.2) + 0.004).squareRoot()), run * smoothstep(a, 0, 0.1)) }
        var pitch = max(s.isDown ? -1.3 : -2.4, soft(steep(ahead)))
        let toes = soft(steep(tip))
        // At the end the heel is so high that the foot rolls on from the ball over the tip of the toes.
        let over = smoothstep(-pitch, 0.6, 0.95)
        s.toes = mix(max(-0.085, toes), toes, s.isDown ? over : max(over, ease(s.swing / 0.3)))
        // A foot that carries lies flat until it rolls over the ball.
        if s.isDown { pitch = min(pitch * smoothstep(abs(pitch), 0.01, 0.13), toesUp[i]) }
        s.pitch = pitch
        // Where the leg ahead of him ends: he puts the foot down there and does not sink after it.
        let hip = fit.hip(i, of: shown.body), high = hip.y - ankle.y - 0.010, long = 0.987 * fit.leg, room = hip.z + max(0.05, long * long - high * high).squareRoot()
        let far = 0.5 * (ankle.z + room - ((ankle.z - room) * (ankle.z - room) + 0.0002).squareRoot())
        s.side = -ankle.x
        s.roll = heelRoll(pitch)
        s.back = -far - s.roll
        // The lowest of heel, ball and toe over the ground. Shoes and cloth of the recording leave a gap of some millimetres.
        let heel = ankle.y + sole.turning(Triple(0, -fit.ankle, -0.055)).y, front = ankle.y + sole.turning(ball[i]).y - (fit.ankle + ball[i].y)
        let low = min(heel, front, front + tip.y * 0.07) - 0.012
        let recorded = max(0, low) * smoothstep(s.swing, 0, 0.12) * (1 - smoothstep(s.swing, 0.9, 1))
        // Slow as it may be, the sole goes clear of the ground until the heel comes down on it.
        let clear = 0.020 * smoothstep(s.swing, 0, 0.25) * (1 - smoothstep(s.swing, 0.8, 1))
        s.lift = s.isDown ? 0 : 0.5 * (recorded + clear + ((recorded - clear) * (recorded - clear) + 0.00003 * clear / 0.02).squareRoot())
        // Out of the water it goes and over it, which brings the knee up. Where it is as deep as his knee he wades through.
        if !s.isDown, wade > 0 {
            let over = min(deep + 0.08, 0.25) * mix(0.5, 0.95, run) * (1 - 0.7 * smoothstep(deep, 0.3, 0.6)) * (bearing == .command ? 0.75 : 1)
            s.lift += wade * over * pow(sin(.pi * s.swing), 1.4)
        }
        let knee = Rotation3(part: shown.body.turns[foot - 2]).turning(.back)
        s.knee = Triple(-knee.x, 0, -knee.z).unit
        return s
    }

    func restore() {
        kept.giveBack()
        open.giveBack()
        hips.position = seat
    }

    /// Moves the body from how it is posed towards the walk, all the way with 1. The rig is refreshed on the way.
    func apply(_ weight: Double) {
        kept.keep()
        open.keep()
        seat = hips.position
        guard weight > 0.0001 else { return }
        rig.root.refresh()
        let frame = rig.visual.world.turn, before = moved.map { $0.joint.world.turn }
        let there = rig.visual.world.point(Triple(pelvis.x, pelvis.y - rig.visual.position.y, pelvis.z))
        hips.position = hips.position.mixed(with: hips.parent!.world.inverse.point(there), weight)
        for (i, bone) in moved.enumerated() {
            let turn = bone.part == bone.next ? turns[bone.part] : turns[bone.part].slerp(to: turns[bone.next], 0.5)
            let goal = before[i].slerp(to: frame * turn * bone.rest, weight)
            bone.joint.turn = (bone.joint.parent!.world.turn.inverse * goal).normalized
            bone.joint.refreshAlone()
        }
        // A hand that hangs is half closed; the flat one of the mesh looks as if it asked for something.
        let grip = mix(bearing == .command ? 0.34 : 0.22, 0.85, run) * weight
        for (joint, curl) in fingers { joint.turn = Rotation3.aroundX(curl * grip) * joint.turn }
        rig.root.refresh()
    }
}

/// Something that is off by so much, with a speed, and comes to rest softly: a spring that never swings over.
private struct Settling {
    var off = Triple(), speed = Triple()
    init() {}
    init(_ off: Triple, _ speed: Triple) { (self.off, self.speed) = (off, speed) }
    /// Half of it is gone after 0.13 s.
    mutating func fade(_ dt: Double, half: Double = 0.13) {
        let y = 2 * 0.6931 / half, j = speed + off * y, e = exp(-y * dt)
        off = (off + j * dt) * e
        speed = (speed - j * y * dt) * e
    }
}

private extension Rotation3 {
    init(part q: SIMD4<Double>) { self.init(x: q.x, y: q.y, z: q.z, w: q.w) }
    var part: SIMD4<Double> { SIMD4(x, y, z, w) }
    /// The axis times the angle.
    init(spin v: Triple) {
        let a = v.length, s = a > 1e-9 ? sin(a / 2) / a : 0.5
        self.init(x: v.x * s, y: v.y * s, z: v.z * s, w: cos(a / 2))
    }
    var spin: Triple {
        let v = w < 0 ? Triple(-x, -y, -z) : Triple(x, y, z), s = v.length
        return v * (s > 1e-9 ? 2 * atan2(s, abs(w)) / s : 2)
    }
}

extension Manner {
    /// The recordings that somebody of that manner walks with, from slow to fast, each where it was recorded.
    var recordings: [MotionChoice] {
        let slow = self == .heavy || self == .broad ? "largo" : "firme"
        return [MotionChoice(take: slow, from: 0, to: 0.92), MotionChoice(take: "passeio", from: 0.92, to: 1.56), MotionChoice(take: "ligeiro", from: 1.56, to: 2.12),
                MotionChoice(take: "trote", from: 2.12, to: 3.9, kind: .run), MotionChoice(take: "corrida", from: 3.9, to: 9, kind: .run),
                MotionChoice(take: "partida", from: 0, to: 4.3, kind: .start), MotionChoice(take: "parada", from: 0, to: 6, kind: .stop)]
    }
    /// The recording whose person holds himself as he does.
    var bearing: String {
        switch self {
        case .heavy, .broad: return "largo"
        case .hurried: return "ligeiro"
        default: return "firme"
        }
    }
    /// How he runs: degrees that his trunk leans ahead, how far his elbows stand off his body, and by how much he sits lower on bent knees.
    var running: (lean: Double, elbows: Double, low: Double) {
        switch self {
        case .heavy, .broad: return (13, 0.30, 0.022)
        case .common: return (15, 0.36, 0.010)
        case .hurried: return (9, 0.17, 0)
        case .cheerful: return (7, 0.24, 0)
        default: return (9, 0.19, 0)
        }
    }
    /// Heavy men take fewer and longer steps than others at the same speed, lively ones more.
    var quick: Double {
        switch self {
        case .heavy, .broad: return 0.96
        case .hurried: return 1.09
        case .cheerful: return 1.03
        default: return 1
        }
    }
}
