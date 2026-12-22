// Port of src/rider-pose.ts and src/rider-transfer.ts: he sits on the donkey, sways with its steps and holds the rope, and
// gets on and off over one side. The web version also lifts the cloth between his knees over the saddle; that is not here.
import Foundation

/// He is on the donkey, or on the way between the street and its back.
public struct RiderState {
    /// The animal as it is drawn, with its slope and its sway; it looks towards -z.
    public var position: Point3, turn: Rotation3, scale: Double
    /// Points of the saddle in the frame of the animal. Pairs are left, then right.
    public var seat: Point3, hands: [Point3], knees: [Point3]
    /// 0 in the street, 1 on its back.
    public var mount: Double
    /// Its steps, as its gait has them.
    public var phase = 0.0, speed = 0.0, rein = 0.0, trot = 0.0
    /// Where he stood in the street, in the frame of the animal when the way began. Nil once he sits.
    public var street: Point3?
    public init(position: Point3, turn: Rotation3, scale: Double, seat: Point3, hands: [Point3], knees: [Point3], mount: Double) {
        self.position = position; self.turn = turn; self.scale = scale
        self.seat = seat; self.hands = hands; self.knees = knees; self.mount = mount
    }
}

/// Where a rider has his limbs, in the frame of the animal. The knees are only directions. Pairs are left, then right.
struct SaddleFrame {
    var pelvis: Triple, hands, knees, feet: [Triple]
    var lean = 0.21, roll = 0.0, yaw = 0.0
    /// How much a hand is closed around the rope, or lies flat on the blanket.
    var grips = [1.0, 1.0], palms = [0.0, 0.0]
    var heels = [0.075, 0.075], blend = 1.0

    /// Tilt of the blanket. The line of the knees moves with the spine of the animal; the rope can go up and down by itself.
    static func saddle(_ s: RiderState) -> Rotation3 {
        let left = Triple(s.knees[0]), right = Triple(s.knees[1]), x = (right - left).unit
        let back = x.cross(left.mixed(with: right, 0.5) - Triple(s.seat)).unit
        return Rotation3(right: x, up: back.cross(x), back: back) * .aroundX(atan2(0.236, -0.202))
    }

    /// At rest on its back.
    init(_ s: RiderState, on saddle: Rotation3) {
        let seat = Triple(s.seat), scale = s.scale
        func at(_ x: Double, _ y: Double, _ z: Double) -> Triple { saddle.turning(Triple(x, y, z) / scale) + seat }
        let knee = 0.227 * scale + 0.099, ankle = 0.224 * scale + 0.135, ahead = 0.208
        let room: Double = 0.414 * 0.414 - (knee - 0.106) * (knee - 0.106) - (ahead - 0.012) * (ahead - 0.012)
        let drop = max(0.031, room).squareRoot()
        let shin: Double = 0.420 * 0.420 - (ankle - knee) * (ankle - knee) - (ahead - 0.036) * (ahead - 0.036)
        let low = 0.108 - drop - shin.squareRoot()
        pelvis = at(0, 0.108, -0.012)
        hands = s.hands.map { Triple($0) }
        knees = [-1, 1].map { at($0 * knee, 0.108 - drop, -ahead) }
        feet = [-1, 1].map { at($0 * ankle, low, -0.036) }
    }

