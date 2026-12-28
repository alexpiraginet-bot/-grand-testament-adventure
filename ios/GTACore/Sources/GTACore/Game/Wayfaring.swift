// Finding the way: the path to the marked place, the walk by itself, the place that is kept and the way back to firm ground.
import Foundation

/// He turns to a door, a lamp or a mill at the end of a guided walk: port of src/door-arrival.ts.
enum DoorArrival {
    private static func usable(_ t: ActionTarget, _ world: VillagePhysics, _ end: Vec2) -> Double? {
        let turn = GTACore.heading(from: end, to: t.anchor), hero = Walker()
        (hero.pos, hero.heading) = (end, turn)
        return t.reachable(hero, height: world.heightAt(end.x, end.z)) { world.clearLine($0, $1) } ? turn : nil
    }

    /// The heading at the end of the way, nil when nothing there can be used.
    static func heading(_ life: Household, _ pin: MapPin?, _ end: Vec2, gate: Int?) -> Double? {
        guard let pin else { return nil }
        let world = life.physics, targets = life.targets(end)
        func door(_ id: Int) -> ActionTarget? { targets.first { $0.action == .openDoor(id) || $0.action == .closeDoor(id) } }
        func isMarked(_ p: MapPin) -> Bool { p.label == pin.label && distance(p.at, pin.at) < 0.01 }
        for h in world.homesNear(end) {
            guard distance(VillageMap.pin(h).at, end) <= 0.01, isMarked(VillageMap.pin(h)) || h.fixtures.contains(where: { isMarked(VillageMap.pin(h, $0)) }) else { continue }
            guard let t = door(h.id) else { return nil }
            if let turn = usable(t, world, end) { return turn }
            break
        }
        var target = gate.flatMap(door)
        if gate == nil, let h = world.home(at: end), let item = h.fixtures.first(where: { isMarked(VillageMap.pin(h, $0)) }) {
            target = targets.first { $0.action == .fixture(item.kind, h.id) }
        }
        guard let target, distance(end, target.anchor) >= 0.02 else { return nil }
        return usable(target, world, end)
    }

    /// Only the body turns to the handle, over the last metre. By distance, so that he does not turn in place while he waits.
    static func approach(_ heading: Double, walking: Double, aim: Double?, before: Double, after: Double) -> Double {
        guard let aim, after < 1, after < before, after >= 0 else { return walking }
        let start = before >= 1 ? walking : heading
        return start + turnBetween(start, aim) * (1 - ease(after) / ease(min(1, before)))
    }

    /// The camera leads the last turn to the door.
    static func view(_ yaw: Double, walk: Double, aim: Double?, remaining: Double, _ dt: Double) -> Double {
        guard let aim, remaining < 5.8 else { return walk }
        guard dt > 0 else { return yaw }
        let u = ease((5.8 - remaining) / 3.1), limit = 2.55 * min(0.1, dt)
        let delta = turnBetween(yaw, walk) * (1 - u) + turnBetween(yaw, aim) * u * (1 - exp(-5 * dt))
        return yaw + clamp(delta, -limit, limit)
    }
}

/// The walk by itself that is under way.
struct GuidedWalk {
    let to: MapPin
    let door: Double?
    /// The camera turns with him only to an entrance in the street.
    let orbit: Double?
    var settle = 0.0
}

extension GameSimulation {
    static let walkSpeed = Motion.runSpeed

    // MARK: The path

    /// The way on foot to the marked place, at most 140 m of it. Empty on the lake.
    public var path: [Vec2] { ride?.isActive == true || pinIsAfloat ? [] : trailPrefix(guide.points, at: hero.pos, radius: 140) }
    /// All of it, for the map.
    public var wholePath: [Vec2] { ride?.isActive == true || pinIsAfloat ? [] : guide.points }
    /// Metres on foot to the marked place, nil while there is no path.
    public var pathLength: Double? {
        let points = guide.points
        return points.count < 2 ? nil : zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }
    public var isFindingPath: Bool { guide.isPending }

    /// Where a walker must not be led: water, trunks, goods, hulls and people. Walls are known to the physics.
    func isOffRoad(_ x: Double, _ z: Double, people isCrowded: Bool = true) -> Bool {
        !world.terrain.inside(x, z, margin: Self.margin) || world.quay?.occupied(x, z) == true || region?.blocked(x, z, ride) == true
            || handwork?.bench.blocked(x, z) == true || world.deck(x, z) == nil && world.terrain.heightAt(x, z) < -0.55
            || isCrowded && people?.crowd.blocks(x, z, from: hero.pos) == true
    }

    /// The same search while the menu covers the game.
    public func lookForPath() {
        judge(pin)
        seekPath()
    }

