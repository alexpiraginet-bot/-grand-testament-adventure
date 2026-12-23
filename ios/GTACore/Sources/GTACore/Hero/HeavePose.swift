// The last layer of the body: both hands take the edge of a table or of a seat and turn it over, as `createHeavePose` of
// src/templo/hero.ts. How far each joint turns is in Temple/TempleHero.swift.
import Foundation

final class HeavePose {
    private let root: Joint
    private let joints: [String: Joint]
    private let feet: [Joint]
    private var below: KeptTurns, isActive = false

    init?(_ rig: Rig) {
        root = rig.root
        joints = Dictionary(Heave.joints.compactMap { name in rig[name].map { (name, $0) } }) { first, _ in first }
        guard joints.count == Heave.joints.count else { return nil }
        feet = ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"].compactMap { rig[$0] }
        below = KeptTurns(Array(joints.values))
    }

    func restore() {
        guard isActive else { return }
        below.giveBack()
        root.refresh()
        isActive = false
    }

    /// Lowers the root too, so that the feet stay on the floor while the knees bend. The original lowers it by `heave.drop`, which
    /// leaves the soles of this body 6 cm inside the floor, so the feet themselves say how much.
    func apply(_ heave: Heave?) {
        guard let heave, heave.isHolding else { return }
        below.keep()
        isActive = true
        let body = root.liveTurn.inverse, floor = lowest
        heave.apply(local: { joints[$0]!.turn }, around: { (body * joints[$0]!.parent!.liveTurn).normalized }, set: { joints[$0]!.turn = $1 })
        root.position.y -= lowest - floor
    }

    private var lowest: Double { feet.map(\.livePosition.y).min() ?? 0 }
}
