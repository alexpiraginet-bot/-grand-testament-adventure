// Port of src/traversal-pose.ts: the body in the water, in the air, over ledges and stones, on a bench and at the oars.
// Every weight comes from the controller, so a pause or a slow frame does not part the hands from the splash.
import Foundation

public struct HeroMotion {
    public struct Dive { public var blend, pitch: Double; public init(blend: Double, pitch: Double) { self.blend = blend; self.pitch = pitch } }
    public struct Impact { public var age, power: Double; public init(age: Double, power: Double) { self.age = age; self.power = power } }
    /// Bench: its height above the feet and how far behind them the hips go.
    public struct Seat {
        public var weight, surface, inset: Double, isPadded: Bool
        public init(weight: Double, surface: Double, inset: Double, isPadded: Bool = false) {
            self.weight = weight; self.surface = surface; self.inset = inset; self.isPadded = isPadded
        }
    }
    /// Running jump over a stone, as `vaultPose` of src/traversal-vault.ts gives it.
    public struct Vault {
        public var phase, weight: Double
        /// Hand on the stone: 1 right, -1 left.
        public var side: Double
        public var point: Point3
        /// Height of the hips above the feet, and how far the body is past the hand.
        public var hip, offset: Double
        /// Height of the ground on the other side. Nil: as high as where he jumped.
        public var landing: Double?
        /// Seconds until he stands there.
        public var left: Double
        public init(phase: Double, weight: Double, side: Double, point: Point3, hip: Double, offset: Double, landing: Double? = nil, left: Double = .infinity) {
            self.phase = phase; self.weight = weight; self.side = side; self.point = point; self.hip = hip; self.offset = offset; self.landing = landing; self.left = left
        }
    }

    /// On a ladder to a flat roof, as `RoofPose` of src/roof-ascent.ts. Contacts are points in the world.
    public struct Roof {
        public struct Contact {
            public var point: Point3
            /// How much the limb follows it, how firmly it rests there, and 1 on a rung or 0 on flat ground.
            public var weight, hold, bar: Double
            /// For a hand: 1 on the upright, 0 on a rung.
            public var post: Double
            public init(_ point: Point3, weight: Double, hold: Double, bar: Double = 1, post: Double = 0) {
                self.point = point; self.weight = weight; self.hold = hold; self.bar = bar; self.post = post
            }
        }
        /// Height of the feet of the figure.
        public var y: Double
        public var handL, handR, footL, footR: Contact
        public var blend: Double
        /// Forward lean in radians and sideways shift of the hips in metres.
        public var lean, sway: Double
        public init(y: Double, handL: Contact, handR: Contact, footL: Contact, footR: Contact, blend: Double, lean: Double, sway: Double) {
            self.y = y; self.handL = handL; self.handR = handR; self.footL = footL; self.footR = footR
            self.blend = blend; self.lean = lean; self.sway = sway
        }
    }

    public var speed = 0.0, isLoaded = false
    /// The speed that he is after, where somebody knows it. Otherwise it is guessed from how he gains speed.
    public var aim: Double?
    /// The heading that he turns to, where somebody knows it.
    public var goal: Double?
    public var swim = 0.0, stroke = 0.0, depth = 0.0
    /// 0…1 how far he bends over work in the water, and whether he looks up from it at somebody.
    public var stoop = 0.0, looksUp = false
    public var air = 0.0, vy = 0.0, land = 0.0, stumble = 0.0
    /// What pulls him down while he is in the air.
    public var gravity = Motion.gravity
    /// Shoulder brush with a passer-by, signed.
    public var bump = 0.0
    public var dive: Dive?
    /// Knot under water in the world, and how much the hand is on it.
    public var anchor: (point: Point3, weight: Double)?
    /// Left and right wrist in the frame of the hero, as `Oars.wrists`.
    public var oars: [Point3]?
    /// Height above what is below the feet.
    public var clearance: Double?
    /// Seconds until the feet reach what is really below them.
    func timeToGround(_ vy: Double) -> Double {
        guard let h = clearance, h.isFinite, vy < 0 else { return .infinity }
        return 2 * h / ((vy * vy + 2 * gravity * h).squareRoot() - vy)
    }
    public var impact: Impact?
    public var vault: Vault?
    public var roof: Roof?
    public var seat: Seat?
    public var isAtPier = false
    /// 0…1 over a ledge, which is `ledgeY` above and `ledgeZ` ahead of the feet. `stone` is its height on land, 0 at a pier.
    public var climb = 0.0, ledgeY: Double?, ledgeZ: Double?, stone = 0.0
    public init() {}
}

