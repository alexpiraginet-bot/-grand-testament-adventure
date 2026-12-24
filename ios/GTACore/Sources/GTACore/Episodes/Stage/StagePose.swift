// How the people of a scene hold themselves: on their knees, on a mat, on a staff, with a sick arm. A pose is a few numbers, so
// that one becomes another without a jump, and the feet stay where they are while the hips move. Lengths are in units of the height
// of the body, angles in radians. `PersonActor.act` turns it into the 31 joints and lets the body rest on the ground.
import Foundation

public struct StagePose: Equatable, Sendable {
    public struct Leg: Equatable, Sendable {
        /// Ankle over its height on a flat foot, and ahead of the place where he stands.
        public var y = 0.0, z = 0.0
        /// 0 is a flat sole, positive points the toes down and then back, negative up.
        public var sole = 0.0, toe = 0.0
        /// Knee away from the other one, and turned out.
        public var out = 0.0, turn = 0.0
        /// How much more the tunic hangs away from the thigh.
        public var cloth = 0.0
        public init(y: Double = 0, z: Double = 0, sole: Double = 0, toe: Double = 0, out: Double = 0, turn: Double = 0, cloth: Double = 0) {
            (self.y, self.z, self.sole, self.toe, self.out, self.turn, self.cloth) = (y, z, sole, toe, out, turn, cloth)
        }
    }
    /// A place where a palm rests: on the chest, the head or the lap of the person, or somewhere in the world.
    public struct Spot: Equatable, Sendable {
        /// `ground` is the ground under him, in units of the height with x to his left and z ahead.
        public enum Base: Sendable { case world, ground, hips, chest, head }
        public var base = Base.world
        /// Metres of the world, or units of the height from the joint, with x to his left, y up and z ahead.
        public var at: SIMD3<Double>
        /// Where the fingers point and where the palm looks, in the same axes. Without a palm the hand goes on in line with the forearm.
        public var fingers = SIMD3<Double>(0, 0, 1)
        public var palm: SIMD3<Double>?
        /// Where the elbow points.
        public var pole: SIMD3<Double>
        public var weight = 1.0
        public init(_ base: Base, _ at: SIMD3<Double>, fingers: SIMD3<Double> = SIMD3(0, 0, 1), palm: SIMD3<Double>? = nil, pole: SIMD3<Double>, weight: Double = 1) {
            (self.base, self.at, self.fingers, self.palm, self.pole, self.weight) = (base, at, fingers, palm, pole, weight)
        }
        /// The same for the other hand.
        var mirrored: Spot {
            func flip(_ v: SIMD3<Double>) -> SIMD3<Double> { SIMD3(-v.x, v.y, v.z) }
            return Spot(base, flip(at), fingers: flip(fingers), palm: palm.map(flip), pole: flip(pole), weight: weight)
        }
    }
    public struct Arm: Equatable, Sendable {
        /// How much of the arm the pose has. 0 leaves it to the walk.
        public var hold = 0.0
        /// x negative raises forward, y negative turns inwards, z positive goes away from the body.
        public var shrug = SIMD3<Double>(), upper = SIMD3<Double>(0.075, -0.012, 0), fore = SIMD3<Double>(-0.227, -0.055, -0.1), hand = SIMD3<Double>(0.05, 0.06, 0.039)
        /// The fingers close with a negative number.
        public var curl = 0.0
        /// Where the palm goes. Their weights add up to 1 at most.
        public var spots: [Spot] = []
        public init(hold: Double = 0) { self.hold = hold }
        public init(_ spot: Spot, curl: Double = -0.25) {
            self.init(upper: SIMD3(-0.4, -0.2, 0.05), fore: SIMD3(-1.2, -0.4, 0), curl: curl)
            spots = [spot]
        }
        public init(upper: SIMD3<Double>, fore: SIMD3<Double>, hand: SIMD3<Double> = SIMD3(0.05, 0.06, 0.039), shrug: SIMD3<Double> = SIMD3(), curl: Double = 0) {
            (hold, self.upper, self.fore, self.hand, self.shrug, self.curl) = (1, upper, fore, hand, shrug, curl)
        }
    }

    public var hipsX = 0.0, hipsY = 0.525, hipsZ = 0.0
    /// The whole trunk from the hips: forward, to the left and to the side.
    public var tilt = 0.0, turn = 0.0, roll = 0.0
    /// The back alone: bent forward, twisted and to the side.
    public var back = 0.0, twist = 0.0, lean = 0.0
    /// The head: down, to the left and to the shoulder.
    public var neck = 0.0, aside = 0.0, headLean = 0.0, jaw = 0.0
    public var left = Leg(), right = Leg()
    public var leftArm = Arm(), rightArm = Arm()
    public init() {}

