// What goes on around him in a frame: people, animals, objects, water, boats and the fishermen.
import Foundation

extension GameSimulation {
    /// The boats as they are drawn now.
    public var boats: BoatPicture {
        var picture = BoatPicture(fleet, ride, rig, moorings, gates, hero: hero.pos, light: Double(light.environment)) { [unowned self] in self.waterHeight($0, $1) }
        picture.gear += crewGear
        if let neighbours {
            let creel = neighbours.creel
            picture.ropes += neighbours.crew.lines + (creel.cord.map { [CordSegment($0.from, $0.to, 0.009, color: colorBytes(0xd3b376))] } ?? [])
            picture.creel = creel.place.map { CreelPicture(at: creel.at, turn: creel.turn, hasStraps: creel.hasStraps, isHome: $0 == .stern) }
        }
        return picture
    }

    /// A film is seen by another camera than his: people are drawn, and walk, as is right for whoever sees them from there.
    public func filmed(from pose: CameraPose) { shown = pose }

    /// People first, so that the objects meet them where they are now.
    func live(_ dt: Double, _ input: GameInput, _ playing: Bool) {
        let onBoard = ride?.isActive == true, isRiding = animals?.trip.isActive == true
        talk.tick(dt, hero, isBlocked: !hasFreeHands || onBoard || isRiding || motion.wet || isAboveStreet)
        if let people {
            let eye = shown?.eye ?? camera(portrait: true).eye
            people.update(player: hero.pos, feetY: motion.y, dt: dt, eye: eye, companions: (animals?.bodies ?? []) + (calling?.bodies ?? []) + (stage?.bodies ?? []), way: animals?.trip.way)
        }
        animals?.frights = stage?.people.filter { $0.marks.gloom > 0.3 }.map(\.pos) ?? []
        animals?.update(dt, .init(hero, y: motion.y, vx: motion.vx, vz: motion.vz, isOnFoot: !onBoard && !motion.wet && !isAboveStreet,
                                  isVisiting: hasFreeHands))
        guard let objects else { return }
        objects.people.begin(around: hero.pos)
        for r in people?.crowd.near ?? [] where distance(r.pos, hero.pos) < ObjectPeople.range { objects.people.add(String(r.id), at: r.pos, ground: r.y) }
        for a in animals?.visible ?? [] where distance(a.pos, hero.pos) < ObjectPeople.range { objects.people.add(a.id, at: a.pos, ground: a.y) }
        for p in stage?.people ?? [] where !p.posture.isLow && distance(p.pos, hero.pos) < ObjectPeople.range { objects.people.add(p.name, at: p.pos, ground: p.y) }
        for d in calling?.present ?? [] where distance(d.pos, hero.pos) < ObjectPeople.range { objects.people.add(d.name.rawValue, at: d.pos, ground: d.y) }
        objects.people.end()
        objects.hands.button(hero, feet: motion.y, dt, down: playing && input.actionHeld)
        objects.advance(dt, hero: hero.pos, feet: motion.y)
    }

    /// The four, before the water shows what they stirred.
    func accompany(_ dt: Double) {
        guard let calling else { return }
        // From a mission of the open world on, all four are with him.
        let open = episodes?.isTogether == true ? missions : shelved ?? missions, isLine = missions.phase == .line, eye = shown?.eye ?? Point3(hero.pos, y: 0)
        let isWalking = motion.standing && !isAboveStreet && ride?.isActive != true && motion.depth < 0.75 && !motion.onLake && world.physics.home(at: hero.pos) == nil
        if isWalking, world.floor(hero.pos.x, hero.pos.z) > -0.2 {
            if lakeHold == .untilLand { lakeHold = .no }
            if isAwaited, episodes?.play == nil { isAwaited = false; for d in calling.friends where d.isAway { calling.join(d, hero.pos) } }
        }
        calling.portraits = people?.portraits ?? []
        calling.update(dt, time: time, hero: .init(pos: hero.pos, y: motion.y, heading: hero.heading, isWalking: isWalking), called: open.followers, isLine: isLine, eye: Vec2(eye.x, eye.z))
    }

