// The playable slice without any rendering: world, hero, doors, missions, camera and save.
// Camera and input numbers come from src/main.ts and src/input.ts.
import Foundation

public struct Cafarnaum {
    public let terrain: Terrain
    public let episode: EpisodeData
    public let routes: [Segment]
    public let homes: [Dwelling]
    public let physics: VillagePhysics
    public let goals: [Goal]

    /// `solids`: stalls, walls, jars, trees and the harbour, which only the baked village knows.
    public init(meta: Data, heights: Data, episode: Data, solids: SceneryFile.Solids? = nil) throws {
        let decoder = JSONDecoder()
        let world = try decoder.decode(WorldMeta.self, from: meta)
        let t = try Terrain(meta: world, cm: decodeHeights(decoder.decode(HeightsFile.self, from: heights)))
        let town = world.places.first { $0.id == "Capernaum" }
        let routes = try missionRoutes(t)
        let lots = districts(t, original: settlementLayout(t, routes, cx: town?.x ?? 0, cz: town?.z ?? 0), routes: routes)
        terrain = t
        self.episode = try decoder.decode(EpisodeData.self, from: episode)
        self.routes = routes
        homes = lots.enumerated().map { planDwelling(t, $0.element, id: $0.offset) }
        let extras = solids.map { $0.village + $0.trees + $0.harbor } ?? []
        physics = VillagePhysics(t, homes: homes, extras: extras.map(Obstacle.init(baked:)))
        goals = episodeGoals(world)
    }
}

public struct GameInput: Sendable {
    /// Right and forward on the stick, length at most 1.
    public var moveX = 0.0, moveY = 0.0
    public var run = false
    /// Points dragged on the looking side since the last frame.
    public var lookX = 0.0, lookY = 0.0
    /// Presses since the last frame.
    public var jump = false, action = false
    public init() {}
}

public struct CameraPose: Equatable, Sendable {
    public var eye: Point3
    public var target: Point3
    /// Vertical field of view in degrees.
    public var fov: Double
}

public final class GameSimulation {
    public enum Action: Equatable, Sendable { case call, openDoor(Int), closeDoor(Int) }

    public let world: Cafarnaum
    public let hero = Walker()
    public let motion = Traversal()
    public private(set) var missions = MissionState()
    public private(set) var save: Save
    public private(set) var action: Action?
    /// Short editorial message, such as asking for room for the door.
    public private(set) var notice = ""
    public private(set) var time = 0.0
    public var yaw = 0.0, pitch = 0.2
    public private(set) var walkTime = 0.0, walkWeight = 0.0
    /// 100 is the original sensitivity.
    public var sensitivity = 100.0
    /// Each substep on foot, before the walls stop him: place, height of the feet and velocity. For `ObjectPhysics.touch`.
    public var onStride: ((_ at: Vec2, _ y: Double, _ vx: Double, _ vz: Double) -> Void)?
    /// Something in his arms lowers his jump.
    public var loaded = false

    /// Rings on the lake around the hero.
    public private(set) var contacts = LakeContacts()

    private var noticeLeft = 0.0
    private static let margin = 60.0

    public init(_ world: Cafarnaum, save: Save) {
        self.world = world
        self.save = save
        let progress = save.progress(world.episode.id)
        let resumed = progress.missionsDone > 0 && progress.missionsDone < world.episode.missoes.count
        if resumed { missions = MissionState(restoring: world.episode, goals: world.goals, missionsDone: progress.missionsDone) }
        let start = WorldMeta.point(world.terrain.meta.points.start), beach = WorldMeta.point(world.terrain.meta.points.beach)
        hero.pos = start
        hero.heading = heading(from: start, to: beach)
        if let place = save.current, place.episode == world.episode.id, place.mission == missions.mission, resumed || place.mission == 0,
           canStand(place.pos) {
            hero.pos = place.pos
            hero.heading = place.heading
        }
        yaw = hero.heading
        // Restored on the floor, never on top of a roof.
        motion.reset(hero.pos, floor: world.physics.heightAt(hero.pos.x, hero.pos.z))
    }

    public func canStand(_ p: Vec2) -> Bool {
        p.x.isFinite && p.z.isFinite && world.terrain.inside(p.x, p.z, margin: Self.margin) && !world.physics.blocked(p.x, p.z)
    }

    public func begin() { _ = missions.start() }

    /// A finished episode starts again; its record stays.
    public func restart(now: Double) {
        save = save.restarting(world.episode.id, now: now)
        missions = MissionState()
        _ = missions.start()
        hero.pos = WorldMeta.point(world.terrain.meta.points.start)
        hero.heading = heading(from: hero.pos, to: world.goals[0].at)
        yaw = hero.heading
        pitch = 0.2
        motion.reset(hero.pos, floor: world.physics.heightAt(hero.pos.x, hero.pos.z))
    }

    public var distanceToGoal: Double? { missions.distanceToGoal(world.goals, hero.pos) }

    /// Angle of the goal relative to the view, clockwise from straight ahead.
    public var goalBearing: Double? {
        guard distanceToGoal != nil else { return nil }
        let a = heading(from: hero.pos, to: world.goals[missions.mission].at) - yaw
        return atan2(sin(a), cos(a))
    }

    public func waterHeight(_ x: Double, _ z: Double) -> Double {
        lakeElevation(x, z, time: time, depth: -world.terrain.heightAt(x, z))
    }

