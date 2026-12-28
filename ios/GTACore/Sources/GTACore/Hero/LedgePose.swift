// The part of src/traversal-pose.ts for edges: hauling himself onto a pier, a boat or a stone, and the running vault.
import Foundation

extension MotionPose {
    /// The palms carry him during the haul, each arm with its own length and on the edge as it moves.
    private func plant(_ side: Limb, _ ledgeY: Double, _ ledgeZ: Double, _ weight: Double, reachOut: Double) {
        let s = side.sign, p = body.point(side.arm), k = body.point(side.fore)
        let upper = p.distance(to: k), lower = k.distance(to: body.point(side.hand))
        let gather = 1 - smoothstep(climb, 0.115, 0.185), lift = 0.172 * smoothstep(climb, 0.639, 0.73)
        let y: Double = ledgeY + 0.046 + 0.076 * gather - 0.47 * (1 - smoothstep(climb, 0.02, 0.138)) + lift
        var wrist = Triple(s * (0.256 + 0.24 * reachOut), y, -ledgeZ + 0.014 + 0.224 * gather)
        let reach = wrist - p, axis = reach.unit
        // Near full stretch the elbow turns very fast, so the last centimetres come in slowly.
        let range = max(reach.length, abs(upper - lower) + 0.073), limit = upper + lower - 0.012, slack = 0.067, start = limit - slack
        let length = range <= start ? range : limit - slack * exp((start - range) / slack)
        wrist = p + axis * length
        let elbow = bentJoint(p, along: axis, length, upper, lower, pole: Triple(s * 0.86, -0.53, 0.62))
        side.arm.aim(elbow - p)
        side.fore.reach(wrist - elbow)
        side.hand.aim(s * 0.07, -0.04, -1)
        side.hand.goal = .aroundZ(s * 1.42) * side.hand.goal
        body.setArm(side, weight)
    }

