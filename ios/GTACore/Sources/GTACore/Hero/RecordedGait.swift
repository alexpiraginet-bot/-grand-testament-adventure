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
    /// The links of the fingers without the thumbs, how far each closes, and by how much of it when the hand hangs.
    private let fingers: [(joint: Joint, curl: Double, loose: Double)]
    private var open: KeptTurns
    /// From the ankle to the ball at rest.
    private let ball: [Triple]

    private(set) var walk: MotionWalk
    /// 0…1 since the left foot came down.
    var phase: Double { walk.phase }
    /// 0 walks, 1 runs.
    private(set) var run = 0.0
    private var isRunning: Bool { walk.kind.isRun }
    /// How far the toes of each foot on the ground may still be up.
    private var toesUp = [1.0, 1.0]
    /// 1 right after he set off, and while he brakes: then the steps are shorter.
    private var fresh = 0.0, brakes = 0.0, bends = 0.0, pace = 0.0
    /// 1 for who has just burst off into a run, until he has found his stride.
    private(set) var burst = 0.0
    /// 1 for arms that hang already although his last step is still to be done, and how fast that comes about.
    private var hush = 0.0, hushing = 0.0
    /// Water over his soles, and 0…1 how much it asks of his legs and arms.
    private var deep = 0.0, wade = 0.0
    /// The turns of the parts, the pelvis and the ankles in the axes of the recordings: as they are shown, a moment ago, and those of the recording.
    private(set) var shown: WalkMoment
    private var last, plain, soon: WalkMoment, seconds = 1 / 60.0
    /// What the seams between two recordings left over, on its way to nothing.
    private var seam: Seam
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
        // Who walks with empty hands lets his arms hang: the elbow stands off the ribs and is hardly bent, the hand goes beside the thigh. The recorded people
        // held their forearms before them. The arm that carries the mantle is held ahead, so that it has room to swing. The bodies stand in a T with the palms
        // down, and a turn around that line brings the thumb ahead and the palm to the thigh.
        let isHis = bearing == .command, bow = manner.bow, held = held, share = own.arms
        var ways = [(before: Rotation3, after: Rotation3)](repeating: (Rotation3(), Rotation3()), count: WalkPose.Part.allCases.count)
        for (arm, fore, side) in [(WalkPose.Part.leftArm, WalkPose.Part.leftFore, 1.0), (.rightArm, .rightFore, -1)] {
            /// Where the recorded person held it on the mean: radians ahead of straight down, and out from his side.
            func mean(_ part: WalkPose.Part) -> (ahead: Double, out: Double) {
                let line = Rotation3(part: library.neutral[part.rawValue]).slerp(to: Rotation3(part: held[part.rawValue]), share).turning(.right * side)
                return (atan2(line.z, -line.y), atan2(line.x * side, -line.y))
            }
            /// From there to where this one does.
            func bring(_ part: WalkPose.Part, ahead: Double, out: Double) -> Rotation3 {
                let was = mean(part)
                return .aroundZ(side * (out.radians - was.out)) * .aroundX(was.ahead - ahead)
            }
            let ahead = mean(arm).ahead + (isHis ? side > 0 ? 0.10 : -0.04 : 0)
            ways[arm.rawValue].before = bring(arm, ahead: ahead, out: bow.elbow)
            ways[fore.rawValue] = (bring(fore, ahead: ahead + bow.bend.radians, out: bow.hand), isHis ? .aroundX(0.45) : Rotation3())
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
        var links: [(Joint, Double, Double)] = []
        // The two hands are mirrored: what closes the right one bends the fingers of the left one backwards.
        for (side, sign) in [("Left", -1.0), ("Right", 1.0)] {
            // Some bodies were made with flat hands, some with half closed ones. All of them hang alike, open and loose.
            var loose = 0.0
            if let wrist = rig[side + "Hand"]?.world.position, let knuckle = rig[side + "HandMiddle1"]?.world.position, let last = rig[side + "HandMiddle3"]?.world.position {
                loose = clamp((0.6 - acos(clamp((knuckle - wrist).unit.dot((last - knuckle).unit), -1, 1))) / 1.3, 0, 0.4)
            }
            for (i, finger) in ["Index", "Middle", "Ring", "Pinky"].enumerated() {
                for (k, curl) in [46.0, 60, 38].enumerated() {
                    if let j = rig["\(side)Hand\(finger)\(k + 1)"] { links.append((j, sign * (curl + 4 * Double(i)).radians, loose)) }
                }
            }
        }
        fingers = links
        open = KeptTurns(links.map(\.0))
        seat = hips.position
        let still = WalkMoment(body: fit.body(pose), feet: [Triple(), Triple()])
        (shown, last, plain, soon) = (still, still, still, still)
        seam = Seam(parts: pose.turns.count)
        turns = still.body.turns.map { Rotation3(part: $0) }
    }

    /// The next moment, `speed` over the ground and `turning` to the left in radians a second.
    /// `rest` radians to the left of him lies where he wants to go.
    /// `hurry` 1 brings the foot in the air down sooner.
    func advance(_ dt: Double, speed: Double, turning: Double, grade: Double, load: Double, aim: Double? = nil, rest: Double = 0, depth: Double = 0, hurry: Double = 0, isGoing: Bool = false) {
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
        // The recorded men let their arms swing on after they stood. In the game he stands within half a second, and a hand that comes ahead then looks as if
        // it asked for something: the arms come down while he brakes and hang when his last foot is down.
        let calms = (aim ?? (speed > 0.06 ? 1 : 0)) < 0.2 ? 1 - smoothstep(speed, 1.1, 3.0) : 0, k = calms > hush ? 12.0 : 7
        let n = max(1, Int((dt * 60).rounded(.up))), h = dt / Double(n)
        for _ in 0..<n { hushing += (k * k * (calms - hush) - 2 * k * hushing) * h; hush = clamp(hush + hushing * h) }
        bends.approach(smoothstep(max(abs(turning), 2 * abs(rest)), 0.3, 0.9), 14, dt)
        let steep = 1 - 0.35 * smoothstep(abs(grade), 0.2, 0.48), calm = quick * MotionWalk.cadence(max(speed, 1.1 * fresh), leg: fit.leg, runs: isRunning) / steep / (1 - 0.24 * fresh)
        if speed > 0.06 || walk.isSettling || walk.isTurning || isGoing {
            if !walk.isTurning, speed > 0.06 || isGoing, walk.seek(dt, speed: speed, turning: turning, leg: fit.leg, aim: aim, rest: rest) { hide(speed) }
            walk.advance(dt, speed: speed, strideRate: isRunning ? calm : mix(calm, max(calm, 1.2), brakes), leg: fit.leg, fresh: fresh, hurry: hurry)
        }
        settle(dt, speed)
    }

    /// The first step from standing, or at the `speed` with which he comes down: one foot is about to pass the other, which carries him. A step that he
    /// has already begun goes on. `shows` how much of the recorded body is still seen from what he did before.
    func begin(left: Bool, done: Double, speed: Double, aim: Double? = nil, rest: Double = 0, shows: Double = 0) {
        let v = max(0.8, speed)
        walk.begin(left: left, done: done, speed: v, leg: fit.leg, aim: aim, rest: rest)
        (fresh, brakes, pace) = (1, 0, speed > 1 ? speed : 0)
        take(over: shows, v)
    }
    /// He comes down from a jump at a run, with that foot first, in `time` seconds. Until then his body flies, and nothing of the last step is left.
    func comeDown(left: Bool, in time: Double, speed: Double) {
        walk.comeDown(left: left, in: time, speed: speed, leg: fit.leg)
        (fresh, brakes, pace) = (0, 0, speed)
        run = isRunning ? 1 : 0
        take(over: 0, speed)
    }
    /// Whoever stood has nothing any more of what he did before.
    private func take(over shows: Double, _ speed: Double) {
        if shows > 0.02 { return hide(speed) }
        seam.clear()
        read(0, speed, into: &shown)
        last = shown
    }

    /// He turns on his place by `angle` to the left, as somebody was recorded. False when nobody was.
    func turnRound(_ angle: Double, shows: Double) -> Bool {
        guard walk.turnRound(angle) else { return false }
        (fresh, brakes, pace) = (0, 0, 0)
        take(over: shows, 0)
        return true
    }
    /// How far he goes round in the next moment while `left` is still to go. Nil when that turn is over.
    func round(_ dt: Double, left: Double) -> Double? { walk.round(dt, left: left) }
    func stopTurning() { walk.stopTurning() }

    /// The recorded body `ahead` seconds from now on his bones, with his own way to hold himself.
    private func read(_ ahead: Double, _ speed: Double, into moment: inout WalkMoment) {
        walk.sample(ahead: ahead, into: &pose)
        fit.put(pose, into: &moment.body)
        // A sole that carries has its ankle lower than the joint of who stands in the mesh. The hips come down with it, or both legs would be straight all the way.
        moment.body.pelvis.y -= max(0, fit.ankle - 0.103) + (isRunning ? running.low * smoothstep(speed, 0.5, 3) : 0)
        hold(&moment.body.turns, leaning: isRunning ? runningLean(speed) : bearing == .command ? min(speed, 2.2) + 0.5 * brakes : walk.kind.isWhole ? 1.2 : 0.9 * min(speed, 2.2) + brakes)
        for i in 0..<2 {
            let p = i == 0 ? pose.left : pose.right
            moment.feet[i] = Triple(p.x * fit.leg, fit.ankle + p.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, p.z * fit.leg * walk.reach)
        }
    }

    /// Degrees. The recorded runners lean by 8 to 17 on the mean, and by 30 when they set off.
    private func runningLean(_ speed: Double) -> Double {
        let isHis = bearing == .command, steady = (isHis ? 3.4 : running.lean) * (0.35 + 0.65 * smoothstep(speed, 0.8, 3.4))
        // The others throw themselves ahead, the more so where the water holds their feet back. He stays upright.
        return steady + (isHis ? 0.8 * burst : 5 * burst + 3 * wade) - (walk.kind == .stop ? (isHis ? 1.5 : 3) : 0)
    }

    /// The recordings went on somewhere else. What that changes in his body settles within a moment, with the speed that it had, so that nobody sees the seam.
    private func hide(_ speed: Double) {
        let step = 1 / MotionLibrary.rate
        read(0, speed, into: &plain)
        read(step, speed, into: &soon)
        seam.hide(shown, last, seconds, plain, soon, step, rate: walk.rate)
    }

    private func settle(_ dt: Double, _ speed: Double) {
        if dt > 0 { swap(&shown, &last); seconds = dt }
        read(0, speed, into: &shown)
        seam.cover(&shown, dt)
        for i in turns.indices { turns[i] = Rotation3(part: shown.body.turns[i]) }
        pelvis = shown.body.pelvis
        // The toes that came down after the heel do not rise again, whatever the recording behind a seam does.
        for i in 0..<2 {
            let ahead = Rotation3(part: shown.body.turns[WalkPose.Part.leftFoot.rawValue + 4 * i]).turning(.back)
            toesUp[i] = walk.feet[i].isDown ? min(toesUp[i], max(0, asin(clamp(ahead.y, -1, 1)))) : 1
        }
        if run > 0 { calmElbows() }
        comeRound()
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

    /// No arm swings in one plane. Ahead of him the hand comes round, before the belly when he runs, and behind him the elbow goes out from the ribs, much
    /// more so then. The recorded people wore tight suits and did little of it, or it was lost with the markers. Under the mantle there is less room: farther
    /// out, one looks into the wide sleeve when he runs.
    private func comeRound() {
        let isHis = bearing == .command
        for (arm, side) in [(WalkPose.Part.leftArm, 1.0), (.rightArm, -1)] {
            let i = arm.rawValue, line = (turns[i] * fit.atRest(arm).inverse).turning(.right * side), ahead = atan2(line.z, -line.y)
            let front = smoothstep(ahead, mix(-0.12, -0.52, run), mix(0.24, 0.02, run))
            // Only the bent arm of a runner goes out. One that he lets down while he brakes hangs at his side.
            let under = isHis && side > 0, lower = (turns[i + 1] * fit.atRest(WalkPose.Part(rawValue: i + 1)!).inverse).turning(.right * side)
            let bent = run > 0 ? smoothstep(acos(clamp(line.dot(lower), -1, 1)), 0.45, 1.25) : 0
            let wide = side * (1 - front) * mix(under ? 0.03 : 0.08, under ? -0.03 : (isHis ? 0.24 : 0.28) * bent, run), out = Rotation3.aroundZ(wide), round = Rotation3(yaw: -side * front * mix(0.15, isHis ? 0.30 : 0.36, run))
            // In a walk the elbow closes on the way ahead and opens on the way back. It never locks, though, and does not bring the hand up before him.
            let bend = atan2(lower.z, -lower.y) - ahead, folded = bend + (front - 0.4) * 0.22, open = folded - 0.05, over = folded - 0.28
            func soft(_ x: Double) -> Double { 0.5 * (x + (x * x + 0.004).squareRoot()) }
            // Where the water comes up to his hands he holds them out of it.
            let wet = 0.5 * smoothstep(deep, 0.35, 0.7)
            let folds = Rotation3.aroundX((bend - (0.05 + soft(open) - soft(over) + wet)) * (1 - run))
            turns[i] = out * turns[i]
            for k in i + 1...i + 2 { turns[k] = out * round * folds * turns[k] }
            // Where the elbow of a runner goes out, the forearm turns back in itself, so that the palm goes on looking at him.
            guard run > 0, !isHis else { continue }
            let fore = (turns[i + 1] * fit.atRest(WalkPose.Part(rawValue: i + 1)!).inverse).turning(.right * side), roll = Rotation3(spin: fore * (-0.75 * wide * fore.z * run))
            for k in i + 1...i + 2 { turns[k] = roll * turns[k] }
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
            // The recorded men set off bent and went round corners bent, and that is more than their mean. He stays upright also then.
            if bearing == .command, part != .neck, part != .head {
                let up = turn.turning(.up), ahead = atan2(up.z, up.y), side = atan2(up.x, up.y), most = (part == .hips ? isRunning ? 2.5 : 0.8 : isRunning ? 3.6 : mix(walk.kind == .walk ? 1.9 : 0.9, 0.35, bends)).radians
                let much = ahead - most, less = (-0.4).radians - ahead
                // The hips may tip from leg to leg with every step, as long as what is above them stays upright.
                let wide = abs(side) - (part == .hips ? mix(6, 1.4, bends) : mix(walk.kind == .walk ? 4.5 : 2, 0.8, bends)).radians
                func over(_ x: Double) -> Double { 0.48 * (x + (x * x + 0.0004).squareRoot()) }
                turn = .aroundX(over(less) - over(much)) * .aroundZ((side < 0 ? -1 : 1) * over(wide)) * turn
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
        return (0.12 * burst + (0.2 * burst + 0.44 * wade) * behind + 0.2 * wade) * (bearing == .command ? 0.35 : 1)
    }

    /// The mantle hangs from his left shoulder down his back. The arm under it swings ahead as the other one does but hardly behind him, where it
    /// would go through the cloth. When he runs the cloth streams behind him and leaves more room: there it is the same swing, smaller and farther ahead.
    private func holdMantle() {
        let arm = WalkPose.Part.leftArm.rawValue, line = (turns[arm] * fit.atRest(.leftArm).inverse).turning(.right)
        // With the elbow near his side it stays farther ahead: there it would push the sleeve out through the back of the mantle.
        let close = 0.40 - atan2(line.x, -line.y), least = mix(mantleArm.radians, -22.0.radians + 0.8 * (close + (close * close + 0.0004).squareRoot()), run)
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
        // The ankle of a runner is a few centimetres higher in the recording when he comes down, in his shoes: this one would land too far ahead and drop.
        let hip = fit.hip(i, of: shown.body), high = mix(ankle.y, landed(max(0, pitch)), run * (s.isDown ? 1 : smoothstep(s.swing, 0.5, 1)))
        let room = hip.z + room(hip.y - high, ankle.x - hip.x)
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

    /// The height of his ankle when the foot has come down, and how far ahead his leg reaches from hips that are so high above it. They may give by a little:
    /// 1 cm in the walk and 2.5 in the run, where the recorded ones sink as fast as that anyway.
    private func landed(_ pitch: Double) -> Double { fit.ankle + 0.05 * pitch }
    private func room(_ high: Double, _ side: Double) -> Double {
        let long = 0.987 * fit.leg, h = high - mix(0.010, 0.025, run)
        return max(0.05, long * long - h * h - run * side * side).squareRoot()
    }

    /// For a foot in the air: the seconds until it comes down, how far his hips rise and go ahead of him until then, and how far ahead of him and to his
    /// left its ankle is by then.
    typealias Landing = (time: Double, rise: Double, gain: Double, ahead: Double, left: Double)
    func landing(isLeft: Bool) -> Landing? {
        let i = isLeft ? 0 : 1
        guard let l = walk.landing(i) else { return nil }
        let hip = fit.hip(i, of: shown.body), rest = seam.left(in: l.time, foot: i), hips = l.hips * fit.leg + rest.pelvis - seam.pelvisNow
        let ankle = SIMD3(l.ankle.x * fit.leg, 0, l.ankle.z * fit.leg * walk.reach) + rest.foot, room = room(hip.y + hips.y - landed(0), ankle.x - hip.x)
        return (l.time, hips.y, hips.z, min(ankle.z, hip.z + hips.z + room), ankle.x)
    }

    /// The parts from the collar bones to the hands.
    private static let arms = WalkPose.Part.leftCollar.rawValue..<WalkPose.Part.leftThigh.rawValue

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
        let hangs = smoothstep(hush, 0, 0.8) * smoothstep(weight, 0, 0.5)
        var near = 0.0
        for (i, bone) in moved.enumerated() {
            let turn = bone.part == bone.next ? turns[bone.part] : turns[bone.part].slerp(to: turns[bone.next], 0.5)
            var goal = before[i].slerp(to: frame * turn * bone.rest, Self.arms.contains(bone.part) ? weight * (1 - hush) : weight)
            // The bodies stand with their arms far off until they rest. Who has just stopped lets them down to his sides at once.
            if hangs > 0, Self.arms.contains(bone.part), bone.part != WalkPose.Part.leftCollar.rawValue, bone.part != WalkPose.Part.rightCollar.rawValue {
                let side = bone.part < WalkPose.Part.rightCollar.rawValue ? 1.0 : -1, plain = frame.inverse * goal
                if bone.part == bone.next, bone.part == WalkPose.Part.leftArm.rawValue || bone.part == WalkPose.Part.rightArm.rawValue {
                    let line = (plain * bone.rest.inverse * fit.atRest(WalkPose.Part(rawValue: bone.part)!).inverse).turning(.right * side)
                    near = side * hangs * max(0, atan2(line.x * side, hypot(line.y, line.z)) - 0.2)
                }
                goal = frame * .aroundZ(-near) * plain
            }
            bone.joint.turn = (bone.joint.parent!.world.turn.inverse * goal).normalized
            bone.joint.refreshAlone()
        }
        // Who runs closes his hands.
        for (joint, curl, loose) in fingers { joint.turn = Rotation3.aroundX(curl * mix(loose, 0.85, run) * weight) * joint.turn }
        rig.root.refresh()
    }
}

extension Manner {
    /// The recordings that somebody of that manner walks with, from slow to fast, each where it was recorded.
    var recordings: [MotionChoice] {
        let slow = self == .heavy || self == .broad ? "largo" : "firme"
        return [MotionChoice(take: slow, from: 0, to: 0.92), MotionChoice(take: "passeio", from: 0.92, to: 1.56), MotionChoice(take: "ligeiro", from: 1.56, to: 2.12),
                MotionChoice(take: "trote", from: 2.12, to: 3.9, kind: .run), MotionChoice(take: "corrida", from: 3.9, to: 9, kind: .run),
                MotionChoice(take: "partida", from: 0, to: 4.3, kind: .start), MotionChoice(take: "parada", from: 0, to: 6, kind: .stop),
                MotionChoice(take: "saida", from: 0, to: 2, kind: .setoff), MotionChoice(take: "chegada", from: 0, to: 2.2, kind: .halt), MotionChoice(take: "esquina", from: 0.6, to: 2.4, kind: .corner), MotionChoice(take: "giro", from: 0, to: 0.1, kind: .turn)]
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
    /// Degrees that the upper arms stand off the body on the mean of a walk, that the forearms do, and that the elbows are bent, seen from the side.
    var bow: (elbow: Double, hand: Double, bend: Double) {
        switch self {
        case .heavy, .broad: return (24, 6, 13)
        case .common: return (21, 6, 9)
        case .hurried: return (18, 3, 12)
        case .cheerful: return (22, 6, 10)
        default: return (22, 6, 11)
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