    /// On the way up, or backwards on the way down. From the right he pushes off with the right foot and swings the left leg
    /// over the croup.
    init(_ s: RiderState, from street: Point3) {
        self.init(s, on: Self.saddle(s))
        let t = clamp(s.mount), side = street.x > 0 ? 1.0 : -1.0, scale = s.scale
        guard t < 1 else { return }
        func ease(_ a: Double, _ b: Double) -> Double { smoothstep(t, a, b) }
        func arc(_ a: Double, _ b: Double) -> Double { sin(.pi * smoothstep(t, a, b)) }
        // In metres: his limbs keep their length whatever the size of the donkey.
        let start = Triple(street) * scale, base = Triple(s.seat) * scale
        func rest(_ x: Double, _ y: Double, _ z: Double) -> Triple { Triple(side * z, y, -side * x) + start }
        func at(_ x: Double, _ y: Double, _ z: Double) -> Triple { Triple(side * x, y, z) + base }
        let near = side > 0 ? 1 : 0, far = 1 - near
        let tall = smoothstep(scale, 0.99, 1.15), uphill = max(0, -start.y)
        yaw = side * .pi * 0.5 * (1 - ease(0.29, 0.84))
        let bow: Double = 0.34 * ease(0.045, 0.305) + 0.47 * ease(0.28, 0.53) - 0.60 * ease(0.56, 0.95)
        lean = bow - 0.15 * tall * arc(0.18, 0.57) - 0.65 * uphill * arc(0.235, 0.575)
        roll = side * (0.065 * arc(0.13, 0.35) + 0.14 * arc(0.37, 0.82))
        blend = ease(0, 0.093)

        // The frame of the animal already has the grade under its feet; the rest of the height goes into this step.
        let edge = 0.28 * scale + 0.217 + 0.026 * tall, inside = clamp((edge + side * base.x) / max(0.01, abs(start.x)))
        let ground = start.y * inside * inside
        var hip = rest(-0.024, 0.934, -0.010).mixed(with: at(edge, ground + 0.861 - base.y, 0.015), ease(0.035, 0.367))
        hip.y -= (0.078 - 0.29 * (scale - 1) - 0.025 * tall) * ease(0.22, 0.375)
        // Farther down on a bank: one foot stays in the street while the other reaches the animal, and the hands its blanket.
        hip.y -= (side > 0 ? 0.041 : 0.075) * arc(0.055, 0.315) + 0.47 * uphill * arc(0.093, 0.336) + 0.55 * max(0, start.y) * arc(0.048, 0.399)
        hip = hip.mixed(with: at(0.285 * scale, 0.253, 0.005), ease(0.36, 0.60))
        hip.x = mix(hip.x, base.x, ease(0.465, 0.81))
        hip.z += 0.093 * arc(0.414, 0.93)
        hip.y -= 0.038 * arc(0.49, 0.86)
        hip = hip.mixed(with: pelvis * scale, ease(0.63, 0.91))
        pelvis = hip / scale

        // He steps closer with one foot at a time, then lifts the heels over the toes.
        func planted(isFront: Bool) -> Triple {
            let isRight = isFront == (side > 0), a = isFront ? 0.025 : 0.20, b = isFront ? 0.202 : 0.354
            let goal = at(edge + (isFront ? 0 : 0.065), ground - base.y + (isRight ? 0.121 : 0.125), isFront ? -0.13 : 0.12)
            var foot = (isRight ? rest(0.074, 0.118, 0.021) : rest(-0.109, 0.127, 0.052)).mixed(with: goal, ease(a, b))
            foot.y += 0.071 * arc(a, b)
            return foot
        }
        func rise(_ angle: Double) -> Double { 0.168 * sin(angle) - 0.109 * (1 - cos(angle)) }
        var lead = planted(isFront: true), trail = planted(isFront: false)
        let toe = 0.53 * arc(0.33, 0.66), push = 0.6 * arc(0.30, 0.64)
        lead.y = max(lead.y + rise(toe), hip.y - 0.763)
        trail.y += rise(push)
        lead = lead.mixed(with: feet[near] * scale, ease(0.465, 0.835))
        lead.y += 0.032 * arc(0.505, 0.854)
        feet[near] = lead / scale
        let ahead = (hip + Triple(-side * 0.265, -0.32, -0.145 - 0.52 * uphill * arc(0.055, 0.35))).mixed(with: at(0.39 * scale, -0.412, -0.235), ease(0.168, 0.37))
        knees[near] = (ahead / scale).mixed(with: knees[near], ease(0.39, 0.84))

        // The thigh opens first, then the bent shin follows over the back.
        let joint = side > 0 ? Triple(-0.103, 0.003, 0.005) : Triple(0.11, -0.004, -0.005)
        let hinge = (Rotation3(yaw: yaw) * .aroundZ(0.35 * roll) * .aroundX(-0.3 * lean)).turning(joint) + hip
        func swept(_ from: Triple, _ keys: [(way: Triple, a: Double, b: Double)], _ length: Double) -> Triple {
            var way = keys.reduce(from) { $0.mixed(with: $1.way, ease($1.a, $1.b)) }.unit * length
            way.x *= side
            return way
        }
        let knee = hinge + swept(Triple(0.36, -0.9, -0.32), [(Triple(0.63, -0.66, 0.41), 0.446, 0.599), (Triple(0.16, -0.17, 0.97), 0.56, 0.67),
                                                              (Triple(-0.63, -0.42, 0.635), 0.622, 0.768), (Triple(-0.56, -0.81, -0.16), 0.702, 0.923)], 0.414)
        let ankle = knee + swept(Triple(0.02, -0.47, 0.88), [(Triple(-0.18, 0.43, 0.89), 0.438, 0.605), (Triple(-0.49, 0.585, 0.649), 0.534, 0.65),
                                                             (Triple(0.12, 0.488, 0.857), 0.606, 0.748), (Triple(-0.045, -0.887, 0.47), 0.689, 0.925)], 0.420)
        let sweep = ease(0.338, 0.555), tuck = ease(0.744, 0.974)
        let back = (hip + Triple(-side * 0.26, -0.32, 0.105)).mixed(with: at(0.39 * scale, -0.392, -0.12), ease(0.210, 0.355))
        knees[far] = (back.mixed(with: knee, sweep) / scale).mixed(with: knees[far], tuck)
        feet[far] = (trail.mixed(with: ankle, sweep) / scale).mixed(with: feet[far], tuck)
        heels[near] = toe + 0.075 * ease(0.56, 0.89)
        heels[far] = push + 0.37 * arc(0.67, 0.90) + 0.075 * tuck

        // Both palms take his weight. The front hand picks up the rope; the other opens for balance and follows after the leg.
        for isFront in [true, false] {
            let isRight = isFront == (side > 0), i = isRight ? 1 : 0
            let reach = isFront ? ease(0.055, 0.305) : ease(0.10, 0.34), off = isFront ? ease(0.385, 0.55) : ease(0.408, 0.556)
            let grip = isFront ? off : ease(0.764, 0.971)
            // The skin of the two hands is not the same at the fingertips.
            let touch = isFront ? (isRight ? -0.021 : -0.013) : (isRight ? -0.024 : -0.008), bias = isFront ? 0.02 : (isRight ? -0.004 : -0.015)
            let palm = at((isFront ? 0.045 : 0.085) * scale, touch * scale + bias * (scale - 1), (isFront ? -0.12 : 0.125) * scale)
            var wrist = (isRight ? rest(0.262, 0.875, -0.062) : rest(-0.289, 0.879, -0.052)).mixed(with: palm, reach)
            wrist.y += (0.10 + 0.12 * reach + 0.24 * uphill) * (isFront ? arc(0.055, 0.305) : arc(0.10, 0.34)) + 0.056 * arc(0, 0.225)
            wrist.z += (isFront ? -0.093 : 0.135) * arc(0, 0.248)
            if !isFront {
                wrist.x -= side * 0.18 * arc(0.062, 0.308)
                wrist = wrist.mixed(with: at(-0.240, 0.275, 0.20).mixed(with: at(-0.32, 0.294, -0.30), ease(0.537, 0.795)), off)
            }
            wrist.y += isFront ? 0.064 * arc(0.385, 0.55) : 0.082 * arc(0.405, 0.566)
            hands[i] = (wrist / scale).mixed(with: hands[i], grip)
            grips[i] = grip
            palms[i] = reach * (1 - off)
        }
    }
}

