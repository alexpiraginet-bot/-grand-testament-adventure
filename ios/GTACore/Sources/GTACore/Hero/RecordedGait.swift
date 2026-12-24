// The walk of the hero and of all who share his kind of body, as a person was recorded (Walk/): pelvis, trunk, arms and knees go
// to the joints, the feet to FootPlacement, which puts them on the real ground.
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

    private var stride: Stride, strides = 0
    /// 0…1 since the left foot came down.
    private(set) var phase = 0.0
    /// 0 walks, 1 runs.
    private(set) var run = 0.0
    /// Metres of a whole stride, of the walk alone as it was recorded, and how much of it is left on stairs.
    private(set) var length = 1.0
    private var scale = 1.0
    /// 1 right after he set off, and while he brakes: then the steps are shorter. `short` is what is left of them.
    private var fresh = 0.0, brakes = 0.0, short = 1.0, pace = 0.0
    /// The ankles in the axes of the recordings.
    private var body: WalkFit.Body, turns: [Rotation3], feet = [Triple(), Triple()]

    /// The time in the delivered walk at which it has the same foot in front, for the sound of the steps, the prints and the wake.
    var clock: Double { (0.256 + strideSeconds * (phase + 0.5 + Double(strides % 2))).truncatingRemainder(dividingBy: 2 * strideSeconds) }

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
        guard found.count == WalkPose.Part.allCases.count else { return nil }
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
        stride = Stride(manner)
        stride.easing = 5
        body = fit.body(stride.middle)
        turns = body.turns.map { Rotation3(part: $0) }
    }

    /// The next moment, `speed` over the ground and `turning` to the left in radians a second.
    func advance(_ dt: Double, speed: Double, turning: Double, grade: Double, load: Double) {
        stride.advance(dt, speed: speed, turning: turning, leg: fit.leg, in: library)
        run.approach(smoothstep(speed, 2.1, 3.3), 10, dt)
        // The person of the recordings took quick, short steps. These bodies go the same way with fewer and longer ones, and not all alike.
        let longer: Double
        switch stride.manner {
        case .broad: longer = 0.11
        case .heavy: longer = 0.12
        case .cheerful: longer = 0.03
        default: longer = 0.08
        }
        let reach = 1 + longer * smoothstep(speed, 0.8, 1.4), steep = 1 - 0.35 * smoothstep(abs(grade), 0.2, 0.48)
        // Nobody sets off with a whole step, also when he has turned on the spot before.
        fresh.approach(0, 1.5 * min(1, speed / 1.2), dt)
        let walk = max(0.25, stride.length * reach * steep * (1 - 0.24 * fresh)), rate = cadence(speed, grade: grade, load: load)
        length = mix(walk, rate > 0 ? speed * strideSeconds / rate : walk, run)
        // Whoever stops or has to become much slower does it with quick steps that grow shorter, so that his feet are together when he stands.
        if dt > 0 { brakes.approach((pace - speed) / dt > 1 ? 1 : 0, 16, dt) }
        pace = speed
        short = mix(1, min(1, speed / (1.2 + 0.16 * min(speed, 2.5)) / length), brakes)
        length *= short
        scale = stride.length > 0.01 ? walk * short / max(0.25, stride.length) : 1
        if speed > 0.06 {
            phase += dt * speed / max(0.02, length)
            strides += Int(phase)
            phase -= floor(phase)
        }
        settle(speed)
    }

    /// The first step from standing: one foot is about to pass the other, which carries him. A step that he has already begun goes on.
    func begin(left: Bool, done: Double) { (phase, fresh, brakes, pace) = ((left ? 0.5 : 0) + mix(0.24, 0.46, done), 1, 0, 0) }

    /// The recorded body at this moment on his bones, with his own way to hold himself.
    private func settle(_ speed: Double) {
        let now = phase - stride.phase
        let pose = livelier(evened(stride.pose(later: now), stride.pose(later: now + 0.5)), speed)
        body = fit.body(pose)
        feet = [pose.left, pose.right].map { Triple($0.x * fit.leg, fit.ankle + $0.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, $0.z * fit.leg) }
        let mean = fit.body(evened(stride.middle, stride.middle))
        turns = upright(body.turns, mean.turns, leaning: 0.9 * min(speed, 2.2))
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
            body.pelvis = body.pelvis.mixed(with: fast.pelvis, run)
        }
        if bearing == .command { holdMantle() }
    }

    /// The person of the recordings went a little lame: his right step was longer, and he sank over it and nodded. What one side does here, the
    /// other does in the same way half a stride later.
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

    /// The person of the recordings walked in a small hall, with arms that hardly swung and shoulders that turned along with the pelvis, as people do who
    /// stroll. On a longer way the arms swing out, and from about 1 m/s on the shoulders turn against the pelvis.
    private func livelier(_ recorded: WalkPose, _ speed: Double) -> WalkPose {
        var pose = recorded
        let loose: Double
        switch stride.manner {
        case .upright, .common: loose = 0.8
        case .heavy, .hurried: loose = 0.5
        default: loose = 0
        }
        if loose > 0, let plain = library.walks["passeio"] {
            let k = smoothstep(speed, 0.6, 1.9), arms = plain.pose(phase, swing: 1, arms: 1 + 2.2 * k, fores: 1 + 1.2 * k)
            for i in WalkPose.Part.leftCollar.rawValue..<WalkPose.Part.leftThigh.rawValue {
                pose.turns[i] = blended(pose.turns[i], arms.turns[i], loose)
            }
        }
        // The weight goes over the leg that carries him, and the hip of the other one sinks.
        let sways = smoothstep(speed, 0.2, 1)
        tip(&pose, 3 * sways * cos(2 * .pi * (phase - 0.17)))
        pose.hips.x += 0.011 * sways * cos(2 * .pi * (phase - 0.27)) / fit.leg
        let twist = 9 * smoothstep(speed, 0.8, 1.45) * cos(2 * .pi * (phase - 0.02))
        turn(&pose, .waist, 0.4 * twist)
        turn(&pose, .chest, 0.6 * twist)
        // The gaze stays on the way.
        turn(&pose, .neck, -twist)
        return pose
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
        for (part, lean) in [(WalkPose.Part.hips, 0.3), (.waist, 1), (.chest, 1), (.neck, 0.6), (.head, 0)] {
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
        let since = isLeft ? phase : phase - 0.5
        s.phase = since - floor(since)
        // The faster, the shorter a foot stays.
        s.duty = clamp(0.675 - 0.047 * speedOfStride, 0.56, 0.65)
        let sole = Rotation3(part: body.turns[foot]), ahead = sole.turning(.back), tip = Rotation3(part: body.turns[foot + 1]).turning(.back)
        var pitch = asin(clamp(ahead.y, -1, 1))
        let toes = asin(clamp(tip.y, -1, 1)), ankle = feet[i]
        if s.isDown {
            // A foot that carries lies flat until it rolls over the ball.
            pitch *= smoothstep(abs(pitch), 0.01, 0.13)
            s.toes = max(-0.085, toes)
        } else {
            // The ground lets go of the toes little by little.
            s.toes = mix(max(-0.085, toes), toes, ease(s.swing / 0.3))
        }
        // In the recording the toes leave the ground early. Here they stay until the leg hands over, so the heel goes up further: that bends the
        // knee before the foot lets go, instead of a straight leg that is torn from the ground.
        let push = smoothstep(s.phase, s.duty - 0.16, s.duty) * (1 - smoothstep(s.swing, 0, 0.45)) * smoothstep(speedOfStride, 0.4, 1.2)
        s.pitch = pitch - 0.25 * push
        s.turn = atan2(ahead.x, ahead.z)
        s.side = -ankle.x
        s.roll = heelRoll(s.pitch)
        s.back = -ankle.z * scale - heelRoll(pitch)
        // The lowest of heel, ball and toe over the ground. Shoes and cloth of the recording leave a gap of some millimetres.
        let heel = ankle.y + sole.turning(Triple(0, -fit.ankle, -0.055)).y, front = ankle.y + sole.turning(ball[i]).y - (fit.ankle + ball[i].y)
        let low = min(heel, front, front + tip.y * 0.07) - 0.012
        let recorded = max(0, low) * smoothstep(s.swing, 0, 0.3) * (1 - smoothstep(s.swing, 0.9, 1))
        // Slow as it may be, the sole goes clear of the ground until the heel comes down on it.
        let clear = 0.020 * smoothstep(s.swing, 0, 0.25) * (1 - smoothstep(s.swing, 0.8, 1))
        s.lift = s.isDown ? 0 : 0.5 * (recorded + clear + ((recorded - clear) * (recorded - clear) + 0.00003 * clear / 0.02).squareRoot())
        let knee = Rotation3(part: body.turns[foot - 2]).turning(.back)
        s.knee = Triple(-knee.x, 0, -knee.z).unit
        guard run > 0.001 else { return s }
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
    private var speedOfStride: Double { stride.length / max(0.3, stride.time) }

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
        let there = rig.visual.world.point(Triple(body.pelvis.x, body.pelvis.y - rig.visual.position.y, body.pelvis.z))
        hips.position = hips.position.mixed(with: hips.parent!.world.inverse.point(there), weight)
        for (i, bone) in moved.enumerated() {
            let turn = bone.part == bone.next ? turns[bone.part] : turns[bone.part].slerp(to: turns[bone.next], 0.5)
            let goal = before[i].slerp(to: frame * turn * bone.rest, weight)
            bone.joint.turn = (bone.joint.parent!.world.turn.inverse * goal).normalized
            bone.joint.refreshAlone()
        }
        for (joint, curl) in fingers where run > 0.001 { joint.turn = Rotation3.aroundX(curl * run * weight) * joint.turn }
        rig.root.refresh()
    }
}

private extension Rotation3 {
    init(part q: SIMD4<Double>) { self.init(x: q.x, y: q.y, z: q.z, w: q.w) }
}

private extension WalkLibrary.Walk {
    /// This walk alone at its own speed. `swing` 0 is the middle of its movement; `arms` and `fores` widen what the upper and lower arms do.
    func pose(_ phase: Double, swing: Double, arms: Double = 1, fores: Double = 1) -> WalkPose {
        let w = WalkLibrary.waves(phase) * Float(swing), wide = [WalkPose.Part.leftArm.rawValue: Float(arms), WalkPose.Part.rightArm.rawValue: Float(arms),
                                                                WalkPose.Part.leftFore.rawValue: Float(fores), WalkPose.Part.rightFore.rawValue: Float(fores)]
        return mean.withUnsafeBufferPointer { c in WalkPose { Double(c[$0].mean + (c[$0].waves * w).sum() * (wide[$0 / 3] ?? 1)) } }
    }
}
