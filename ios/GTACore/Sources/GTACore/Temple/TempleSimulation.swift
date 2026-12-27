// The Temple of Jerusalem (Matthew 21:12–13), a phase of its own, without any drawing: port of src/templo/game.ts and of
// the page loop of src/templo/main.ts. One object holds the court, the missions, the people and the physics; `update` moves
// them one frame, and everything the app shows or plays is a plain value.
import Foundation

public final class TempleSimulation {
    /// The question whether he goes back to Galilee, and where it was asked.
    public enum Journey: Sendable { case menu, gate }
    /// Where the hands are: the piece, the place where the body stands to hold its edge, and the way it faces.
    struct Holding { let grip: TempleGrip, stand: Vec2, heading: Double }
    /// The arrow that shows the way, clockwise from straight ahead, and its text.
    public struct Guide: Equatable, Sendable { public let bearing: Double, text: String }

    public static let bodyRadius = 0.32
    private static let walk = 2.3, run = 4.4
    /// Who walks as a person was recorded also starts, stops and turns as in Galilee. Nil moves at once, as the web version.
    private var weight: Weight?, velocity = Vec2(0, 0)
    /// A seller gets up when the one turning seats over comes this near.
    private static let noticed = 3.6

    public let data: TempleData
    public let court: TempleCourt
    public let physics: TemplePhysics
    public let people: TemplePeople
    public private(set) var state = TempleState()
    public private(set) var door = TempleDoor()
    public let hero = Walker(pos: TempleCourt.start)
    public private(set) var speed = 0.0
    /// The way his body is drawn, a little behind `hero.heading`.
    public private(set) var facing = 0.0
    public private(set) var walkTime = 0.0, walkWeight = 0.0
    public private(set) var heave = Heave(.table, after: -1)
    private var heaveTime = -1.0
    /// The body of the private model, and its bones in this frame from the place where he stands. Empty without one.
    private var body: HeroBody?
    public private(set) var joints: [Mat4] = []
    private var holding: Holding?

    /// While it is not nil the court stands still. Answer with `stay()`, or leave the phase.
    public private(set) var journey: Journey?
    private var wasOffered = false
    /// The last line was read: show the end card.
    public private(set) var isOver = false
    private var ending: Double?
    /// The passage is recorded here when it ends. The place where he stands in Galilee stays as it was.
    public private(set) var save: Save

    public private(set) var time = 0.0
    public var yaw = 0.0, pitch = 0.2
    /// 100 is the original sensitivity.
    public var sensitivity = 100.0
    /// False for whoever turned the shaking of the camera off.
    public var shakes = true
    private var turnTo: Double?
    private var orbit: TempleCourt.Orbit
    private var shake = 0.0
    private var looksOut = false
    private(set) var panorama = 0.0

    /// What starts to sound in this frame.
    public private(set) var cues: [TempleCue] = []
    private var sound = TempleSound()

    public init(_ data: TempleData, save: Save) {
        self.data = data
        self.save = save
        court = TempleCourt(data.nivel)
        physics = TemplePhysics(court, coinsPerTable: data.nivel.moedas_por_mesa)
        people = TemplePeople(court)
        orbit = court.orbit(TempleCourt.start, yaw: 0, pitch: 0.2, distance: 4.5, last: 4.5, dt: 0)
    }

    public var mission: TempleData.Mission { data.missoes[state.mission] }
    var isInside: Bool { hero.pos.z < TempleCourt.inside && abs(hero.pos.x) < TempleCourt.hx }
    var isAtExit: Bool { hero.pos.x >= TempleCourt.eastStop - 1.92 && abs(hero.pos.z - TempleCourt.exit.at.z) < TempleCourt.exit.half }
    var isAtLookout: Bool { hero.pos.z >= TempleCourt.southStop - 1.7 }

    @discardableResult public func begin() -> [TempleEvent] { state.start() }

    /// Gives him the body of the private model, as in Galilee.
    @discardableResult
    public func wear(_ model: SkinnedModel, walks: WalkLibrary? = nil) -> Bool {
        body = HeroBody(model, bearing: .command, hasWeight: true, walks: walks, manner: .upright) { _, _ in 0 }
        weight = walks == nil || body == nil ? nil : Weight()
        animate(0)
        return body != nil
    }

    /// Puts him somewhere at once, for a photograph.
    public func stand(at p: Vec2, heading: Double) {
        guard court.canStand(p) else { return }
        (hero.pos, hero.heading, facing, yaw) = (p, heading, heading, heading)
        orbit = court.orbit(p, yaw: yaw, pitch: pitch, distance: 4.5, last: 4.5, dt: 0)
    }

    // MARK: Going back

    /// The menu button.
    public func askToLeave() { ask(.menu) }
    private func ask(_ place: Journey) { if !isOver && state.phase != .done && state.phase != .intro { journey = place } }

