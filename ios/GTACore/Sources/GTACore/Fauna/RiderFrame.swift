// Where the body of the rider has to be, from the street to the saddle and while he rides: port of src/rider-transfer.ts and of
// the resting frame of src/rider-pose.ts. `HeroRig` brings his bones there.
import Foundation

/// In the frame of the donkey (its nose to -z), in units of its size. The angles are radians.
struct RiderFrame: Equatable {
    /// The goals of one side: the rope or the palm for the hand, a direction for the knee, the ankle for the foot.
    struct Side: Equatable {
        var hand, knee, foot: Double3
        /// 1 with the rope in the hand. `palm` leans the open hand on the blanket.
        var grip = 1.0, palm = 0.0, heel = 0.075
    }
    var pelvis: Double3
    var left, right: Side
    var lean = 0.21, roll = 0.0, yaw = 0.0
    /// 0 is his own pose in the street.
    var blend = 1.0

    /// Tilt and bank of the blanket, apart from the slope under the hooves.
    static func saddle(_ pad: PadGrip) -> Rotation3 {
        let x = (pad.rightKnee - pad.leftKnee).unit, lift = pad.leftKnee.mixed(pad.rightKnee, 0.5) - pad.seat
        let back = x.cross(lift).unit
        return (Rotation3(axes: x, back.cross(x), back) * .aroundX(atan2(0.236, -0.202))).unit
    }

    /// In the saddle. He keeps his human measures on a small and on a large donkey.
    init(_ pad: PadGrip, scale: Double) {
        let turn = Self.saddle(pad), advance = 0.208, knee = 0.227 * scale + 0.099, ankle = 0.224 * scale + 0.135
        func at(_ x: Double, _ y: Double, _ z: Double) -> Double3 { turn.turned(Double3(x, y, z) / scale) + pad.seat }
        let thigh: Double = 0.414 * 0.414 - (knee - 0.106) * (knee - 0.106) - (advance - 0.012) * (advance - 0.012), drop = max(0.031, thigh).squareRoot()
        let shin: Double = 0.420 * 0.420 - (ankle - knee) * (ankle - knee) - (advance - 0.036) * (advance - 0.036), low = 0.108 - drop - shin.squareRoot()
        pelvis = at(0, 0.108, -0.012)
        left = Side(hand: pad.leftHand, knee: at(-knee, 0.108 - drop, -advance), foot: at(-ankle, low, -0.036))
        right = Side(hand: pad.rightHand, knee: at(knee, 0.108 - drop, -advance), foot: at(ankle, low, -0.036))
    }