    @discardableResult
    public func update(_ dt: Double, _ input: GameInput, now: Double) -> [MissionEvent] {
        guard dt > 0, dt.isFinite else { return [] }
        time += dt
        look(input)
        let playing = missions.phase != .intro
        let physics = world.physics
        var drive = Drive()
        if playing {
            let fx = sin(yaw), fz = -cos(yaw), rx = cos(yaw), rz = sin(yaw)
            drive.x = fx * input.moveY + rx * input.moveX
            drive.z = fz * input.moveY + rz * input.moveX
            drive.run = input.run
            drive.jump = input.jump
        }
        var space = TravelSpace { x, z, y, standing in physics.supportAt(x, z, feetY: y, grounded: standing) }
        space.ceiling = { physics.ceilingAt($0, $1, feetY: $2) }
        space.riser = { physics.riserAt($0, $1, feetY: $2) }
        drive.loaded = loaded
        space.move = { [terrain = world.terrain, motion, onStride] p, dx, dz, y, standing in
            if standing && motion.standing { onStride?(p, y, motion.vx, motion.vz) }
            return physics.moveBody(p, dx: dx, dz: dz, feetY: y, grounded: standing) { !terrain.inside($0, $1, margin: Self.margin) }
        }
        space.wave = { [unowned self] in self.waterHeight($0, $1) }
        motion.update(dt, hero, drive, space)
        physics.step(dt, player: hero.pos)
        contacts.wade(hero.pos, speed: hypot(motion.vx, motion.vz), ground: world.terrain.heightAt(hero.pos), time: time)
        contacts.swim(hero.pos, heading: hero.heading, stroke: motion.stroke, speed: hypot(motion.vx, motion.vz), swimming: motion.swimming,
                      entry: motion.splash, time: time)
        animate(dt)

        noticeLeft = max(0, noticeLeft - dt)
        if noticeLeft == 0 { notice = "" }
        // Decide on this frame's position, as the prompt is painted from the previous one.
        let near = playing ? availableAction() : nil
        var call = false
        if input.action, let near {
            switch near {
            case .call: call = true
            case .openDoor(let id), .closeDoor(let id):
                if physics.toggle(id, from: hero.pos) == .standClear {
                    notice = "Dê um passo para o lado e deixe a porta girar."
                    noticeLeft = 3
                }
            }
        }
        let events = missions.step(world.episode, world.goals, pos: hero.pos,
                                   groundHeight: world.terrain.heightAt(hero.pos), action: call, dt: dt)
        for event in events {
            if case .missionDone(let k) = event {
                save = save.recording(world.episode.id, mission: k, total: world.episode.missoes.count, now: now)
            }
        }
        if playing { save.playSeconds += dt }
        action = playing ? availableAction() : nil
        return events
    }

    /// The save with the current place, ready to be written.
    public func checkpoint(now: Double) -> Save {
        save.updatedAt = now
        let open = missions.phase == .play || missions.phase == .line
        save.current = open && canStand(hero.pos) && motion.standing
            ? SavedPlace(episode: world.episode.id, mission: missions.mission, pos: hero.pos, heading: hero.heading)
            : missions.phase == .done ? nil : save.current
        return save
    }

    private func availableAction() -> Action? {
        guard motion.standing else { return nil }
        if missions.phase == .play, case .call(let at, let radius, _) = world.goals[missions.mission], distance(hero.pos, at) <= radius { return .call }
        var best: (id: Int, distance: Double)?
        for h in world.physics.homesNear(hero.pos) {
            let gate = buildingPoint(h.plan, h.gate.x, h.gate.z), d = distance(gate, hero.pos)
            if d < 2.3 && d < best?.distance ?? .infinity { best = (h.id, d) }
        }
        guard let best, let door = world.physics.doors[best.id], !door.moving else { return nil }
        return door.open ? .closeDoor(best.id) : .openDoor(best.id)
    }

    private func look(_ input: GameInput) {
        // Touch gain 1.6 of input.ts, then the orbit rates of main.ts.
        let gain = 1.6 * sensitivity / 100
        yaw += input.lookX * gain * 0.0042
        pitch = clamp(pitch + input.lookY * gain * 0.003, -0.25, 0.85)
    }

    private func animate(_ dt: Double) {
        let speed = hypot(motion.vx, motion.vz)
        let walking = speed > 0.06 && !motion.airborne
        walkWeight = mix(walkWeight, walking ? 1 : 0, 1 - exp(-12 * dt))
        if walking { walkTime += dt * cadence(speed) }
    }

    public func camera(portrait: Bool) -> CameraPose {
        let physics = world.physics
        let base = portrait ? 5.2 : 4.4
        let fov = portrait ? 62.0 : 52.0
        let indoors = physics.home(at: hero.pos) != nil
        let range = missions.phase == .intro ? 7 : indoors ? min(2.48, base) : base * (1 - 0.18 * motion.swim)
        let angle = missions.phase == .intro ? 0.24 : indoors ? min(0.39, pitch) : pitch + 0.075 * motion.swim
        let turn = missions.phase == .intro ? yaw + 0.12 * time : yaw
        let head = Point3(x: hero.pos.x, y: max(0.54, motion.followY + 1.55), z: hero.pos.z)
        var eye = Point3(x: head.x - sin(turn) * cos(angle) * range, y: head.y + sin(angle) * range,
                         z: head.z + cos(turn) * cos(angle) * range)
        eye.y = max(eye.y, max(physics.heightAt(eye.x, eye.z), 0) + 0.4)
        let hit = physics.ray(head, eye, radius: 0.16)
        if hit < 1 {
            let length = (pow(eye.x - head.x, 2) + pow(eye.y - head.y, 2) + pow(eye.z - head.z, 2)).squareRoot()
            let u = max(0.095, hit * length - 0.055) / max(length, 0.001)
            eye = Point3(x: mix(head.x, eye.x, u), y: mix(head.y, eye.y, u), z: mix(head.z, eye.z, u))
        }
        return CameraPose(eye: eye, target: head, fov: fov)
    }
}