    /// He keeps on. The threshold does not ask again until he has walked away from it.
    public func stay() {
        journey = nil
        wasOffered = isAtExit
    }

    /// Walking into the threshold of the open door offers the journey too.
    private func offersJourney(eastward: Double) -> Bool {
        if !isAtExit { wasOffered = false }
        guard !wasOffered, state.phase == .play, isAtExit, hero.pos.x >= TempleCourt.eastStop - Self.bodyRadius - 0.13, eastward > 0.35, door.open >= 0.88 else { return false }
        wasOffered = true
        return true
    }

    // MARK: One frame

    @discardableResult
    public func update(_ dt: Double, _ input: GameInput, now: Double) -> [TempleEvent] {
        cues.removeAll(keepingCapacity: true)
        guard dt > 0, dt.isFinite else { return [] }
        let dt = min(0.05, dt)
        if journey != nil || isOver {
            // The air of the court goes on under the question and the end card.
            cues += sound.update(dt, money: 0)
            return []
        }
        let playing = state.phase == .play, input = state.phase == .intro ? GameInput() : input
        time += dt
        look(input, dt)
        if playing && input.action && isAtExit { ask(.gate); return [] }
        if playing && input.action && isAtLookout {
            looksOut.toggle()
            turnTo = looksOut ? .pi : 0
        }
        let pace = input.run ? Self.run : Self.walk
        let v = Vec2((cos(yaw) * input.moveX + sin(yaw) * input.moveY) * pace, (sin(yaw) * input.moveX - cos(yaw) * input.moveY) * pace)
        if v.x != 0 || v.z != 0 {
            if looksOut { turnTo = nil }
            looksOut = false
        }
        if offersJourney(eastward: v.x) { ask(.gate); return [] }
        travel(weight == nil ? v : driven(input, dt), dt)
        let events = play(dt, action: input.action && !isAtLookout && !isAtExit, now: now)
        door.update(dt, people.people)
        animate(dt)
        listen(dt, events)
        aim(dt)
        if let left = ending {
            ending = left - dt
            isOver = left <= dt
        }
        return events
    }

    private func look(_ input: GameInput, _ dt: Double) {
        if input.lookX != 0 || input.lookY != 0 {
            (turnTo, looksOut) = (nil, false)
            let gain = 1.6 * sensitivity / 100
            yaw += input.lookX * gain * 0.0042
            pitch = clamp(pitch + input.lookY * gain * 0.003, -0.12, 0.95)
        }
        if let to = turnTo {
            // Half a turn of the camera goes to the right; half a turn of a body, by `wrapped`, to the left.
            let angle = atan2(sin(to - yaw), cos(to - yaw))
            yaw += clamp(angle, -4.2 * dt, 4.2 * dt)
            pitch += (0.23 - pitch) * min(1, dt * 7)
            if abs(angle) < 0.01 { turnTo = nil }
        }
    }

    /// What the stick asks for, and the velocity that his mass allows him on the way to it.
    private var wanted: Vec2?
    private func driven(_ input: GameInput, _ dt: Double) -> Vec2 {
        wanted = nil
        guard let weight, state.phase != .windup, state.phase != .intro else { velocity = Vec2(0, 0); return velocity }
        let push = min(1, hypot(input.moveX, input.moveY)), top = input.run ? weight.run * push : weight.walking(push)
        let k = push > 0.001 ? top / hypot(input.moveX, input.moveY) : 0
        let to = Vec2((cos(yaw) * input.moveX + sin(yaw) * input.moveY) * k, (sin(yaw) * input.moveX - cos(yaw) * input.moveY) * k)
        let next = weight.step(velocity.x, velocity.z, to: to.x, to.z, heading: hero.heading, runs: input.run, dt)
        velocity = Vec2(next.vx, next.vz)
        wanted = to
        return velocity
    }

    /// Walks by a velocity, sliding along walls, columns, furniture and people.
    private func travel(_ v: Vec2, _ dt: Double) {
        let wanted = state.phase == .windup || state.phase == .intro ? 0 : hypot(v.x, v.z), blend = 1 - exp(-dt * 12)
        if wanted <= 0 { speed = weight == nil ? speed * (1 - blend) : 0; return }
        let from = hero.pos, around = physics.obstacles() + people.bodies
        let n = max(1, (wanted * dt / 0.12).rounded(.up)), span = dt / n
        for _ in 0..<Int(n) { advance(v.x * span, v.z * span, around) }
        // The feet follow what he really walked: a stick held against a wall does not leave them running in place.
        let dx = hero.pos.x - from.x, dz = hero.pos.z - from.z, moved = min(wanted, hypot(dx, dz) / dt)
        if weight == nil { speed += (moved - speed) * blend } else {
            speed = moved
            // A wall takes what of his way goes into it.
            velocity = Vec2(dx / dt, dz / dt)
        }
        if moved > 0.05 { hero.heading = atan2(dx, -dz) }
    }