final class MotionPose {
    struct Finger { let joint: Joint, open: Rotation3; var saved = Rotation3() }
    /// What the hands held before the trunk moved.
    struct Hold { var start = Triple(), middle = Triple(), end = Triple(), upper = Rotation3(), lower = Rotation3(), palm = Rotation3() }

    let body: GoalBody
    let ladder: RoofLayer
    var root: Joint { body.rig.root }
    var visual: Joint { body.rig.visual }
    var fingers: [Finger] = [], tieFingers: [Finger] = []
    var isSpreading = false, isTying = false
    /// A great cloth hangs from his left shoulder.
    var wearsMantle = false
    /// People who go as they were recorded do not throw their arms out for a mere step down, as the original does.
    var stepsDown = false
    /// Before he jumps over a stone: how high his feet stood, and his legs in the last picture and in the one before it.
    private(set) var footing = 0.0
    private var stride: [(before: Rotation3, now: Rotation3)] = [], strideTime = 0.0, flown = 0.0
    /// His legs go from the stride into the vault, and not by way of a leap.
    private var vaults = false
    /// How much of his legs is the run again before he has come down from a stone.
    private var runsOn = 0.0
    private var holds = [Hold(), Hold()]
    private var origin = Triple(), isActive = false

    private(set) var swim = 0.0, air = 0.0, land = 0.0, bump = 0.0, climb = 0.0, seated = 0.0, roof = 0.0
    var stroke = 0.0, drive = 0.0, approaching = 0.0
    private var bracing = 0.0, restTime = 0.0, glance = 0.0, airSpeed = 0.0
    /// The leg in front: 1 right, -1 left, 0 not known yet.
    private var lead = 0.0, catchSide = 1.0, tripSide = 0.0
    private var isDescending = false, isPlunging = false
    private var kneeLoad = 0.0, lean = 0.0, twist = 0.0, roll = 0.0

    /// Before the first step of the walk.
    init?(_ rig: Rig) {
        guard let body = GoalBody(rig) else { return nil }
        self.body = body
        ladder = RoofLayer(body)
        // At rest every finger curls differently. For an open palm they follow the middle ray and keep their own roll.
        for side in body.sides {
            let ray = side.middleFinger.position.unit
            for digit in side.hand.joint.children where ["Index1", "Middle1", "Ring1", "Pinky1"].contains(where: { digit.name.hasSuffix("Hand" + $0) }) {
                var joint = digit
                for i in 0..<3 {
                    guard let tip = joint.children.first else { break }
                    let along = joint.turn.turning(tip.position).unit
                    fingers.append(Finger(joint: joint, open: Rotation3(from: along, to: i > 0 ? joint.position.unit : ray) * joint.turn))
                    joint = tip
                }
            }
        }
        for (name, curl) in [("Index", 38.0), ("Middle", 32), ("Ring", 29), ("Pinky", 27), ("Thumb", 7)] {
            if let j = body.right.finger(name) { tieFingers.append(Finger(joint: j, open: .aroundX(curl.radians) * j.turn)) }
        }
    }

    func restore() {
        guard isActive else { return }
        ladder.restore()
        if isSpreading { for f in fingers { f.joint.turn = f.saved } }
        if isTying { for f in tieFingers { f.joint.turn = f.saved } }
        isSpreading = false
        isTying = false
        visual.position = origin
        body.restore()
        isActive = false
    }

