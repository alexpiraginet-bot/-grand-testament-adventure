// Port of src/hero-posture.ts: a straighter back while he stands, the open hand of an invitation, and lean and arms of a run.
import Foundation

final class HeroPosture {
    private struct Part {
        let joint: Joint
        /// As the clip left it.
        var base: Rotation3
        /// Standing upright, and inviting. Nil for the joints that only take part in a run.
        var standing: Rotation3?, inviting: Rotation3?
    }
    private enum Name: Int, CaseIterable {
        case chest, neck, head, leftShoulder, rightShoulder, rightArm, rightFore, rightHand, hips, spine, leftArm, leftFore
        var joint: String {
            switch self {
            case .chest: return "Spine2"
            case .neck: return "Neck"
            case .head: return "Head"
            case .leftShoulder: return "LeftShoulder"
            case .rightShoulder: return "RightShoulder"
            case .rightArm: return "RightArm"
            case .rightFore: return "RightForeArm"
            case .rightHand: return "RightHand"
            case .hips: return "Hips"
            case .spine: return "Spine"
            case .leftArm: return "LeftArm"
            case .leftFore: return "LeftForeArm"
            }
        }
    }
    private let root: Joint
    private var parts: [Part]
    private var turn: Rotation3
    private var invitation = 0.0, drive = 0.0

    /// On the standing pose.
    init?(_ rig: Rig) {
        let found = Name.allCases.compactMap { rig[$0.joint] }
        guard found.count == Name.allCases.count else { return nil }
        func hangs(_ a: Name, _ b: Name) -> Bool { found[a.rawValue].parent === found[b.rawValue] }
        guard hangs(.rightFore, .rightArm), hangs(.rightHand, .rightFore), hangs(.head, .neck), hangs(.leftFore, .leftArm) else { return nil }
        root = rig.root
        turn = rig.root.liveTurn
        parts = found.map { Part(joint: $0, base: $0.turn) }
        let acting = 0..<Name.hips.rawValue
        rotate(.chest, .right, 1.8)
        aim(.leftShoulder, Triple(-0.95, -0.29, 0.06), within: 4.8)
        aim(.rightShoulder, Triple(0.95, -0.29, -0.045), within: 4.8)
        rotate(.neck, .right, 3.5)
        aim(.head, .up, within: 7.5)
        for i in acting { parts[i].standing = parts[i].joint.turn }
        // One open hand in front of the body: no salute, no finger that points.
        aim(.rightArm, Triple(0.25, -0.78, -0.57), within: 38)
        aim(.rightFore, Triple(0.12, 0.15, -0.98), within: 64)
        aim(.rightHand, Triple(0.08, 0.20, -0.976), within: 16)
        for i in acting { parts[i].inviting = parts[i].joint.turn; parts[i].joint.turn = parts[i].base }
        root.refresh()
    }

    private func rotate(_ name: Name, _ axis: Triple, _ degrees: Double) {
        let joint = parts[name.rawValue].joint
        joint.turnBy(Rotation3(axis: joint.parent!.liveTurn.inverse.turning(turn.turning(axis)).unit, degrees.radians))
    }
    private func aim(_ name: Name, _ direction: Triple, within degrees: Double) {
        let joint = parts[name.rawValue].joint
        root.refresh()
        let delta = Rotation3(from: joint.world.turn.turning(.up), to: turn.turning(direction.unit))
        // The original means to go as far as the limit. Its quaternion overwrites itself, so a joint farther away stays.
        guard 2 * acos(min(1, abs(delta.w))) <= degrees.radians else { return }
        let above = joint.parent!.world.turn
        joint.turnBy(above.inverse * delta * above)
    }
    /// Points a segment in the frame of the figure, `amount` of the way.
    private func direct(_ name: Name, _ direction: Triple, _ amount: Double) {
        let joint = parts[name.rawValue].joint, away = joint.parent!.liveTurn.inverse
        let goal = away.turning(turn.turning(direction.unit))
        joint.turnBy(Rotation3(from: joint.turn.turning(.up).unit, to: goal).slerp(to: Rotation3(), 1 - amount))
    }

    func restore() { for part in parts { part.joint.turn = part.base } }

    /// `idle` is 1 while he stands. `clock` is the time in the clip, `load` 1 with both hands full.
    func apply(_ speed: Double, _ dt: Double, idle: Double, isInviting: Bool, clock: Double, load: Double) {
        invitation.approach(isInviting && speed <= 0.06 ? 1 : 0, isInviting ? 7 : 10, dt)
        let still = clamp(idle), gesture = invitation * still * still
        for i in parts.indices {
            let joint = parts[i].joint
            parts[i].base = joint.turn
            guard let standing = parts[i].standing, let inviting = parts[i].inviting else { continue }
            joint.turn = joint.turn.slerp(to: standing, still).slerp(to: inviting, gesture)
        }
        drive.approach(smoothstep(speed, 2.5, 4.3), 12, dt)
        let gait = drive * (1 - still)
        guard gait > 0.0001 else { return }
        turn = root.liveTurn
        let cycle = 2 * .pi * (clock - 0.256) / strideSeconds
        let wave = cos(cycle + 0.39), support = cos(cycle - 0.77)
        let lean = gait * (1 - 0.33 * load) * (1 + 0.048 * sin(2 * cycle)), twist = wave * gait * (1 - 0.72 * load)
        // Hips and ribs turn against each other. The gaze takes back most of it.
        let hips = 11 * gait * cos(cycle + 0.79)
        rotate(.hips, .up, hips)
        rotate(.spine, .up, -hips)
        rotate(.spine, .right, -12 * lean)
        rotate(.chest, .right, -4 * lean)
        rotate(.chest, .up, -7 * twist)
        rotate(.chest, .back, -2 * support * gait)
        rotate(.neck, .right, 10 * lean)
        rotate(.neck, .up, 5.6 * twist)
        rotate(.neck, .back, 1.6 * support * gait)
        for side in [-1.0, 1] {
            let rear = side * wave, upper = (14 + 40 * rear).radians
            let bend = upper - (90 - 14 * rear + 5 * side * sin(cycle + 0.39)).radians
            direct(side == 1 ? .rightArm : .leftArm, Triple(side * (0.2 + 0.074 * rear), -cos(upper), sin(upper)), gait)
            direct(side == 1 ? .rightFore : .leftFore, Triple(side * (-0.17 + 0.203 * rear), -cos(bend), sin(bend)), gait)
        }
    }
}
