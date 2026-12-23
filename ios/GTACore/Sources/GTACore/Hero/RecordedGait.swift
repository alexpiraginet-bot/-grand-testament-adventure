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
    private let rig: Rig, hips: Joint
    /// The joints from the pelvis outwards, with the turn that each has when he just stands, and the recorded part that moves it.
    /// The middle of the back lies between two recorded parts.
    private let moved: [(joint: Joint, rest: Rotation3, part: Int, next: Int)]
    private var kept: KeptTurns, seat: Triple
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
        case .heavy: longer = 0.05
        case .cheerful: longer = 0.03
        default: longer = 0.08
        }
        let reach = 1 + longer * smoothstep(speed, 0.8, 1.4), steep = 1 - 0.35 * smoothstep(abs(grade), 0.2, 0.48)
        let walk = max(0.25, stride.length * reach * steep), rate = cadence(speed, grade: grade, load: load)
        length = mix(walk, rate > 0 ? speed * strideSeconds / rate : walk, run)
        scale = stride.length > 0.01 ? walk / max(0.25, stride.length) : 1
        if speed > 0.06 {
            phase += dt * speed / length
            strides += Int(phase)
            phase -= floor(phase)
        }
        settle(speed)
    }

    /// The first step from standing: one foot is about to pass the other, which carries him.
    func begin(left: Bool) { phase = left ? 0.74 : 0.24 }

    /// The recorded body at this moment on his bones, with his own way to hold himself.
    private func settle(_ speed: Double) {
        let pose = stride.pose(later: phase - stride.phase)
        body = fit.body(pose)
        feet = [pose.left, pose.right].map { Triple($0.x * fit.leg, fit.ankle + $0.y * fit.leg - WalkPose.ankle / WalkPose.leg * fit.leg, $0.z * fit.leg) }
        let mean = fit.body(stride.middle)
        turns = upright(body.turns, mean.turns, leaning: 1.2 * min(speed, 2.2))
        if run > 0.001, let jog = library.walks["trote"] {
            // Of the slow run only the time and the size of its movement change with the speed.
            let fast = fit.body(jog.pose(phase, swing: 1 + 0.25 * smoothstep(speed, 2, 5)))
            let calm = fit.body(jog.pose(0, swing: 0)), other = upright(fast.turns, calm.turns, leaning: 8)
            for i in turns.indices { turns[i] = turns[i].slerp(to: other[i], run) }
            body.pelvis = body.pelvis.mixed(with: fast.pelvis, run)
        }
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
        }
        return out
    }

    /// One foot, `frame` telling how the feet of somebody who runs go.
    func step(isLeft: Bool, _ frame: GaitFrame) -> Step {
        let i = isLeft ? 0 : 1, foot = WalkPose.Part.leftFoot.rawValue + 4 * i
        var s = Step()
        let since = isLeft ? phase : phase - stride.other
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
        s.pitch = pitch
        s.turn = atan2(ahead.x, ahead.z)
        s.side = -ankle.x
        s.roll = heelRoll(pitch)
        s.back = -ankle.z * scale - s.roll
        // The lowest of heel, ball and toe over the ground. Shoes and cloth of the recording leave a gap of some millimetres.
        let heel = ankle.y + sole.turning(Triple(0, -fit.ankle, -0.055)).y, front = ankle.y + sole.turning(ball[i]).y - (fit.ankle + ball[i].y)
        let low = min(heel, front, front + tip.y * 0.07) - 0.012
        s.lift = s.isDown ? 0 : max(0, low) * smoothstep(s.swing, 0, 0.12) * (1 - smoothstep(s.swing, 0.9, 1))
        let knee = Rotation3(part: body.turns[foot - 2]).turning(.back)
        s.knee = Triple(-knee.x, 0, -knee.z).unit
        guard run > 0.001 else { return s }
        let path = FootPath(clock, isLeft: isLeft, frame, release: frame.duty), sign = isLeft ? -1.0 : 1
        s.duty = mix(s.duty, frame.duty, run)
        s.side = mix(s.side, sign * 0.06, run)
        s.back = mix(s.back, path.back + 0.01, run)
        s.roll = mix(s.roll, path.roll, run)
        s.lift = s.isDown ? 0 : mix(s.lift, path.lift, run)
        s.pitch = mix(s.pitch, path.pitch, run)
        s.toes = mix(s.toes, path.toePitch, run)
        s.turn *= 1 - run
        s.knee = s.knee.mixed(with: Triple(sign * 0.10, 0, -1), run).unit
        return s
    }
    private var speedOfStride: Double { stride.length / max(0.3, stride.time) }

    func restore() {
        kept.giveBack()
        hips.position = seat
    }

    /// Moves the body from how it is posed towards the walk, all the way with 1. The rig is refreshed on the way.
    func apply(_ weight: Double) {
        kept.keep()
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
        rig.root.refresh()
    }
}

private extension Rotation3 {
    init(part q: SIMD4<Double>) { self.init(x: q.x, y: q.y, z: q.z, w: q.w) }
}

private extension WalkLibrary.Walk {
    /// This walk alone at its own speed. `swing` 0 is the middle of its movement.
    func pose(_ phase: Double, swing: Double) -> WalkPose {
        let w = WalkLibrary.waves(phase) * Float(swing)
        return mean.withUnsafeBufferPointer { c in WalkPose { Double(c[$0].mean + (c[$0].waves * w).sum()) } }
    }
}