    private func advance(_ dx: Double, _ dz: Double, _ around: [TempleObstacle]) {
        var p = Vec2(hero.pos.x + dx, hero.pos.z + dz)
        for _ in 0..<3 {
            for o in around {
                let ox = p.x - o.at.x, oz = p.z - o.at.z, d = hypot(ox, oz), keep = o.radius + Self.bodyRadius
                if d < keep && d > 1e-5 { p = Vec2(o.at.x + ox / d * keep, o.at.z + oz / d * keep) }
            }
        }
        // The whole step, else along one axis, else none.
        for q in [p, Vec2(p.x, hero.pos.z), Vec2(hero.pos.x, p.z)] where court.canStand(q) { hero.pos = q; return }
    }

    /// Tables and seats where they stand now.
    private var targets: [TempleTarget] {
        (court.tables + court.chairs).map { f in
            let p = physics.piece(f.id).position
            return TempleTarget(id: f.id, kind: f.kind, at: Vec2(p.x, p.z), isReady: people.isReady(f.id))
        }
    }

    private func play(_ dt: Double, action: Bool, now: Double) -> [TempleEvent] {
        if let to = holding {
            // One step up to the edge, squared to it, while the hands take hold.
            let k = min(1, dt * 11)
            hero.pos = Vec2(mix(hero.pos.x, to.stand.x, k), mix(hero.pos.z, to.stand.z, k))
            hero.heading += wrapped(to.heading - hero.heading) * k
        }
        let p = hero.pos, targets = targets
        if state.phase == .play && mission.id == .chairs {
            for t in targets where t.kind == .chair && !state.turned.contains(t.id) && distance(t.at, p) < Self.noticed { people.alarm(t.id) }
        }
        let events = state.step(data, at: p, inside: isInside, action: action, targets, dt)
        for event in events {
            switch event {
            case .windup(let id, let kind):
                let hold = take(targets.first { $0.id == id }!, from: p)
                holding = hold
                (heaveTime, heave.grip) = (0, hold.grip)
                if kind == .table { physics.reserve(id, from: hold.stand) }
                people.alarm(id)
            case .flip(let id, let kind, let from):
                physics.flip(id, from: from)
                people.flipped(id)
                holding = nil
                (heaveTime, shake) = (TempleState.windup, kind == .table ? 0.5 : 0.25)
            case .missionStart(let k):
                // "expulsou todos os que estavam vendendo e comprando no Templo": they go, untouched, by the east gate.
                if data.missoes[k].id == .word { people.finale(p) }
            case .episodeDone:
                save = save.recording(data.id, mission: data.missoes.count - 1, total: data.missoes.count, now: now)
                ending = 1.4
            case .line, .missionDone: break
            }
        }
        physics.setHero(p)
        physics.update(dt)
        people.update(dt, hero: p, physics.obstacles(crowd: true))
        return events
    }

    /// Hands on the nearest long side of a table, or on the back or the front of a seat.
    private func take(_ t: TempleTarget, from p: Vec2) -> Holding {
        let across = physics.piece(t.id).rotation.flatAcross, dx = p.x - t.at.x, dz = p.z - t.at.z, table = t.kind == .table
        let side = dx * across.x + dz * across.z < 0 ? -1.0 : 1, grip = table ? clamp(dx * across.z - dz * across.x, -0.45, 0.45) : 0
        let off = side * ((table ? TempleCourt.Table.depth : TempleCourt.Chair.depth) / 2 + 0.44)
        return Holding(grip: table ? .table : side > 0 ? .back : .seat,
                       stand: Vec2(t.at.x + across.z * grip + across.x * off, t.at.z - across.x * grip + across.z * off),
                       heading: atan2(-side * across.x, side * across.z))
    }

    private func animate(_ dt: Double) {
        facing += wrapped(hero.heading - facing) * min(1, dt * (holding == nil ? 12 : 22))
        if heaveTime >= 0 {
            heaveTime = state.phase == .windup ? TempleState.windup - state.windLeft : heaveTime + dt
            if heaveTime > Heave.seconds { heaveTime = -1 }
        }
        heave = Heave(heave.grip, after: heaveTime)
        let pace = state.phase == .windup ? 0 : speed
        if let body {
            var s = HeroPoseState()
            s.position = Point3(hero.pos, y: 0)
            s.heading = facing
            s.isInviting = isSpeaking
            s.speech = isSpeaking ? Face.murmur(time) : 0
            s.motion.speed = pace
            if let wanted { s.motion.aim = hypot(wanted.x, wanted.z); s.motion.goal = s.motion.aim! > 0.05 ? atan2(wanted.x, -wanted.z) : nil }
            s.heave = heave
            joints = body.pose(dt, s)
            (walkTime, walkWeight) = (body.walkTime, body.walkWeight)
            return
        }
        walkWeight = mix(walkWeight, pace > 0.06 ? 1 : 0, 1 - exp(-12 * dt))
        if pace > 0.06 { walkTime += dt * cadence(pace) }
    }

