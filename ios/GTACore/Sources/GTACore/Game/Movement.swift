// How he moves in a frame: on foot, on the ladder, beside the well, on the donkey or with the boat, and what he meets there.
import Foundation

extension GameSimulation {
    // MARK: What he is free to do

    /// Nothing of the story is being said.
    var hasFreeHands: Bool { (missions.phase == .play || missions.phase == .done) && story?.isSpeaking != true }
    /// Nothing in his hands and nothing that he is in the middle of.
    var isIdle: Bool {
        hasFreeHands && ride?.isActive != true && !carrying && fishing?.isActive != true && !skipping.isBusy
            && !cruise.isActive && !care.isActive && (animals.map { !$0.trip.isActive && $0.care.walkSpeed == nil && !$0.care.isGesturing } ?? true)
    }
    /// On a ladder or on a roof. The street below neither blocks nor greets him.
    var isAboveStreet: Bool { ride?.isActive != true && animals?.trip.isActive != true && roofs.isAbove }
    /// On his feet in a street of the village, and idle.
    var isInStreet: Bool {
        isIdle && !roofs.isActive && !rest.isActive && bed?.isActive != true && !motion.wet && !motion.climbing && !isAboveStreet && world.deck(hero.pos.x, hero.pos.z) == nil
    }
    private var isSteppingOnRungs: Bool { roofs.ascent.isActive && !roofs.ascent.isApproaching }

    /// Lets go of whatever his hand on the stick or the jump ends. Returns whether he jumps.
    func prepare(_ dt: Double, _ input: GameInput) -> Bool {
        if rest.isActive && !isIdle && !(rest.isOwn && care.isActive) { rest.reset() }
        let jump = input.jump && hasFreeHands && !motion.climbing && !roofs.ascent.isActive
        let manual = jump || hypot(input.moveX, input.moveY) > 0.08, street = isInStreet, bond = animals?.bond
        if input.lookX != 0 || input.lookY != 0 { bond?.dismiss() }
        if manual && care.isActive { care.interrupt() }
        if manual { gestures.stop() } else if let g = input.gesture { gestures.ask(g) }
        draw.prepare(dt, allowed: street && motion.standing, manual: manual, jump: jump)
        bond?.prepare(dt, allowed: street && motion.standing && visit?.isActive != true && !draw.isBusy, manual: manual)
        visit?.prepare(dt, allowed: street && bond?.isActive != true, manual: manual)
        roofs.prepare(manual: manual, free: isIdle)
        reviewWalk(manual: manual, dt, looks: input.lookX != 0 || input.lookY != 0)
        // From the ground he stands up, and nothing more.
        return jump && !gestures.isSeated
    }

