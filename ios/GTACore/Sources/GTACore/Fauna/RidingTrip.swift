// One ride, from the moment he walks to the flank until both feet are back in the street: port of src/riding-trip.ts and of
// src/riding-map.ts. Only one of three things moves him at a time: his own walk, the way to and from the saddle, or the donkey.
import Foundation

public final class RidingTrip {
    /// What the stick and the buttons ask for. `x` and `z` are a direction in the world with the length of the push.
    public struct Reins {
        public var x, z: Double, runs, brakes: Bool
        /// He pulls the stick towards himself. Without it a push to where the camera looks from is a turn, not a step back.
        public var mayBackUp: Bool
        public init(x: Double, z: Double, runs: Bool = false, brakes: Bool = false, mayBackUp: Bool = true) {
            (self.x, self.z, self.runs, self.brakes, self.mayBackUp) = (x, z, runs, brakes, mayBackUp)
        }
    }
    public enum Phase: String { case foot, approach, mount, ride, brake, stopping, `return`, dismount, leave }

    /// Of the movement into the saddle or out of it.
    static let seconds = 2.16
    private static let occupied = "A passagem está ocupada. Procure um trecho mais largo."

    private struct Stretch { let a, b: Point3, start, end, heading: Double }
    /// The way of a `RideTransfer` in time. It can run backwards.
    private struct Move {
        let spot: RideTransfer, stretches: [Stretch], turned, end: Double
        /// Where he looked before.
        let initial: Double
        var elapsed = 0.0, isReturning = false

        init(_ spot: RideTransfer, from initial: Double) {
            var list: [Stretch] = [], a = spot.isMounting ? spot.from : spot.at, time = spot.isMounting ? 0 : RidingTrip.seconds
            for b in spot.path {
                let d = GTACore.distance(a.flat, b.flat)
                if d < 1e-6 { continue }
                let walk = d / (spot.isMounting ? 1.9 : 1.21)
                list.append(Stretch(a: a, b: b, start: time, end: time + walk, heading: spot.isMounting ? atan2(b.x - a.x, a.z - b.z) : spot.heading))
                time += walk
                a = b
            }
            turned = spot.isMounting ? time + max(0.16, abs(turnBetween(list.last?.heading ?? initial, spot.heading)) / 5.6) : 0
            (self.spot, stretches, self.initial) = (spot, list, initial)
            end = spot.isMounting ? turned + RidingTrip.seconds : time
        }
    }
    private struct Session { let animal: Animal; var move: Move?, stops = false, brakes = false, blocked = 0.0, silence = 0.0 }

    private let care: AnimalCare, life: Household, isReady: (Animal) -> Bool
    private var drive: Riding, session: Session?, frame = 0.0
    /// The donkey that he left last, and where he stood.
    private var last: (animal: Animal, foot: Vec2)?
    /// 0 in the street, 1 in the saddle.
    public private(set) var mount = 0.0
    /// The ground under him, or under the hooves.
    public private(set) var y = 0.0

    init(_ care: AnimalCare, _ life: Household, _ world: RidingWorld, isReady: @escaping (Animal) -> Bool) {
        (self.care, self.life, self.isReady, drive) = (care, life, isReady, Riding(world))
    }

    public var isActive: Bool { session != nil }
    public var isSeated: Bool { session != nil && session!.move == nil }
    /// The end of the stretch that he wants to ride next, for the people who walk there.
    public private(set) var way: Vec2?
    /// Something is in the way of the donkey; it stands; it steps back.
    public var isBlocked: Bool { drive.isBlocked }
    public var canStop: Bool { drive.canStop }
    public var goesBack: Bool { drive.goesBack }
    var animal: Animal? { session?.animal }
    var spot: RideTransfer? { session?.move?.spot }
    public var phase: Phase {
        guard let s = session else { return .foot }
        guard let move = s.move else { return s.stops ? .stopping : s.brakes ? .brake : .ride }
        if move.isReturning { return .return }
        return move.spot.isMounting ? mount > 0 ? .mount : .approach : mount > 0 ? .dismount : .leave
    }

