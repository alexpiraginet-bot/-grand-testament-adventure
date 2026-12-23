// The last layer of the body in his house: from the edge of the bed he turns onto his back, stretches his legs, lays one hand beside
// him and the other on the blanket, and closes his eyes. Backwards the same way sits him up again.
import Foundation

final class SleepPose {
    private struct Side {
        let arm: StandingArm
        let palm: Rotation3
        let links: [(joint: Joint, turn: Rotation3)]
        let thigh, calf, foot: Joint
    }
    private let root, hips, spine, mid, chest, neck, head: Joint
    private let left, right: Side
    /// How every joint is turned while he stands straight.
    private var straight: [(joint: Joint, turn: Rotation3)]
    private var below: KeptTurns, isActive = false, breath = 0.0

    /// From the middle of his hips to the straw under him, with his clothes.
    private static let deep = 0.118

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let hips = rig["Hips"], let spine = rig["Spine"], let mid = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck"], let head = rig["Head"] else { return nil }
        func side(_ sign: Double) -> Side? {
            let name = sign > 0 ? "Right" : "Left"
            guard let arm = StandingArm(figure, side: sign), let thigh = rig[name + "UpLeg"], let calf = rig[name + "Leg"], let foot = rig[name + "Foot"] else { return nil }
            let open = arm.opened(curl: [0.10, 0.24, 0.40], spread: 0.045, thumb: [(-0.36, -0.42), (-0.10, -0.14), (0.12, 0.02)])
            return Side(arm: arm, palm: open.palm, links: open.links, thigh: thigh, calf: calf, foot: foot)
        }
        guard let left = side(-1), let right = side(1) else { return nil }
        root = rig.root
        self.hips = hips; self.spine = spine; self.mid = mid; self.chest = chest; self.neck = neck; self.head = head
        self.left = left; self.right = right
        var joints = [hips, spine, mid, chest, neck, head] + left.arm.joints + right.arm.joints
        for s in [left, right] { joints += [s.thigh, s.calf, s.foot] }
        joints += ["LeftToeBase", "RightToeBase"].compactMap { rig[$0] }
        straight = joints.map { ($0, $0.turn) }
        below = KeptTurns(joints)
    }

    func restore() {
        guard isActive else { return }
        below.giveBack()
        root.refresh()
        isActive = false
    }

    func apply(_ dt: Double, _ lying: Lying?) {
        guard let lying, lying.weight > 0 else { return }
        breath += dt * mix(1.5, 1.05, lying.sleep)
        isActive = true
        below.keep()
        root.refresh()
        let u = lying.weight, body = smoothstep(u, 0, 0.86), legs = smoothstep(u, 0.10, 1), over = sin(.pi * smoothstep(u, 0, 1))
        let hipsBefore = hips.world.position, turnBefore = root.world.turn
        for (joint, turn) in straight { joint.turn = joint.turn.slerp(to: turn, joint === left.thigh || joint === right.thigh || joint === left.calf || joint === right.calf ? legs : body) }
        root.refresh()

        // Knees up while the legs come over the edge, the right one after the left. At rest they fall apart a little.
        for s in [left, right] {
            let side = s.arm.side, lag = sin(.pi * smoothstep(u, side > 0 ? 0.08 : 0, side > 0 ? 1 : 0.9))
            s.thigh.bend(pitch: 0.50 * lag + 0.03 * body, yaw: -side * 0.10 * body, roll: side * 0.035 * body, in: root)
            s.calf.bend(pitch: -0.62 * lag - 0.06 * body, in: root)
            s.foot.bend(pitch: -0.42 * body, yaw: -side * 0.26 * body, in: root)
        }
        // His chest leads, and the pillow holds his head.
        let rise = sin(breath) * body, sleep = lying.sleep
        spine.bend(pitch: -0.26 * over, in: root)
        mid.bend(pitch: -0.10 * over + 0.004 * rise, in: root)
        chest.bend(pitch: -0.03 * body + 0.012 * rise, in: root)
        neck.bend(pitch: -0.20 * body - 0.22 * over - 0.008 * rise, in: root)
        head.bend(pitch: -0.10 * body - 0.12 * over, yaw: -0.10 * body * sleep, roll: 0.03 * body * sleep, in: root)

        // The body turns as one from the edge onto the straw, over the hand that holds him.
        let up = Triple(sin(lying.heading), 0, -cos(lying.heading)), down = Triple(0, -1, 0)
        let goal = Rotation3(right: up.cross(down), up: up, back: down), turn = turnBefore.slerp(to: goal, body)
        root.turn = turn
        root.position = Triple()
        root.refresh()
        let rest = Triple(lying.place) + Triple(0, Self.deep, 0)
        root.position = hipsBefore.mixed(with: rest, smoothstep(u, 0, 0.8)) + Triple(0, 0.035 * over, 0) - hips.world.position
        root.refresh()

        hands(lying, body, over)
        root.refresh()
    }

    private func hands(_ lying: Lying, _ body: Double, _ over: Double) {
        let away = root.world.inverse, h = away.point(hips.world.position)
        /// A palm that lies on something whose way out is `out`, with the fingers along `along`.
        func grip(_ s: Side, _ along: Triple, _ out: Triple) -> Rotation3 {
            let f = along.across(out).unit, across = f.cross(out).unit
            return Rotation3(right: across, up: f, back: across.cross(f)) * s.palm
        }
        // The left hand carries him down and then lies beside him.
        let beside = h + Triple(-0.272, -0.075, Self.deep - 0.052)
        left.arm.place(beside, grip: grip(left, Triple(-0.12, -1, 0.02), Triple(-0.10, 0, -1)), pole: Triple(-1, 0.1, 0.35), slack: (0.003, 0.004),
                       .init(upper: 0.44, lower: 0.79, haste: 0.2), smoothstep(body, 0.35, 1), in: root)
        // The right hand draws the blanket up from his thigh and stays on his breast bone's end.
        let drawn = smoothstep(lying.cover, 0.35, 1), low = h + Triple(0.17, -0.02, -0.155), high = h + Triple(0.095, 0.175, -0.172)
        let wrist = low.mixed(with: high, drawn) + Triple(0, 0, -0.03 * sin(.pi * drawn) - 0.004 * sin(breath) * body)
        let along = Triple(-0.45, -0.75, 0.1).mixed(with: Triple(-1, 0.20, 0.10), drawn)
        right.arm.place(wrist, grip: grip(right, along, Triple(0.14, 0.05, -1).unit), pole: Triple(1, -0.35, 0.55), slack: (0.003, 0.004),
                        .init(upper: 0.44, lower: 0.79, haste: 0.2), smoothstep(body, 0.3, 1), in: root)
        for s in [left, right] { for link in s.links { link.joint.blend(link.turn, smoothstep(body, 0.4, 1)) } }
    }
}
