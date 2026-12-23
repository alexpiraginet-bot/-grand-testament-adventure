// The body of the player turning something over: port of the acting layer in src/templo/hero.ts. It bends the knees and the
// back, takes the edge with both hands and throws it up and forward. Only joints turn; the mesh and its walk stay as they are.
import Foundation

/// Where the hands take hold.
public enum TempleGrip: String, CaseIterable, Sendable { case table = "mesa", back = "encosto", seat = "assento" }

public struct Heave: Equatable, Sendable {
    /// Seconds from the hands taking hold to the body upright again.
    static let seconds = TempleState.windup + 1

    public var grip = TempleGrip.table
    /// How bent the body is and how far through the heave, 0...1.
    public var crouch = 0.0, lift = 0.0

    init(_ grip: TempleGrip, after t: Double) {
        self.grip = grip
        if t < 0 { return }
        let later = t - TempleState.windup
        if later < 0 { crouch = ease(t / (TempleState.windup * 0.82)); return }
        crouch = 1 - ease(later / 0.34)
        lift = later < 0.24 ? ease(later / 0.24) : 1 - ease((later - 0.42) / 0.55)
    }

    private var amount: Double { min(1, crouch + lift) }
    var isHolding: Bool { amount >= 0.002 }

    /// How far the hips come down, in metres: draw him this much lower and his feet stay on the floor.
    public var drop: Double {
        if !isHolding { return 0 }
        let bend = hold.bend * crouch * .pi / 180
        return 0.811 * (1 - cos(bend)) + 0.187 * sin(bend)
    }

    // MARK: Joints

