// The part of src/traversal-pose.ts for the lake: the breaststroke at the surface and under water, and the hand on a knot.
import Foundation

/// Each row is an eighth of the stroke: reach, catch, pull with wide elbows, recover, kick, glide.
/// Directions of upper arm, forearm and hand in the frame of the hero, then thigh, calf and foot in degrees.
private let surfaceStroke: [[Double]] = [
    [0.15, 0.06, -1, -0.52, 0.09, -1, -0.28, -0.06, -1, 76, 83, 115],
    [0.47, 0.05, -1, 0.13, 0.03, -1, 0.27, -0.32, -1, 74, 82, 113],
    [0.96, -0.11, -0.48, 0.84, -0.49, -0.63, 0.72, -0.57, -0.19, 70, 80, 108],
    [0.98, -0.33, 0.12, -0.08, -0.94, -0.57, -0.28, -0.89, 0.14, 60, 86, 98],
    [0.52, -0.55, 0.69, -0.79, -0.74, -0.08, -0.56, -0.38, -0.68, 44, 99, 81],
    [0.18, -0.76, 0.55, -0.56, 0.04, -0.84, -0.22, 0.46, -0.96, 41, 116, 76],
    [0.22, -0.82, -0.65, -0.52, 0.55, -0.97, -0.17, 0.31, -0.95, 54, 108, 92],
    [0.17, -0.23, -1, -0.54, 0.31, -1, -0.20, 0.06, -1, 71, 89, 112],
]
/// The same under water, in a level frame: longer, and drawn in under the chest.
private let submergedStroke: [[Double]] = [
    [0.05, 0.01, -1, -0.35, 0.02, -1, -0.16, -0.03, -1, 87, 92, 127],
    [0.22, 0.02, -1, 0.09, -0.02, -1, 0.15, -0.08, -1, 86, 91, 126],
    [0.86, -0.13, -0.60, 0.56, -0.47, -0.64, 0.32, -0.72, -0.50, 84, 94, 125],
    [0.93, -0.25, 0.21, 0.06, -0.86, -0.49, -0.36, -0.79, -0.32, 77, 104, 120],
    [0.74, -0.55, 0.68, -0.54, -0.58, -0.29, -0.33, -0.35, -0.77, 66, 123, 104],
    [0.35, -0.66, 0.74, -0.44, -0.10, -0.83, -0.15, 0.08, -0.97, 56, 131, 93],
    [0.16, -0.81, -0.49, -0.34, 0.50, -0.83, -0.19, 0.31, -0.96, 61, 117, 105],
    [0.08, -0.22, -1, -0.33, 0.16, -0.98, -0.17, 0.18, -1, 80, 98, 124],
]

/// A periodic cubic, so that the wrist does not jerk at the end of the glide.
private func sample(_ keys: [[Double]], _ phase: Double) -> [Double] {
    let t = phase * 8 / (2 * .pi), i = Int(floor(t)), u = t - Double(i)
    let a = keys[(i + 7) & 7], b = keys[i & 7], c = keys[(i + 1) & 7], d = keys[(i + 2) & 7]
    return b.indices.map { j -> Double in
        let m = (c[j] - a[j]) * 0.5, n = (d[j] - b[j]) * 0.5, step = c[j] - b[j]
        let cubic: Double = 3 * step - 2 * m - n + u * (m + n - 2 * step)
        return b[j] + u * (m + u * cubic)
    }
}

private let tiePalm = Rotation3.aroundX(0.78) * .aroundZ(.pi)