    /// One frame of his way. The first thing that holds him decides who moves him.
    func move(_ dt: Double, _ input: GameInput, jump: Bool, _ space: TravelSpace) {
        let before = hero.pos, turned = hero.heading, bond = animals?.bond
        var drive = Drive()
        if missions.phase != .intro {
            // The stick goes by the picture, also where the camera has stepped aside.
            let sight = yaw + detour.aside.x
            drive.x = sin(sight) * input.moveY + cos(sight) * input.moveX
            drive.z = -cos(sight) * input.moveY + sin(sight) * input.moveX
            drive.run = input.run
        }
        drive.jump = jump
        drive.loaded = carrying
        // Whom he leads by the hand sets the pace, unless he runs.
        drive.walkSpeed = animals?.care.walkSpeed ?? (care.led == nil || input.run ? nil : 1.15)
        let pilot: RoofRun.Pilot = { [unowned self] in self.motion.update($0, self.hero, $1, space) }
        if let trip = animals?.trip, trip.isActive {
            // The camera keeps still: turning it would bend a diagonal that he holds.
            trip.advance(dt, hero, .init(x: drive.x, z: drive.z, runs: input.run, brakes: jump, mayBackUp: input.moveY < -0.12))
            motion.reset(hero.pos, floor: trip.y, free: false)
        } else if ride?.isActive == true {
            sail(dt, input, jump: jump, space)
        } else if roofs.drive(dt, pilot) {
        } else if gestures.holdsFeet {
            // From the ground he rises first, whoever wants to lead him on.
            drive = Drive()
            drive.hasWeight = hasWeight
            pilot(dt, drive)
        } else if draw.isActive {
            pilot(dt, draw.advance(hero, y: motion.y, dt))
        } else if let bond, bond.isActive {
            pilot(dt, bond.advance(hero, dt))
        } else if care.leads {
            pilot(dt, care.drive(hero.pos))
            // Whoever stands before him on the way to somebody sick steps aside.
            pressing = care.heldUp(hero.pos) == nil ? 0 : pressing + dt
            if pressing >= 0.3, let way = care.heldUp(hero.pos) {
                pressing = 0
                _ = stage?.press(hero.pos, way)
                if let bump = people?.crowd.press(hero.pos, way.x, way.z, height: motion.y) { meet(bump) }
            }
        } else if cruise.isActive {
            stride(dt)
        } else if let bed, bed.isActive {
            pilot(dt, bed.guide(hero, motion, drive, dt))
            keepBed()
        } else if let visit, visit.isAssisted {
            pilot(dt, visit.drive(dt))
            follow(visit.facing, dt)
        } else {
            drive.hasWeight = hasWeight && drive.walkSpeed == nil
            round(&drive, dt)
            pilot(dt, rest.guide(hero, motion, drive, dt))
            press(dt, drive, from: before)
            bond?.releaseTurn(hero, from: turned, dt)
            draw.releaseTurn(hero, before: turned, dt)
        }
        saddleTilt = animals?.trip.cameraTilt(dt) ?? 0
        draw.afterMove(y: motion.y, hero.pos)
        roofs.follow(yaw: &yaw, pitch: &pitch, idle: lookIdle, dt)
        roofs.settle()

        // The real way of his feet: against a wall he does not walk in place.
        pace = distance(before, hero.pos) / dt
        if let ride, ride.isActive, !ride.isCrossing { pace = ride.deck.isActive ? ride.deck.speed : ride.isPlaced ? ride.berth?.pace ?? 0 : 0 }
        if isSteppingOnRungs || (animals?.trip.mount ?? 0) > 0 { pace = 0 }
        care.update(dt, hero: hero, y: motion.y, pace: pace)
        if let bond, bond.waiting != nil, pace < 0.08, isInStreet, motion.standing { bond.look(hero, dt) }
        if missions.phase == .line, pace < 0.06 {
            let goal = calling?.framed?.at ?? world.goals[missions.mission].at
            if distance(goal, hero.pos) > 0.1 { hero.heading += turnBetween(hero.heading, heading(from: hero.pos, to: goal)) * min(1, dt * 7) }
        }
        if let heading = skipping.heading, pace < 0.16, motion.standing { hero.heading += turnBetween(hero.heading, heading) * (1 - exp(-14 * dt)) }
    }

    private func round(_ drive: inout Drive, _ dt: Double) {
        guard motion.standing, !motion.wet, !motion.climbing, hasFreeHands, !isAboveStreet, !drive.jump, !rest.isActive else { rounding.reset(); return }
        let physics = world.physics, y = motion.y, home = physics.home(at: hero.pos)?.id
        let edge: (Double, Double) -> Bool = { [world] in !world.terrain.inside($0, $1, margin: Self.margin) || physics.home(at: Vec2($0, $1))?.id != home }
        // A basket in the gap is no reason to stand before the stall: his legs push it out of the way.
        let shoved = physics.shoves
        physics.shoves = true
        defer { physics.shoves = shoved }
        if let way = rounding.steer(Vec2(drive.x, drive.z), went: pace * dt, dt, from: hero.pos, walk: { p, v, far in
            physics.moveBody(p, dx: v.x * far, dz: v.z * far, feetY: y, grounded: true, other: edge)
        }) { (drive.x, drive.z) = (way.x, way.z) }
    }

