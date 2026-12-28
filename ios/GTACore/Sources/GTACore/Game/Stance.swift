// What his body has to show in a frame, gathered from everything he is doing, and what then follows his hands.
import Foundation

extension GameSimulation {
    /// Gives him the body of the private model. Without one he still walks, and the picture shows no hero. With `walks` he goes as a
    /// person was recorded.
    @discardableResult
    public func wear(_ model: SkinnedModel, walks: WalkLibrary? = nil) -> Bool {
        body = HeroBody(model, bearing: .command, hasWeight: true, walks: walks, manner: .upright) { [unowned self] in self.shoeFloor($0, $1) }
        tunic = body == nil ? nil : HeroTunic(model)
        skipping.hand = { [unowned self] in self.body?.stoneHand(at: $0) }
        return body != nil
    }

    /// The folds of his tunic over the saddle, for the picture. Empty on foot.
    public var folds: [HeroTunic.Fold] {
        guard let tunic, let rider = animals?.rider, !joints.isEmpty else { return [] }
        let place = Mat4.translation(Float3(Float(hero.pos.x), Float(motion.y), Float(hero.pos.z))) * Mat4.rotationY(-Float(hero.heading))
        return tunic.drape(joints, place, over: rider)
    }

    /// After he and everything around him has moved.
    func animate(_ dt: Double) {
        shove.age += dt
        if let body {
            joints = body.pose(dt, stance(dt))
            (walkTime, walkWeight) = (body.walkTime, body.walkWeight)
        } else {
            let walking = pace > 0.06 && !motion.airborne
            walkWeight = mix(walkWeight, walking ? 1 : 0, 1 - exp(-12 * dt))
            if walking { walkTime += dt * cadence(pace) }
        }
        // Things in his hands follow the hands of this frame.
        objects?.hands.follow(dt, hero, feet: motion.y, hand: body?.points.grip, wet: motion.swimming || motion.climbing)
        handwork?.update(dt, hero, feet: motion.y, palms: body?.points.grip)
    }

    func stance(_ dt: Double) -> HeroPoseState {
        var s = HeroPoseState()
        let onBoard = ride?.isActive == true, isRiding = animals?.trip.isActive == true, wet = motion.inMotion
        s.position = Point3(hero.pos, y: motion.y)
        s.heading = hero.heading
        s.strideRate = cruise.isActive ? max(1, pace / Self.walkSpeed) : 1
        s.isClimbing = motion.climbing || roofs.ascent.isActive && !roofs.ascent.isApproaching
        s.isInviting = animals?.care.isGesturing == true || missions.phase == .line && (missions.line?.ref == "Marcos 1:17" || (calling?.framed?.age ?? 9) < 2.6)

        // His face, towards those he calls.
        let speaks = missions.phase == .line && missions.line?.ref == "Marcos 1:17" || (calling?.framed?.age ?? 9) < 2.6 && missions.phase == .line
        if speaks { s.speech = Face.murmur(time) }
        if missions.phase == .line || speaks {
            let near = calling?.friends.min { distance($0.pos, hero.pos) < distance($1.pos, hero.pos) }
            s.gaze = near.flatMap { distance($0.pos, hero.pos) < 24 ? Point3($0.pos, y: $0.y + 1.6) : nil }
        }
        s.wind = climate.air.onCloth(time, hero.pos)

        // His hands.
        if !wet && !s.isClimbing, let load = hold { (s.held, s.heldRadius) = load }
        s.release = handwork?.release(in: dt) ?? objects?.hands.followThroughPhase
        if !motion.airborne && !motion.climbing {
            if let wrists = ride?.wrists ?? rig?.wrists, onBoard {
                // From the oars to the sheets while the yard goes up.
                let trim = ease(((ride?.pilot.hoist ?? 0) - 0.025) / 0.295)
                s.gesture = HandGesture(reach: mix(0.52, 0.45, trim), lift: mix(0.25, 0.26, trim), oars: wrists)
            } else if let wrists = region?.yards?.wrists(hero.pos, hero.heading), !onBoard {
                s.gesture = HandGesture(reach: 0.67, lift: 0.39, oars: wrists)
            } else if let net = fishing?.gesture { s.gesture = HandGesture(reach: net.reach, lift: net.lift) }
        }

        if !wet && !s.isClimbing {
            s.care = care.pose(hero, y: motion.y) ?? gestures.hold(hero, y: motion.y)
            s.grounded = ease(gestures.seat)
        }
        if let at = s.care?.gaze, s.gaze == nil { s.gaze = at }

        s.motion = motion.pose
        s.motion.speed = pace
        s.motion.isLoaded = carrying
        s.motion.bump = shove.power * max(0, 1 - shove.age / 0.5)
        s.motion.seat = rest.pose.map { .init(weight: $0.weight, surface: $0.surface, inset: $0.inset, isPadded: $0.padded) }
        if let p = bed?.pose { s.motion.seat = .init(weight: p.weight, surface: p.surface, inset: p.inset, isPadded: p.padded) }
        s.lying = bed?.lying
        if let ride, ride.isPlaced, let b = ride.berth {
            if b.sit > 0 { s.motion.seat = .init(weight: b.sit, surface: b.seat, inset: 0.457) }
            (s.repose, s.isAsleep, s.slope) = (b.lie, b.sleeps, ride.pose.pitch * cos(b.facing))
        }
        s.motion.roof = roofs.ascent.pose.map(Self.rungs)

        let mayTurn = !isAboveStreet && !isRiding && !rest.isActive && !gestures.isSeated && bed?.isActive != true && !wet && !motion.wet && !onBoard
        s.courtesy = mayTurn ? talk.courtesy : nil
        s.handsAreTaken = s.held != nil || s.care != nil || s.grounded > 0 || s.gesture != nil || animals?.care.isGesturing == true || animals?.petting != nil || draw.hands != nil
        s.skipping = skipping.armTime
        s.job = life.job
        s.isBusy = isRiding || s.grounded > 0 || missions.phase == .line || onBoard || wet || carrying || s.gesture != nil || animals?.care.isGesturing == true
        s.rider = animals?.rider
        s.petting = carrying || wet || motion.wet ? nil : animals?.petting
        if let (rig, weight) = draw.hands { s.well = Self.hold(rig, weight, isWalking: draw.guarding?.walking ?? false) }
        if let (rig, walking) = draw.guarding, distance(hero.pos, Vec2(rig.station.x, rig.station.z)) < 1.65 {
            s.kerb = WellGuard(spot: Self.spot(rig), floor: rig.frame.floor, isWalking: walking)
        }
        return s
    }

