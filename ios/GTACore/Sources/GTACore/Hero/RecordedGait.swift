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

    private var walk: MotionWalk
    /// 0…1 since the left foot came down.
    var phase: Double { walk.phase }
    /// 0 walks, 1 runs.
    private(set) var run = 0.0
    /// 1 right after he set off, and while he brakes: then the steps are shorter. `short` is what is left of those of a run.
    /// How far the toes of each foot on the ground may still be up.
    private var toesUp = [1.0, 1.0]
    private var fresh = 0.0, brakes = 0.0, short = 1.0, pace = 0.0
    /// The turns of the parts, the pelvis and the ankles in the axes of the recordings: as they are shown, a moment ago, and those of the recording.
    private struct Moment { var body: WalkFit.Body, feet: [Triple] }
    private var shown, last, plain, soon: Moment, seconds = 1 / 60.0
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
        // Elbows are soft and stand a little off the ribs. The arm that carries the mantle is held ahead, so that it has room to swing. The bodies stand in a T
        // with the palms down, and a turn around that line brings the thumb ahead and the palm to the thigh.
        let isHis = bearing == .command
        var ways = [(before: Rotation3, after: Rotation3)](repeating: (Rotation3(), Rotation3()), count: WalkPose.Part.allCases.count)
        for (arm, fore, side) in [(WalkPose.Part.leftArm, WalkPose.Part.leftFore, 1.0), (.rightArm, .rightFore, -1)] where isHis {
            let ahead = side > 0 ? -0.10 : 0.04
            ways[arm.rawValue].before = .aroundZ(0.12 * side) * .aroundX(ahead)
            ways[fore.rawValue] = (.aroundX(side > 0 ? -0.10 : -0.04), .aroundX(0.45))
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
    func advance(_ dt: Double, speed: Double, turning: Double, grade: Double, load: Double) {
        guard dt > 0 else { return settle(0, speed) }
        run.approach(smoothstep(speed, 2.1, 3.3), 10, dt)
        // Nobody sets off with a whole step, also when he has turned on the spot before.
        fresh.approach(0, 1.2 * min(1, speed / 1.2), dt)
        if speed > pace + 0.8 * dt { fresh = max(fresh, 1 - smoothstep(speed, 0.2, 1.3)) }
        // Whoever stops or has to become much slower does it with quick steps that grow shorter, so that his feet are together when he stands.
        brakes.approach((pace - speed) / dt > 1 ? 1 : 0, 16, dt)
        pace = speed
        let steep = 1 - 0.35 * smoothstep(abs(grade), 0.2, 0.48), calm = quick * MotionWalk.cadence(max(speed, 1.1 * fresh), leg: fit.leg) / steep / (1 - 0.24 * fresh)
        let hasty = cadence(speed, grade: grade, load: load) / strideSeconds
        short = mix(1, min(1, hasty * (1.2 + 0.16 * min(speed, 2.5)) / max(0.1, speed)), brakes)
        if speed > 0.06 {
            if walk.seek(dt, speed: speed, turning: turning, leg: fit.leg) { hide(speed) }
            walk.advance(dt, speed: speed, strideRate: mix(mix(calm, max(calm, 1.2), brakes), hasty / short, run), leg: fit.leg, fresh: fresh)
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
        moment.body.pelvis.y -= max(0, fit.ankle - 0.103) * (1 - run)
        hold(&moment.body.turns, leaning: 0.9 * min(speed, 2.2) + brakes + (bearing == .command ? 1.6 : 0) * smoothstep(speed, 0.2, 1.1))
        for i in 0..<2 {
            let p = i == 0 ? pose.left : pose.right
            moment.feet[i] = Triple(p.x * fit.leg, fit.ankle + p.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, p.z * fit.leg * walk.reach)
        }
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
        if run > 0.001, let jog = library.walks["trote"] {
            // Of the slow run only the time and the size of its movement change with the speed.
            let k = smoothstep(speed, 2, 5)
            var running = evened(jog.pose(phase, swing: 1 + 0.25 * k), jog.pose(phase + 0.5, swing: 1 + 0.25 * k))
            // The side of the leg that swings ahead goes with it, the ribs against it.
            let twist = 9 * cos(2 * .pi * (phase + 0.04))
            turn(&running, .hips, -twist)
            turn(&running, .waist, 1.1 * twist)
            // The hip of the leg in the air sinks a little.
            tip(&running, 3 * cos(2 * .pi * (phase - 0.12)))
            let fast = fit.body(running), still = jog.pose(0, swing: 0)
            let calm = fit.body(evened(still, still))
            var other = upright(fast.turns, calm.turns, leaning: bearing == .command ? 3 : 8)
            pump(&other, k)
            for i in turns.indices { turns[i] = turns[i].slerp(to: other[i], run) }
            pelvis = pelvis.mixed(with: fast.pelvis, run)
        }
        if bearing == .command { holdMantle() }
    }

    /// How much of the lean each part of the trunk takes. Written out once, because it is read in every picture.
    private static let trunk: [(WalkPose.Part, Double)] = [(WalkPose.Part.hips, 0.3), (.waist, 1), (.chest, 1), (.neck, 0.6), (.head, 0)]

    /// The recorded person held himself in his way, and now and then as an actor does. Only this mean is changed, and all that moves around it stays.
    private func hold(_ turns: inout [SIMD4<Double>], leaning degrees: Double) {
        let mean = walk.mean
        for (part, lean) in Self.trunk {
            let i = part.rawValue, rest = fit.atRest(part), m = Rotation3(part: mean[i]) * rest, goal = Rotation3.aroundX(lean * degrees.radians).slerp(to: Rotation3(part: held[i]) * rest, own.trunk)
            turns[i] = (Rotation3(part: turns[i]) * m.inverse * goal).normalized.part
        }
        for i in WalkPose.Part.leftCollar.rawValue..<WalkPose.Part.leftThigh.rawValue {
            let rest = fit.atRest(WalkPose.Part(rawValue: i)!), m = Rotation3(part: mean[i]), goal = ways[i].before * Rotation3(part: library.neutral[i]).slerp(to: Rotation3(part: held[i]), own.arms) * ways[i].after
            turns[i] = (Rotation3(part: turns[i]) * rest.inverse * m.inverse * goal * rest).normalized.part
        }
    }

    /// For the run, which is still made of one mean stride: what one side does, the other does in the same way half a stride later.
    private func evened(_ now: WalkPose, _ halfAStrideLater: WalkPose) -> WalkPose {
        var out = now
        for (i, j) in WalkPose.mirrored.enumerated() {
            let q = halfAStrideLater.turns[j]
            out.turns[i] = blended(now.turns[i], SIMD4(q.x, -q.y, -q.z, q.w), 0.5)
        }
        let over = SIMD3(-1.0, 1, 1)
        out.hips = (now.hips + halfAStrideLater.hips * over) / 2
        out.left = (now.left + halfAStrideLater.right * over) / 2
        out.right = (now.right + halfAStrideLater.left * over) / 2
        return out
    }

    /// The arms of a runner: bent at the elbow and close to the ribs, each ahead with the leg of the other side. The forearms go past his sides
    /// and never cross before the belly.
    private func pump(_ turns: inout [Rotation3], _ k: Double) {
        let ribs = turns[WalkPose.Part.chest.rawValue].turning(.back), yaw = Rotation3(yaw: 0.7 * atan2(ribs.x, ribs.z))
        for side in [1.0, -1] {
            // 1 ahead, -1 behind; the forearm follows a moment later.
            let swing = -side * cos(2 * .pi * (phase + 0.02)), late = -side * cos(2 * .pi * (phase - 0.03))
            let upper = (-9 + (22 + 8 * k) * swing).radians, bend = upper + (79 + 9 * late).radians
            let a = yaw.turning(Triple(side * 0.17, -cos(upper), sin(upper)).unit), b = yaw.turning(Triple(side * (0.02 - 0.10 * late), -cos(bend), sin(bend)).unit)
            // The elbow is a hinge: both bones turn around the line across them.
            let hinge = (b.cross(a) * side).unit, arm = side == 1 ? WalkPose.Part.leftArm : .rightArm, fore = side == 1 ? WalkPose.Part.leftFore : .rightFore
            for (part, way) in [(arm, a), (fore, b)] {
                turns[part.rawValue] = Rotation3(right: way * side, up: hinge, back: (way * side).cross(hinge)) * fit.atRest(part)
            }
            // The palms face each other and a little the ground.
            turns[fore.rawValue] = Rotation3(axis: b, 0.7 * side) * turns[fore.rawValue]
        }
    }

    /// The mantle hangs from his left shoulder down his back. The arm under it swings ahead as the other one does but hardly behind him, where it
    /// would go through the cloth.
    private func holdMantle() {
        let arm = WalkPose.Part.leftArm.rawValue, line = (turns[arm] * fit.atRest(.leftArm).inverse).turning(.right), least = mantleArm.radians
        let angle = atan2(line.z, -line.y) + 0.05, free = 0.5 * (angle + least + ((angle - least) * (angle - least) + 0.006).squareRoot())
        let give = Rotation3.aroundZ(0.05 * (1 - smoothstep(angle, least, least + 0.3))) * .aroundX(-(free - angle + 0.05))
        turns[arm] = give * turns[arm]
        turns[arm + 1] = give * turns[arm + 1]
    }

    private func turn(_ pose: inout WalkPose, _ part: WalkPose.Part, _ degrees: Double) {
        let half = degrees.radians / 2
        pose.turns[part.rawValue] = times(SIMD4(0, sin(half), 0, cos(half)), pose.turns[part.rawValue])
    }
    /// The left hip up. The waist takes it back, so that the shoulders stay level.
    private func tip(_ pose: inout WalkPose, _ degrees: Double) {
        for (part, share) in [(WalkPose.Part.hips, 1.0), (.waist, -0.75), (.chest, -0.35)] {
            let half = (degrees * share).radians / 2
            pose.turns[part.rawValue] = times(SIMD4(0, 0, sin(half), cos(half)), pose.turns[part.rawValue])
        }
    }
    private func blended(_ a: SIMD4<Double>, _ b: SIMD4<Double>, _ share: Double) -> SIMD4<Double> {
        let near = (a * b).sum() < 0 ? -b : b, q = a * (1 - share) + near * share
        return q / (q * q).sum().squareRoot()
    }

    /// Takes away how the recorded person held himself on the whole and keeps all that moves: Jesus walks as upright as he stands.
    private func upright(_ now: [SIMD4<Double>], _ mean: [SIMD4<Double>], leaning degrees: Double) -> [Rotation3] {
        var out = now.map { Rotation3(part: $0) }
        // How much of the recorded bearing the others keep.
        let own = bearing == .command ? 0 : 0.4
        for (part, lean) in Self.trunk {
            let i = part.rawValue, m = Rotation3(part: mean[i])
            let goal = Rotation3.aroundX(lean * degrees.radians).slerp(to: m, own)
            out[i] = (out[i] * m.inverse * goal).normalized
            // Whoever runs keeps his eyes on one point.
            if part == .head { out[i] = out[i].slerp(to: goal, 0.75 * run) }
            if part == .neck { out[i] = out[i].slerp(to: goal, 0.4 * run) }
        }
        return out
    }

    /// One foot, `frame` telling how the feet of somebody who runs go.
    func step(isLeft: Bool, _ frame: GaitFrame) -> Step {
        let i = isLeft ? 0 : 1, foot = WalkPose.Part.leftFoot.rawValue + 4 * i
        var s = Step()
        // On the ground and in the air as in the recording.
        let own = walk.feet[i]
        s.phase = own.isDown ? s.duty * min(0.9999, own.done) : s.duty + (1 - s.duty) * max(0.0001, own.done)
        let sole = Rotation3(part: shown.body.turns[foot]), ahead = sole.turning(.back), tip = Rotation3(part: shown.body.turns[foot + 1]).turning(.back)
        var pitch = max(-1.3, asin(clamp(ahead.y, -1, 1)))
        let across = sole.turning(.right), toes = asin(clamp(tip.y, -1, 1)), ankle = shown.feet[i]
        // At the end the heel is so high that the foot rolls on from the ball over the tip of the toes.
        let over = smoothstep(-pitch, 0.6, 0.95)
        s.toes = mix(max(-0.085, toes), toes, s.isDown ? over : max(over, ease(s.swing / 0.3)))
        // A foot that carries lies flat until it rolls over the ball.
        if s.isDown { pitch = min(pitch * smoothstep(abs(pitch), 0.01, 0.13), toesUp[i]) }
        s.pitch = pitch
        // Not from where the foot points, which nobody can tell while it hangs straight down.
        s.turn = atan2(-across.z, across.x)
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
        let knee = Rotation3(part: shown.body.turns[foot - 2]).turning(.back)
        s.knee = Triple(-knee.x, 0, -knee.z).unit
        guard run > 0.001 else { return s }
        let since = isLeft ? phase : phase - 0.5
        s.phase = mix(s.phase, since - floor(since), run)
        let path = FootPath(clock, isLeft: isLeft, frame, release: frame.duty), sign = isLeft ? -1.0 : 1
        // He lands with the foot nearly under him, which brakes him less than one far ahead, and it leaves before the leg behind him has no length left.
        let under = 0.045
        s.duty = mix(s.duty, 0.95 * frame.duty, run) * (1 - 0.4 * run * (1 - run))
        s.side = mix(s.side, sign * 0.06, run)
        s.back = mix(s.back, ((path.isStance ? path.back : runBack(path.swing, frame)) + under) * short, run)
        // Between a walk and a run the steps are short, so that he does not sink into a long one.
        s.back *= 1 - 0.5 * run * (1 - run)
        let off = 0.14 * smoothstep(path.phase, 0.6 * frame.duty, s.duty) * (1 - smoothstep(path.swing, 0, 0.35)), tilt = path.pitch - off
        s.roll = mix(s.roll, path.roll + heelRoll(tilt) - heelRoll(path.pitch), run)
        // The heel goes up at once. Under a long robe the knees stay lower than those of a runner on a track.
        s.lift = s.isDown ? 0 : mix(s.lift, 0.78 * path.lift + 0.05 * sin(.pi * min(1, path.swing / 0.4)), run)
        s.pitch = mix(s.pitch, tilt, run)
        s.toes = mix(s.toes, path.toePitch, run)
        s.turn *= 1 - run
        s.knee = s.knee.mixed(with: Triple(sign * 0.10, 0, -1), run).unit
        return s
    }
    /// The foot of a runner in the air: it leaves with the speed of the ground, folds up behind him, swings through and is already on its way
    /// back when it lands. Nothing of it changes from one picture to the next.
    private func runBack(_ swing: Double, _ g: GaitFrame) -> Double {
        let rate = g.travel * (1 - g.duty) / g.duty, a = 0.06, b = 0.13
        let behind = 0.608 * g.travel, ahead = -0.392 * g.travel, out = rate * a / 2, reach = 0.3 * rate * b / 2
        if swing < a { let u = swing / a; return behind + out * (2 * u - u * u) }
        if swing > 1 - b { let u = (swing - 1 + b) / b; return ahead - reach + reach * u * u }
        return mix(behind + out, ahead - reach, ease((swing - a) / (1 - a - b)))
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
        let grip = mix(bearing == .command ? 0.34 : 0.22, 1, run) * weight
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
        return [MotionChoice(take: slow, from: 0, to: 0.92), MotionChoice(take: "passeio", from: 0.92, to: 1.56), MotionChoice(take: "ligeiro", from: 1.56, to: 9)]
    }
    /// The recording whose person holds himself as he does.
    var bearing: String {
        switch self {
        case .heavy, .broad: return "largo"
        case .hurried: return "ligeiro"
        default: return "firme"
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

private extension WalkLibrary.Walk {
    /// This walk alone at its own speed. `swing` 0 is the middle of its movement; `arms` and `fores` widen what the upper and lower arms do.
    func pose(_ phase: Double, swing: Double, arms: Double = 1, fores: Double = 1) -> WalkPose {
        let w = WalkLibrary.waves(phase) * Float(swing), wide = [WalkPose.Part.leftArm.rawValue: Float(arms), WalkPose.Part.rightArm.rawValue: Float(arms),
                                                                WalkPose.Part.leftFore.rawValue: Float(fores), WalkPose.Part.rightFore.rawValue: Float(fores)]
        return mean.withUnsafeBufferPointer { c in WalkPose { Double(c[$0].mean + (c[$0].waves * w).sum() * (wide[$0 / 3] ?? 1)) } }
    }
}