    /// Joints of the hero that the heave turns, without the prefix `mixamorig` of the file. Every parent comes before its children.
    public static let joints = ["Spine", "Spine2", "Neck", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
                                "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]

    /// Directions of the arm and of the forearm in the space of the body (+x his right, −z forward), then the turn of the
    /// forearm about itself and the wrist. They were fitted to the two hands of the reviewed hero.
    private struct Arm { let arm, fore: Point3; let roll: Double; let wrist: Rotation3 }
    private struct Hold { let bend, lean: Double; let left, right: Arm }
    private static func arm(_ a: (Double, Double, Double), _ f: (Double, Double, Double), _ roll: Double, _ w: (Double, Double, Double, Double)) -> Arm {
        Arm(arm: Point3(x: a.0, y: a.1, z: a.2), fore: Point3(x: f.0, y: f.1, z: f.2), roll: roll, wrist: Rotation3(x: w.0, y: w.1, z: w.2, w: w.3).unit)
    }
    private static let holds: [TempleGrip: Hold] = [
        .table: Hold(bend: 36, lean: 1,
                     left: arm((-0.5184, -0.8368, 0.1759), (0.3322, -0.635, -0.6974), -1.3069, (-0.1594, -0.489, -0.3071, 0.8007)),
                     right: arm((0.5883, -0.7535, 0.2934), (-0.2826, -0.6842, -0.6723), 1.3479, (0.3014, 0.3837, -0.1162, 0.8651))),
        .back: Hold(bend: 21, lean: 0.73,
                    left: arm((-0.1655, -0.9861, 0.0124), (0.5485, 0.2372, -0.8017), 1.3528, (-0.174, 0.0087, 0.2823, 0.9434)),
                    right: arm((0.2419, -0.9645, 0.1062), (-0.5453, 0.1935, -0.8156), -1.6061, (0.0918, -0.1458, 0.3293, 0.9284))),
        .seat: Hold(bend: 38, lean: 1.88,
                    left: arm((-0.5021, -0.8641, 0.0352), (0.2323, -0.7648, -0.6009), -0.6558, (0.1459, -0.3609, -0.1189, 0.9134)),
                    right: arm((0.6276, -0.7611, 0.1641), (-0.234, -0.7264, -0.6462), 0.4487, (-0.0995, 0.2174, -0.1375, 0.9612))),
    ]
    private var hold: Hold { Self.holds[grip]! }

    /// Turns the joints of a skeleton that already stands or walks. `local` is the rotation of a joint in its parent and
    /// `around` that of the parent in the space of the body, after the changes made so far; both receive names of `joints`.
    public func apply(local: (String) -> Rotation3, around: (String) -> Rotation3, set: (String, Rotation3) -> Void) {
        if !isHolding { return }
        func turn(_ name: String, _ axis: Point3, _ degrees: Double) {
            set(name, (Rotation3(axis: around(name).inverse.turning(axis), degrees * .pi / 180) * local(name)).unit)
        }
        /// Points the limb, which lies along its own +y, to `to`.
        func aim(_ name: String, _ to: Point3, _ share: Double) {
            let now = local(name), l = (to.x * to.x + to.y * to.y + to.z * to.z).squareRoot()
            let way = around(name).inverse.turning(Point3(x: to.x / l, y: to.y / l, z: to.z / l))
            let whole = Rotation3(from: now.turning(Point3(x: 0, y: 1, z: 0)), to: way)
            set(name, (whole.slerp(Rotation3(), 1 - share) * now).unit)
        }
        let right = Point3(x: 1, y: 0, z: 0), bend = hold.bend * crouch, lean = hold.lean * crouch
        for (side, share) in [("Left", 1.012), ("Right", 0.988)] {
            turn(side + "UpLeg", right, bend * share)
            turn(side + "Leg", right, -2 * bend * share)
            turn(side + "Foot", right, bend * share)
        }
        turn("Spine", right, 9 * lift - 26 * lean)
        turn("Spine2", right, 9 * lift - 13 * lean)
        turn("Neck", right, 17 * lean - 5 * lift)
        // The hands low on the edge, then up and forward with it.
        let low = grip == .seat, grasp = amount * (1 - lift), arc = grasp * grasp * pow(1 - grasp, 0.64)
        for (side, s, h) in [("Left", -1.0, hold.left), ("Right", 1, hold.right)] {
            func rising(_ from: Point3, _ x: Double, _ y: Double, _ z: Double) -> Point3 {
                Point3(x: mix(from.x, x, lift), y: mix(from.y, y, lift), z: mix(from.z, z, lift))
            }
            aim(side + "Arm", rising(h.arm, s * 0.24, low ? -0.20 : 0.09, -0.95), amount)
            aim(side + "ForeArm", rising(h.fore, s * 0.06, low ? 0.2 : 0.4, -0.9), amount)
            set(side + "ForeArm", local(side + "ForeArm") * Rotation3(yaw: h.roll * grasp))
            set(side + "Hand", local(side + "Hand").slerp(h.wrist, grasp))
            // Clears the rail from above and the seat from its sides.
            if grip == .back { turn(side + "ForeArm", right, 128 * arc) }
            if low { turn(side + "Arm", Point3(x: 0, y: 0, z: 1), s * 134 * arc * grasp) }
        }
    }
}

extension Rotation3 {
    var unit: Rotation3 {
        let l = (x * x + y * y + z * z + w * w).squareRoot()
        return Rotation3(x: x / l, y: y / l, z: z / l, w: w / l)
    }

    /// The shortest turn between two directions of length 1.
    init(from a: Point3, to b: Point3) {
        let r = a.x * b.x + a.y * b.y + a.z * b.z + 1
        if r < 1e-8 {
            // Opposite: any axis across `a`.
            self = (abs(a.x) > abs(a.z) ? Rotation3(x: -a.y, y: a.x, w: 0) : Rotation3(y: -a.z, z: a.y, w: 0)).unit
        } else {
            self = Rotation3(x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x, w: r).unit
        }
    }

    func slerp(_ b: Rotation3, _ t: Double) -> Rotation3 {
        let d = x * b.x + y * b.y + z * b.z + w * b.w, s = d < 0 ? -1.0 : 1, angle = acos(min(1, abs(d)))
        if angle < 1e-6 { return self }
        let u = sin((1 - t) * angle) / sin(angle), v = s * sin(t * angle) / sin(angle)
        return Rotation3(x: u * x + v * b.x, y: u * y + v * b.y, z: u * z + v * b.z, w: u * w + v * b.w)
    }
}