    /// Reach, pull, plant a foot, stand.
    func mantle(_ ledgeY: Double, _ ledgeZ: Double, stone: Double, depth: Double) {
        let t = climb, dry: Double = stone > 0 ? 1 : 0
        let pull = smoothstep(t, 0.13, 0.46), press = smoothstep(t, 0.38, 0.62)
        let kneeUp = smoothstep(t, 0.49, 0.62), transfer = smoothstep(t, 0.6, 0.84)
        let rail = stone > 0 ? 0 : smoothstep(root.position.y + ledgeY, 0.71, 1.16)
        // On land both feet push against the ground, the one behind a little longer.
        let plantFront = dry * (1 - smoothstep(t, 0.375, 0.63)), plantRear = dry * (1 - smoothstep(t, 0.46, 0.67))
        let stoop = stone > 0 ? (1 - smoothstep(stone, 0.75, 1.37)) * (1 - smoothstep(t, 0.395, 0.68)) : 0
        let weight = smoothstep(t, 0, 0.18 + 0.103 * rail) * (1 - smoothstep(t, 0.83, 1))
        let lock = smoothstep(t, 0, 0.142 + 0.04 * rail) * (1 - smoothstep(t, 0.641, 0.792))
        let rise = smoothstep(t, 0.8, 1)
        // A swimmer has no foothold: first the hands take the load, then he presses up and the legs trail.
        let wet = stone > 0 ? 0 : smoothstep(depth, Motion.swimEnd, Motion.waterline)
        let haul = smoothstep(t, 0.27, 0.65)
        let kick = wet * smoothstep(t, 0.155, 0.387) * (1 - smoothstep(t, 0.425, 0.712))
        // The chin stays clear of the edge as the shoulders come over it.
        let back = wet * smoothstep(t, 0.294, 0.414) * (1 - smoothstep(t, 0.465, 0.652))
        let crest = wet * smoothstep(t, 0.415, 0.575) * (1 - smoothstep(t, 0.635, 0.77))
        let height = mix(-0.704 + 0.58 * pull + 0.375 * press, -0.704 + 0.955 * haul * (0.58 + 0.42 * haul), wet)
        let py = max(height + 0.375 * transfer + 0.293 * rise, min(0.23, 0.81 + 0.008 * dry - 0.48 * wet - ledgeY))
        let away: Double = 0.432 + 0.076 * kick + 0.136 * back - 0.064 * plantFront - 0.244 * smoothstep(t, 0.558, 0.735)
            - 0.274 * smoothstep(t, 0.68, 0.85)
        let pz = mix(away, ledgeZ, rise)
        let bow: Double = 14 + 3 * kick + 7 * back + 24 * stoop + 17 * pull
        let lean: Double = bow + 34 * press + 7 * kneeUp - 25 * transfer - 43 * rise
        root.refresh()
        let hips = body.point(body.hips), lift = ledgeY + py - hips.y
        let clearKnee = 0.022 * dry * smoothstep(t, 0.61, 0.69) * (1 - smoothstep(t, 0.724, 0.82))
        let clearLip = 0.066 * wet * smoothstep(t, 0.605, 0.7) * (1 - smoothstep(t, 0.816, 0.865))
        visual.position.y += lift * (stone > 0 && lift < 0 ? weight * weight : weight) + clearKnee + clearLip
        visual.position.z += (pz - ledgeZ - hips.z) * weight
        torso(lean, 4 * press - 5 * transfer + 7 * crest)
        body.neck.pitch(9 - 0.63 * lean)
        body.head.pitch(6 - 0.43 * lean - 12 * press + 13 * transfer)
        // Once the right knee is over the edge that hand goes around the outside of the tunic.
        let release = wet * smoothstep(t, 0.63, 0.701) * (1 - smoothstep(t, 0.715, 0.829))
        for side in body.sides {
            let s = side.sign, first = s > 0, out = first ? release : 0
            side.shoulder.pitch(-lean, yaw: s * 8, roll: s * (17 - 12 * pull))
            side.arm.aim(s * (0.5 + 0.67 * out), -0.82, 0.25 - 0.55 * rise)
            side.fore.aim(s * (0.25 + 0.7 * out), -0.75, -0.56)
            side.hand.aim(s * 0.11, -0.81, -0.48)
            let hip, knee, ankle, spread: Double
            if first {
                hip = (9 + 14 * kick + 15 * crest + 8 * plantFront + 17 * pull + 48 * kneeUp - 22 * transfer - 41 * rise).radians
                let flex = shin(py, hip, above: 0.109 + 0.022 * smoothstep(t, 0.83, 0.875))
                knee = mix((38 + 7 * kick + 12 * plantFront + 24 * press).radians, flex, smoothstep(t, 0.5, 0.68))
                ankle = -28 - 12 * kick + 27 * plantFront + 33 * smoothstep(t, 0.575, 0.744)
                spread = 0.07 + 0.23 * press * (1 - rise) + 0.41 * crest
            } else {
                hip = (-8 - 12 * kick + 12 * plantRear - 15 * pull + 14 * transfer + 18 * rise).radians
                let flex = shin(py, hip, above: 0.222)
                knee = mix((32 + 17 * kick + 16 * plantRear + 15 * press + 9 * transfer).radians, flex, smoothstep(t, 0.64, 0.8))
                ankle = -32 - 17 * kick + 29 * plantRear + 39 * smoothstep(t, 0.72, 0.86)
                spread = 0.07 + 0.08 * press * (1 - rise) + 0.06 * kick
            }
            side.thigh.aim(s * spread, -cos(hip), -sin(hip))
            side.calf.aim(-s * 0.07, -cos(knee), sin(knee))
            side.foot.pitch(ankle)
            side.toe.pitch(ankle + 3)
        }
        body.blend(weight)
        if lock > 0 {
            root.refresh()
            for side in body.sides { plant(side, ledgeY, ledgeZ, lock, reachOut: side.sign > 0 ? release : 0) }
        }
    }
    /// Angle of a shin that puts the sole on the edge, `above` which the ankle ends.
    private func shin(_ hips: Double, _ thigh: Double, above: Double) -> Double {
        acos(clamp((hips - 0.41 * cos(thigh) - above) / 0.42, 0.04, 0.97))
    }