    /// A basket or a tray lies against his legs.
    private var isAmongBaskets: Bool {
        let p = hero.pos, y = motion.y
        return world.physics.solids(at: p.x, p.z).contains { $0.isLight && $0.top > y + looseStep && $0.bottom < y + bodyHeight && contact(p.x, p.z, $0, bodyRadius + 0.03) != nil }
    }

    /// Behind the baskets there is room for him. Between a stall and a wall he would only come to stand in them.
    private func leadsOn(_ way: Vec2) -> Bool {
        let physics = world.physics, was = physics.shoves
        physics.shoves = true
        defer { physics.shoves = was }
        var p = hero.pos
        for _ in 0..<6 { p = physics.moveBody(p, dx: way.x * 0.2, dz: way.z * 0.2, feetY: motion.y, grounded: true) }
        return (p.x - hero.pos.x) * way.x + (p.z - hero.pos.z) * way.z > 0.85
    }

    /// Nobody holds him between a wall and a shoulder: whoever stands there gives way. Nor does a tray that came to lie in a corner: held, he has
    /// no speed left for `touch`, so he leans on it, harder every time, and on light things his legs go on.
    private func press(_ dt: Double, _ drive: Drive, from p: Vec2) {
        let wish = hypot(drive.x, drive.z)
        if shoving > 0 {
            shoving -= dt
            if shoving <= 0 { shoving = wish > 0.35 && isAmongBaskets && leadsOn(Vec2(drive.x / wish, drive.z / wish)) ? 0.1 : 0 }
            world.physics.shoves = shoving > 0
        }
        guard wish > 0.35, motion.standing, !motion.wet, hasFreeHands, !isAboveStreet, distance(p, hero.pos) < 0.5 * dt else {
            (pressing, leaning) = (0, 0)
            return
        }
        pressing += dt
        if shoving == 0, pressing > 0.13, isAmongBaskets, leadsOn(Vec2(drive.x / wish, drive.z / wish)) {
            shoving = 0.6
            world.physics.shoves = true
            objects?.touch(hero.pos, feet: motion.y, vx: drive.x / wish * 2, vz: drive.z / wish * 2)
        }
        if pressing < 0.4 { return }
        pressing = 0
        leaning = min(3.6, leaning + 1.2)
        objects?.touch(hero.pos, feet: motion.y, vx: drive.x / wish * leaning, vz: drive.z / wish * leaning)
        if leaning >= 3.6 { animals?.space.stepOver(hero.pos, drive.x / wish, drive.z / wish) }
        guard let crowd = people?.crowd else { return }
        if stage?.press(hero.pos, Vec2(drive.x / wish, drive.z / wish)) == true { return }
        if let bump = crowd.press(hero.pos, drive.x / wish, drive.z / wish, height: motion.y) { meet(bump) }
        // Nobody can step aside in a gap between two stalls. After three tries they turn their shoulders and he passes.
        if leaning >= 3.6 { crowd.squeeze(hero.pos, drive.x / wish, drive.z / wish) }
    }

    /// Behind the neighbour who shows him the way the camera turns by itself.
    private func follow(_ facing: Double?, _ dt: Double) {
        guard let facing, lookIdle > 0.65 else { return }
        let k = 1 - exp(-3.18 * dt)
        yaw += clamp(k * turnBetween(yaw, facing), -1.95 * dt, 1.95 * dt)
        pitch += (0.285 - pitch) * k * 0.45
    }

    // MARK: The world around him