    func apply(_ dt: Double, _ s: HeroMotion) {
        restore()
        let lastAir = air, step = max(0, dt), depth = s.depth
        if s.vault == nil { rememberStride(step) } else {
            // Whoever stands somewhere else in one picture did not jump from there.
            if flown == 0, abs(root.position.y - footing) > 0.25 { footing = root.position.y }
            flown += step
        }
        swim = clamp(s.swim)
        air = clamp(s.air)
        climb = clamp(s.climb)
        if dt > 0 || air > 0 && lead == 0 { airSpeed = s.speed }
        let age = s.impact?.age ?? 0, power = clamp(s.impact?.power ?? 0)
        let react = s.impact != nil && !s.isLoaded ? 1 - 0.22 * smoothstep(airSpeed, 2.5, 5.2) : 0
        land = s.clearance == nil ? clamp(s.land) * (1 - swim) * (1 - air * 0.35) : 0
        if s.impact != nil {
            // Fold quickly as the feet take the load and stretch over the next step.
            let peak = power * (1.74 - 0.74 * power), sink = 0.073 + 0.041 * peak, end = 0.257 + 0.202 * peak
            let flex = 1 - pow(1 - clamp(age / sink), 2.5)
            land = peak * flex * (1 - smoothstep(age, sink, end)) * (1 - swim) * (1 - smoothstep(depth, 0.15, 0.61))
        }
        let trip = clamp(s.stumble) * (1 - swim) * (1 - air)
        if trip == 0 { tripSide = 0 }
        land = max(land, 0.41 * trip)
        bump = clamp(s.bump, -1, 1) * (1 - swim) * (1 - air)
        if bump == 0 || glance * bump < 0 { glance = 0 }
        if bump != 0 {
            glance.approach(bump, 11.5, step)
            glance = clamp(glance, -1.75 * abs(bump), 1.75 * abs(bump))
        }
        stroke = s.stroke
        // The feet break the surface well before the chest floats. The pose of the fall lasts through that gap.
        let sunk = -root.position.y
        if s.isLoaded || climb > 0 || depth < Motion.swimStart || sunk <= 0 || swim == 1 || s.vy >= 0 && swim == 0 { isPlunging = false }
        else if air > 0 || lastAir > 0 { isPlunging = true }
        if isPlunging {
            if swim == 0 { stroke = 0 }
            air = max(air, min(1 - swim, lastAir + step * 9.5))
            swim = mix(0.81 * smoothstep(sunk, 0.13, min(Motion.waterline, depth)), 1, swim)
        }
        if air == 0 { lead = 0; isDescending = false }
        // At contact the fall speed is 0 before the pose has faded. Without this the tuck of the highest point would return.
        if air > 0 && air < lastAir { isDescending = true }
        if s.vy > 0 { isDescending = false }
        if swim > 0 { approaching.approach(s.isAtPier ? 1 : 0, 17, step) } else { approaching = 0 }
        let target = climb > 0 || s.isAtPier ? 0 : smoothstep(s.speed, 0.1, 1.44)
        if swim > 0 { drive.approach(target, 5.7, step) } else { drive = target }
        row(step, s.oars)
        let rowing = kneeLoad > 0 && !s.isLoaded && swim == 0 && climb == 0 && bump == 0 && air < 1
        let free = !s.isLoaded && s.vault == nil && air == 0 && swim == 0 && climb == 0 && !rowing
        seated = 0
        if free, let seat = s.seat, (0.4...0.66).contains(seat.surface), (0.42...0.49).contains(seat.inset) { seated = clamp(seat.weight) }
        restTime = seated > 0 ? restTime + step : 0
        // At the edge of a pier he shortens the stride and sets the hips back, a hand's breadth for the knee in front.
        if climb >= 0.18 { bracing = 0 } else { bracing.approach(s.isAtPier ? 1 - swim : 0, 22, step) }
        let gather = bracing > 0.001 ? bracing * (1 - smoothstep(climb, 0.06, 0.18)) : 0
        roof = free && seated == 0 ? clamp(s.roof?.blend ?? 0) : 0
        guard air > 0 || swim > 0 || land > 0 || bump != 0 || climb > 0 || rowing || seated > 0 || gather > 0 || roof > 0 else { return }

        isActive = true
        origin = visual.position
        body.begin()
        if roof > 0, let pose = s.roof { ladder.apply(pose, roof); return }
        if seated > 0, let seat = s.seat { sit(seat, seated); root.refresh(); return }
        // A jump on deck lets go of the oars and eases back into the moving grips. What he carries follows the whole arc.
        let hold = swim > 0 || climb > 0 ? 0 : s.isLoaded ? 1 : rowing ? 1 - smoothstep(air, 0, 0.62) : 0
        if hold > 0 { rememberGrip() }
        if rowing { braceDeck() }
        vaults = stepsDown && (s.vault?.phase ?? 1) < 0.45 && strideTime > 0
        if vaults { swingOn() }
        if air > 0 { fall(s, depth, age, power) }
        if let v = s.vault { vault(v) }
        if gather > 0 {
            gatherFeet(gather)
            visual.position.z += 0.102 * gather
        }
        if swim > 0 { water(s) }
        if climb > 0 && climb < 1 {
            mantle(s.ledgeY ?? 1.8 * (1 - climb), s.ledgeZ ?? 0.42 - climb * climb, stone: s.stone, depth: depth)
            // As the arms leave the water each hand passes in front of its own shoulder.
            if s.isAtPier && climb < 0.2 {
                root.refresh()
                rememberGrip()
                if holds.contains(where: { abs($0.end.x) > 0.27 }) { maintainGrip(1, width: 0.27) }
            }
        } else if land > 0 || bump != 0 {
            if air > 0 || swim > 0 || rowing { root.refresh() }
            // The sandal in front settles while the heel behind is still in the air.
            if air > 0 && s.impact != nil && hold == 0 && swim == 0 && !rowing && power < 0.3 {
                visual.position.y -= clamp(soleClearance(), 0, 0.05) * (1 - smoothstep(power, 0.22, 0.3))
            }
            balance(react, age, power)
            if trip > 0 {
                if tripSide == 0 { tripSide = leadingLeg() }
                body.offset(body.spine, .right, -8 * trip)
                body.offset(body.chest, .up, tripSide * 6 * trip)
                body.offset(body.neck, .right, 5 * trip)
                if hold == 0 { for side in body.sides { body.offset(side.arm, .right, (side.sign == tripSide ? 19 : 9) * trip) } }
            }
        }
        if hold > 0 { maintainGrip(hold) }
        root.refresh()
    }