    /// Looks for the way during at most 3 ms of the frame.
    func seekPath() {
        let isLand = pin != nil && !pinIsAfloat && ride?.isActive != true
        guide.sync(hero.pos, isLand ? pin?.at : nil, now: time)
        if guide.isPending { guide.advance(seconds: 0.003) }
    }

    // MARK: The walk by itself

    /// Why he cannot be led on foot now, nil when he can.
    public var walkBlock: String? {
        if draw.isActive { return "Solte a corda antes de seguir a pé" }
        if animals?.bond.isActive == true { return "Termine o carinho para seguir a pé" }
        if animals?.trip.isActive == true { return "Desça do jumento para seguir a pé" }
        let isAboard = ride?.isActive == true
        if roofs.ascent.isActive || motion.inMotion || motion.depth > 0.5 || !isAboard && motion.y - world.floor(hero.pos.x, hero.pos.z) > 0.17 {
            return "Volte a pisar em terra firme para seguir"
        }
        return walkingRestriction(visiting: isFree, aboard: isAboard, carrying: carrying, delivery: market?.destination != nil, talking: !hasFreeHands,
                                  leading: animals?.care.walkSpeed != nil)
    }
    /// The mark can be reached by a walk of its own.
    public var canFollow: Bool { pin.map { !pinIsAfloat && distance($0.at, hero.pos) > 2 } == true && walkBlock == nil && guide.isUsable }

    /// Walks to the marked place. A touch on the stick takes over again.
    @discardableResult
    public func followPath() -> Bool {
        guard canFollow, let pin, let end = guide.points.last, cruise.start(guide.points) else { return false }
        rest.reset()
        let door = DoorArrival.heading(life, pin, end, gate: guide.gate)
        walk = GuidedWalk(to: pin, door: door, orbit: world.physics.home(at: end) == nil ? door : nil)
        life.say(cruise.isEligible ? "Toque em 4× para acelerar. Mova o analógico para parar." : "Mova o personagem para assumir o controle.")
        return true
    }

    public func togglePace() {
        guard cruise.isEligible else { return }
        life.say(cruise.togglePace() ? "Viagem acelerada. O passo volta ao normal perto do destino." : "Velocidade normal.")
    }

    /// The walk ends when he takes over, when the mark changes, or when something else holds him.
    func reviewWalk(manual: Bool, _ dt: Double, looks: Bool) {
        if cruise.isActive {
            let block = walkBlock
            if pin != walk?.to || block != nil || manual {
                cruise.cancel()
                walk = nil
                if manual && block == nil { life.say("Caminhada manual. O destino continua no mapa.", 1.8) }
            }
        } else if var w = walk {
            // Arrived: the camera ends its turn to the door.
            if looks || manual || w.settle <= 0 || cruise.status != .arrived { walk = nil; return }
            yaw = DoorArrival.view(yaw, walk: yaw, aim: w.orbit, remaining: 0, min(dt, w.settle))
            w.settle = max(0, w.settle - dt)
            walk = w
        }
    }