final class RidingPose {
    /// A rope of 28 mm.
    private static let rope = StandingArm.Bar(y: 34, z: -8, pad: [33, 33, 33, 33], wrap: [0, 0, 0, 0], thumb: [48, 28, 7, -29])
    private struct Side {
        let arm: StandingArm, hold: StandingArm.Hold
        let thigh, calf, foot, toe: StandingJoint
    }
    private let rig: Rig
    private let hips, spine, mid, chest, neck, head: StandingJoint
    private let sides: [Side]
    /// Everything that he stands on: the root, the shifted figure and the joints, standing and as the layers below left them.
    private let moved: [Joint]
    private let standing: [(position: Triple, turn: Rotation3)]
    private var below: [(position: Triple, turn: Rotation3)] = []
    private var steer: Double?

    /// On the standing pose.
    init?(_ rig: Rig) {
        let figure = StandingFigure(rig)
        guard let hips = figure["Hips"], let spine = figure["Spine", under: hips], let mid = figure["Spine1", under: spine],
              let chest = figure["Spine2", under: mid], let neck = figure["Neck", under: chest], let head = figure["Head", under: neck],
              abs(hips.point.y - 0.934) <= 0.035 else { return nil }
        sides = [-1.0, 1.0].compactMap { sign in
            let name = sign > 0 ? "Right" : "Left"
            guard let arm = StandingArm(figure, side: sign), let thigh = figure[name + "UpLeg"], let calf = figure[name + "Leg", under: thigh],
                  let foot = figure[name + "Foot", under: calf], let toe = figure[name + "ToeBase", under: foot] else { return nil }
            return Side(arm: arm, hold: arm.hold(Self.rope), thigh: thigh, calf: calf, foot: foot, toe: toe)
        }
        guard sides.count == 2 else { return nil }
        self.rig = rig
        self.hips = hips; self.spine = spine; self.mid = mid; self.chest = chest; self.neck = neck; self.head = head
        moved = [rig.root, rig.visual] + rig.joints
        standing = moved.map { ($0.position, $0.turn) }
    }