    private func rememberStride(_ dt: Double) {
        footing = root.position.y
        flown = 0
        guard dt > 0 else { return }
        let legs = body.sides.flatMap(\.leg)
        stride = legs.indices.map { (stride.isEmpty ? legs[$0].joint.turn : stride[$0].now, legs[$0].joint.turn) }
        strideTime = dt
    }

    /// His legs keep the swing that they had on the ground, for a moment.
    private func swingOn() {
        let time = 0.02, on = 1 + time * (1 - exp(-flown / time)) / strideTime
        for (j, s) in zip(body.sides.flatMap(\.leg), stride) { j.joint.turn = s.before.slerp(to: s.now, on).normalized }
    }

    private func leadingLeg() -> Double { body.point(body.right.calf).z < body.point(body.left.calf).z ? 1 : -1 }

    // MARK: - In the air

    private func fall(_ s: HeroMotion, _ depth: Double, _ age: Double, _ power: Double) {
        if lead == 0 { lead = leadingLeg() }
        // Over a stone the leg beside the free arm goes first, and he comes down on it. The other one is still folded then and goes on into the stride.
        if stepsDown, let v = s.vault, v.phase > 0.3 { lead = -v.side }
        runsOn = stepsDown && s.speed > 1 ? 1 - smoothstep(s.vault?.left ?? .infinity, 0.09, 0.148) : 0
        catchSide = lead
        let lands = s.impact != nil, down = lands ? 1.2 + 6.6 * power : 5
        let vy = isPlunging ? min(s.vy, -5 * smoothstep(-root.position.y, 0.015, 0.52)) : isDescending ? -down : s.vy
        let time = s.timeToGround(vy)
        let brace = lands ? 1 : (1 - smoothstep(depth, 0.3, 0.61)) * (1 - smoothstep(time, 0.009, 0.148))
        let rise = vy * vy / (2 * s.gravity)
        let low = s.clearance == nil && !lands ? 1 : 1 - smoothstep((s.clearance ?? 0) + rise, 0.23, 0.55)
        flight(vy, depth, brace, low, travel: airSpeed * (age - vy / s.gravity))
    }

