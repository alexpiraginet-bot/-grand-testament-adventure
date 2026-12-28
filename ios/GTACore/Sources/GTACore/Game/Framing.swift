// The camera that follows him.
import Foundation

extension GameSimulation {
    /// High enough for those ahead to be seen above his head, as in the reference film.
    static let restingPitch = 0.28

    func look(_ input: GameInput, _ dt: Double) {
        lookIdle = input.lookX != 0 || input.lookY != 0 ? 0 : lookIdle + dt
        if input.lookX != 0 || hypot(motion.vx, motion.vz) > 0.6 { yaw += detour.yield() }
        // Touch gain 1.6 of input.ts, then the orbit rates of main.ts.
        let gain = 1.6 * sensitivity / 100
        yaw += input.lookX * gain * 0.0042
        // Where people gather before him the camera goes round to them once, unless he looks about himself.
        if let view = gestures.view {
            let left = turnBetween(yaw, view)
            if lookIdle == 0 || !gestures.isActive || abs(left) < 0.02 { gestures.view = nil } else { yaw += clamp(1.7 * left, -1.15, 1.15) * dt }
        }
        // Close behind him while he walks. It draws back a little when he runs, and for those who follow him: their heads and shoulders are in
        // the lower corners of the picture, as in the reference film, and he stays the largest in it.
        let followers = Double(calling?.friends.filter { $0.duty == .following }.count ?? 0)
        // And for those who listen to him or walk with him.
        let circle = min(0.75, 0.09 * Double(people?.crowd.guests.count ?? 0))
        let wanted = 0.5 * smoothstep(hypot(motion.vx, motion.vz), 2.2, 5) + 0.12 * followers + circle
        roomBehind += (wanted - roomBehind) * (1 - exp(-1.6 * dt))
        pitch = clamp(pitch + input.lookY * gain * 0.003, -0.25, 0.85)
    }

    /// What he sees and hears with the eyes and ears of somebody else, while a mission wants it.
    public var senses: SceneSenses {
        var s = episodes?.play?.scene?.senses ?? SceneSenses()
        // Where he prays the street is far away.
        s.hush = max(s.hush, 0.75 * ease(gestures.stillness))
        return s
    }

    /// `aspect` is width by height of the picture.
    public func camera(portrait: Bool, aspect: Double? = nil) -> CameraPose {
        let wide = aspect ?? (portrait ? 0.46 : 2.17), own = bedside(orbit(portrait: portrait, aspect: wide))
        pictured = wide
        var pose = episodes?.play?.sight(aspect: wide) ?? own
        if let eye = senses.eye { pose = eye }
        if arrival.isActive { pose = arrival.pose(own) { world.physics.cameraRay($0, $1, radius: 0.35) } }
        shown = pose
        // Only the arm of the camera brings the eye so near by accident. Whatever a scene shows, it means.
        heroSeen = (pose.eye - orbitEye).size < 0.02 && missions.phase != .intro ? smoothstep(boom.x, 0.62, 0.92) : 1
        return pose
    }

    /// He is outside and nothing but his own feet moves him, so that a gesture can have its own picture.
    private var isOutside: Bool {
        missions.phase != .intro && hasFreeHands && ride?.isActive != true && afloat < 0.05 && !motion.inMotion && !motion.wet && !isAboveStreet && !rest.isActive
            && animals?.trip.isActive != true && world.physics.home(at: hero.pos) == nil
    }