    /// How much of his legs and trunk this pose needs: 0 for somebody who merely stands, 1 for one who kneels, sits, lies or cannot stand upright.
    var holds: Double {
        func leg(_ l: Leg) -> Double { abs(l.y) + abs(l.z) + 0.3 * abs(l.sole) + 0.4 * abs(l.out) }
        return smoothstep(4 * abs(hipsY - 0.525) + 2 * abs(hipsX) + 2 * abs(hipsZ) + abs(tilt) + abs(roll) + leg(left) + leg(right), 0.08, 0.34)
    }

    public func mixed(with b: StagePose, _ t: Double) -> StagePose {
        if t <= 0 { return self }
        if t >= 1 { return b }
        var p = StagePose()
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        (p.hipsX, p.hipsY, p.hipsZ) = (m(hipsX, b.hipsX), m(hipsY, b.hipsY), m(hipsZ, b.hipsZ))
        (p.tilt, p.turn, p.roll) = (m(tilt, b.tilt), m(turn, b.turn), m(roll, b.roll))
        (p.back, p.twist, p.lean) = (m(back, b.back), m(twist, b.twist), m(lean, b.lean))
        (p.neck, p.aside, p.headLean, p.jaw) = (m(neck, b.neck), m(aside, b.aside), m(headLean, b.headLean), m(jaw, b.jaw))
        p.left = Self.leg(left, b.left, t)
        p.right = Self.leg(right, b.right, t)
        p.leftArm = Self.arm(leftArm, b.leftArm, t)
        p.rightArm = Self.arm(rightArm, b.rightArm, t)
        return p
    }
    private static func leg(_ a: Leg, _ b: Leg, _ t: Double) -> Leg {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        return Leg(y: m(a.y, b.y), z: m(a.z, b.z), sole: m(a.sole, b.sole), toe: m(a.toe, b.toe), out: m(a.out, b.out), turn: m(a.turn, b.turn), cloth: m(a.cloth, b.cloth))
    }
    private static func arm(_ a: Arm, _ b: Arm, _ t: Double) -> Arm {
        // An arm that nobody holds has no direction of its own.
        var from = a, to = b
        if a.hold == 0 { from = b; from.hold = 0 }
        if b.hold == 0 { to = a; to.hold = 0 }
        var c = Arm()
        c.hold = from.hold + (to.hold - from.hold) * t
        c.shrug = from.shrug + (to.shrug - from.shrug) * t
        c.upper = from.upper + (to.upper - from.upper) * t
        c.fore = from.fore + (to.fore - from.fore) * t
        c.hand = from.hand + (to.hand - from.hand) * t
        c.curl = from.curl + (to.curl - from.curl) * t
        if a.spots == b.spots { c.spots = a.spots } else {
            c.spots = a.spots.map { var s = $0; s.weight *= 1 - t; return s } + b.spots.map { var s = $0; s.weight *= t; return s }
        }
        return c
    }
}

/// What legs and back do.
public enum Posture: Equatable, Sendable {
    case standing
    /// On his feet with a bent back: weak, old or in pain. `bent`: folded at the hips, and he cannot straighten.
    case stooped, bent
    /// Halfway between the ground and his feet.
    case crouching
    case oneKnee, kneeling, onHeels
    /// The forehead almost on the ground.
    case bowed
    /// On the ground with the knees drawn up, and on a bench of this height in metres.
    case sitting, seated(Double)
    case lying, propped

    /// On the ground: he needs time to rise and has no legs to walk with.
    public var isLow: Bool { self != .standing && self != .stooped && self != .bent }