    /// `low` is 1 on a short drop, `travel` how far he came since the edge of a step.
    private func flight(_ vy: Double, _ depth: Double, _ brace: Double, _ low: Double, travel: Double) {
        let run = smoothstep(airSpeed, 0.2, 4.5), rise = smoothstep(vy, -0.85, 4.5)
        let tuck = 1 - smoothstep(abs(vy), 0.4, 4.8), drop = smoothstep(-vy, 1.5, 7)
        // Over land the arms reach out for balance. Over the lake the toes point down and the legs come together.
        let deep = smoothstep(depth, 0.78, 1.42), enter = deep * smoothstep(-vy, 0.26, 4.9)
        let tilt: Double = 7 + 8 * tuck + 4 * rise + run * (5 * tuck + 7 * rise + 3 * drop) + brace * 11
        torso(tilt, lead * run * (8 * rise + 6 * tuck + drop))
        body.neck.pitch(8 - 6 * tuck - 4 * drop - 4 * run - 6 * brace)
        body.head.pitch(3 - 8 * drop - 5 * deep - 5 * brace)
        let step = brace * brace
        if step > 0 { body.hips.goal = body.hips.goal.slerp(to: body.turn(body.hips), step) }
        let stride = run * (1 - low) * smoothstep(-vy, 1.24, 3.76) * (1 - smoothstep(depth, 0.35, 0.8))
        for side in body.sides {
            let s = side.sign, first: Double = s == lead ? 1 : -1
            let split: Double = first * (0.25 + 0.75 * run) * (rise + 0.72 * tuck + 0.11 * drop)
            let hip: Double = (12 + 18 * tuck + 7 * rise + split * 27 - 6 * enter + first * 13 * stride).radians
            let knee: Double = (18 + 31 * tuck + 15 * rise - split * 21 - 6 * enter - first * 14 * stride).radians
            side.thigh.aim(s * (0.04 + 0.045 * tuck), -cos(hip), -sin(hip))
            side.calf.aim(-s * 0.04, -cos(knee), sin(knee))
            let ankle: Double = 4 - 13 * tuck - 16 * rise + split * 8 - 15 * enter + first * 9 * stride
            side.foot.pitch(ankle)
            side.toe.pitch(ankle + 3)
            side.shoulder.pitch(4 - 0.67 * tilt, yaw: -s * split * 10, roll: s * (4 + 4 * drop))
            if step > 0 { meetGround(side, step, low, travel) }
            if runsOn > 0 { for j in side.leg { j.goal = j.goal.slerp(to: body.turn(j), runsOn) } }
            let out: Double = 0.32 + 0.38 * tuck + 0.74 * drop + 0.15 * run - 0.1 * enter + 0.24 * brace
            let armZ: Double = 0.64 * split - 0.05 + 0.14 * drop + brace * (0.22 + 0.38 * first)
            side.arm.aim(s * out * (stepsDown ? 1 - 0.5 * low : 1), -0.82 + 0.26 * max(0, -split), armZ)
            let foreY: Double = -0.32 - 0.66 * split - 0.21 * enter - 0.15 * brace
            side.fore.aim(s * (0.14 + 0.22 * tuck + 0.37 * drop), foreY, -0.71 + 0.54 * split + 0.35 * first * brace)
            side.hand.aim(s * (0.04 + 0.23 * drop), -0.53 - 0.61 * split - 0.14 * enter, -0.73 + 0.57 * split)
        }
        guard vaults else { return body.blend(air) }
        let hips = body.hips.joint.turn
        body.blend { j in body.sides.contains { $0.leg.contains { $0 === j } } ? 0 : air }
        // His hips tilt with the trunk. The legs keep the swing they had: with the hips they would be thrown up behind him, twice as fast as in the run.
        let back = body.hips.joint.turn.inverse * hips
        for side in body.sides { side.thigh.joint.turn = (back * side.thigh.joint.turn).normalized }
    }