    /// Ground, piers, walls, boats, animals and people, as the walking body meets them.
    func travel(_ playing: Bool) -> TravelSpace {
        let physics = world.physics, terrain = world.terrain, quay = world.quay, crowd = people?.crowd, motion = motion, objects = objects
        let world = world, region = region, ride = ride
        var space = TravelSpace { x, z, y, standing in
            max(physics.supportAt(x, z, feetY: y, grounded: standing), quay?.height(x, z) ?? -.infinity, world.deck(x, z) ?? -.infinity)
        }
        space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
        space.riser = { physics.riserAt($0, $1, feetY: $2) }
        space.wave = { [unowned self] in self.waterHeight($0, $1) }
        let edge: (Double, Double) -> Bool = { !terrain.inside($0, $1, margin: Self.margin) }
        if lakeHold != .no { space.carries = { [unowned self] in self.waterHeight($0, $1) } }
        let animals = animals, speaks = playing && hasFreeHands, stage = stage, tended = care.plan?.who
        space.move = { [unowned self] p, dx, dz, y, standing in
            if standing && motion.standing { objects?.touch(p, feet: y, vx: motion.vx, vz: motion.vz) }
            let herd = physics.isAboveStreet(p, y) ? nil : animals
            let feet = AnimalSpace.Feet(y: y, isStanding: standing, vy: motion.vy, speed: hypot(motion.vx, motion.vz), gravity: motion.gravity)
            let bend: (Vec2) -> Vec2 = { herd?.pass(p, dx: $0.x, dz: $0.z, feet) ?? $0 }
            let other: (Double, Double) -> Bool = { x, z in
                if edge(x, z) || herd?.space.blocks(x, z, from: p, feet) == true || region?.holds(x, z, from: p, feet: y, world.ports, ride) == true || stage?.blocks(x, z, from: p, but: tended) == true { return true }
                guard let quay else { return false }
                return quay.hull(x, z, from: p) || quay.height(x, z) > y + (standing ? bodyStep : 0.001) || quay.steep(x, z, from: p, limit: y + bodyStep)
            }
            guard let crowd else {
                let step = bend(Vec2(dx, dz))
                return physics.moveBody(p, dx: step.x, dz: step.z, feetY: y, grounded: standing, other: other)
            }
            let q = crowd.moveHero(physics, p, dx: dx, dz: dz, feetY: y, grounded: standing, bend: bend, other: other)
            if speaks && !motion.airborne && !motion.swimming && !crowd.isAbove(physics, q, y),
               let bump = crowd.brush(q, vx: motion.vx, vz: motion.vz, feetY: y, clear: { physics.clearLine($0, $1) }) {
                self.meet(bump)
                self.brushed = (cos(self.yaw - atan2(motion.vx, -motion.vz)) < 0 ? 1 : -1) * bump.side * bump.strength
                self.shove = (bump.side * bump.strength, 0)
            }
            return q
        }
        let walls = world.walls
        space.climbEnd = { [unowned self] grip in
            let boat = grip.vessel ?? Fleet.skiff
            guard grip.boat, ride?.takeHelm(boat) == true else { return }
            self.life.say(boat == Fleet.skiff ? "Você está a bordo." : "Você assumiu o leme. Use o movimento para pilotar.", 2.6)
            self.focus = nil
        }
        func busy(_ x: Double, _ z: Double, _ r: Double) -> Bool { edge(x, z) || crowd?.occupied(x, z, radius: r) == true }
        func onWall(_ x: Double, _ z: Double) -> Bool { busy(x, z, 0.33) || world.deck(x, z) != nil || quay?.occupied(x, z) == true }
        space.ledge = { p, y, heading, drive, speed in
            if y < 0.04 || motion.onLake, let boat = ride?.ledge(p, heading, within: 1.64) { return boat.grip }
            if y < 0.2, let grip = quay?.ledge(p, y, heading, busy: { busy($0, $1, 0.31) || physics.blocked($0, $1) }) { return grip }
            if y < 0.04, world.deck(p.x, p.z) == nil, let port = world.ports.first(where: { $0.isNear(p.x, p.z) }),
               let hold = port.dock.hold(p, y, heading, 1.64, raised: ride?.landed != port, deck: { port.deck($0, $1) }, busy: { busy($0, $1, 0.31) || physics.blocked($0, $1) }) { return hold.grip }
            if let stone = walls.ledge(physics, p, y, heading, drive, speed, busy: onWall) { return stone }
            guard y < 0.04 || motion.onLake else { return nil }
            return ride?.wayAboard(p) { q, boat in
                !edge(q.x, q.z) && !physics.blocked(q.x, q.z) && world.deck(q.x, q.z) == nil && quay?.occupied(q.x, q.z) != true && quay?.hull(q.x, q.z, but: boat) != true
            }
        }
        space.vault = { walls.vault(physics, $0, $1, $2, $3, vx: $4, vz: $5, busy: onWall) }
        return space
    }

