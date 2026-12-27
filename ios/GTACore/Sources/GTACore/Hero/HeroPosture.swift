// Port of src/hero-posture.ts: a straighter back while he stands, the open hand of an invitation, and lean and arms of a run.
import Foundation

/// How somebody carries himself.
public enum Bearing {
    /// As the clip has it: a hanging head and soft knees.
    case recorded
    /// Upright and calm, always: long back, open chest, level gaze and a straight leg under the body. Jesus.
    case command
}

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
    private let bearing: Bearing, crown: Joint?, thighs: [Joint], wrists: [Joint]

    /// On the standing pose.
    init?(_ rig: Rig, _ bearing: Bearing = .recorded) {
        self.bearing = bearing
        crown = rig["HeadTop_End"]
        thighs = [rig["LeftUpLeg"], rig["RightUpLeg"]].compactMap { $0 }
        wrists = [rig["LeftHand"], rig["RightHand"]].compactMap { $0 }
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

    /// Turns a joint until the line to `tip` leans `goal` degrees forward. A sixth of what the walk does with it stays.
    private func raise(_ name: Name, to tip: Joint, leaning goal: Double, sideways: Double) {
        let joint = parts[name.rawValue].joint, away = root.world.turn.inverse
        joint.refreshFromTop()
        joint.refresh()
        let line = away.turning(tip.world.position - joint.world.position)
        rotate(name, .right, (atan2(-line.z, line.y) * 180 / .pi - goal) * 0.84)
        rotate(name, .back, atan2(line.x, line.y) * 180 / .pi * sideways)
    }
    private func standTall(running: Double, still: Double, lean: Double) {
        turn = root.liveTurn
        if thighs.count == 2, still > 0 {
            // Both hips at one height, so that both legs can be straight.
            for joint in thighs { joint.refreshFromTop() }
            let line = root.world.turn.inverse.turning(thighs[1].world.position - thighs[0].world.position)
            rotate(.hips, .back, -atan2(line.y, line.x) * 180 / .pi * still)
        }
        // A straight lower back, and over it a raised breastbone that takes the roundness out of the shoulders.
        raise(.spine, to: parts[Name.neck.rawValue].joint, leaning: 4 + 5 * running + lean, sideways: 0.8 * still)
        raise(.chest, to: parts[Name.neck.rawValue].joint, leaning: -7 + 5 * running + lean, sideways: 0)
        // The shoulder blades come together and down.
        for side in [-1.0, 1] {
            let name = side == 1 ? Name.rightShoulder : .leftShoulder
            rotate(name, .up, -9 * side)
            rotate(name, .back, -2.4 * side)
        }
        raise(.neck, to: parts[Name.head.rawValue].joint, leaning: 4 + 3 * running + 0.4 * lean, sideways: 0.8 * still)
        if let crown { raise(.head, to: crown, leaning: -0.8, sideways: 0.8 * still) }
    }

    /// What the mass of the body does to its parts: the trunk takes its share of the lean, the head stays level and turns first,
    /// the ribs breathe and the arms hang behind. `leaning` is how much of its share the trunk does not have yet.
    private func carry(_ b: Balance, handsAreFree: Bool, gesture: Double, leaning: Double, walking: Double = 0) {
        turn = root.liveTurn
        let toDegrees = 180 / Double.pi, forward = b.forward * toDegrees * leaning, side = b.sideways * toDegrees
        if bearing == .recorded, b.sideStep > 0.02 {
            // The hip over the free leg sinks, and the back takes it up again.
            let tilt = 4 * b.shift / b.sideStep
            rotate(.hips, .back, tilt)
            rotate(.spine, .back, -1.3 * tilt)
        }
        if leaning > 0 { rotate(.spine, .right, -0.45 * forward) }
        rotate(.spine, .back, -0.2 * side)
        rotate(.neck, .back, 0.5 * side)
        rotate(.head, .back, 0.55 * side)
        if leaning > 0 { rotate(.neck, .right, 0.6 * forward) }
        let lead = b.lead * toDegrees, behind = b.chestLead * toDegrees
        rotate(.spine, .up, -0.22 * behind)
        rotate(.chest, .up, -0.24 * behind)
        rotate(.neck, .up, -0.30 * lead)
        rotate(.head, .up, -0.36 * lead)
        // Ribs up and out, the head gives it back. The shoulders ride on the breath.
        let air = b.breath * (0.55 + 1.5 * b.effort)
        rotate(.chest, .right, air)
        rotate(.neck, .right, -air)
        for s in [-1.0, 1] {
            rotate(s == 1 ? .rightShoulder : .leftShoulder, .back, 0.6 * air * s)
            guard handsAreFree else { continue }
            hang(s == 1 ? .rightArm : .leftArm, s == 1 ? .rightFore : .leftFore, side: s, s == 1 ? 1 - gesture : 1, free: 9 + 8 * walking)
            let swing = b.arms * toDegrees * (s == 1 ? 1 - gesture : 1)
            rotate(s == 1 ? .rightArm : .leftArm, .right, -swing)
            rotate(s == 1 ? .rightFore : .leftFore, .right, -0.45 * swing)
        }
    }

    /// The clips were recorded on other shoulders: on a new body they hold the arms away from the ribs like a wrestler's. A free arm hangs
    /// about nine degrees out; of what is more than that a third stays, so that its swing goes on.
    private func hang(_ arm: Name, _ fore: Name, side: Double, _ amount: Double, free: Double) {
        let joint = parts[arm.rawValue].joint
        joint.refreshFromTop()
        joint.refresh()
        let line = root.world.turn.inverse.turning(parts[fore.rawValue].joint.world.position - joint.world.position)
        let out = atan2(line.x * side, -line.y) * 180 / .pi
        rotate(arm, .back, -0.67 * max(0, out - free) * side * amount)
    }

    /// For somebody who walks as a person was recorded: he stands upright, `walk` moves him from there by `walking`, and over both
    /// comes what his mass does.
    func apply(_ speed: Double, _ dt: Double, walking: Double, isInviting: Bool, balance: Balance?, handsAreFree: Bool, walk: () -> Void) {
        invitation.approach(isInviting && speed <= 0.06 ? 1 : 0, isInviting ? 7 : 10, dt)
        let still = 1 - clamp(walking), gesture = invitation * still * still
        for i in parts.indices {
            let joint = parts[i].joint
            parts[i].base = joint.turn
            if let standing = parts[i].standing, let inviting = parts[i].inviting { joint.turn = standing.slerp(to: inviting, gesture) }
        }
        if bearing == .command { standTall(running: 0, still: 1, lean: (balance?.forward ?? 0) * 180 / .pi) }
        walk()
        if let balance { carry(balance, handsAreFree: handsAreFree, gesture: gesture, leaning: bearing == .recorded ? 1 : clamp(walking), walking: clamp(walking)) }
        if handsAreFree, walking > 0.001 { for side in [-1.0, 1] { clear(side, clamp(walking), run: smoothstep(speed, 2.1, 3.3)) } }
    }

    /// The person of the recordings wore tight clothes, and his hands came in front of him. Beside a robe they pass at its side.
    /// Those of a runner are higher, where he is narrower.
    private func clear(_ side: Double, _ amount: Double, run: Double) {
        guard wrists.count == 2 else { return }
        let fore = parts[(side == 1 ? Name.rightFore : .leftFore).rawValue].joint, wrist = wrists[side == 1 ? 1 : 0]
        fore.refreshFromTop()
        wrist.refreshAlone()
        let away = root.world.turn.inverse, elbow = away.turning(fore.world.position - root.world.position), hand = away.turning(wrist.world.position - root.world.position)
        let line = hand - elbow, long = line.length, out = hand.x * side, least = 0.245 - 0.055 * run
        // Evenly from free to held, so that nothing knocks against the limit.
        let free = 0.5 * (out + least + ((out - least) * (out - least) + 0.0016).squareRoot())
        let x = clamp((mix(out, free, amount) - elbow.x * side) / long, -0.9, 0.9), rest = (line.y * line.y + line.z * line.z).squareRoot()
        guard rest > 0.02 else { return }
        let k = (1 - x * x).squareRoot() / rest, goal = Triple(x * side, line.y * k, line.z * k)
        let above = fore.parent!.world.turn, turn = root.world.turn
        fore.turnBy(above.inverse * Rotation3(from: turn.turning(line / long), to: turn.turning(goal)) * above)
    }

    func restore() { for part in parts { part.joint.turn = part.base } }

    /// `idle` is 1 while he stands. `clock` is the time in the clip, `load` 1 with both hands full.
    func apply(_ speed: Double, _ dt: Double, idle: Double, isInviting: Bool, clock: Double, load: Double,
               balance: Balance? = nil, handsAreFree: Bool = false) {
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
        defer {
            if bearing == .command { standTall(running: gait, still: still, lean: (balance?.forward ?? 0) * 180 / .pi) }
            if let balance { carry(balance, handsAreFree: handsAreFree, gesture: gesture, leaning: bearing == .recorded ? 1 : 0) }
        }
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