    /// The soles go to where foot placement put them before the upper body has finished.
    private func meetGround(_ side: Limb, _ step: Double, _ low: Double, _ travel: Double) {
        // On a short drop the heel behind can still be above the edge that he left.
        let z = body.point(side.foot).z, hold = 1 - smoothstep(travel - z, -0.055, 0.193)
        let place = step * (1 - low * smoothstep(z, 0.065, 0.19) * hold)
        for j in side.leg { j.goal = j.goal.slerp(to: body.turn(j), place) }
        // A long backswing would cut through the ground if only the two ends were blended.
        let heel: Double = 0.54 * step * low * hold * (1 - hold) * smoothstep(z, 0.325, 0.395)
        if heel > 0 {
            side.thigh.goal = .aroundX(heel) * side.thigh.goal
            side.calf.goal = .aroundX(-heel) * side.calf.goal
        }
    }

    func torso(_ tilt: Double, _ turn: Double) {
        body.hips.pitch(-tilt - 6, yaw: turn)
        body.spine.pitch(-tilt - 3, yaw: turn * 0.6)
        body.mid.pitch(-tilt, yaw: -turn * 0.5)
        body.chest.pitch(-tilt + 3, yaw: -turn)
    }

    /// The leg that is ahead while he flies comes down first.
    var landsWithLeft: Bool { (lead == 0 ? leadingLeg() : lead) == body.left.sign }

    func soleClearance() -> Double {
        var gap = Double.infinity
        for side in body.sides {
            let end = side.tip.map { body.home.point($0.world.position).y } ?? .infinity
            gap = min(gap, body.point(side.foot).y - 0.11, body.point(side.toe).y - 0.053, end - 0.05)
        }
        return gap
    }

    // MARK: - Legs under load

    /// Bends one leg so that the hip can be at `hip` and the ankle at `ankle`. The knee keeps its plane.
    private func fold(_ side: Limb, hip: Triple, ankle: Triple, pole: Triple) {
        let p = body.point(side.thigh), k = body.point(side.calf), f = body.point(side.foot)
        let reach = ankle - hip, d = max(0.001, reach.length)
        let knee = bentJoint(hip, along: reach.unit, d, k.distance(to: p), k.distance(to: f), pole: pole)
        side.thigh.swing(k - p, to: knee - hip)
        side.calf.swing(f - k, to: ankle - knee)
    }
    private func kneePlane(_ side: Limb, x: Double) -> Triple {
        let p = body.point(side.thigh), axis = (body.point(side.foot) - p).unit, pole = (body.point(side.calf) - p).across(axis)
        return pole.dot(pole) < 0.00001 ? Triple(x * side.sign, 0, -1) : pole
    }

    /// Brings hips and ankles closer. The soles stay where foot placement put them, with their slope.
    private func compress(_ drop: Double, back: Double? = nil, sit: Double = 0, heel: Double = 0) {
        let delta = Triple(0, -drop, back ?? 0.35 * drop)
        visual.position += delta
        body.holdAll()
        for side in body.sides {
            var ankle = body.point(side.foot), pole = kneePlane(side, x: 0.14)
            if sit > 0 { pole = pole.unit.mixed(with: Triple(0.18 * side.sign, 0.15, -1), sit) }
            if heel != 0 && side.sign < 0 {
                // On a high seat the left heel rises around the ball of its foot.
                let ball = body.point(side.toe), q = Rotation3.aroundX(-heel.radians)
                ankle = ball + q.turning(ankle - ball)
                side.foot.goal = q * side.foot.goal
            }
            fold(side, hip: body.point(side.thigh) + delta, ankle: ankle, pole: pole)
        }
        body.blend(1)
    }

    /// Shortens the step in front, so that the toes stay clear of the pile under water.
    private func gatherFeet(_ weight: Double) {
        var changed = false
        for side in body.sides {
            let shift = (-body.point(side.toe).z - 0.172) * weight
            if shift <= 0 { continue }
            if !changed { body.holdAll() }
            changed = true
            fold(side, hip: body.point(side.thigh), ankle: body.point(side.foot) + Triple(0, 0, shift), pole: kneePlane(side, x: 0.16))
        }
        if changed { body.blend(1) }
    }