    /// One frame of the walk, up to four times as fast between the towns.
    func stride(_ dt: Double) {
        let before = cruise.remaining, from = hero.pos, physics = world.physics
        let feet = AnimalSpace.Feet(y: physics.heightAt(from.x, from.z)), herd = animals?.space
        let next = cruise.step(from, dt: dt, speed: Self.walkSpeed, move: { p, dx, dz in
            physics.move(p, dx: dx, dz: dz) { [unowned self] x, z in self.isOffRoad(x, z) || herd?.blocks(x, z, from: p, feet) == true }
        }, people: people?.crowd.near.map(\.pos) ?? [], yard: herd.map { herd in
            { p, q, margin in herd.blocksRoute(p, q, feetY: physics.heightAt(p.x, p.z), margin: margin) }
        })
        if distance(next, from) > 0.0001 {
            let turn = heading(from: from, to: next)
            func align(_ a: Double, _ rate: Double) -> Double { a + turnBetween(a, turn) * min(1, rate * dt) }
            hero.heading = DoorArrival.approach(hero.heading, walking: align(hero.heading, 12), aim: walk?.door, before: before, after: cruise.remaining)
            if lookIdle > 0.85 {
                yaw = DoorArrival.view(yaw, walk: align(yaw, 3), aim: walk?.orbit, remaining: cruise.remaining, dt)
                if cruise.status == .arrived, walk?.orbit != nil { walk?.settle = 0.88 }
            }
            hero.pos = next
        }
        if cruise.status == .blocked { life.say("Passagem ocupada. Contorne o obstáculo ou atualize a rota no mapa.") }
        if cruise.status == .arrived { arrive() }
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z), free: false)
    }

    private func arrive() {
        let to = walk?.to
        let donkey = animals.flatMap { a in a.trip.pins(hero.pos).contains { $0.label == to?.label } ? a.visible.filter { $0.kind == .donkey }.min { distance($0.pos, hero.pos) < distance($1.pos, hero.pos) } : nil }
        if let donkey, distance(donkey.pos, hero.pos) < 4 {
            hero.heading = heading(from: hero.pos, to: donkey.pos)
            yaw = hero.heading
            walk?.settle = 0
            life.say("", 0)
        } else if let view = errand, view.pin == to, let s = market?.stations.first(where: { $0.id == view.station }) {
            hero.heading = heading(from: hero.pos, to: Vec2(s.x, s.z))
            yaw = hero.heading
            walk?.settle = 0
            life.say(view.detail)
        } else { life.say("Fim do percurso.") }
        keepPlace()
    }

    // MARK: The mark

    /// The line that leads to the marked place, for the interface.
    func leadOn(_ dt: Double) {
        let before = pin
        if let market { waypoint.follow(market.destination?.id ?? -1, market.stations) }
        if pin != before { judge(pin) }
        followErrand()
        // The mark of the favour goes with the basket and then with its owner, that of a boat with the boat.
        if let mark = pin, pinIsAfloat { pin = CreelFavour.isPin(mark) ? favour?.pin : follow(mark) }
        let home = { [physics = world.physics] (p: Vec2) in physics.home(at: p)?.id }
        compass = waypoint.update(dt, at: hero.pos, yaw: yaw, path: path, hint: ride?.isActive == true ? nil : guide.hint, cruise: cruise, home: home, hold: pinIsAfloat)
        // The list of the skiff begins with the marked port.
        if portMark != pin {
            portMark = pin
            _ = ride?.setDestination(pinIsAfloat ? nil : pin?.at)
        }
    }

    /// A mark on the open water leads nobody on foot.
    private func kind(of mark: MapPin) -> LakeMark.Kind? { lakeMarks.first { $0.pin.label == mark.label }?.kind }
    func judge(_ mark: MapPin?) {
        pinKind = mark.flatMap(kind)
        pinIsAfloat = mark.map(CreelFavour.isPin) == true || [.vessel, .dock, .fisher].contains(pinKind)
    }

    // MARK: Free exploration

    /// He does as he likes: a visit, or the time after the last mission.
    public var isFree: Bool { isVisiting || missions.phase == .done && story?.isSpeaking != true }

    /// Walks freely from the start screen. The mission that was begun stays as it was saved.
    /// `resume` goes on where the last visit ended; otherwise he stands before the first counter of the market.
    public func visit(resume: Bool, now: Double) {
        guard !isVisiting else { return }
        shelved = missions
        isVisiting = true
        missions = MissionState(finished: world.episode, goals: world.goals)
        story?.openRegion()
        let last = resume ? kept.current : nil
        let place = last == nil ? nil : kept.resolve(valid: { [unowned self] in self.canStand($0) }, clear: { [physics = world.physics] in physics.clearLine($0, $1) })
        if let place {
            if let port = place.port { _ = ride?.restore(at: port) }
            (hero.pos, hero.heading, yaw, pitch) = (place.pos, place.heading, place.yaw, place.pitch)
        } else if let first = market?.stations.first {
            let facing = -first.rot, at = Vec2(first.approach.x, first.approach.z), back = Vec2(at.x - 2.9 * sin(facing), at.z + 2.9 * cos(facing))
            hero.pos = canStand(back) && world.physics.clearLine(at, back) ? back : at
            (hero.heading, yaw, pitch) = (facing, facing, 0.15)
            if last != nil { life.say("O caminho mudou. Você voltou à praça de Cafarnaum.") }
        }
        settle()
        pin = place?.mark ?? errand?.pin
        region?.lastStop = errand?.pin
        keepPlace()
        if !isKept { life.say("A posição desta visita não pôde ser salva neste aparelho.", 5) }
    }

    /// Puts him at a place, for the photographs of a diagnostic launch.
    public func stand(at p: Vec2, heading: Double) {
        guard canStand(p) else { return }
        (hero.pos, hero.heading, yaw) = (p, heading, heading)
        settle()
    }

    /// There is a place where the last visit ended.
    public var canResumeVisit: Bool { kept.current != nil }

    /// Stands here from nothing: no jump, no rope, no boat.
    func settle() {
        letGo()
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z))
        footing.reset()
        markStop()
        keptAt = hero.pos
    }

    func isFirm(_ p: Vec2) -> Bool { canStand(p) && world.floor(p.x, p.z) >= -0.08 && people?.crowd.occupied(p.x, p.z, radius: 0.34) != true }

    /// The last firm places under his feet, for the way back.
    func markStop() {
        guard ride?.isActive != true, animals?.trip.isActive != true, !isAboveStreet, motion.standing, !motion.wet,
              abs(motion.y - world.floor(hero.pos.x, hero.pos.z)) < 0.15 else { return }
        footing.remember(hero.pos, heading: hero.heading, port: ride?.landed?.site.id) { [unowned self] in self.isFirm($0) }
    }

    /// His legs go on from there, a metre and a half in three of eight directions. The ropes of a pier hold only his body, and no map of places knows them.
    private func opens(_ p: Vec2) -> Bool {
        let y = world.floor(p.x, p.z)
        return (0..<8).filter { k in
            let a = Double(k) * .pi / 4, v = Vec2(sin(a), -cos(a))
            var q = p
            for _ in 0..<6 {
                let at = q
                q = world.physics.moveBody(at, dx: v.x * 0.25, dz: v.z * 0.25, feetY: y, grounded: true) { [region, world, ride] in
                    region?.holds($0, $1, from: at, feet: y, world.ports, ride) == true
                }
            }
            return distance(p, q) > 1.4
        }.count > 2
    }

    /// Without a step of his own to go back to, as after a swim from a boat: the nearest firm place with room to walk on, but none behind a door.
    private func nearestStop() -> Foothold? {
        let from = hero.pos, home = world.physics.home(at: from)?.id
        for r in Swift.stride(from: 0.9, through: 90, by: 1.2) {
            let n = max(12, Int(r * 2.4))
            for i in 0..<n {
                let a = hero.heading + 2 * .pi * Double(i) / Double(n), p = Vec2(from.x + sin(a) * r, from.z - cos(a) * r)
                // Most of a circle on the lake is water, and that is known at once.
                guard world.terrain.heightAt(p) > -0.4 || world.deck(p.x, p.z) != nil else { continue }
                let house = world.physics.home(at: p)?.id
                guard house == nil || house == home, isFirm(p), (0..<8).filter({ isFirm(Vec2(p.x + cos(Double($0) * .pi / 4) * 0.8, p.z + sin(Double($0) * .pi / 4) * 0.8)) }).count > 3, opens(p) else { continue }
                return Foothold(pos: p, heading: hero.heading, port: nil)
            }
        }
        return nil
    }

    /// Back to the last firm ground, without losing anything of the journey.
    @discardableResult
    public func recover() -> Bool {
        guard missions.phase != .intro else { return false }
        guard let stop = footing.retreat(from: hero.pos, clear: { [unowned self] in self.isFirm($0) }, connected: { [physics = world.physics] in physics.clearLine($0, $1) }) ?? nearestStop() else {
            life.say(footing.latest == nil && motion.wet ? "Não há terra firme por perto. Nade até a margem ou até um barco."
                : "O ponto de volta está ocupado. Espere a passagem liberar e tente de novo.")
            return false
        }
        letGo()
        talk.clear()
        if let ride, ride.isActive || ride.isAnchored || ride.landed != nil { ride.secure(at: stop.port) }
        (hero.pos, hero.heading, yaw, pitch) = (stop.pos, stop.heading, stop.heading, 0.19)
        motion.reset(hero.pos, floor: world.floor(hero.pos.x, hero.pos.z))
        keepPlace()
        life.say("Você voltou a um ponto seguro. A jornada continua.", 2.8)
        return true
    }

    /// Keeps the place of a visit. On the lake the last pier stays, on a roof or in the saddle the last firm ground.
    @discardableResult
    public func keepPlace() -> Bool {
        guard isVisiting else { return false }
        let aboard = ride?.isActive == true, isHeld = !aboard && (isAboveStreet || animals?.trip.isActive == true || !motion.standing || motion.depth > 0.5 || motion.onLake)
        let back = isHeld ? footing.latest : nil
        sinceKept = 0
        guard !aboard, !isHeld || back != nil else { return false }
        keptAt = back?.pos ?? hero.pos
        isKept = kept.save(VisitPoint(pos: keptAt, heading: back?.heading ?? hero.heading, yaw: yaw, pitch: pitch, mark: pin,
                                      port: isHeld ? back?.port : ride?.landed?.site.id), aboard: false)
        return isKept
    }

    /// Every four seconds of a visit, once he has moved.
    func keepUp(_ dt: Double) {
        markStop()
        sinceKept += dt
        if sinceKept > 4, isVisiting, ride?.isActive != true, distance(hero.pos, keptAt) > 0.4 { keepPlace() }
    }
}
