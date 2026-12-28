// Joints with a goal, for the layers that pose the whole body. Goals are in the frame of the figure: +x to its right, +y up,
// -z where it looks. They become local turns only after every parent has its own goal.
import Foundation

final class GoalJoint {
    let joint: Joint
    let parent: GoalJoint?
    /// Turn in the frame of the figure while it stands.
    let neutral: Rotation3
    /// Direction of the segment that starts here, also while it stands.
    fileprivate(set) var axis = Triple()
    var goal: Rotation3, saved: Rotation3

    fileprivate init(_ joint: Joint, _ parent: GoalJoint?, home: Rotation3) {
        self.joint = joint; self.parent = parent
        neutral = (home * joint.world.turn).normalized
        goal = neutral
        saved = joint.turn
    }

    /// Goal in degrees around x, then y, then z, from the standing turn.
    func pitch(_ x: Double, yaw: Double = 0, roll: Double = 0) {
        goal = .aroundX(x.radians) * neutral
        if yaw != 0 { goal = Rotation3(yaw: yaw.radians) * goal }
        if roll != 0 { goal = .aroundZ(roll.radians) * goal }
    }
    /// Points the segment along (x, y, z) and rolls around it.
    func aim(_ x: Double, _ y: Double, _ z: Double, roll: Double = 0) { aim(Triple(x, y, z), roll: roll) }
    func aim(_ direction: Triple, roll: Double = 0) {
        let d = direction.unit
        goal = Rotation3(from: axis, to: d) * neutral
        if roll != 0 { goal = Rotation3(axis: d, roll) * goal }
    }
    /// The same by way of straight ahead. A forearm can point against its neutral direction, where the shortest turn is any turn.
    func reach(_ direction: Triple) {
        goal = Rotation3(from: .ahead, to: direction.unit) * Rotation3(from: axis, to: .ahead) * neutral
    }
    /// Swings the goal as `a` turns to `b`.
    func swing(_ a: Triple, to b: Triple) { goal = (Rotation3(from: a.unit, to: b.unit) * goal).normalized }
    /// Blends the joint towards its goal, below the goal of its parent.
    func apply(_ weight: Double, base: Rotation3) {
        joint.turn = joint.turn.slerp(to: (base * goal).normalized, weight).normalized
    }
}

/// Arm and leg of one side.
final class Limb {
    /// 1 on the right, -1 on the left.
    let sign: Double
    let shoulder, arm, fore, hand, thigh, calf, foot, toe: GoalJoint
    let middleFinger: Joint
    /// End of the toes.
    let tip: Joint?
    var brace: [GoalJoint] { [arm, fore, hand] }
    var leg: [GoalJoint] { [thigh, calf, foot, toe] }

    fileprivate init?(_ sign: Double, _ find: (String, GoalJoint) -> GoalJoint?, chest: GoalJoint, hips: GoalJoint) {
        let side = sign > 0 ? "Right" : "Left"
        guard let shoulder = find(side + "Shoulder", chest), let arm = find(side + "Arm", shoulder), let fore = find(side + "ForeArm", arm),
              let hand = find(side + "Hand", fore), let thigh = find(side + "UpLeg", hips), let calf = find(side + "Leg", thigh),
              let foot = find(side + "Foot", calf), let toe = find(side + "ToeBase", foot),
              let finger = hand.joint.children.first(where: { $0.name.hasSuffix("HandMiddle1") }) else { return nil }
        self.sign = sign
        self.shoulder = shoulder; self.arm = arm; self.fore = fore; self.hand = hand
        self.thigh = thigh; self.calf = calf; self.foot = foot; self.toe = toe
        middleFinger = finger
        tip = toe.joint.children.first
        for (j, next) in [(arm, fore.joint), (fore, hand.joint), (hand, finger), (thigh, calf.joint), (calf, foot.joint)] {
            j.axis = j.neutral.turning(next.position).unit
        }
    }
    /// First bone of a finger: Index, Middle, Ring, Pinky or Thumb.
    func finger(_ name: String) -> Joint? { hand.joint.children.first { $0.name.hasSuffix("Hand\(name)1") } }
}

/// The 22 joints of trunk, arms and legs. Made while the figure stands in its neutral pose.
final class GoalBody {
    let rig: Rig
    let hips, spine, mid, chest, neck, head: GoalJoint
    let left, right: Limb
    var sides: [Limb] { [left, right] }
    /// Parents come first.
    let joints: [GoalJoint]
    /// Undoes the turn of what the hips hang from.
    private let base: Rotation3
    /// From the world to the frame of the figure, as of `begin`.
    private(set) var home = Placement()

    init?(_ rig: Rig) {
        rig.root.refresh()
        let away = rig.root.world.turn.inverse
        var made: [GoalJoint] = []
        func find(_ name: String, _ parent: GoalJoint?) -> GoalJoint? {
            guard let joint = parent == nil ? rig[name] : rig[name, under: parent?.joint] else { return nil }
            made.append(GoalJoint(joint, parent, home: away))
            return made[made.count - 1]
        }
        guard let hips = find("Hips", nil), let above = hips.joint.parent, let spine = find("Spine", hips), let mid = find("Spine1", spine),
              let chest = find("Spine2", mid), let neck = find("Neck", chest), let head = find("Head", neck),
              let left = Limb(-1, find, chest: chest, hips: hips), let right = Limb(1, find, chest: chest, hips: hips) else { return nil }
        self.rig = rig
        self.hips = hips; self.spine = spine; self.mid = mid; self.chest = chest; self.neck = neck; self.head = head
        self.left = left; self.right = right
        joints = made
        base = (away * above.world.turn).inverse
        home = rig.root.world.inverse
    }

    func begin() {
        for j in joints { j.saved = j.joint.turn }
        rig.root.refresh()
        home = rig.root.world.inverse
    }
    func restore() { for j in joints { j.joint.turn = j.saved } }

    /// Where a joint was at the last refresh, in the frame of the figure.
    func point(_ j: GoalJoint) -> Triple { home.point(j.joint.world.position) }
    func turn(_ j: GoalJoint) -> Rotation3 { (home.turn * j.joint.world.turn).normalized }
    /// Goals from what is there now, so that a blend of 1 keeps the pose apart from what changes afterwards.
    func holdAll() { for j in joints { j.goal = turn(j) } }
    func blend(_ weight: Double) { for j in joints { j.apply(weight, base: j.parent?.goal.inverse ?? base) } }
    /// Every joint as far towards its goal as `weight` says for it.
    func blend(_ weight: (GoalJoint) -> Double) { for j in joints { j.apply(weight(j), base: j.parent?.goal.inverse ?? base) } }
    func setArm(_ side: Limb, _ weight: Double) { for j in side.brace { j.apply(weight, base: j.parent!.goal.inverse) } }

    /// Adds degrees around an axis of the figure to what the joint does now.
    func offset(_ j: GoalJoint, _ axis: Triple, _ degrees: Double) {
        let a = j.joint.parent!.world.turn.inverse.turning(rig.root.world.turn.turning(axis))
        j.joint.turnBy(Rotation3(axis: a, degrees.radians))
    }
}
