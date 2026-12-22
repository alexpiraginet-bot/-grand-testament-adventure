// Port of src/shore-skip-pose.ts: the sidearm throw of a flat stone, on top of whatever the feet do.
import Foundation

final class SkippingPose {
    static let release = 0.48, settle = 0.93

    private let root: Joint
    private let trunk: [(joint: Joint, share: Double)]
    private let arm, fore, hand: Joint, left, balance: Joint?
    private let fingers: [(joint: Joint, curl: Double)], thumb: Joint?
    private var saved: [(Joint, Rotation3)]
    private var isActive = false

    init?(_ rig: Rig) {
        guard let arm = rig["RightArm"], let fore = rig["RightForeArm", under: arm], let hand = rig["RightHand", under: fore] else { return nil }
        root = rig.root
        self.arm = arm; self.fore = fore; self.hand = hand
        trunk = zip(["Spine", "Spine1", "Spine2", "Neck", "Head"], [0.45, 0.31, 0.24, -0.35, -0.4]).compactMap { name, k in rig[name].map { ($0, k) } }
        left = rig["LeftArm"]
        balance = rig["LeftForeArm"]
        fingers = ["Index", "Middle", "Ring", "Pinky"].flatMap { name in
            [(1, 0.50), (2, 0.32)].compactMap { n, curl in rig["RightHand\(name)\(n)"].map { ($0, curl) } }
        }
        thumb = rig["RightHandThumb1"]
        let all = trunk.map(\.joint) + [arm, fore, hand] + [left, balance, thumb].compactMap { $0 } + fingers.map(\.joint)
        saved = all.map { ($0, $0.turn) }
    }

    func restore() {
        guard isActive else { return }
        for (joint, turn) in saved { joint.turn = turn }
        isActive = false
    }

    /// `t` seconds since the throw began. Returns where the stone lies in his hand, in the world.
    func apply(_ t: Double) -> Point3? {
        restore()
        guard t > 0, t < Self.settle else { return nil }
        isActive = true
        for i in saved.indices { saved[i].1 = saved[i].0.turn }
        let basis = root.liveTurn
        let weight = smoothstep(t, 0, 0.25) * (1 - smoothstep(t, 0.60, Self.settle))
        let swing = smoothstep(t, 0.32, 0.63), twist = smoothstep(t, 0.20, 0.55), wind = smoothstep(t, 0.14, 0.32)
        func rotate(_ j: Joint, _ delta: Rotation3) {
            j.turn = j.turn.slerp(to: j.parent!.liveTurn.inverse * delta * j.liveTurn, weight)
        }
        for (joint, k) in trunk {
            let turn = Rotation3(yaw: (-0.56 + 1.10 * twist) * k) * .aroundX(-0.24 * k) * .aroundZ(-0.15 * k)
            rotate(joint, basis * turn * basis.inverse)
        }
        func aim(_ j: Joint?, _ back: Triple, _ front: Triple) {
            guard let j else { return }
            rotate(j, Rotation3(from: j.liveTurn.turning(.up), to: basis.turning(back.mixed(with: front, swing).unit)))
        }
        aim(left, Triple(-0.50, -0.68, -0.51), Triple(-0.53, -0.79, 0.34))
        aim(balance, Triple(0.31, -0.50, -0.81), Triple(-0.16, -0.98, -0.08))
        aim(arm, Triple(0.68, -0.66, 0.52), Triple(0.05, -0.52, -0.85))
        aim(fore, Triple(0.87, -0.47, 0.22 * wind), Triple(-0.51, 0.06, -0.86))
        aim(hand, Triple(0.86, -0.45, 0.20 * wind), Triple(-0.50, 0.06, -0.86))
        let grip = weight * (1 - smoothstep(t, Self.release - 0.045, Self.release + 0.025))
        for (joint, curl) in fingers { joint.turn = joint.turn * .aroundX(curl * grip) }
        if let thumb { thumb.turn = thumb.turn * .aroundX(0.26 * grip) * .aroundZ(-0.36 * grip) }
        let turn = hand.liveTurn
        return Point3(hand.world.position + turn.turning(Triple(0.006, 0.125, 0.035)))
    }
}