    func restore() {
        guard !below.isEmpty else { return }
        for (joint, was) in zip(moved, below) { (joint.position, joint.turn) = was }
        below = []
        rig.root.refresh()
    }

    /// After every layer of the walk. Moves the root itself from the street to the saddle.
    func apply(_ dt: Double, _ state: RiderState?) {
        restore()
        guard let s = state, s.mount > 0, s.hands.count == 2, s.knees.count == 2, s.scale >= 0.80, s.scale <= 1.20 else { steer = nil; return }
        let saddle = SaddleFrame.saddle(s), f = s.street.map { SaddleFrame(s, from: $0) } ?? SaddleFrame(s, on: saddle)
        let weight = clamp(s.street == nil ? smoothstep(s.mount, 0, 0.18) : f.blend)
        guard weight > 0 else { return }
        below = moved.map { ($0.position, $0.turn) }
        for (joint, was) in zip(moved, standing).dropFirst() { (joint.position, joint.turn) = was }

        let root = rig.root, phase = s.phase.truncatingRemainder(dividingBy: 1) * 2 * .pi, trot = clamp(s.trot)
        let riding = s.street == nil ? max(trot, smoothstep(abs(s.speed), 0.04, 0.95)) : 0, sway = riding * sin(phase - 0.46)
        let lean = f.lean + riding * (0.045 * trot + 0.018 * cos(2 * phase - 0.65)), command = clamp(s.rein, -1.7, 1.7) * riding
        if dt < 0.2, s.street == nil, steer != nil { steer!.approach(command, 11, dt) } else { steer = command }
        let turn = steer!, bank = f.roll + 0.021 * sway - 0.041 * turn * clamp(s.speed, -1, 1)
        let lift = riding * (0.005 + 0.020 * trot) * (0.5 - 0.5 * cos(phase * 2 - 0.32))

        let animal = Placement(position: Triple(s.position), turn: s.turn, scale: s.scale)
        root.turn = s.turn * Rotation3(yaw: f.yaw)
        root.position = animal.point(f.pelvis) + root.turn.turning(Triple(0.006 * sway, lift, 0.004 * riding * sin(2 * phase)) - hips.point)
        root.refresh()
        let here = root.world.inverse * animal
        // A small donkey brings the rope closer to his belly: the wrists roll forward around it.
        let grip = Rotation3(yaw: -f.yaw) * saddle * .aroundX(-0.06 - 0.38 * (1 - smoothstep(s.scale, 0.85, 0.995)))
        swivel(hips, -0.30 * lean, -0.009 * sway, 0.35 * bank)
        swivel(spine, -0.77 * lean, -0.020 * sway, 0.77 * bank)
        swivel(mid, -lean, -0.022 * sway, bank)
        swivel(chest, -0.92 * lean, 0.015 * sway, bank)
        swivel(neck, -0.28 * lean, -0.051 * turn, -0.19 * bank)
        swivel(head, 0.014 - 0.09 * lean + 0.011 * riding * sin(2 * phase - 0.82), -0.12 * turn - 0.013 * sway, -0.35 * bank)
        let brace = s.street == nil ? 0 : smoothstep(s.mount, 0.075, 0.23) * (1 - smoothstep(s.mount, 0.70, 0.87))
        for (i, side) in sides.enumerated() {
            leg(side, here, f.feet[i], f.knees[i], heel: f.heels[i], beat: sway)
            arm(side, here, f.hands[i], grip, closed: clamp(f.grips[i]), flat: clamp(f.palms[i], 0, 1 - clamp(f.grips[i])), lean: f.lean, brace: brace)
        }
        if weight < 1 {
            for (joint, was) in zip(moved, below) {
                joint.turn = joint.turn.slerp(to: was.turn, 1 - weight)
                joint.position = joint.position.mixed(with: was.position, 1 - weight)
            }
        }
        root.refresh()
    }

