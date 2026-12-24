// Bent over work in the water, as at a net: the hips go back and down over bent knees, the back leans over and the arms hang from it. It lies on
// the stance and on the walk alike, before the legs find the ground, so that somebody who is called runs off out of it.
import Foundation

final class StoopPose {
    private let root: Joint, hips: Joint, trunk: [(joint: Joint, share: Double)], neck: Joint, head: Joint, arms: [Joint]
    private var kept: KeptTurns, seat = Triple(), isOn = false
    /// How far down he is, 0…1, and how far his face is up from the work.
    private(set) var bend = 0.0, look = 0.0
    private var speed = 0.0

    /// Degrees of the whole back, metres that the hips go down and back.
    static let lean = 36.0, sink = 0.115, back = 0.085

    init?(_ rig: Rig) {
        guard let hips = rig["Hips"], let waist = rig["Spine"], let middle = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck"], let head = rig["Head"],
              let left = rig["LeftArm"], let right = rig["RightArm"] else { return nil }
        (root, self.hips, self.neck, self.head, arms) = (rig.root, hips, neck, head, [left, right])
        // Fishermen bend in the hips and keep a long back.
        trunk = [(hips, 0.46), (waist, 0.2), (middle, 0.17), (chest, 0.17)]
        kept = KeptTurns(trunk.map(\.joint) + [neck, head] + arms)
    }

    func restore() {
        guard isOn else { return }
        kept.giveBack()
        hips.position = seat
        isOn = false
    }

    /// `goal` 0…1 how deep he bends, `isUp` when he looks at somebody and not at his hands.
    func apply(_ dt: Double, to goal: Double, isUp: Bool) {
        // Up it goes as a spring that never swings over, quicker than down.
        let y = goal < bend ? 6.5 : 3.6, off = bend - goal, j = speed + off * y, e = exp(-y * dt)
        bend = clamp(goal + (off + j * dt) * e)
        speed = (speed - j * y * dt) * e
        look.approach(isUp ? 1 : 0, 7, dt)
        if goal == 0, bend < 0.002 { (bend, speed) = (0, 0) }
        guard bend > 0 else { return }
        isOn = true
        kept.keep()
        seat = hips.position
        root.refresh()
        let hang = arms.map(\.world.turn), whole = -Self.lean.radians * bend
        let down = root.world.turn.turning(Triple(0, -Self.sink, Self.back)) * bend
        hips.position = hips.parent!.world.inverse.point(hips.world.position + down)
        for (joint, share) in trunk { joint.bend(pitch: whole * share, in: root) }
        // The face stays on the net two steps ahead of him, or comes up to who calls.
        let face = -whole * mix(0.42, 0.9, look)
        neck.bend(pitch: face * 0.45, in: root)
        head.bend(pitch: face * 0.55, in: root)
        // The arms hang down from a back that leans over, a little ahead.
        for (arm, turn) in zip(arms, hang) { arm.face(turn.slerp(to: arm.liveTurn, 0.22)) }
        root.refresh()
    }
}