    // MARK: What the camera and the words on the screen need

    /// The camera goes up with him.
    public var cameraLift: Double { mount * (0.23 + 0.17 * (animal?.scale ?? 1)) }
    /// Once per frame, also without a ride: how much further down the camera looks.
    public func cameraTilt(_ dt: Double) -> Double {
        frame += ((isActive ? 1 : 0) - frame) * (1 - exp(-dt * 6))
        return frame * 0.43 + 0.53 * ease(mount)
    }
    /// The three lines at the top while he rides, nil otherwise.
    public var status: (activity: String, objective: String, detail: String)? {
        guard let s = session else { return nil }
        let speed = s.animal.speed, pace = goesBack ? "RÉ" : speed > 2 ? "TROTE" : speed > 0.04 ? "PASSO" : "PARADO"
        let objective: String
        switch phase {
        case .return: objective = "Voltando ao apoio"
        case .approach: objective = "Aproximando pela lateral"
        case .mount: objective = "Subindo na manta"
        case .stopping: objective = "Procurando apoio"
        case .dismount, .leave: objective = "Descendo para a rua"
        default: objective = isBlocked ? "Passagem ocupada" : phase == .brake ? canStop ? "Solte o direcional" : "Freando" : "Siga pelas ruas largas"
        }
        return ("JUMENTO · " + pace, objective, isBlocked ? "Puxe para trás para recuar." : !isSeated ? "Espere o movimento terminar ou cancele."
                : "Arraste até a borda para trotar. Use Frear para parar.")
    }

    /// The room that he needs in the street, for those who walk there: the donkey, and his way to and from the saddle.
    public func bodies() -> [(pos: Vec2, radius: Double)] {
        guard let state = drive.mount else { return [] }
        var discs = drive.world.discs(state)
        guard let spot else { return discs }
        let edge = spot.at.flat
        discs.append((Vec2(mix(state.pos.x, edge.x, 0.67), mix(state.pos.z, edge.z, 0.67)), 0.34))
        var a = spot.isMounting ? spot.from.flat : edge
        discs.append((a, 0.34))
        for b in spot.path.map(\.flat) {
            let n = Int((distance(a, b) / 0.38).rounded(.up))
            for i in 0..<n { discs.append((Vec2(mix(a.x, b.x, Double(i + 1) / Double(n)), mix(a.z, b.z, Double(i + 1) / Double(n))), 0.34)) }
            a = b
        }
        return discs
    }

    // MARK: The buttons

    private func canCarry(_ a: Animal) -> Bool { a.kind == .donkey && a.scale >= 0.8 && a.scale <= 1.2 && isReady(a) }

    /// The street is swept only when he taps, so the button does not flicker while somebody passes.
    func offers(_ p: Vec2, _ y: Double) -> [AnimalTarget] {
        isActive ? [] : care.riders(p).compactMap { a in
            if distance(Point3(a.pos, y: a.y), Point3(p, y: y)) > 1.8 || abs(a.y - y) > 0.35 || !canCarry(a) { return nil }
            let k = min(0.95, 0.67 * a.radius / max(0.001, distance(p, a.pos)))
            return AnimalTarget(action: .mount(a.id), label: "Montar jumento", anchor: Vec2(mix(a.pos.x, p.x, k), mix(a.pos.z, p.z, k)), height: a.y)
        }
    }
    func controls(_ p: Vec2, _ y: Double) -> [AnimalTarget] {
        guard let s = session else { return [] }
        func target(_ action: AnimalAction, _ label: String) -> [AnimalTarget] { [AnimalTarget(action: action, label: label, anchor: p, height: y)] }
        if let move = s.move { return move.isReturning ? [] : target(.cancelMount, "Cancelar") }
        return s.stops ? target(.stayMounted, "Continuar montado") : target(.dismount, canStop ? "Descer do jumento" : "Parar e descer")
    }
    func use(_ action: AnimalAction, _ hero: Walker, _ y: Double) -> Bool {
        if case .mount(let id) = action, session == nil {
            guard let a = care.riders(hero.pos).first(where: { $0.id == id }), canCarry(a) else { life.say(Self.occupied, 3.2); return false }
            switch drive.board(a, Point3(hero.pos, y: y)) {
            case .failure(let why):
                life.say(why == .unsafeApproach ? "Aproxime-se pela outra lateral do jumento." : why == .tooFar ? Self.occupied
                         : "Espere a rua liberar ou conduza o jumento para um lugar aberto.", 3.2)
                return false
            case .success(let spot):
                (self.y, mount) = (y, 0)
                session = Session(animal: a, move: Move(spot, from: hero.heading))
                a.stop()
                care.riding(a, true)
                return true
            }
        }
        guard let s = session else { return false }
        switch action {
        case .cancelMount where s.move?.isReturning == false: session!.move!.isReturning = true
        case .stayMounted where s.stops: session!.stops = false
        case .dismount where s.move == nil && !s.stops: (session!.stops, session!.brakes) = (true, false)
        default: return false
        }
        return true
    }