    /// The missions, the people of the streets who need him, and the stage on which both stand.
    func perform(_ dt: Double) {
        guard let stage else { return }
        episodes?.update(dt)
        if stage.people.isEmpty { stage.rest(); return }
        let eye = shown?.eye ?? camera(portrait: true).eye
        stage.portraits = people?.portraits ?? []
        var around = calling?.bodies ?? []
        for r in people?.crowd.near.prefix(40) ?? [] { around.append(Companion(pos: r.pos, radius: 0.3)) }
        stage.update(dt, hero: Point3(hero.pos, y: motion.y), others: around, eye: eye)
    }

    /// The lake around him, and the stone that he throws over it.
    func stir(_ dt: Double) {
        let onBoard = ride?.isActive == true
        let busy = onBoard || motion.inMotion || carrying || pace > 0.25 || !hasFreeHands || fishing?.isActive == true
        skipping.update(dt, hero.pos, yaw: yaw, interrupted: busy)
        wake.update(dt, .init(at: hero.pos, heading: hero.heading, speed: hypot(motion.vx, motion.vz), depth: motion.depth, wet: motion.wet && !onBoard,
                              swim: motion.swim, stroke: motion.stroke, splash: motion.splash, kick: motion.kick, walkTime: walkTime), time: time,
                    limbs: body.map { .init(fingers: $0.points.knuckles, toes: $0.points.balls) })
        if motion.onLake { ring(dt) }
        for t in touches { contacts.strike(t.x, t.z, strength: t.power, time: time - t.age) }
        touches.removeAll(keepingCapacity: true)
    }

    /// Where the lake carries him, a ring under each of his steps.
    private func ring(_ dt: Double) {
        tread.way += pace * dt
        guard tread.way > 0.64 else { return }
        tread = (0, !tread.isLeft)
        let side = tread.isLeft ? -0.1 : 0.1
        touches.append((hero.pos.x + cos(hero.heading) * side, hero.pos.z + sin(hero.heading) * side, 0.2, 0))
    }

    /// The fishermen, and the basket in the hands that have it now.
    func carry(_ dt: Double) {
        guard let neighbours, let quay = world.quay else { return }
        let terrain = world.terrain, wave: BoatPose.Wave = { [unowned self] in self.waterHeight($0, $1) }
        neighbours.crew.portraits = people?.portraits ?? []
        neighbours.crew.update(time, hero.pos, fleet)
        let helm = ride.flatMap { $0.isActive && !$0.isCrossing ? (pose: $0.helmPose, scale: $0.helmScale) : nil }
        neighbours.creel.carry(time, dt, neighbours.stage,
                               .init(at: Point3(hero.pos, y: motion.y), heading: hero.heading, hips: body?.points.hips, neck: body?.points.neck), helm: helm,
                               owner: fleet[CreelFavour.owner], wave: wave, clear: motion.swimming ? { terrain.heightAt($0, $1) < -0.28 && quay.canFloat($0, $1) } : nil)
    }

    /// He can speak over the water or reach for the basket: he wades, swims or steers, and nothing else holds him.
    var waterContext: CreelFavour.Context? {
        guard missions.phase != .line, missions.phase != .intro, story?.isSpeaking != true, !carrying, !motion.climbing else { return nil }
        if let ride, ride.isActive {
            guard ride.isManual else { return nil }
            let hull = ride.helmPose
            return .init(pos: Vec2(ride.seat.x, ride.seat.z), aboard: true, deck: .init(at: Vec2(hull.x, hull.z), yaw: hull.yaw, scale: ride.helmScale))
        }
        return motion.wet ? .init(pos: hero.pos) : nil
    }
}