    /// `height` is that of the body in metres.
    func pose(height: Double) -> StagePose {
        typealias Leg = StagePose.Leg
        typealias V = SIMD3<Double>
        var p = StagePose()
        /// Both hands on the legs, as seen from the hips.
        func rest(_ at: V, fingers: V, palm: V) {
            let s = StagePose.Spot(.hips, at, fingers: fingers, palm: palm, pole: V(0.7, -0.6, -0.8))
            p.leftArm = .init(s)
            p.rightArm = .init(s.mirrored)
        }
        switch self {
        case .standing: break
        case .stooped:
            (p.tilt, p.back, p.neck, p.hipsZ, p.hipsY) = (0.2, 0.42, -0.12, -0.035, 0.508)
            p.left = Leg(z: 0.03)
            p.right = Leg(z: -0.03)
        case .bent:
            (p.tilt, p.back, p.neck, p.hipsZ, p.hipsY) = (0.62, 0.74, -0.24, -0.085, 0.496)
            p.left = Leg(z: 0.045)
            p.right = Leg(z: -0.03)
        case .crouching:
            (p.hipsY, p.hipsZ, p.tilt, p.back, p.neck) = (0.27, -0.06, 0.6, 0.3, -0.34)
            rest(V(0.075, 0.075, 0.2), fingers: V(-0.35, -0.6, 1), palm: V(0, -1, -0.5))
            p.left = Leg(z: 0.06, out: 0.1)
            p.right = Leg(z: -0.05, sole: 0.3, toe: -0.3, out: 0.12)
        case .oneKnee:
            (p.hipsY, p.tilt, p.back) = (0.285, 0.06, 0.05)
            p.left = Leg(z: 0.19, out: 0.06)
            p.right = Leg(y: 0.03, z: -0.2, sole: 1.75, toe: -1.1, out: 0.04, cloth: 0.12)
        case .kneeling:
            (p.hipsY, p.tilt, p.back) = (0.288, 0.05, 0.06)
            p.left = Leg(z: -0.225, sole: 2.75, out: 0.05, cloth: 0.1)
            p.right = Leg(z: -0.235, sole: 2.75, out: 0.05, cloth: 0.1)
        case .onHeels:
            (p.hipsY, p.hipsZ, p.tilt, p.back, p.neck) = (0.15, -0.05, 0.1, 0.12, 0.05)
            p.left = Leg(z: -0.055, sole: 2.8, out: 0.09, cloth: 0.25)
            p.right = Leg(z: -0.07, sole: 2.8, out: 0.09, cloth: 0.25)
            rest(V(0.055, 0.02, 0.13), fingers: V(-0.35, -0.25, 1), palm: V(0, -1, -0.15))
        case .bowed:
            (p.hipsY, p.hipsZ, p.tilt, p.back, p.neck) = (0.19, -0.08, 1.05, 0.62, 0.1)
            p.left = Leg(z: -0.11, sole: 2.8, out: 0.09, cloth: 0.2)
            p.right = Leg(z: -0.12, sole: 2.8, out: 0.09, cloth: 0.2)
            let s = StagePose.Spot(.ground, V(0.085, 0.004, 0.34), fingers: V(-0.12, 0, 1), palm: V(0, -1, 0), pole: V(0.8, 0.3, -0.6))
            p.leftArm = .init(s)
            p.rightArm = .init(s.mirrored)
        case .sitting:
            (p.hipsY, p.tilt, p.back, p.neck) = (0.066, -0.12, 0.42, -0.05)
            p.left = Leg(z: 0.27, sole: 0.02, out: 0.13)
            p.right = Leg(z: 0.33, sole: -0.05, out: 0.1)
            rest(V(0.05, 0.19, 0.235), fingers: V(-0.8, -0.5, 0.35), palm: V(-0.4, -0.6, -0.7))
        case .seated(let seat):
            let up = seat / height + 0.066
            (p.hipsY, p.tilt, p.back) = (up, -0.04, 0.1)
            p.left = Leg(z: 0.225, out: 0.08)
            p.right = Leg(z: 0.255, out: 0.08)
            rest(V(0.062, 0.012, 0.185), fingers: V(-0.2, -0.25, 1), palm: V(0, -1, -0.1))
        case .lying:
            (p.hipsY, p.tilt, p.neck) = (0.06, -1.53, 0.2)
            p.left = Leg(z: 0.462, sole: -1.15, out: 0.06)
            p.right = Leg(z: 0.44, sole: -1.1, out: 0.05)
            p.leftArm = .init(.init(.ground, V(0.155, 0.008, 0.03), fingers: V(0.12, 0, 1), palm: V(0, -1, 0), pole: V(0.7, 0.2, 0)))
            p.rightArm = .init(.init(.chest, V(-0.012, -0.12, 0.078), fingers: V(1, -0.3, -0.1), palm: V(0, 0, -1), pole: V(-1, -0.4, -0.5)))
        case .propped:
            (p.hipsY, p.tilt, p.back, p.neck) = (0.062, -1.0, 0.25, 0.32)
            p.left = Leg(z: 0.455, sole: -1.1, out: 0.06)
            p.right = Leg(z: 0.4, sole: -0.7, out: 0.06)
            p.leftArm = .init(.init(.ground, V(0.165, 0.004, -0.23), fingers: V(0.5, 0, -1), palm: V(0, -1, 0), pole: V(0.4, 0.1, -1)))
            p.rightArm = .init(.init(.chest, V(-0.012, -0.13, 0.085), fingers: V(1, -0.3, -0.1), palm: V(0, 0, -1), pole: V(-1, -0.6, -0.4)))
        }
        return p
    }