    private func release() {
        if let a = animal {
            a.home = a.pos
            a.stop()
            care.riding(a, false)
        }
        session = nil
        drive.release()
        mount = 0
    }
    /// The game starts again, or he is somewhere else.
    public func reset() { release(); last = nil }

    // MARK: The frame

    /// Moves him and the donkey. The ground under him is `y` afterwards.
    public func advance(_ dt: Double, _ hero: Walker, _ input: Reins) {
        way = nil
        guard var s = session, dt > 0 else { return }
        let h = min(dt, 0.25)
        if s.move != nil { step(&s, hero, h); return }
        let isPressed = hypot(input.x, input.z) > 0.08, a = s.animal
        if !isPressed { s.brakes = false }
        if input.brakes && !s.stops { s.brakes = true }
        let pace = s.brakes || s.stops ? 0 : input.runs ? 1 : 0.45
        drive.update(h, Vec2(input.x * pace, input.z * pace), reverse: input.mayBackUp ? nil : false)
        let next = drive.mount!
        (a.pos, a.y, a.heading, a.speed, a.isMoving) = (next.pos, next.y, next.heading, next.speed, next.speed > 0.02)
        a.incline = drive.world.ground.incline(a.pos, heading: a.heading, radius: a.radius)
        (hero.pos, hero.heading, y) = (a.pos, a.heading, a.y)
        if isPressed && pace > 0 && !goesBack {
            let far = 2.6 + 1.3 * a.speed
            way = Vec2(a.pos.x + sin(a.heading) * far, a.pos.z - cos(a.heading) * far)
        }
        s.blocked = isBlocked ? s.blocked + h : 0
        s.silence = max(0, s.silence - h)
        if s.stops && canStop {
            s.stops = false
            if let spot = drive.exit() { s.move = Move(spot, from: hero.heading) }
            else { life.say("Sem espaço para descer. Afaste-se um pouco.", 2.8); s.silence = 2.8 }
        } else if s.blocked > 0.28 && s.silence == 0 && isPressed {
            s.silence = 3.8
            life.say("Solte o direcional e puxe para trás para recuar.", 2.8)
        }
        session = s
    }