    // MARK: Limbs

    /// Gives a joint a turn in the frame of the root.
    private func orient(_ j: StandingJoint, _ goal: Rotation3) {
        j.joint.turn = ((rig.root.world.turn.inverse * j.joint.parent!.world.turn).inverse * goal).normalized
        j.joint.refreshAlone()
    }
    private func swivel(_ j: StandingJoint, _ pitch: Double, _ yaw: Double, _ roll: Double) {
        orient(j, .aroundZ(roll) * Rotation3(yaw: yaw) * .aroundX(pitch) * j.rest)
    }
    private func place(_ j: StandingJoint) -> Triple {
        j.joint.refreshAlone()
        return rig.root.world.inverse.point(j.joint.world.position)
    }

    /// An arm pushed up can point against its own axis: it turns by way of the front, or the sleeve would flip over.
    private func solve(_ a: StandingJoint, _ b: StandingJoint, _ c: StandingJoint, to end: Triple, pole: Triple, isArm: Bool) {
        let axisA = (b.point - a.point).unit, axisB = (c.point - b.point).unit, upper = a.point.distance(to: b.point), lower = b.point.distance(to: c.point)
        let start = place(a), way = end - start, distance = clamp(way.length, abs(upper - lower) + 0.001, upper + lower - 0.0003)
        let bend = bentJoint(start, along: way.unit, distance, upper, lower, pole: pole)
        orient(a, Rotation3(from: axisA, to: (bend - start).unit) * a.rest)
        let last = (end - place(b)).unit
        orient(b, (isArm ? Rotation3(from: .ahead, to: last) * Rotation3(from: axisB, to: .ahead) : Rotation3(from: axisB, to: last)) * b.rest)
    }

    /// No stirrups: a loose heel trails each shift of his weight.
    private func leg(_ s: Side, _ here: Placement, _ foot: Triple, _ knee: Triple, heel: Double, beat: Double) {
        let sign = s.arm.side, end = here.point(foot) + Triple(0.004 * beat, 0, sign * 0.010 * beat), angle = heel + sign * 0.041 * beat
        solve(s.thigh, s.calf, s.foot, to: end, pole: here.point(knee) - place(s.thigh), isArm: false)
        swivel(s.foot, -angle, sign * -0.025, sign * -0.025)
        swivel(s.toe, -angle * 0.7, sign * -0.025, sign * -0.025)
    }

    private func arm(_ s: Side, _ here: Placement, _ hand: Triple, _ grip: Rotation3, closed: Double, flat: Double, lean: Double, brace: Double) {
        let sign = s.arm.side
        swivel(s.arm.shoulder, -lean, sign * 0.09, -sign * 0.09)
        let end = grip.turning(s.hold.wrist) * closed + Triple(0, 0.052, 0.102) * flat + here.point(hand)
        // The elbows open while the hands bear his weight, and keep the sleeves off the gathered tunic.
        solve(s.arm.upper, s.arm.lower, s.arm.hand, to: end, pole: Triple(sign * (0.81 + 0.49 * closed), -0.70 + 0.64 * brace, 0.77 - 0.265 * closed - 0.91 * brace), isArm: true)
        var goal = grip * s.hold.change * s.arm.hand.rest
        if flat > 0 {
            // Flat on the blanket, with the fingers forward.
            let press = .aroundX(0.20) * Rotation3(right: Triple(-sign, 0, 0), up: .ahead, back: Triple(0, -sign, 0))
            goal = goal.slerp(to: press, flat / (closed + flat))
        }
        orient(s.arm.hand, s.arm.hand.rest.slerp(to: goal, closed + flat))
        for link in s.hold.links { link.joint.blend(link.closed, closed) }
    }
}