extension MotionPose {
    func water(_ s: HeroMotion) {
        let depth = s.depth, free = !(s.isAtPier || climb > 0 || air > 0 || s.isLoaded)
        var t = sample(surfaceStroke, stroke)
        if free && s.oars == nil {
            // Room for the fingers where the hands come together and at full stretch.
            let spread = 0.28 * smoothstep(-cos(stroke - 0.33), 0.76, 1) + 0.1 * smoothstep(cos(stroke + 0.22), 0.8, 1)
            t[3] += spread
            t[6] += spread
        }
        let pull = (1 - cos(stroke)) * 0.5, shallow = 1 - smoothstep(depth, 0.87, 1.48)
        let tilt = mix(mix(12 + 4 * pull + 24 * shallow, 74 - 16 * pull, drive), 13, approaching)
        torso(tilt, 0.9 * sin(stroke))
        body.neck.pitch(15 - 0.475 * tilt)
        body.head.pitch(mix(9, 1, drive) + 5 * pull)
        // The palms press back in the pull and turn in for the way forward, just below the surface.
        let sweep = free && s.oars == nil ? drive * (1 - approaching) : 0
        surfaceLimbs(t, tilt, pull, shallow: shallow, sweep: sweep)

        var w = 0.0, onKnot = 0.0, target = Triple()
        if free, let dive = s.dive, dive.blend.isFinite, dive.pitch.isFinite {
            w = clamp(dive.blend)
            if w > 0 { underwater(w, clamp(dive.pitch, -0.65, 0.75), pull) }
        }
        if let knot = s.anchor, w > 0, swim == 1, s.oars == nil {
            target = body.home.point(Triple(knot.point))
            // He commits only within reach, with room for the swell and his own error.
            let near = 1 - smoothstep(hypot(target.x - 0.2, target.z + 0.37), 0.05, 0.22), level = 1 - smoothstep(abs(target.y + 1.12), 0.16, 0.36)
            onKnot = clamp(knot.weight) * smoothstep(w, 0.9, 1) * near * level
        }
        let extend = sweep * swim * (0.91 - 0.24 * pull) * (1 - smoothstep(onKnot, 0, 0.26))
        if extend > 0 {
            isSpreading = true
            for i in fingers.indices {
                fingers[i].saved = fingers[i].joint.turn
                fingers[i].joint.turn = fingers[i].joint.turn.slerp(to: fingers[i].open, extend)
            }
        }
        let reach = onKnot > 0 ? tipDown(onKnot) : 0
        body.blend(swim)
        root.refresh()
        // While the walk returns in shallow water the hands pass the thighs. Keep them out of the tunic.
        if sweep > 0 && swim < 1 && w == 0 {
            let pass = sweep * smoothstep(swim, 0, 0.24) * (1 - smoothstep(swim, 0.38, 0.82))
            for side in body.sides {
                let gap = body.point(side.hand) - body.point(side.thigh), near = 1 - smoothstep(abs(gap.z), 0.16, 0.33)
                let angle = clamp((0.226 - side.sign * gap.x) * 108, 0, 10)
                if near * angle > 0 { body.offset(side.arm, .back, side.sign * angle * pass * near) }
            }
        }
        // The physics lowers him by 1.24 m. The visual group makes up for the real height of the head as the trunk leans.
        let head = body.point(body.head).y, hips = body.point(body.hips).y
        let eyes: Double = min(Motion.waterline, depth) + 0.05 + drive * 0.034 + 0.044 * pull + (0.085 - 0.048 * drive) * shallow
        var drop = (eyes - head) * swim
        if w > 0 { drop = mix(drop, (0.79 - 0.06 * pull * drive - hips) * swim, w) }
        if reach > 0 { drop = mix(drop, target.y + 1.04 - hips, reach) }
        // In the shallows the heels are drawn up instead of going into the bed.
        if depth < 1.57 { drop = max(drop, -depth - root.position.y - soleClearance()) }
        visual.position.y += drop
        visual.position.z += mix(mix(0.12 * drive, 0.085, w) * swim, 0.027, reach)
        if onKnot > 0.26 { tieLine(onKnot, target) }
    }