    // MARK: - What the hands hold

    /// The layer of the hands owns the thing and the fingers. This keeps the wrists where it put them while the trunk moves.
    private func rememberGrip() {
        for (i, side) in body.sides.enumerated() {
            holds[i] = Hold(start: body.point(side.arm), middle: body.point(side.fore), end: body.point(side.hand),
                            upper: body.turn(side.arm), lower: body.turn(side.fore), palm: body.turn(side.hand))
        }
    }

    private func maintainGrip(_ weight: Double, width: Double = .infinity) {
        root.refresh()
        for (h, side) in zip(holds, body.sides) {
            let upper = h.start.distance(to: h.middle), lower = h.middle.distance(to: h.end), p = body.point(side.arm)
            side.shoulder.goal = body.turn(side.shoulder)
            var wrist = h.end
            wrist.x = clamp(wrist.x, -width, width)
            let reach = wrist - p, axis = reach.unit
            let d = clamp(reach.length, abs(upper - lower) + 0.001, upper + lower - 0.001)
            wrist = p + axis * d
            // The plane of the elbow moves along, also when the arm had not reached its full grip.
            let old = (h.end - h.start).unit
            var pole = (h.middle - h.start).across(old)
            pole = pole.dot(pole) < 0.000001 ? Triple(0.29 * side.sign, -0.61, 0.72) : Rotation3(from: old, to: axis).turning(pole)
            let elbow = bentJoint(p, along: axis, d, upper, lower, pole: pole)
            side.arm.goal = h.upper
            side.fore.goal = h.lower
            side.hand.goal = h.palm
            side.arm.swing(h.middle - h.start, to: elbow - p)
            side.fore.swing(h.end - h.middle, to: wrist - elbow)
            body.setArm(side, weight)
        }
    }

    // MARK: - Balance, bench and oars

    /// A reaction above the hips on top of the walk that goes on.
    private func balance(_ react: Double, _ age: Double, _ power: Double) {
        let b = body
        if land > 0 {
            compress((0.134 + 0.069 * react) * land)
            b.offset(b.spine, .right, -(13 + 23 * react) * land)
            b.offset(b.chest, .right, -(5 + 6 * react) * land)
            b.offset(b.neck, .right, (10 + 14 * react) * land)
            for side in b.sides {
                let s = side.sign
                if react == 0 {
                    b.offset(side.arm, .back, s * 18 * land)
                    b.offset(side.fore, .right, 17 * land)
                    continue
                }
                // The forearm across from the landing leg swings against it.
                side.shoulder.joint.refreshFromTop()
                side.shoulder.goal = b.turn(side.shoulder)
                let d = s * catchSide, pull = smoothstep(age, 0.018, 0.19), spread = smoothstep(power, 0.45, 0.87) * (1 - pull)
                // Under a mantle the left one stays beside him: behind him its elbow would come out through the cloth.
                let isHeld = wearsMantle && side === b.left
                side.arm.aim(s * (1 - 0.39 * pull + 0.39 * spread), -0.82, isHeld ? 0.1 : 0.25 + 0.4 * d + 0.25 * pull)
                side.fore.aim(s * (0.38 - 0.19 * pull + 0.13 * spread), -0.47 - 0.29 * pull, -0.71 + (isHeld ? 0 : 0.36 * d + 0.19 * pull))
                side.hand.aim(s * (0.17 - 0.1 * pull), -0.53 - 0.19 * pull, -0.73 + 0.13 * d + 0.22 * pull)
                b.setArm(side, min(1, air * smoothstep(power, 0.16, 0.36) + land * 1.61))
            }
        }
        if bump != 0 {
            b.offset(b.spine, .back, -7 * bump)
            b.offset(b.chest, .up, -10 * bump)
            b.offset(bump > 0 ? b.left.shoulder : b.right.shoulder, .back, -bump * 8)
            // The shoulder gives way first. Then he glances at the other one and nods.
            b.offset(b.neck, .back, 5 * bump)
            b.offset(b.neck, .up, 7 * glance)
            b.offset(b.head, .up, 10 * bump + 17 * glance)
            b.offset(b.head, .right, -8 * abs(glance))
        }
    }