    private func listen(_ dt: Double, _ events: [TempleEvent]) {
        for case .line(let line) in events { cues.append(TempleSound.line(line)) }
        for thud in physics.thuds {
            if let cue = sound.landed(thud) { cues.append(cue) }
            if thud.kind == .table { shake = max(shake, thud.strength * 0.8) }
        }
        physics.thuds.removeAll(keepingCapacity: true)
        cues += sound.update(dt, money: physics.coinNoise)
    }

    // MARK: Camera

    private func aim(_ dt: Double) {
        orbit = court.orbit(hero.pos, yaw: yaw, pitch: pitch, distance: 4.5, last: orbit.reach, dt: dt)
        // From the parapet he can look over Jerusalem, only when he asks for it.
        let south = max(0, -cos(yaw))
        panorama += ((looksOut && isAtLookout ? south * south : 0) - panorama) * (1 - exp(-dt * 5))
        shake = max(0, shake - dt * 2.4)
    }

    /// `aspect` is width over height.
    public func camera(aspect: Double) -> CameraPose {
        let p = hero.pos
        var eye = orbit.eye, look = Point3(p, y: 1.42 - heave.drop * 0.5)
        if !orbit.showsHero {
            eye = Point3(p, y: 1.64)
            look = Point3(x: p.x + sin(yaw), y: 1.64 - tan(pitch), z: p.z - cos(yaw))
        }
        if panorama > 0.001 {
            let narrow = clamp((1 - aspect) / 0.5)
            eye.y = mix(eye.y, 4.2, panorama)
            eye.z = mix(eye.z, p.z - 2.52, panorama)
            look.x += narrow * 2.22 * panorama
            look.y = mix(look.y, 3.5 + 0.92 * narrow, panorama)
            look.z = mix(look.z, p.z + 8, panorama)
        }
        if shakes && orbit.reach > 1.2 {
            let jolt = shake * shake * 0.045
            eye.x += sin(time * 61) * jolt
            eye.y += cos(time * 53) * jolt
        }
        return CameraPose(eye: eye, target: look, fov: aspect < 1 ? 62 : 52)
    }

    /// He is not drawn when the camera looks through his eyes, nor in front of the view of the city on a tall screen.
    public func showsHero(aspect: Double) -> Bool { orbit.showsHero && !(panorama > 0.65 && aspect < 0.85) }

    /// The hands open while he says what is written.
    public var isSpeaking: Bool { state.phase == .line && mission.id == .word }

    // MARK: What the screen says

    /// "Mesas 2/5".
    public var counter: String? {
        guard state.phase != .intro, state.phase != .done, let kind = mission.id.kind else { return nil }
        let all = (court.tables + court.chairs).filter { $0.kind == kind }
        return "\(kind == .table ? "Mesas" : "Cadeiras") \(all.filter { state.turned.contains($0.id) }.count)/\(all.count)"
    }

    /// The button, nil when there is nothing to do.
    public var actionLabel: String? {
        guard state.phase == .play else { return nil }
        if isAtExit { return "Viajar à Galileia" }
        if isAtLookout { return looksOut ? "Olhar o portão" : "Ver Jerusalém" }
        return state.canAct ? mission.acao ?? "" : nil
    }

    private var destination: (at: Vec2, name: String)? {
        typealias C = TempleCourt
        let p = hero.pos
        guard state.phase == .play, !state.canAct else { return nil }
        if p.x > C.hx - 0.5 { return (Vec2(C.hx - 2, C.exit.at.z), "Pátio") }
        guard p.z <= C.hz - 0.5, let kind = mission.id.kind else { return (p.z > C.inside ? Vec2(0, C.inside - 0.6) : C.centre, "Pátio") }
        let left = targets.filter { $0.kind == kind && !state.turned.contains($0.id) }
        return left.min { distance($0.at, p) < distance($1.at, p) }.map { ($0.at, kind == .table ? "Mesa" : "Cadeira") }
    }

    public var guide: Guide? {
        guard actionLabel == nil, let (at, name) = destination else { return nil }
        return Guide(bearing: heading(from: hero.pos, to: at) - yaw, text: "\(name) · \(max(1, Int(distance(at, hero.pos).rounded()))) m")
    }

    /// He tapped the arrow: the camera turns to where it points.
    public func faceGuide() { if let guide { turnTo = yaw + guide.bearing } }
}
