// The hands of Jesus: he lays a hand on somebody, takes a hand and raises who lies there, stretches out his arm with
// authority, blesses, breaks bread and lifts his eyes in prayer. The back stays long and the chest open in all of it. For
// somebody on the ground he goes down on one knee instead of bending over him.
import Foundation

/// What his arms show now. Places are in the world.
public struct CareHold: Equatable, Sendable {
    public enum Gesture: Equatable, Sendable { case lay, lift, command, invite, bless, breakBread, pray, teach, look }
    public var gesture: Gesture
    /// 0 with the arms at his sides, 1 in the gesture.
    public var weight: Double
    /// 0 on his feet, 1 on one knee.
    public var knee: Double
    /// Where the palm goes, and the way out of what it touches.
    public var point, normal: Point3
    /// Where the fingers point. Nil: away from him, along what he touches.
    public var fingers: Point3?
    /// Both hands go there, one beside the other.
    public var isBoth: Bool
    /// Metres from the middle to each of them.
    public var spread = 0.05
    /// How far a gesture of its own has gone on, such as the two halves of the bread.
    public var progress = 0.0
    /// Bread: how far his right hand goes out with a piece to the one before him.
    public var give = 0.0
    /// Bread: 0 with his hand in the fold of his mantle, where the loaf is, 1 with the loaf between both hands. And how far the two hands
    /// come together again, so that the right one takes from the other half.
    public var fetch = 1.0, near = 0.0
    public var gaze: Point3?
    public init(_ gesture: Gesture, weight: Double, knee: Double = 0, point: Point3 = Point3(x: 0, y: 0, z: 0), normal: Point3 = Point3(x: 0, y: 1, z: 0),
                fingers: Point3? = nil, isBoth: Bool = false, gaze: Point3? = nil) {
        (self.gesture, self.weight, self.knee, self.point, self.normal, self.fingers, self.isBoth, self.gaze) = (gesture, weight, knee, point, normal, fingers, isBoth, gaze)
    }
}

extension CareHold {
    /// How far the two halves of the loaf are apart.
    var open: Double { smoothstep(clamp(progress), 0.45, 0.75) * smoothstep(fetch, 0.5, 1) * (1 - ease(clamp(near))) }
}

final class CarePose {
    /// The hand on the breast, where the mantle blouses over the belt.
    static let fold = Triple(0.03, 1.13, -0.175)
    private struct Side {
        let arm: StandingArm, palm: Rotation3
        /// The open hand, and the hand that holds another.
        let open, clasp: [(joint: Joint, turn: Rotation3)]
    }
    private struct Leg {
        let thigh, calf, foot, toe: StandingJoint
        let upperAxis, lowerAxis: Triple, upper, lower: Double
        init?(_ f: StandingFigure, _ name: String) {
            guard let thigh = f[name + "UpLeg"], let calf = f[name + "Leg"], let foot = f[name + "Foot"], let toe = f[name + "ToeBase"] else { return nil }
            (self.thigh, self.calf, self.foot, self.toe) = (thigh, calf, foot, toe)
            let a = calf.point - thigh.point, b = foot.point - calf.point
            (upperAxis, lowerAxis, upper, lower) = (a.unit, b.unit, a.length, b.length)
        }
        var joints: [Joint] { [thigh.joint, calf.joint, foot.joint, toe.joint] }