    private func orbit(portrait: Bool, aspect: Double) -> CameraPose {
        let physics = world.physics, trip = animals?.trip
        let base = (portrait ? 2.46 : 2.55) + roomBehind
        let fov = portrait ? 62.0 : 52.0
        let indoors = !isAboveStreet && physics.home(at: hero.pos) != nil
        let lift = trip?.cameraLift ?? 0
        // Where a scene has put him in the boat the camera comes near, and goes down with him.
        let berth = ride.flatMap { $0.isPlaced ? $0.berth : nil }, drop = berth.map { 0.42 * $0.sit + 1.05 * $0.lie } ?? 0
        let afar = (portrait ? 13.6 : 11.75) * (berth == nil ? 1 : 0.5)
        let still = ease(gestures.stillness)
        let range = missions.phase == .intro ? 7 : indoors ? min(2.48, base) : mix(base * (1 - 0.18 * motion.swim - 0.17 * still), afar, afloat) + 1.65 * lift
        let angle = missions.phase == .intro ? 0.24 : indoors ? min(0.39, pitch) : pitch + 0.075 * (motion.swim + afloat) - 0.15 * still
        // On the waves the camera keeps the seat and only a part of the hop.
        let follow = ride.map { $0.isActive && !$0.isCrossing ? $0.seat.y + 0.36 * (motion.y - $0.seat.y) : motion.followY } ?? motion.followY
        var turn = yaw
        let head = Point3(x: hero.pos.x, y: max(0.54, follow + 1.55 + lift - rest.cameraDrop - (bed?.cameraDrop ?? 0) - gestures.cameraDrop - drop), z: hero.pos.z)
        // Under a low awning his head touches the cloth, and from there no way would be free: the arm begins at his shoulders.
        var root = head
        while root.y > head.y - 0.55, physics.cameraIsShut(root, radius: 0.165) { root.y -= 0.11 }
        if root.y <= head.y - 0.55 { root = head }
        let crowns = indoors || afloat > 0.05 || missions.phase == .intro ? [] : physics.foliage(at: hero.pos) + (region?.grove.field.crowns(near: hero.pos, within: VillagePhysics.armReach) ?? [])
        /// The part of the way to there before the first leaves.
        func before(_ eye: Point3) -> Double { crowns.reduce(1) { min($0, $1.ray(root, eye, 0.16)) } }
        /// Where the eye would be that much aside and lower, as far as nothing stands in between.
        func reach(_ aside: Double, _ dip: Double = 0, firm: Bool = false) -> Point3 {
            let turn = turn + aside, angle = angle - dip
            var eye = Point3(x: head.x - sin(turn) * cos(angle) * range, y: head.y + sin(angle) * range,
                             z: head.z + cos(turn) * cos(angle) * range)
            eye.y = max(eye.y, max(world.floor(eye.x, eye.z), 0) + 0.4)
            let hit = min(physics.armRay(root, eye, radius: 0.16, firm: firm), handwork?.bench.ray(root, eye, 0.16) ?? 1, region?.yards?.ray(root, eye) ?? 1)
            let length = (eye - root).size, u = hit < 1 ? max(0.095, hit * length - 0.055) / max(length, 0.001) : 1
            let leaves = firm ? 1 : before(eye), open = leaves * length - 0.055
            // Leaves nearer behind him than that hide him from everywhere on this side.
            if leaves < 1, open < u * length, open >= CameraDetour.tight { return root.toward(eye, open / length) }
            return hit < 1 ? root.toward(eye, u) : eye
        }
        /// How long the arm is there. A place where leaves are between him and the eye is no better than one with a wall behind him.
        func arm(_ aside: Double, _ dip: Double) -> Double {
            let eye = reach(aside, dip), long = (eye - head).size
            return before(eye) < 0.999 ? min(long, CameraDetour.tight - 0.05) : long
        }
        if missions.phase == .intro {
            // Behind the first page the camera goes round him. Where a wall is in the way it swings to and fro in the widest gap.
            if opening.map({ distance($0.at, hero.pos) > 0.01 }) ?? true {
                turn = yaw
                opening = (hero.pos, OpenArc(arms: (0..<24).map { (reach(Double($0) * .pi / 12) - head).size }))
            }
            turn = yaw + (opening?.arc?.turn(time) ?? 0.12 * time)
        }
        let since = time - boomedAt, isNew = missions.phase == .intro || since < 0 || since > 0.5
        // With the cloth on his head the arm begins at his shoulders, and the eye has to come down below them as well.
        let low = angle + 0.08 + 1.2 * (head.y - root.y)
        if missions.phase == .intro || afloat > 0.05 || trip?.isActive == true || rest.isActive { detour.reset() } else {
            detour.update(isNew ? 0 : since, snaps: isNew, isTurning: lookIdle < 0.25, isMoving: hypot(motion.vx, motion.vz) > 0.6, low: low, arm: arm) {
                let far = Point3(x: head.x + sin(turn) * 5, y: head.y - 0.5, z: head.z - cos(turn) * 5)
                return physics.cameraRay(head, far, radius: 0.1) * 5
            }
        }
        var eye = reach(detour.aside.x, detour.dip.x), free = (eye - head).size, allowed = free
        if !isNew, free < boom.x {
            // Behind a trunk or the edge of an awning the arm is not cut off at once. Before it is short, the eye is under the cloth or beside the trunk.
            let past = reach(detour.aside.x, detour.dip.x, firm: true), long = (past - head).size
            if long > free { (eye, free, allowed) = (past, long, max(free, min(long, boom.x * exp(-7 * since)))) }
        }
        turn += detour.aside.x
        boomedAt = time
        if isNew { boom = Spring1(x: free) } else { boom.boom(allowed: allowed, omega: CamSpring.outward, dt: since) }
        if boom.x < free { eye = head.toward(eye, boom.x / free) }
        orbitEye = eye
        // Sitting, the face stays above the buttons. Near a wall the arm of the camera is short, and so is the correction.
        let length = (eye - head).size, near = smoothstep(length, 0.65, 2.82)
        let side = (trip?.mount ?? 0) * 0.21 * smoothstep(length, 0.6, 2.6)
        let aim = Point3(x: head.x + cos(turn) * side, y: head.y - (rest.cameraTilt + (bed?.cameraTilt ?? 0) + gestures.cameraTilt + saddleTilt) * near - abs(side) * 0.38, z: head.z + sin(turn) * side)
        return showing(CameraPose(eye: eye, target: aim, fov: fov), head: head, aspect: aspect)
    }