    /// He rows standing. The mean of both oars loads the legs, their difference turns the shoulders.
    private func row(_ dt: Double, _ oars: [Point3]?) {
        guard oars != nil || kneeLoad != 0 else { return }
        var goal = (knee: 0.0, lean: 0.0, twist: 0.0, roll: 0.0)
        if let oars, oars.count == 2 {
            let l = oars[0], r = oars[1]
            let sweep = clamp((-0.67 - l.z - r.z) / 0.23, -1, 1), pull = clamp((l.y + r.y - 2.188) / 0.454)
            goal = (0.015 + 0.007 * sweep + 0.008 * pull, -2.3 - 8 * sweep, (l.z - r.z) * 35, (r.y - l.y) * 16)
        }
        kneeLoad.approach(goal.knee, 16, dt)
        lean.approach(goal.lean, 16, dt)
        twist.approach(goal.twist, 16, dt)
        roll.approach(goal.roll, 16, dt)
        if oars == nil && kneeLoad < 0.00008 { kneeLoad = 0; lean = 0; twist = 0; roll = 0 }
    }
    private func braceDeck() {
        let b = body
        compress(kneeLoad * (1 - air))
        b.offset(b.spine, .right, lean)
        b.offset(b.chest, .up, twist)
        b.offset(b.chest, .back, roll)
        b.offset(b.neck, .right, -0.76 * lean)
        b.offset(b.head, .up, -0.65 * twist)
        b.offset(b.head, .back, -0.64 * roll)
    }

    /// The hips go to the board while both feet stay. He reaches over the knees first; backwards the same curve stands him up.
    private func sit(_ seat: HeroMotion.Seat, _ w: Double) {
        let b = body, lean = 4 * w * (1 - w), hips = b.point(b.hips), tall = clamp((seat.surface - 0.45) / 0.19)
        // On higher seats the weight moves to the edge, which keeps both contacts.
        let pivot = smoothstep(tall, 0.12, 1)
        let height = seat.isPadded ? 0.176 : 0.194
        let depth: Double = (seat.isPadded ? 0.066 + 0.094 * tall : 0.077 + 0.11 * tall) - 0.014 * pivot
        let down = (hips.y - seat.surface - height - 0.007 * lean) * w
        compress(down, back: (seat.inset - hips.z - depth) * w, sit: w, heel: 17 * pivot * smoothstep(w, 0.15, 0.9))
        // A quiet breath goes on at rest.
        let tilt = (14 + 1.25 * sin(restTime * 1.58)) * w + 31 * lean
        b.offset(b.spine, .right, -0.78 * tilt)
        b.offset(b.chest, .right, -0.22 * tilt)
        b.offset(b.neck, .right, 0.66 * tilt)
        b.offset(b.head, .up, 5 * w * sin(restTime * 0.91) * smoothstep(restTime, 1.1, 3.2))
        root.refresh()
        for side in b.sides {
            let s = side.sign, p = b.point(side.arm), k = b.point(side.fore), upper = p.distance(to: k), lower = k.distance(to: b.point(side.hand))
            // Clear of the robe first, then to rest along the slope of the thigh.
            let hip = b.point(side.thigh), knee = b.point(side.calf), length = max(0.001, hip.distance(to: knee))
            let y = (knee.y - hip.y) / length, z = (knee.z - hip.z) / length
            var wrist = knee.mixed(with: hip, 0.475 + s * 0.037)
            wrist += Triple(s * (0.034 + 0.08 * lean), -z * 0.157, y * 0.157)
            let reach = wrist - p, axis = reach.unit, d = clamp(reach.length, abs(upper - lower) + 0.003, upper + lower - 0.007)
            wrist = p + axis * d
            let elbow = bentJoint(p, along: axis, d, upper, lower, pole: Triple(s * 0.65, -0.38, 0.85))
            side.shoulder.goal = b.turn(side.shoulder)
            side.arm.aim(elbow - p)
            side.fore.reach(wrist - elbow)
            side.hand.aim(Triple(-s * 0.16, y, z), roll: -s * 1.12)
            b.setArm(side, smoothstep(w, 0, 0.67))
        }
    }
}