    /// A piece of the workshop or the jar of an order, otherwise the loose thing, held like the piece that is most like it.
    private var hold: (WorkKind, Double?)? {
        if let piece = handwork?.inHands { return (piece, nil) }
        guard let objects, let i = objects.hands.carried else { return nil }
        let thing = objects.items[i]
        let kind: WorkKind
        switch thing.kind {
        case .stone: kind = .yarn
        case .jar, .pitcher: kind = .jar
        default: kind = .basket
        }
        return (kind, thing.half.x)
    }

    private static func spot(_ rig: WellDraw.Rig) -> WellSpot {
        WellSpot(center: Point3(x: rig.station.x, y: rig.station.y, z: rig.station.z), turn: rig.station.rot, side: rig.side)
    }
    private static func hold(_ rig: WellDraw.Rig, _ weight: Double, isWalking: Bool) -> WellHold {
        let f = rig.frame
        return WellHold(spot: spot(rig), t: f.t, floor: f.floor, jar: f.jar, left: f.left, right: f.right, mouth: f.mouth,
                        leftGrip: f.leftGrip, rightGrip: f.rightGrip, jarTilt: 0, weight: weight, isWalking: isWalking)
    }

    private static func rungs(_ p: RoofPose) -> HeroMotion.Roof {
        func hand(_ c: RoofPose.Contact) -> HeroMotion.Roof.Contact { .init(c.point, weight: c.weight, hold: c.hold, post: 1 - c.rung) }
        func foot(_ c: RoofPose.Contact) -> HeroMotion.Roof.Contact { .init(c.point, weight: c.weight, hold: c.hold, bar: c.rung) }
        return .init(y: p.at.y, handL: hand(p.leftHand), handR: hand(p.rightHand), footL: foot(p.leftFoot), footR: foot(p.rightFoot),
                     blend: p.blend, lean: p.lean, sway: p.sway)
    }

    /// Where a sole rests: port of src/shoe-floor.ts. The body follows the smooth slope of the steps, the shoe stands on the step.
    func shoeFloor(_ x: Double, _ z: Double) -> Double {
        let y = motion.y
        if motion.inMotion || roofs.ascent.isActive || animals?.trip.isActive == true || ride?.isActive == true { return y }
        if motion.onLake { return waterHeight(x, z) }
        // Small patches on loose boulders, the whole foot at the masonry of a pier.
        let atPier = world.quay?.piers.contains { p in
            hero.pos.z > p.z - 1.2 && hero.pos.z < p.z + (p.masonry ?? 10) + 1.5 && abs(hero.pos.x - p.x) < p.half + 1.75
        } == true
        let rock = world.quay.map { atPier ? $0.footing(x, z) : $0.footing(x, z, ring: 0.014) } ?? -.infinity
        let base = max(world.physics.supportAt(x, z, feetY: y, grounded: true), world.deck(x, z) ?? -.infinity, min(y + 0.408, rock))
        let edge = 0.045
        for h in world.physics.homesNear(Vec2(x, z)) {
            let p = localPoint(h.plan, x, z), out = p.z - h.plan.d / 2
            if out < 0 || out > Double(h.steps.count) * stepRun + edge || abs(p.x - h.gate.x) > stepWidth / 2 { continue }
            let i = max(0, Int(((out - edge) / stepRun).rounded(.down)))
            guard i < h.steps.count else { continue }
            // The step holds the shoe up to its edge and lets go of it over a few centimetres.
            let k = clamp((out - Double(i + 1) * stepRun) / edge), rise = h.plan.y + h.steps[i].top - base
            return base + max(0, rise) * (1 - k * k * (3 - 2 * k))
        }
        return base
    }
}