        /// The ankle goes to a place in the frame of `root`, the knee forward, and the sole leans by `pitch`.
        func place(_ ankle: Triple, pitch: Double, in root: Joint, _ weight: Double) {
            let away = root.world.inverse, start = away.point(thigh.joint.livePosition), way = ankle - start, axis = way.unit
            let d = clamp(way.length, abs(upper - lower) + 0.01, upper + lower - 0.002)
            let knee = bentJoint(start, along: axis, d, upper, lower, pole: Triple(0, 0.25, -1))
            let a = (knee - start).unit, b = (start + axis * d - knee).unit
            let raised = Rotation3(from: upperAxis, to: a), shin = Rotation3(from: raised.turning(lowerAxis), to: b) * raised
            let one = raised * thigh.rest, two = shin * calf.rest, three = Rotation3.aroundX(pitch) * foot.rest
            thigh.joint.blend((away.turn * thigh.joint.parent!.liveTurn).inverse * one, weight)
            calf.joint.blend(one.inverse * two, weight)
            foot.joint.blend(two.inverse * three, weight)
            toe.joint.blend(three.inverse * toe.rest, weight)
        }
    }
    private let root: Joint
    private let spine, mid, chest, neck, head: Joint
    private let left, right: Side, front, rear: Leg
    private var below: KeptTurns, isActive = false
    /// The breastbone when he stands, and how much lower and farther back it is now, on a seat.
    private let upright: Triple
    private var sunk = Triple(0, 0, 0)

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let spine = rig["Spine"], let mid = rig["Spine1"], let chest = rig["Spine2"], let neck = rig["Neck", under: chest], let head = rig["Head", under: neck], let breast = figure["Spine2"],
              let front = Leg(figure, "Left"), let rear = Leg(figure, "Right") else { return nil }
        func side(_ sign: Double) -> Side? {
            guard let arm = StandingArm(figure, side: sign) else { return nil }
            let open = arm.opened(curl: [0.05, 0.16, 0.3], spread: 0.055, thumb: [(-0.30, -0.52), (-0.10, -0.24), (0.07, -0.04)])
            let clasp = arm.opened(curl: [0.42, 1.25, 2.6], spread: 0.02, thumb: [(0.25, -0.5), (0.5, -0.2), (0.8, 0.05)])
            return Side(arm: arm, palm: open.palm, open: open.links, clasp: clasp.links)
        }
        guard let left = side(-1), let right = side(1) else { return nil }
        root = rig.root
        upright = breast.point
        (self.spine, self.mid, self.chest, self.neck, self.head, self.left, self.right, self.front, self.rear) = (spine, mid, chest, neck, head, left, right, front, rear)
        below = KeptTurns([spine, mid, chest, neck, head] + left.arm.joints + right.arm.joints + front.joints + rear.joints)
    }

    func restore() { below.giveBack(&isActive, under: root) }

    func apply(_ care: CareHold?) {
        restore()
        guard let care, care.weight > 0 || care.knee > 0 else { return }
        isActive = true
        below.keep()
        root.refresh()
        if care.knee > 0 { kneel(clamp(care.knee)) }
        let now = root.world.inverse.point(chest.livePosition) - upright, isSeated = care.knee > 0 ? 0 : smoothstep(-now.y, 0.08, 0.3)
        sunk = Triple(0, now.y, now.z) * isSeated
        let w = ease(clamp(care.weight))
        switch care.gesture {
        case .lay, .lift: touch(care, w)
        case .command:
            lift(gaze: care.gaze, up: 0, w)
            // The arm goes out from the shoulder with a soft elbow, and the open palm says enough.
            hand(right, at: sunk + Triple(0.13, 1.355, -0.525), fingers: Triple(-0.04, 0.42, -0.9), palm: Triple(-0.05, -0.8, -0.45), pole: Triple(0.75, -0.75, 0.1), right.open, w)
        case .invite:
            lift(gaze: care.gaze, up: 0, w)
            // The hand is open and lower than in a command: it asks, and the other is free to come.
            hand(right, at: sunk + Triple(0.165, 1.14, -0.47), fingers: Triple(-0.03, 0.13, -1), palm: Triple(-0.38, 0.92, 0), pole: Triple(0.55, -1, 0.25), right.open, w)
        case .bless:
            lift(gaze: care.gaze, up: 0, w)
            hand(right, at: sunk + Triple(0.225, 1.4, -0.3), fingers: Triple(-0.06, 1, -0.22), palm: Triple(-0.12, -0.1, -1), pole: Triple(0.6, -1, 0.15), right.open, w)
        case .breakBread:
            // First up to heaven, then to the bread between his hands.
            let p = clamp(care.progress), apart = 0.055 + 0.075 * care.open, high = 1.17 + 0.075 * (1 - smoothstep(p, 0.3, 0.5)), f = ease(clamp(care.fetch))
            lift(gaze: care.gaze, up: f * (0.3 * (1 - smoothstep(p, 0.28, 0.5)) - 0.26 * smoothstep(p, 0.3, 0.55)) - 0.16 * (1 - f), w)
            for s in [left, right] {
                let k = s.arm.side, out = k > 0 ? ease(clamp(care.give)) : 0, bread = Triple(k * apart - 0.03 * out, high + 0.02 * out, -0.33 - 0.19 * out)
                // The right hand comes with the loaf out of the mantle, and the left one is there to take it.
                let from = k > 0 ? Self.fold : Triple(-0.13, 1.06, -0.28), fingers = Triple(-k * 0.62, 0.12, -0.72), palm = Triple(-k * 0.55, 0.85, 0)
                hand(s, at: sunk + from.mixed(with: bread, f), fingers: k > 0 ? Triple(-1, -0.18, -0.1).mixed(with: fingers, f) : fingers, palm: k > 0 ? Triple(0.1, 0.12, 1).mixed(with: palm, f) : palm,
                     pole: k > 0 ? Triple(0.9, -0.7, 0.4).mixed(with: Triple(0.8, -1, 0.2), f) : Triple(-0.8, -1, 0.2), s.open, w)
            }
        case .pray:
            lift(gaze: nil, up: 0.33, w)
            for s in [left, right] {
                let k = s.arm.side
                hand(s, at: sunk + Triple(k * 0.3, 1.2, -0.31), fingers: Triple(k * 0.22, 0.45, -0.85), palm: Triple(-k * 0.3, 0.85, -0.12), pole: Triple(k * 0.5, -1, 0.3), s.open, w)
            }
        case .look: lift(gaze: care.gaze, up: 0, w)
        case .teach:
            // The open hand goes with the words, never faster than they are said.
            let t = care.progress, up = 0.035 * sin(t * 1.9), out = 0.03 * sin(t * 1.1 + 0.6)
            lift(gaze: care.gaze, up: 0, w)
            hand(right, at: sunk + Triple(0.235 + out, 1.17 + up, -0.33), fingers: Triple(0.05 + out, 0.36 + up * 2, -0.9), palm: Triple(-0.42, 0.8, -0.2), pole: Triple(0.55, -1, 0.3), right.open, w)
        }
        root.refresh()
    }

    // MARK: Parts

    /// Down on the right knee, with the left foot in front. The pelvis comes straight down between them.
    private func kneel(_ k: Double) {
        let step = smoothstep(k, 0, 0.55), down = smoothstep(k, 0.12, 1), away = root.world.inverse
        let floor = rear.foot.point.y, ankles = [front, rear].map { away.point($0.foot.joint.livePosition) }
        // The knee of a standing man is a hand wide above the ground when he kneels.
        let drop = (rear.thigh.point.y - 0.062 - rear.upper * 0.995) * down
        root.position.y -= drop
        root.refresh()
        let hold = min(1, k * 6)
        let ahead = Triple(-0.115, floor, -front.upper * 0.94), behind = Triple(0.1, 0.122, rear.lower * 0.98 + 0.03)
        var a = ankles[0].mixed(with: ahead, step), b = ankles[1].mixed(with: behind, down)
        a.y += drop + 0.055 * sin(.pi * min(1, k / 0.55))
        b.y += drop
        front.place(a, pitch: 0.16 * sin(.pi * min(1, k / 0.55)), in: root, hold)
        rear.place(b, pitch: -1.12 * down, in: root, hold)
        root.refresh()
        // The other hand rests on the raised knee.
        let knee = root.world.inverse.point(front.calf.joint.livePosition), w = smoothstep(k, 0.55, 1) * 0.94
        if w > 0 { hand(left, at: knee + Triple(-0.02, 0.075, 0.09), fingers: Triple(0.12, -0.22, -1), palm: Triple(0, -1, 0.1), pole: Triple(-0.9, -0.35, 0.5), left.open, w) }
    }

    /// The head turns to what he sees, or up to the sky.
    private func lift(gaze: Point3?, up: Double, lean: Double = 0, _ w: Double) {
        var tilt = -up, yaw = 0.0
        if let gaze {
            let away = root.world.inverse, seen = away.point(head.livePosition) - away.point(Triple(gaze)), d = max(0.3, hypot(seen.x, seen.z))
            tilt += clamp(0.62 * atan2(seen.y + 0.07, d), -0.3, 0.55)
            yaw = clamp(atan2(seen.x, max(0.05, seen.z)), -0.9, 0.9) * 0.7
        }
        neck.bend(pitch: (lean - tilt) * 0.4 * w, yaw: yaw * 0.4 * w, in: root)
        head.bend(pitch: (lean - tilt) * 0.6 * w, yaw: yaw * 0.6 * w, in: root)
        // To look at the sky the breastbone rises, too.
        if up > 0 { chest.bend(pitch: up * 0.2 * w, in: root) }
        root.refresh()
    }

    private func touch(_ care: CareHold, _ w: Double) {
        let away = root.world.inverse, point = away.point(Triple(care.point)), out = away.turn.turning(Triple(care.normal)).unit
        var fingers = care.fingers.map { away.turn.turning(Triple($0)).unit } ?? Triple(-0.12, 0.16, -1)
        fingers = fingers.across(out).unit
        // Around a head the palms look at each other, and the tips of the fingers come to the ears.
        let apart = care.isBoth && care.spread > 0.07, side = fingers.cross(out).unit, tips = apart ? (fingers * 0.8 - out * 0.6).unit : fingers
        // As far forward as the arm is short, from the hips up, with a straight back.
        let start = away.point(right.arm.upper.joint.livePosition), wrist = apart ? point + side * (care.spread + 0.036) - tips * 0.198 : point + out * 0.036 - fingers * 0.078
        let lacks = (wrist - start).length - (right.arm.upperLength + right.arm.lowerLength - 0.012)
        let lean = clamp(lacks / 0.44, 0, 0.46) * w, twist = 0.1 * w
        spine.bend(pitch: -lean * 0.68, yaw: twist * 0.4, in: root)
        mid.bend(pitch: -lean * 0.24, yaw: twist * 0.4, in: root)
        chest.bend(pitch: -lean * 0.08, yaw: twist * 0.2, in: root)
        right.arm.shoulder.joint.bend(yaw: 0.12 * w, in: root)
        lift(gaze: care.gaze ?? care.point, up: 0, lean: lean, w)
        for s in care.isBoth ? [right, left] : [right] {
            let k = s.arm.side, beside = side * (care.isBoth ? k * care.spread : 0) - tips * (apart ? 0.12 : 0)
            let clear = out * (0.11 * (1 - w))
            hand(s, at: point + beside + clear, fingers: tips, palm: apart ? side * -k : out * -1, pole: Triple(k * 0.62, -0.72, 0.35), care.gesture == .lift ? s.clasp : s.open, w)
        }
    }

    /// The palm at `at`, with the fingers and the palm that way.
    private func hand(_ s: Side, at: Triple, fingers: Triple, palm: Triple, pole: Triple, _ links: [(joint: Joint, turn: Rotation3)], _ w: Double) {
        root.refresh()
        let out = palm.unit * -1, f = fingers.across(out).unit, across = f.cross(out).unit
        let grip = Rotation3(right: across, up: f, back: out) * s.palm, wrist = at + out * 0.036 - f * 0.078
        s.arm.place(wrist, grip: grip, pole: pole, slack: (0.01, 0.004), .init(upper: 0.42, lower: 0.76, haste: 0.2), w, in: root)
        for link in links { link.joint.blend(link.turn, w) }
        root.refresh()
    }
}