    /// Between which of them somebody passes on the way from one to another, and the seconds of each part.
    static func way(from a: Posture, to b: Posture) -> [(Posture, Double)] {
        func rank(_ p: Posture) -> Int {
            switch p {
            case .standing, .stooped, .bent: return 0
            case .crouching, .oneKnee, .seated: return 1
            case .kneeling, .onHeels, .bowed, .sitting: return 2
            case .propped: return 3
            case .lying: return 4
            }
        }
        if a == b { return [(b, 0.4)] }
        // A back that was bent for years comes up slowly.
        if a == .bent, b == .standing { return [(.stooped, 1.5), (b, 1.7)] }
        let from = rank(a), to = rank(b)
        var steps: [(Posture, Double)] = []
        let isOnBack = from >= 3 || to >= 3 || a == .sitting || b == .sitting
        if from > to {
            if from == 4 { steps.append((.propped, 0.95)) }
            if from >= 3 && to < 3 && b != .sitting { steps.append((.sitting, 0.75)) }
            if from >= 2 && to == 0 { steps.append((isOnBack ? .crouching : .oneKnee, isOnBack ? 0.85 : 0.6)) }
            steps.append((b, 0.8))
        } else if from < to {
            if from == 0 && to >= 2 { steps.append((isOnBack ? .crouching : .oneKnee, 0.6)) }
            if from < 2 && to >= 3 { steps.append((.sitting, 0.8)) }
            if from < 3 && to == 4 { steps.append((.propped, 0.7)) }
            steps.append((b, 0.8))
        } else { steps.append((b, 0.7)) }
        return steps.reduce(into: []) { list, s in if list.last?.0 != s.0 { list.append(s) } }
    }
}

/// What the arms and the head say, on top of any posture.
public enum Bearings: Equatable, Sendable {
    case rest
    /// The left arm hangs sick against the body, and the other hand holds it.
    case sickArm
    /// Both hands before the eyes, or one hand on the ear.
    case coverFace, coverEar
    /// Both arms around the body, bent over the pain.
    case pain
    /// Open hands towards somebody.
    case plead
    /// A hand on the heart and the head a little bowed.
    case thanks
    /// Both arms raised, the face to the sky.
    case praise
    /// Turned in upon himself, with the arms crossed over the head.
    case wrapped
    /// The hand on a staff before him, or on the pole of a stretcher at his right or left side.
    case staff, pole(isLeft: Bool)
    /// The staff at his own side, out of the way of somebody who has come close.
    case staffBeside
    /// The arm stretched towards a place.
    case point
    /// Both hands forward at the height of the belt, with something to give.
    case offer
    case embrace
    /// The hands folded before the breast.
    case folded
    /// The mouth covered with the cloth of a sleeve, and the other hand held out: come no nearer.
    case coverMouth
    /// The right hand on a staff, the other one feels what is ahead, and the face looks at nothing.
    case grope
    /// Leans on a crutch under the right arm.
    case crutch
    /// Both hands pressed against the head.
    case clutchHead
    /// Looks at his own hand before him, open.
    case showHand
    /// Something long under the left arm, such as a mat that is rolled up.
    case armful
    /// The right hand goes up with an open palm, to call or to greet somebody.
    case hail
    /// The right hand is closed and sick, and the other one covers it so that nobody sees it.
    case hiddenHand
    /// The right arm stretched forward with an open hand. Both hands open before the eyes, one beside the other.
    case stretch, bothHands
    /// Both hands hold something low before the knees, such as a stone that is being laid.
    case lay
    /// The eyes on the ground, for shame.
    case ashamed