    /// The hand on the donkey and the rope of the well have their own pictures, unless he has just turned the camera himself.
    private func showing(_ usual: CameraPose, head: Point3, aspect: Double) -> CameraPose {
        var pose = usual
        let dt = max(0, time - framedAt)
        framedAt = time
        guard isOutside else {
            patCamera?.reset()
            wellCamera.reset()
            return hands(pose, dt, aspect)
        }
        if let animals {
            let bond = animals.bond
            _ = patCamera?.update(head: Double3(head), &pose, dt, aspect: aspect, bond.isActive ? lookIdle > 0.62 ? bond.reserved : nil : bond.waiting,
                                  flank: bond.side, seconds: bond.seconds, palm: animals.figures.palm?.point)
        }
        wellCamera.update(head: head, &pose, dt, aspect: aspect, well: lookIdle > 0.62 ? draw.station : nil, side: draw.side,
                          frame: draw.isActive ? draw.rig?.frame : nil,
                          guide: visit?.framed.map { .init(at: Point3($0.pos, y: $0.y), height: $0.height) })
        return hands(pose, dt, aspect)
    }

    /// His hands and whoever they help, while they do it.
    private func hands(_ usual: CameraPose, _ dt: Double, _ aspect: Double) -> CameraPose {
        var pose = usual
        // In the streets the picture stays with somebody until everybody has seen what became of him.
        let beheld = episodes?.beheld ?? [], who = care.plan?.who ?? beheld.first
        let isOn = care.phase == .reach || care.phase == .hold || care.phase == .release || (!care.isActive || careCamera.share > 0.5) && !beheld.isEmpty
        let way = Vec2(sin(hero.heading), -cos(hero.heading)), head = Point3(hero.pos, y: motion.y + 1.62 - 0.45 * care.knee)
        var subjects: [CareCamera.Subject] = [(head, 0.2)], axis = hero.heading
        if let who {
            let other = who.point(.head)
            let aim = care.isActive ? care.aim : who.point(.chest)
            subjects += [(aim, 0.13), (other, 0.2)]
            axis = heading(from: hero.pos, to: Vec2(aim.x, aim.z))
            if beheld.first === who {
                // How he stands says more than his face.
                subjects.append((Point3(who.pos, y: who.y + (who.posture.isLow ? 0.32 : 0.6)), 0.32))
                subjects += beheld.dropFirst().map { ($0.point(.head), 0.2) }
            }
        } else {
            subjects.append((Point3(x: hero.pos.x + way.x * 0.3, y: motion.y + 1.18, z: hero.pos.z + way.z * 0.3), 0.24))
        }
        // Metres from the wall of the rooms into the court. In its passage hangs a curtain.
        let depth = { (h: Dwelling, x: Double, z: Double) in localPoint(h.plan, x, z).z - h.partition }
        let court = world.physics.home(at: hero.pos).flatMap { depth($0, hero.pos.x, hero.pos.z) > 0 ? $0 : nil }
        careCamera.update(&pose, dt, aspect: aspect, isOn: isOn, isTurned: lookIdle < 0.62, axis: axis, isAlone: who == nil, subjects,
                          .init(ray: { [physics = world.physics] in physics.cameraRay($0, $1, radius: $2) }, floor: { [world] in max(world.floor($0, $1), 0) },
                                isHidden: { [unowned self] in self.isHidden($0, $1, but: who) }, isCrowded: { [unowned self] in self.isCrowded($0, $1) },
                                isNextDoor: { [world] eye in court.map { world.physics.home(at: Vec2(eye.x, eye.z))?.id == $0.id && depth($0, eye.x, eye.z) < 0.45 } ?? false }))
        return pose
    }
    /// Somebody stands so close before the eye that he would fill a good part of the picture.
    private func isCrowded(_ eye: Point3, _ to: Point3) -> Double {
        let l = max(0.01, hypot(to.x - eye.x, to.z - eye.z)), f = Vec2((to.x - eye.x) / l, (to.z - eye.z) / l)
        func part(_ q: Vec2, _ top: Double) -> Double {
            let dx = q.x - eye.x, dz = q.z - eye.z, ahead = dx * f.x + dz * f.z, aside = abs(dx * f.z - dz * f.x)
            guard ahead > -0.25, ahead < min(1.3, l - 0.2), aside < 0.35 + 0.5 * max(0, ahead), eye.y < top + 0.25 + 0.3 * max(0, ahead) else { return 0 }
            return 1 - smoothstep(ahead, 0.55, 1.3)
        }
        var most = 0.0
        for s in stage?.people ?? [] where !s.isLeaving { most = max(most, part(s.pos, s.posture.isLow ? s.y + 0.9 : s.y + s.height)) }
        for f in calling?.present ?? [] { most = max(most, part(f.pos, motion.y + 1.78)) }
        for r in people?.crowd.near.prefix(40) ?? [] { most = max(most, part(r.pos, motion.y + 1.75)) }
        return most
    }
    /// Somebody stands between the eye and that point, and is not looked over.
    private func isHidden(_ eye: Point3, _ p: Point3, but who: StagedPerson?) -> Bool {
        func covers(_ q: Vec2, _ top: Double) -> Bool {
            let dx = p.x - eye.x, dz = p.z - eye.z, l = max(1e-6, dx * dx + dz * dz), t = ((q.x - eye.x) * dx + (q.z - eye.z) * dz) / l
            guard t > -0.12, t < 0.93, hypot(eye.x + dx * t - q.x, eye.z + dz * t - q.z) < 0.34 else { return false }
            return eye.y + (p.y - eye.y) * t < top
        }
        for s in stage?.people ?? [] where s !== who && !s.isLeaving && covers(s.pos, s.posture.isLow ? s.y + 0.9 : s.y + s.height) { return true }
        for f in calling?.present ?? [] where covers(f.pos, motion.y + 1.78) { return true }
        for r in people?.crowd.near.prefix(40) ?? [] where covers(r.pos, motion.y + 1.75) { return true }
        return false
    }
}