    /// The boats on their ropes and at work, before he moves among them.
    func float(_ dt: Double) {
        guard let quay = world.quay else { return }
        let wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        ride?.rest(dt, time: time, wave)
        if ride?.isActive != true { moor(quay, wave) }
        afloat = mix(ride?.isActive == true ? ride!.zoom : 0, afloat, exp(-5.7 * dt))
    }

    func moor(_ quay: Quay, _ wave: BoatPose.Wave) {
        fleet = Fleet.plans.enumerated().map { i, plan in
            i == Fleet.skiff && ride != nil ? ride!.pose : ride?.others.moved(i) ?? .moored(plan, i, time: time, wave)
        }
        quay.moor(fleet)
    }

    /// He is on board: the boat moves him, unless he jumps over the side.
    private func sail(_ dt: Double, _ input: GameInput, jump: Bool, _ space: TravelSpace) {
        guard let ride, let quay = world.quay else { return }
        let side = abs(input.moveX) > 0.38 ? (input.moveX < 0 ? -1.0 : 1) : 0, wasOffered = side != 0 && side == offeredSide
        var hop = jump && !motion.airborne
        if hop && side != 0 {
            if leap(side) {
                motion.update(dt, hero, Drive(), space)
                return
            }
            // The button said "Nadar": he does not hop in place instead.
            if wasOffered { hop = false; life.say("Passagem bloqueada. Escolha um lado livre.", 2) }
        }
        let wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        if ride.tick(hero, &yaw, Helm(x: input.moveX, y: input.moveY, run: input.run), idle: lookIdle, dt, time: time, wave) { did(Deed(id: "ride:splash")) }
        moor(quay, wave)
        if ride.isActive && !ride.isCrossing {
            motion.ride(dt, hero, floor: ride.seat.y, jump: hop && ride.canHop)
        } else {
            motion.reset(hero.pos, floor: ride.floor(hero.pos.x, hero.pos.z) ?? world.floor(hero.pos.x, hero.pos.z), free: false)
        }
        offeredSide = side != 0 && ride.canHop && !motion.airborne && ride.clearSide(side) ? side : 0
    }

    /// Over the side into the water, onto a pier or onto the shore. The boat drops its anchor.
    func leap(_ side: Double) -> Bool {
        guard let ride else { return false }
        let seat = ride.seat.y, heading = (side > 0 ? .pi : 0) - ride.helmPose.yaw, speed = ride.velocity
        guard ride.dropAnchor(side) else { return false }
        motion.jumpOverboard(hero, seat: seat, heading: heading, inertia: speed)
        offeredSide = 0
        return true
    }

    /// Oars, tiller, sheet and pole of a borrowed boat, and the wake that it leaves.
    func steer() {
        guard let ride else { return }
        let terrain = world.terrain
        let splashed = rig?.update(ride, hero, isSteady: !motion.airborne, time: time, { [unowned self] in self.waterHeight($0, $1) }, bed: { renderedGroundHeight(terrain, $0, $1) },
                                   strike: { [unowned self] in self.touches.append(($0, $1, $2, 0)) })
        if splashed == true { did(Deed(id: "ride:splash")) }
    }

    /// What the button of the jump does now, nil when it does nothing.
    public var jumpLabel: String? {
        if missions.phase == .intro || !hasFreeHands || motion.climbing || roofs.ascent.isActive { return nil }
        if let trip = animals?.trip, trip.isActive { return trip.isSeated ? "Frear" : nil }
        if gestures.isSeated { return gestures.isOn(.sit) ? "Levantar" : nil }
        if let ride, ride.isActive { return ride.canHop ? offeredSide != 0 ? "Nadar" : "Pular" : nil }
        switch motion.button {
        case .jump: return "Pular"
        case .swim: return "Nadar"
        case .climb: return "Subir"
        }
    }
}