    func dress(_ p: inout StagePose) {
        typealias Arm = StagePose.Arm
        typealias Spot = StagePose.Spot
        typealias V = SIMD3<Double>
        /// The left arm goes to the place, and the right one to the same place on the other side.
        func both(_ s: Spot, curl: Double = -0.25) {
            p.leftArm = Arm(s, curl: curl)
            p.rightArm = Arm(s.mirrored, curl: curl)
        }
        switch self {
        case .rest: break
        case .sickArm:
            p.leftArm = Arm(Spot(.chest, V(-0.028, -0.085, 0.088), fingers: V(-1, -0.35, 0.05), palm: V(0, -0.35, -1), pole: V(0.5, -1, -0.1)), curl: -0.75)
            p.rightArm = Arm(Spot(.chest, V(0.045, -0.092, 0.112), fingers: V(1, 0.05, -0.12), palm: V(0, 0.2, -1), pole: V(-0.7, -1, 0)), curl: -0.6)
            p.back += 0.12
            p.neck += 0.16
            p.lean += 0.05
        case .coverFace:
            both(Spot(.head, V(0.024, 0.05, 0.062), fingers: V(-0.18, 1, -0.05), palm: V(-0.12, 0, -1), pole: V(0.35, -1, 0.25)))
            p.back += 0.1
            p.neck += 0.26
        case .coverEar:
            p.rightArm = Arm(Spot(.head, V(-0.052, 0.042, 0.002), fingers: V(0.12, 1, -0.35), palm: V(1, 0, 0), pole: V(-1, -0.7, 0.35)))
            p.headLean -= 0.14
        case .pain:
            p.leftArm = Arm(Spot(.chest, V(-0.042, -0.135, 0.082), fingers: V(-1, -0.1, -0.15), palm: V(0, 0, -1), pole: V(0.8, -0.8, -0.2)))
            p.rightArm = Arm(Spot(.chest, V(0.04, -0.158, 0.1), fingers: V(1, -0.05, -0.15), palm: V(0, 0, -1), pole: V(-0.8, -0.8, -0.2)))
            p.back += 0.36
            p.neck += 0.12
        case .plead:
            p.leftArm = Arm(upper: V(-0.75, -0.1, 0.12), fore: V(-0.95, 0.35, 0), hand: V(-0.35, 0.3, 0))
            p.rightArm = Arm(upper: V(-0.95, -0.1, 0.12), fore: V(-0.7, 0.35, 0), hand: V(-0.35, 0.3, 0))
            p.neck -= 0.12
        case .thanks:
            p.rightArm = Arm(Spot(.chest, V(0.018, 0.0, 0.07), fingers: V(1, 0.45, -0.1), palm: V(0, 0, -1), pole: V(-0.7, -1, -0.1)))
            p.neck += 0.24
            p.back += 0.08
        case .praise:
            p.leftArm = Arm(upper: V(-2.25, 0.1, 0.26), fore: V(-0.42, 0.2, 0), hand: V(-0.2, 0, 0))
            p.rightArm = p.leftArm
            p.neck -= 0.34
            p.back -= 0.08
        case .wrapped:
            p.leftArm = Arm(Spot(.head, V(0.05, 0.085, 0.012), fingers: V(-0.55, 0.6, -0.5), palm: V(-1, -0.25, 0), pole: V(0.5, -0.5, 1)), curl: -0.8)
            p.rightArm = Arm(Spot(.head, V(-0.047, 0.1, -0.012), fingers: V(0.6, 0.5, -0.5), palm: V(1, -0.3, 0), pole: V(-0.35, -0.7, 1)), curl: -0.8)
            p.back += 0.34
            p.neck += 0.36
            p.twist += 0.14
        case .staff:
            // The arm hangs from the trunk: over a bent back it has to come up as far as the back went down.
            p.rightArm = Arm(upper: V(-0.68 - max(0, p.tilt + p.back - 0.35) * 0.86, -0.06, 0.1), fore: V(-1.0, -0.12, 0), hand: V(0, 0, 0), curl: -1.1)
        case .staffBeside:
            p.rightArm = Arm(upper: V(0.34 - max(0, p.tilt + p.back - 0.35) * 0.4, 0.1, 0.52), fore: V(-0.92, 0.5, 0), hand: V(0, 0, 0), curl: -1.1)
        case .pole(let isLeft):
            let arm = Arm(upper: V(0.06, 0, 0.05), fore: V(-0.16, 0, 0), curl: -1.2)
            if isLeft { p.leftArm = arm } else { p.rightArm = arm }
        case .point:
            p.rightArm = Arm(upper: V(-1.32, 0.1, 0.16), fore: V(-0.16, 0, 0), hand: V(0, 0, 0))
            p.aside -= 0.1
        case .offer:
            both(Spot(.chest, V(0.045, -0.1, 0.17), fingers: V(-0.35, 0.1, 1), palm: V(-0.35, 1, 0), pole: V(0.4, -1, -0.3)))
        case .embrace:
            p.leftArm = Arm(upper: V(-1.12, -0.1, 0.24), fore: V(-0.95, -0.95, 0))
            p.rightArm = Arm(upper: V(-0.92, -0.1, 0.22), fore: V(-1.1, -0.95, 0))
            p.neck += 0.12
            p.headLean += 0.16
        case .folded:
            both(Spot(.chest, V(0.004, -0.012, 0.095), fingers: V(-0.12, 1, 0.42), palm: V(-1, 0, 0), pole: V(0.8, -1, -0.1)), curl: -0.05)
            p.neck += 0.14
        case .coverMouth:
            p.rightArm = Arm(Spot(.head, V(-0.016, -0.028, 0.066), fingers: V(1, 0.1, -0.12), palm: V(0.1, 0.1, -1), pole: V(-0.7, -1, 0.1)), curl: -0.35)
            p.leftArm = Arm(upper: V(-0.92, 0.05, 0.2), fore: V(-0.5, 0.25, 0), hand: V(-0.95, 0, 0), curl: -0.08)
            p.back += 0.12
            p.neck += 0.14
            p.aside += 0.22
        case .grope:
            p.rightArm = Arm(upper: V(-0.68 - max(0, p.tilt + p.back - 0.35) * 0.86, -0.06, 0.1), fore: V(-1.0, -0.12, 0), hand: V(0, 0, 0), curl: -1.1)
            p.leftArm = Arm(upper: V(-0.72, 0.02, 0.12), fore: V(-0.62, 0.05, 0), hand: V(-0.22, 0.1, 0), curl: -0.12)
            p.neck -= 0.16
        case .crutch:
            p.rightArm = Arm(upper: V(0.05, 0, 0.3), fore: V(-0.62, 0.1, 0), hand: V(0, 0, 0), curl: -1.15)
            p.roll -= 0.05
            p.lean -= 0.1
            p.left = StagePose.Leg(y: 0.028, z: 0.055, sole: 0.42, toe: -0.3)
        case .clutchHead:
            both(Spot(.head, V(0.05, 0.075, 0.018), fingers: V(-0.4, 1, -0.35), palm: V(-1, 0, 0), pole: V(1, -0.45, 0.25)), curl: -0.45)
            p.back += 0.26
            p.neck += 0.24
        case .showHand:
            p.leftArm = Arm(upper: V(-0.8, -0.1, 0.1), fore: V(-0.95, 0.25, 0), hand: V(-0.12, 0.5, 0), curl: 0.06)
            p.neck += 0.2
            p.aside += 0.12
        case .armful:
            p.leftArm = Arm(upper: V(0.1, 0, 0.2), fore: V(-1.1, -0.15, 0), curl: -0.8)
        case .hail:
            p.rightArm = Arm(upper: V(-1.5, 0.05, 0.42), fore: V(-1.12, 0.2, 0), hand: V(-0.12, 0.1, 0), curl: -0.05)
            p.neck -= 0.05
        case .hiddenHand:
            p.rightArm = Arm(Spot(.chest, V(0.022, -0.118, 0.092), fingers: V(1, -0.35, 0.05), palm: V(0, -0.35, -1), pole: V(-0.5, -1, -0.1)), curl: -1.3)
            p.leftArm = Arm(Spot(.chest, V(-0.03, -0.112, 0.12), fingers: V(-1, 0.05, -0.12), palm: V(0, 0.2, -1), pole: V(0.7, -1, 0)), curl: -0.5)
            p.back += 0.14
            p.neck += 0.2
            p.lean -= 0.05
        case .stretch:
            p.rightArm = Arm(upper: V(-1.18, 0.02, 0.1), fore: V(-0.34, 0.2, 0), hand: V(-0.12, 0.25, 0), curl: 0.05)
            p.neck += 0.14
        case .bothHands:
            both(Spot(.chest, V(0.058, -0.028, 0.19), fingers: V(-0.12, 0.6, 1), palm: V(-0.1, 1, -0.75), pole: V(0.55, -1, -0.15)), curl: 0.04)
            p.neck += 0.3
            p.back += 0.05
        case .lay:
            both(Spot(.ground, V(0.075, 0.33, 0.3), fingers: V(-0.12, -0.25, 1), palm: V(-1, -0.1, 0), pole: V(1, -0.2, -0.5)), curl: -0.3)
            p.back += 0.26
            p.neck += 0.22
        case .ashamed:
            p.neck += 0.46
            p.back += 0.14
        }
    }
}