    private func surfaceLimbs(_ t: [Double], _ tilt: Double, _ pull: Double, shallow: Double, sweep: Double) {
        let out = sin(stroke), press = cos(stroke), kick = smoothstep(-out, 0, 1)
        let dip = sweep * smoothstep(cos(stroke - 0.04), 0.34, 0.95)
        let turn = sweep * (0.21 + 1.12 * smoothstep(cos(stroke - 0.77), -0.95, 0.42))
        // At a pier he paddles with the elbows in and the knees below the hips, clear of the piles.
        func part(_ i: Int, _ rest: Double, _ tuck: Double) -> Double { mix(mix(rest, t[i], drive), tuck, approaching) }
        for side in body.sides {
            let s = side.sign, k = s * sin(stroke - 0.52)
            side.shoulder.pitch(-tilt + 4, yaw: s * drive * (9 - 7 * pull), roll: s * drive * (8 - 7 * pull))
            side.arm.aim(s * part(0, 0.82 + 0.26 * out, 0.12), part(1, -0.13 + 0.06 * press, -0.95) - dip * 0.14,
                         part(2, -0.57 + 0.24 * out, 0.17), roll: -s * 0.63 * dip)
            side.fore.aim(s * part(3, 0.13 + 0.85 * out, -0.56), part(4, 0.5 - 0.14 * press, -0.78) - dip * 0.235,
                          part(5, -0.78, -0.61), roll: -s * 0.91 * turn)
            side.hand.aim(s * part(6, 0.02 + 0.69 * out, 0.05), part(7, -0.07 - 0.23 * press, -0.86), part(8, -1, -0.34), roll: -s * turn)
            let hip = part(9, mix(-34 + 16 * k, -56 + 4 * k, shallow), -12 + 5 * k).radians
            let bend = part(10, mix(51 + 12 * k, 83 + 3 * k, shallow), 68 + 6 * k)
            // In the shallows a straight shin would lift the whole head as it swings through.
            let knee = mix(bend, max(bend, 103), shallow * 4 * drive * (1 - drive)).radians
            side.thigh.aim(s * mix(0.13 + 0.08 * k, 0.05 + 0.17 * kick, drive), -cos(hip), sin(hip))
            side.calf.aim(s * mix(0.07 - 0.17 * k, -0.035 + 0.24 * kick, drive), -cos(knee), sin(knee))
            let ankle = mix(mix(60 + 18 * k, 2 + 5 * k, shallow), t[11], drive), yaw = s * kick * drive * 13
            side.foot.pitch(-ankle, yaw: yaw)
            side.toe.pitch(-ankle + 5, yaw: yaw)
        }
    }

    /// Blended with the surface before the whole swimmer is pitched, so that a steep dive cannot bend a knee backwards.
    private func underwater(_ weight: Double, _ angle: Double, _ pull: Double) {
        let surface = body.joints.map(\.goal), t = sample(submergedStroke, stroke)
        // A vertical dive drives him too, at no speed over ground.
        let effort = mix(drive, 1, 0.65 * smoothstep(abs(angle), 0.08, 0.7))
        let reach = 1 - pull, press = sin(stroke), tilt = mix(75, 89, effort) - effort * 6 * pull + 1.7 * press
        torso(tilt, 2.5 * press)
        body.neck.pitch(-0.68 * tilt)
        // The eyes go to the surface on the way up.
        body.head.pitch(-0.47 * tilt + 0.26 * angle * angle * 180 / .pi, yaw: -2 * press)
        let kick = smoothstep(sin(stroke - 2.25), -0.15, 1)
        for side in body.sides {
            let s = side.sign, scull = s * sin(stroke - 0.35)
            side.shoulder.pitch(-tilt + 4, yaw: s * effort * (3 + 10 * reach), roll: s * effort * (4 + 9 * reach))
            side.arm.aim(s * mix(0.64 + 0.12 * press, t[0], effort), mix(-0.44, t[1], effort), mix(-0.52, t[2], effort),
                         roll: -s * (0.18 + 0.78 * reach) * effort)
            let roll = -s * (s > 0 ? 1.53 : 1.08) * (0.38 + 0.62 * reach)
            side.fore.aim(s * mix(-0.25 + 0.35 * press, t[3], effort), mix(0.19, t[4], effort), mix(-0.81, t[5], effort), roll: roll * 0.84)
            side.hand.aim(s * mix(-0.18 + 0.38 * press, t[6], effort), mix(0.13 * scull, t[7], effort), mix(-0.86, t[8], effort), roll: roll)
            let hip = mix(65 + 10 * scull, t[9], effort).radians, knee = mix(111 + 12 * scull, t[10], effort).radians
            side.thigh.aim(s * mix(0.16, 0.02 + 0.13 * kick, effort), -cos(hip), sin(hip))
            side.calf.aim(s * mix(0.13, -0.015 + 0.235 * kick, effort), -cos(knee), sin(knee))
            let ankle = mix(118 + 13 * scull, t[11], effort), yaw = s * kick * effort * 15
            side.foot.pitch(-ankle, yaw: yaw)
            side.toe.pitch(-ankle - 8, yaw: yaw)
        }
        let whole = Rotation3.aroundX(-angle * weight), remain = 1 - weight
        for (j, before) in zip(body.joints, surface) {
            // The hands start their deeper sweep just before the trunk.
            let isArm = body.sides.contains { side in side.brace.contains { $0 === j } }
            j.goal = whole * j.goal.slerp(to: before, isArm ? remain * remain : remain)
        }
    }