    /// Both legs fold away from the arm that carries him, and that wrist stays in one place.
    func vault(_ v: HeroMotion.Vault) {
        let s = v.side, t = v.phase, swings = stepsDown
        let load = (swings ? glide(t, 0, 0.25) : smoothstep(t, 0, 0.185)) * (1 - smoothstep(t, 0.54, 0.925)), tuck = smoothstep(t, 0, 0.245) * (1 - smoothstep(t, 0.64, 0.945))
        let turn = smoothstep(t, 0.24, 0.68)
        root.refresh()
        let hips = body.point(body.hips).y
        let crest = v.point.y + 0.44 + 0.041 * smoothstep(v.offset, -0.55, -0.175) + 0.15 * smoothstep(v.offset, -0.24, 0.39)
        var rise = mix(v.hip - 0.925, crest - root.position.y - hips, load)
        if swings {
            // His hips go over the stone in one arc, from where he stood to where he lands, and are highest a little after the middle.
            // He pushes off for a moment: at their full speed in one picture, they would leave the robe behind.
            let up = t / 0.55, soft = 0.1, isRising = t < 0.55, left = isRising ? 1 - (up - soft * (1 - exp(-up / soft))) / (1 - soft) : (t - 0.55) / 0.45
            let ground = isRising ? footing : v.landing ?? footing
            rise = mix(v.point.y + 0.55, ground + hips, left * left) - root.position.y - hips
        }
        visual.position += Triple(-s * 0.071 * load, rise, 0.045 * load)
        body.hips.pitch(-25, yaw: -s * 7, roll: -s * 33)
        body.spine.pitch(-47, yaw: -s * 7, roll: -s * 49)
        body.mid.pitch(-67, yaw: -s * 4, roll: -s * 58)
        body.chest.pitch(-72, yaw: s * 4, roll: -s * 66)
        body.neck.pitch(-37, yaw: s * 4, roll: -s * 32)
        body.head.pitch(-12, yaw: s * 2, roll: -s * 17)
        var shares: [ObjectIdentifier: Double] = [:]
        for side in body.sides {
            let h = side.sign, brace = h == s, first: Double = brace ? 0 : 1
            side.shoulder.pitch(-73, roll: -s * 66)
            side.arm.aim(h * (brace ? 0.53 : 0.76), brace ? -0.81 : 0.08, brace ? -0.33 : -0.39)
            side.fore.aim(h * 0.24, brace ? 0.26 : -0.22, -0.78)
            side.hand.aim(h * 0.09, brace ? 0.25 : -0.45, -0.67)
            // The free leg goes first, the one beside the arm follows, and each shin folds for longer than its thigh.
            let late = 0.03 * (1 - first), opens = 1 - smoothstep(t, 0.66 - first * 0.04, 0.96 - first * 0.04)
            let thigh = swings ? glide(t, late, 0.36 - first * 0.08) * opens : tuck, shin = swings ? glide(t, late, 0.42 - first * 0.1) * opens : tuck
            let hip = (49 + first * 26 + thigh * 17 - turn * 10).radians, knee = (88 - first * 20 + shin * 12 - turn * 15).radians
            side.thigh.aim(-s * (0.35 + first * 0.24), -cos(hip), -sin(hip))
            side.calf.aim(-s * (0.32 + first * 0.16), -cos(knee), sin(knee))
            side.foot.pitch(-25 + first * 14, yaw: -s * 12)
            side.toe.pitch(-21 + first * 14, yaw: -s * 12)
            for j in side.leg { shares[ObjectIdentifier(j)] = j === side.thigh ? thigh : shin }
        }
        if swings { body.blend { shares[ObjectIdentifier($0)] ?? load } } else { body.blend(max(tuck, load)) }
        guard v.weight > 0 else { return }
        let side = s == 1 ? body.right : body.left
        root.refresh()
        side.shoulder.goal = body.turn(side.shoulder)
        let p = body.point(side.arm), k = body.point(side.fore), upper = p.distance(to: k), lower = k.distance(to: body.point(side.hand))
        var wrist = body.home.point(Triple(v.point))
        wrist.y += 0.065 + 0.16 * (1 - v.weight) * (1 - v.weight)
        wrist.z += 0.012
        let reach = wrist - p, axis = reach.unit, range = clamp(reach.length, abs(upper - lower) + 0.04, upper + lower - 0.006)
        wrist = p + axis * range
        let elbow = bentJoint(p, along: axis, range, upper, lower, pole: Triple(s * 0.92, -0.12, 0.52))
        side.arm.aim(elbow - p)
        side.fore.reach(wrist - elbow)
        side.hand.aim(s * 0.04, -0.035, -1)
        side.hand.goal = .aroundZ(s * 1.42) * side.hand.goal
        body.setArm(side, v.weight)
    }

    /// From 0 to 1 at an even speed between a soft beginning and a soft end. A smoothstep is half as fast again in its middle.
    private func glide(_ t: Double, _ from: Double, _ to: Double) -> Double {
        let u = clamp((t - from) / (to - from)), soft = 0.3, speed = 1 / (1 - soft)
        if u < soft { return speed * u * u / (2 * soft) }
        return u > 1 - soft ? 1 - speed * (1 - u) * (1 - u) / (2 * soft) : speed * (u - soft / 2)
    }
}