    private func step(_ s: inout Session, _ hero: Walker, _ h: Double) {
        guard var t = s.move else { return }
        let spot = t.spot, climbs = spot.isMounting, a = s.animal
        if !t.isReturning && !drive.isValid(spot) {
            t.isReturning = true
            life.say(Self.occupied, 2.7)
        }
        t.elapsed = clamp(t.elapsed + (t.isReturning ? -h : h), 0, t.end)
        // A very short way can leave him looking elsewhere. He finishes the turn before he touches the blanket.
        if climbs && !t.isReturning && t.elapsed >= t.turned && mount == 0 && abs(turnBetween(hero.heading, spot.heading)) > 6.5 * h { t.elapsed = t.turned - 1e-7 }
        let f = t.elapsed, share = clamp((f - t.turned) / Self.seconds)
        mount = climbs ? share : 1 - share
        let m = ease(mount)
        var at = Point3(x: mix(spot.at.x, a.pos.x, m), y: mix(spot.at.y, a.y, m), z: mix(spot.at.z, a.pos.z, m)), heading = spot.heading + turnBetween(spot.heading, a.heading) * m
        if climbs && f < t.turned || !climbs && mount == 0 {
            if let i = t.stretches.firstIndex(where: { f <= $0.end }) {
                let part = t.stretches[i], k = clamp((f - part.start) / (part.end - part.start)), x = mix(part.a.x, part.b.x, k), z = mix(part.a.z, part.b.z, k)
                at = Point3(x: x, y: drive.world.height(x, z), z: z)
                heading = part.heading
                if climbs && i == t.stretches.count - 1 { heading += turnBetween(heading, spot.heading) * ease(1 - (part.end - f) / 0.16) }
            } else if !climbs, let end = t.stretches.last { at = end.b }
            if t.isReturning && climbs && f < 0.24 { heading += turnBetween(heading, t.initial) * ease(1 - f / 0.24) }
            heading = hero.heading + clamp(turnBetween(hero.heading, heading), -6.5 * h, 6.5 * h)
        }
        (hero.pos, hero.heading, y) = (at.flat, heading, at.y)
        s.move = t
        session = s
        if t.isReturning ? f > 1e-8 : t.end - f > 1e-8 { return }
        if climbs != t.isReturning {
            session!.move = nil
            mount = 1
            (hero.pos, hero.heading, y) = (a.pos, a.heading, a.y)
        } else {
            if !climbs {
                guard drive.isValid(spot) else {
                    session!.move!.isReturning = true
                    life.say(Self.occupied, 2.7)
                    return
                }
                last = (a, hero.pos)
            }
            release()
        }
    }

    // MARK: On the map

    /// A pin with the sentence that explains it. The street is checked again when he arrives.
    public struct Pin: Equatable { public let pos: Vec2, label, note: String }

    /// Beside a flank, never through the donkey.
    private func stop(beside a: Animal, _ p: Vec2) -> Vec2? {
        guard canCarry(a), !isActive else { return nil }
        let h = a.heading, away = min(1.59, MountPose(a).radius + 0.82), side = (p.x - a.pos.x) * cos(h) + (p.z - a.pos.z) * sin(h) < 0 ? -1.0 : 1
        for yaw in [atan2(p.x - a.pos.x, a.pos.z - p.z), h + side * .pi / 2, h - side * .pi / 2, h, h + .pi] {
            let q = Vec2(a.pos.x + away * sin(yaw), a.pos.z - away * cos(yaw))
            if case .success = drive.check(a, Point3(q, y: drive.world.height(q.x, q.z))) { return q }
        }
        return nil
    }

    /// The donkey that he rode last and the nearest other one, or the yard where one lives.
    public func pins(_ p: Vec2) -> [Pin] {
        if isActive { return [] }
        let near = care.visible.filter { $0.kind == .donkey }.sorted { squared($0.pos, p) < squared($1.pos, p) }
        var out: [Pin] = []
        if let last {
            if near.contains(where: { $0 === last.animal }), let q = stop(beside: last.animal, p) { out.append(Pin(pos: q, label: "Voltar ao jumento", note: "Último animal montado nesta visita")) }
            else { out.append(Pin(pos: last.foot, label: "Voltar ao jumento", note: "Ponto em que você desceu nesta visita")) }
        }
        for a in near where a !== last?.animal {
            if let q = stop(beside: a, p) { out.append(Pin(pos: q, label: "Montar jumento", note: "Chegue pela lateral e escolha Montar jumento.")); break }
        }
        if near.isEmpty { out.append(Pin(pos: Vec2(-13.39, 43.23), label: "Pátio de Cafarnaum", note: "Procure o jumento nas ruas próximas.")) }
        return out
    }
}