    /// On the way up; down is the same way back. `origin` is his place in the street and `side` 1 on the right of the donkey: the
    /// foot of that side pushes off and the other leg swings over the croup. Everything is in metres until the end.
    init(climbing mount: Double, side s: Double, from origin: Double3, _ pad: PadGrip, scale: Double) {
        self.init(pad, scale: scale)
        let t = clamp(mount)
        if t == 1 { return }
        func ease(_ a: Double, _ b: Double) -> Double { smoothstep(t, a, b) }
        func arc(_ a: Double, _ b: Double) -> Double { sin(.pi * ease(a, b)) }
        let start = origin * scale, base = pad.seat * scale
        func rest(_ x: Double, _ y: Double, _ z: Double) -> Double3 { Double3(s * z, y, -s * x) + start }
        func at(_ x: Double, _ y: Double, _ z: Double) -> Double3 { Double3(s * x, y, z) + base }
        let pace = ease(0.035, 0.367), press = ease(0.22, 0.375), jump = ease(0.36, 0.60), sit = ease(0.63, 0.91)
        let tall = smoothstep(scale, 0.99, 1.15), uphill = max(0, -start.y)
        yaw = s * .pi * 0.5 * (1 - ease(0.29, 0.84))
        lean = 0.34 * ease(0.045, 0.305) + 0.47 * ease(0.28, 0.53) - 0.60 * ease(0.56, 0.95)
        lean -= 0.15 * tall * arc(0.18, 0.57) + 0.65 * uphill * arc(0.235, 0.575)
        roll = s * (0.065 * arc(0.13, 0.35) + 0.14 * arc(0.37, 0.82))
        // The street beside a donkey on a bank is higher or lower than under its hooves.
        let edge = 0.28 * scale + 0.217 + 0.026 * tall, share = clamp((edge + s * base.x) / max(0.01, abs(start.x))), ground = start.y * share * share
        var hip = rest(-0.024, 0.934, -0.010).mixed(at(edge, ground + 0.861 - base.y, 0.015), pace)
        hip.y -= (0.078 - 0.29 * (scale - 1) - 0.025 * tall) * press
        // Lower on a bank: one foot stays in the street until both hands are on the blanket.
        hip.y -= (s > 0 ? 0.041 : 0.075) * arc(0.055, 0.315)
        hip.y -= 0.47 * uphill * arc(0.093, 0.336)
        hip.y -= 0.55 * max(0, start.y) * arc(0.048, 0.399)
        hip = hip.mixed(at(0.285 * scale, 0.253, 0.005), jump)
        hip.x = mix(hip.x, base.x, ease(0.465, 0.81))
        hip.z += 0.093 * arc(0.414, 0.93)
        hip.y -= 0.038 * arc(0.49, 0.86)
        hip = hip.mixed(pelvis * scale, sit)

        var near = s > 0 ? right : left, far = s > 0 ? left : right
        // One step closer with each foot, then up on the toes.
        func planted(_ isFront: Bool) -> Double3 {
            let isRight = isFront == (s > 0), a = isFront ? 0.025 : 0.20, b = isFront ? 0.202 : 0.354
            var foot = isRight ? rest(0.074, 0.118, 0.021) : rest(-0.109, 0.127, 0.052)
            foot = foot.mixed(at(edge + (isFront ? 0 : 0.065), ground - base.y + (isRight ? 0.121 : 0.125), isFront ? -0.13 : 0.12), ease(a, b))
            foot.y += 0.071 * arc(a, b)
            return foot
        }
        func rise(_ angle: Double) -> Double { 0.168 * sin(angle) - 0.109 * (1 - cos(angle)) }
        let toe = 0.53 * arc(0.33, 0.66), push = 0.6 * arc(0.30, 0.64)
        var lead = planted(true), trail = planted(false)
        lead.y += rise(toe)
        trail.y += rise(push)
        lead.y = max(lead.y, hip.y - 0.763)
        lead = lead.mixed(near.foot * scale, ease(0.465, 0.835))
        lead.y += 0.032 * arc(0.505, 0.854)
        near.foot = lead / scale
        let front = (hip + Double3(-s * 0.265, -0.32, -0.145 - 0.52 * uphill * arc(0.055, 0.35))).mixed(at(0.39 * scale, -0.412, -0.235), ease(0.168, 0.37)) / scale
        near.knee = front.mixed(near.knee, ease(0.39, 0.84))

        // The thigh of the other leg opens first, then its lower half follows over the back.
        let socket = s > 0 ? Double3(-0.103, 0.003, 0.005) : Double3(0.11, -0.004, -0.005)
        let hinge = (Rotation3(yaw: yaw) * .aroundZ(0.35 * roll) * .aroundX(-0.3 * lean)).turned(socket) + hip
        func swing(_ first: Double3, _ stops: [(Double3, Double, Double)], _ length: Double) -> Double3 {
            var d = stops.reduce(first) { $0.mixed($1.0, ease($1.1, $1.2)) }.unit * length
            d.x *= s
            return d
        }
        let femur = swing(Double3(0.36, -0.9, -0.32), [(Double3(0.63, -0.66, 0.41), 0.446, 0.599), (Double3(0.16, -0.17, 0.97), 0.56, 0.67),
                                                       (Double3(-0.63, -0.42, 0.635), 0.622, 0.768), (Double3(-0.56, -0.81, -0.16), 0.702, 0.923)], 0.414)
        let shin = swing(Double3(0.02, -0.47, 0.88), [(Double3(-0.18, 0.43, 0.89), 0.438, 0.605), (Double3(-0.49, 0.585, 0.649), 0.534, 0.65),
                                                      (Double3(0.12, 0.488, 0.857), 0.606, 0.748), (Double3(-0.045, -0.887, 0.47), 0.689, 0.925)], 0.420)
        let sweep = ease(0.338, 0.555), knee = femur + hinge, tuck = ease(0.744, 0.974)
        let pole = (hip + Double3(-s * 0.26, -0.32, 0.105)).mixed(at(0.39 * scale, -0.392, -0.12), ease(0.210, 0.355)).mixed(knee, sweep) / scale
        far.knee = pole.mixed(far.knee, tuck)
        far.foot = (trail.mixed(shin + knee, sweep) / scale).mixed(far.foot, tuck)
        near.heel = toe + 0.075 * ease(0.56, 0.89)
        far.heel = push + 0.37 * arc(0.67, 0.90) + 0.075 * tuck

        // Both palms on the blanket. The front hand takes the rope, the other opens for balance until the thigh is over.
        func place(_ side: inout Side, isFront: Bool) {
            let isRight = isFront == (s > 0), reach = isFront ? ease(0.055, 0.305) : ease(0.10, 0.34), off = isFront ? ease(0.385, 0.55) : ease(0.408, 0.556)
            let grip = isFront ? off : ease(0.764, 0.971), touch = isFront ? (isRight ? -0.021 : -0.013) : (isRight ? -0.024 : -0.008)
            let bias = isFront ? 0.02 : isRight ? -0.004 : -0.015, height: Double = touch * scale + bias * (scale - 1)
            var wrist = isRight ? rest(0.262, 0.875, -0.062) : rest(-0.289, 0.879, -0.052)
            wrist = wrist.mixed(at((isFront ? 0.045 : 0.085) * scale, height, (isFront ? -0.12 : 0.125) * scale), reach)
            wrist.y += (0.10 + 0.12 * reach + 0.24 * uphill) * arc(isFront ? 0.055 : 0.10, isFront ? 0.305 : 0.34)
            wrist.z += (isFront ? -0.093 : 0.135) * arc(0, 0.248)
            wrist.y += 0.056 * arc(0, 0.225)
            if !isFront {
                wrist.x -= s * 0.18 * arc(0.062, 0.308)
                wrist = wrist.mixed(at(-0.240, 0.275, 0.20).mixed(at(-0.32, 0.294, -0.30), ease(0.537, 0.795)), off)
            }
            wrist.y += isFront ? 0.064 * arc(0.385, 0.55) : 0.082 * arc(0.405, 0.566)
            side.hand = (wrist / scale).mixed(side.hand, grip)
            (side.grip, side.palm) = (grip, reach * (1 - off))
        }
        place(&near, isFront: true)
        place(&far, isFront: false)
        (left, right) = s > 0 ? (far, near) : (near, far)
        pelvis = hip / scale
        blend = ease(0, 0.093)
    }
}
