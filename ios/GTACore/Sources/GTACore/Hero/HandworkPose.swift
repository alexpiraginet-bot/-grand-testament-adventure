// Port of src/handwork-pose.ts: both hands around a vessel, a basket or a stone, on the oars, and for the cast of the net.
import Foundation

public struct HandGesture {
    /// 0…1: how far the arms are stretched out, and how high they are.
    public var reach, lift: Double
    /// Left and right wrist in the frame of the hero, as `Oars.wrists`.
    public var oars: [Point3]?
    public init(reach: Double, lift: Double, oars: [Point3]? = nil) { self.reach = reach; self.lift = lift; self.oars = oars }
}

/// Half the distance between the wrists, turn of the palm and opening of the thumb. Each hand closes a little differently.
private struct PalmFit { let width, yaw, thumb: Double }
private extension WorkKind {
    func fit(isRight: Bool) -> PalmFit {
        switch self {
        case .jar: return isRight ? PalmFit(width: 0.186, yaw: 0.040, thumb: 0.32) : PalmFit(width: 0.186, yaw: -0.026, thumb: 0.12)
        case .basket: return isRight ? PalmFit(width: 0.216, yaw: 0.015, thumb: 0.30) : PalmFit(width: 0.206, yaw: -0.040, thumb: 0.24)
        case .bowl: return isRight ? PalmFit(width: 0.172, yaw: -0.028, thumb: 0.35) : PalmFit(width: 0.177, yaw: 0.042, thumb: 0.27)
        case .yarn: return isRight ? PalmFit(width: 0.143, yaw: 0.097, thumb: 0.25) : PalmFit(width: 0.131, yaw: -0.015, thumb: 0.18)
        }
    }
}
private let palmsIn = Rotation3(right: .up, up: .ahead, back: Triple(-1, 0, 0))

final class HandworkPose {
    private struct Arm {
        let arm, fore, hand: Joint, thumb: Joint?
        let sign, upper, lower: Double
        var start = Triple()
        var joints: [Joint] { [arm, fore, hand] + (thumb.map { [$0] } ?? []) }
    }
    private let root: Joint
    private var arms: [Arm] = []
    private var saved: [(Joint, Rotation3)]
    private var home = Placement(), away = Rotation3()
    private var isActive = false, blend = 0.0, kind = WorkKind.jar
    private var isCasting = false, stretch = 0.0, lift = 0.0, follow = 0.0
    private var oars: [Point3]?
    /// Middle between the hands, in the frame of the hero.
    private var center = Triple()
    /// The same in the world, while the hands do something.
    var middle: Point3? { isActive ? Point3(root.world.point(center)) : nil }

    init?(_ rig: Rig) {
        root = rig.root
        root.refresh()
        for (side, sign) in [("Left", -1.0), ("Right", 1)] {
            guard let arm = rig[side + "Arm"], let fore = rig[side + "ForeArm", under: arm], let hand = rig[side + "Hand", under: fore] else { return nil }
            let upper = arm.world.position.distance(to: fore.world.position), lower = fore.world.position.distance(to: hand.world.position)
            guard upper >= 0.14, lower >= 0.14 else { return nil }
            arms.append(Arm(arm: arm, fore: fore, hand: hand, thumb: rig[side + "HandThumb1", under: hand], sign: sign, upper: upper, lower: lower))
        }
        saved = arms.flatMap(\.joints).map { ($0, $0.turn) }
    }

    func restore() {
        guard isActive else { return }
        for (joint, turn) in saved { joint.turn = turn }
        isActive = false
    }

    private func local(_ joint: Joint) -> Triple { home.point(joint.world.position) }
    private func orient(_ joint: Joint, _ world: Rotation3) {
        joint.turn = (joint.parent!.liveTurn.inverse * world).normalized
        joint.refresh()
    }
    private func aim(_ joint: Joint, _ end: Triple) {
        let direction = away.turning((end - local(joint)).unit), now = joint.liveTurn
        orient(joint, Rotation3(from: now.turning(.up).unit, to: direction) * now)
    }

    /// The elbow goes down and outwards, clear of the ribs.
    private func solve(_ a: Arm, _ radius: Double?) {
        let fit = kind.fit(isRight: a.sign == 1)
        var wrist = center
        if let oars {
            wrist = Triple(oars[a.sign == 1 ? 1 : 0])
        } else if isCasting {
            // An underarm cast, then the hands pull in the line in turn.
            wrist += Triple(a.sign * (0.117 + 0.136 * stretch), 0.043 * a.sign * (1 - stretch), 0.057 * a.sign * (1 - stretch))
        } else {
            wrist.x += a.sign * (radius.map { clamp($0 * 0.89, 0.09, 0.305) } ?? fit.width)
            wrist.z += kind == .yarn ? 0.129 : 0.113
        }
        let reach = wrist - a.start, axis = reach.unit
        let d = clamp(reach.length, abs(a.upper - a.lower) + 0.001, a.upper + a.lower - 0.001)
        aim(a.arm, bentJoint(a.start, along: axis, d, a.upper, a.lower, pole: Triple(0.29 * a.sign, -0.61, 0.72)))
        aim(a.fore, wrist)
        let angle = oars != nil ? 0 : isCasting ? 0.26 * (1 - stretch) : fit.yaw
        orient(a.hand, away * Rotation3(yaw: a.sign * angle) * palmsIn)
        if let thumb = a.thumb, !isCasting || oars != nil { thumb.turnBy(.aroundX(-a.sign * (oars != nil ? 0.26 : fit.thumb))) }
    }

    /// `kind` is what he holds and `radius` its size, `gesture` the net or the oars, `release` 0…1 after a throw.
    func apply(_ held: WorkKind?, _ dt: Double, gesture: HandGesture?, release: Double?, radius: Double?) {
        restore()
        if held != nil { oars = nil } else if let gesture { oars = gesture.oars?.count == 2 ? gesture.oars : nil }
        if let held {
            kind = held
            isCasting = false
        } else if let gesture {
            isCasting = true
            stretch = clamp(gesture.reach)
            lift = clamp(gesture.lift)
        }
        let isBusy = held != nil || gesture != nil, isTossing = !isBusy && release != nil
        follow = isBusy ? 0 : release.map { $0 * $0 * (3 - 2 * $0) } ?? follow * exp(-4 * dt)
        blend = clamp(blend + (isBusy || isTossing ? 4.7 : -4.4) * dt)
        guard isBusy || isTossing || blend > 0 else {
            isCasting = false
            follow = 0
            oars = nil
            return
        }
        root.refresh()
        away = root.world.turn
        home = root.world.inverse
        for i in saved.indices { saved[i].1 = saved[i].0.turn }
        for i in arms.indices { arms[i].start = local(arms[i].arm) }
        let l = arms[0].start, r = arms[1].start
        center = Triple((l.x + r.x) * 0.39, (l.y + r.y) * 0.5 - 0.302 - 0.048 * sin(.pi * blend),
                        -0.402 + 0.32 * (l.z + r.z) - max(0, (radius ?? 0) - 0.22))
        if follow > 0 {
            // The hands follow the throw and then find back into the walk.
            center.z -= 0.125 * follow
            center.y += 0.205 * follow
        } else if isCasting {
            center.z += 0.167 - 0.192 * stretch
            center.y += 0.302 - 0.321 * (1 - lift) * (1 - 0.38 * stretch) + 0.096 * lift
        }
        for arm in arms { solve(arm, radius) }
        if blend < 1 { for (joint, turn) in saved { joint.turn = joint.turn.slerp(to: turn, 1 - ease(blend)) } }
        root.refresh()
        isActive = true
    }
}