    /// Head down over the knot. The left hand and the legs keep him there.
    private func tipDown(_ t: Double) -> Double {
        let weight = smoothstep(t, 0, 0.9), before = body.joints.map(\.goal), scull = sin(stroke), l = body.left, r = body.right
        torso(149, 0)
        body.neck.pitch(-119, roll: 8)
        body.head.pitch(-92, roll: 17)
        for side in body.sides {
            let s = side.sign, curl = s * sin(stroke - 0.4)
            side.shoulder.pitch(-142, yaw: s * 9, roll: s * 8)
            side.thigh.aim(s * 0.11, 0.56 + 0.065 * curl, 0.82)
            side.calf.aim(s * 0.14, 0.92, 0.35 + 0.09 * curl)
            side.foot.pitch(-169 - 6 * curl, yaw: s * 7)
            side.toe.pitch(-173 - 6 * curl, yaw: s * 7)
        }
        r.arm.aim(0.58, -0.62, -0.45, roll: -0.72)
        r.fore.aim(-0.37, -0.86, -0.36, roll: -1.38)
        r.hand.aim(-0.23, -0.84, -0.55, roll: -1.32)
        l.arm.aim(-0.85, 0.12 + 0.1 * scull, -0.16, roll: 1.35)
        l.fore.aim(-0.54, -0.57, -0.82, roll: 1.18)
        l.hand.aim(0.08 + 0.27 * scull, -0.46, -0.97, roll: 1.32)
        for (j, was) in zip(body.joints, before) { j.goal = j.goal.slerp(to: was, 1 - weight) }
        return weight
    }

    /// The right hand closes on the knot.
    private func tieLine(_ t: Double, _ knot: Triple) {
        let side = body.right, w = smoothstep(t, 0.26, 0.88), close = smoothstep(t, 0.67, 0.985)
        isTying = true
        for i in tieFingers.indices {
            tieFingers[i].saved = tieFingers[i].joint.turn
            tieFingers[i].joint.turn = tieFingers[i].joint.turn.slerp(to: tieFingers[i].open, close)
        }
        root.refresh()
        let p = body.point(side.arm), k = body.point(side.fore), upper = p.distance(to: k), lower = k.distance(to: body.point(side.hand))
        // From the wrist to the pad of the closed forefinger.
        var wrist = knot - tiePalm.turning(Triple(-0.002, 0.197, 0.071))
        let free = 1 - smoothstep(t, 0.66, 1)
        wrist.y = mix(wrist.y, p.y - (upper + lower) * 0.72, free)
        wrist.z += 0.04 * free
        let reach = wrist - p, axis = reach.unit, d = clamp(reach.length, abs(upper - lower) + 0.02, upper + lower - 0.004)
        wrist = p + axis * d
        let elbow = bentJoint(p, along: axis, d, upper, lower, pole: Triple(0.87, 0.1, 0.46))
        side.arm.aim(elbow - p, roll: -0.91)
        side.fore.aim(wrist - elbow, roll: -1.59)
        side.hand.goal = tiePalm
        side.shoulder.goal = body.turn(side.shoulder)
        for j in side.brace { j.goal = j.goal.slerp(to: body.turn(j), 1 - w) }
        body.setArm(side, 1)
    }
}
