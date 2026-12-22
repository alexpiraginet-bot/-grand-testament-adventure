// Boarding, rowing and leaving the skiff of the second pier: port of src/harbor-ride.ts for the lake in front of the village.
import Foundation

public final class BoatRide {
    public enum Action: String, Equatable, Sendable { case board, home, manual, land, deck }
    public struct Hint: Equatable, Sendable {
        public let title, message: String
        /// Metres to the pier, nil on the ropes.
        public let distance: Double?
    }
    struct Site { let x, z, length, half, top: Double }

    static let walking = "Caminhe de um bordo ao outro. Salte para o lado livre para mergulhar."
    static let returning = "Voltando ao leme."

    public let pilot: SkiffPilot
    public private(set) var deck = DeckWalk()
    public private(set) var pose: BoatPose
    /// Where the rower stands or sits.
    public private(set) var seat = Point3(x: 0, y: 0, z: 0)
    public private(set) var oars = Oars()
    public private(set) var wake = BoatWake()
    private var buoyancy = SkiffBuoyancy()
    private var normal = Point3(x: 0, y: 1, z: 0)
    private let pier: Site
    let spot: Vec2
    private var from = (pos: Vec2(0, 0), heading: 0.0), threshold: Vec2
    private var time = 0.0, lastSplash = -1.0

    private static let plan = SkiffPilot.berth, station = Floatation.station

    init?(_ terrain: Terrain, piers: [(x: Double, z: Double, length: Double, half: Double, top: Double)], story: Vec2?) {
        guard piers.count > 1 else { return nil }
        let p = piers[1]
        pier = Site(x: p.x, z: p.z, length: p.length, half: p.half, top: p.top)
        pilot = SkiffPilot(LakeChart(terrain, gate: SkiffPilot.gate, piers: piers.map { ($0.x, $0.z, $0.length, $0.half) }, story: story))
        spot = Vec2(p.x - 0.16, Self.plan.z + Self.station * Self.plan.scale)
        threshold = spot
        pose = BoatPose(x: Self.plan.x, y: 0, z: Self.plan.z, yaw: Self.plan.rot, pitch: 0, roll: 0)
        settle(0) { _, _ in 0 }
    }

    public var isActive: Bool { pilot.isActive }
    /// Its place at the pier.
    public var home: Vec2 { spot }
    public var isAnchored: Bool { pilot.phase == .floating }
    public var isCrossing: Bool { pilot.isCrossing }
    /// It left its ropes, so its place at the pier is free.
    public var isAway: Bool { !pilot.isSecured }
    /// 0 on land, 1 at the oars: the camera draws back.
    public var zoom: Double { ease(pilot.progress) }
    public var canHop: Bool { pilot.canHop }

    // MARK: On the water

    private func settle(_ dt: Double, _ wave: BoatPose.Wave) {
        let berth = Self.plan
        if pilot.isSecured {
            pose = .moored(berth, Fleet.skiff, time: time, wave)
        } else {
            let channel = pilot.phase == .launch || pilot.phase == .dock
            let sway = channel ? 0.016 * sin(time * 0.47 + Double(Fleet.skiff) * 2.09) * (1 - ease((pilot.z - berth.z) / 2.6)) : 0
            let yaw = .pi / 2 - pilot.heading + sway, water = BoatPose.plane(pilot.x, pilot.z, yaw, berth.scale, wave)
            let m = buoyancy.update(pilot, min(0.5, dt), y: water.y, tilt: water.pitch, bank: water.roll, open: channel ? ease((pilot.z - berth.z) / 3.2) : 1)
            pose = BoatPose(x: pilot.x, y: m.y, z: pilot.z, yaw: yaw, pitch: m.pitch, roll: m.roll)
        }
        let walks = pilot.isActive && deck.isActive
        if walks { pose.roll += deck.roll; pose.pitch += deck.pitch }
        let turn = pose.rotation, s = berth.scale
        normal = turn.turning(Point3(x: 0, y: 1, z: 0))
        let p = turn.turning(Point3(x: Self.station * s + (walks ? deck.x : 0), y: 0.438 * s, z: walks ? deck.z : 0))
        seat = Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
    }

    /// The boards under his feet, nil on land.
    public func floor(_ x: Double, _ z: Double) -> Double? {
        guard pilot.isActive else { return nil }
        let plane = seat.y - ((x - seat.x) * normal.x + (z - seat.z) * normal.z) / normal.y
        if !pilot.isCrossing { return plane }
        let gangway = mix(0.733, pier.top, ease((x - 22.69) / 0.94))
        return mix(plane, gangway, ease((x - 21.79) / 0.75))
    }

    // MARK: Actions

    private func atPier(_ p: Vec2) -> Bool { p.z > spot.z - 1.31 && p.z <= pier.z + pier.length && abs(p.x - pier.x) <= pier.half - 0.27 }
    private var deckAvailable: Bool { pilot.phase == .free }

    public func targets(_ p: Vec2) -> [(action: Action, label: String)] {
        var list: [(Action, String)] = []
        if !deck.isActive {
            switch pilot.phase {
            case .tied: if atPier(p) { list = [(.board, "Embarcar")] }
            case .free: list = [(.home, "Voltar ao cais")]
            case .return: list = [(.manual, "Retomar remos")]
            case .moored: list = [(.land, "Desembarcar")]
            default: break
            }
        }
        if deckAvailable && !deck.isReturning { list.append((.deck, deck.isActive ? "Voltar ao leme" : "Andar no convés")) }
        return list
    }

    /// What the notice says after the button; nil when nothing happened.
    func use(_ action: Action, _ hero: Walker, loaded: Bool) -> String? {
        if action == .deck {
            guard deckAvailable else { return nil }
            deck.toggle()
            return deck.isReturning ? Self.returning : Self.walking
        }
        if deck.isActive { return "Volte ao leme para manobrar." }
        switch action {
        case .board:
            guard atPier(hero.pos), pilot.phase == .tied else { return nil }
            if loaded { return "Deixe a carga em terra antes de embarcar." }
            // First inside the posts: he never cuts a rope, even from the last board.
            threshold.x = clamp(hero.pos.x, pier.x - 0.75, pier.x + 0.26)
            guard pilot.board(approach: distance(hero.pos, threshold)) else { return nil }
            from = (hero.pos, hero.heading)
            return "Embarcando. Ao sair do cais, use o controle de movimento para remar."
        case .home: return pilot.returnNow() ? "Voltando ao cais pelo canal livre." : nil
        case .manual: return pilot.resume() ? "Você está de volta aos remos." : nil
        case .land: return pilot.land() ? "Atravessando para o cais." : nil
        case .deck: return nil
        }
    }

    // MARK: Leaving by the side

    public func clearSide(_ side: Double) -> Bool { (!deck.isActive || deck.z * side >= -0.12) && pilot.clearSide(side) }
    func dropAnchor(_ side: Double) -> Bool {
        guard clearSide(side), pilot.dropAnchor(side) else { return false }
        deck.reset()
        return true
    }
    func takeHelm() -> Bool { !pilot.isActive && pilot.climbAboard() }

    /// The rail that a swimmer beside the skiff can hold. A tied boat is boarded the same way.
    func ledge(_ p: Vec2, _ heading: Double, within limit: Double) -> (grip: Grip, score: Double)? {
        guard !pilot.isActive, abs(p.x - pose.x) <= 3.5, abs(p.z - pose.z) <= 3.5 else { return nil }
        let c = cos(pose.yaw), s = sin(pose.yaw), dx = p.x - pose.x, dz = p.z - pose.z, u = dx * c - dz * s, v = dx * s + dz * c, scale = Self.plan.scale
        guard abs(u) <= 2.12, abs(v) <= scale * 1.13 + 1.12, abs(v) >= 0.72 else { return nil }
        let side = (v < 0 ? -1 : 1) * scale * 1.1, reach = clamp(u, -0.62, 1.24)
        let edge = Vec2(pose.x + c * reach + s * side, pose.z - s * reach + c * side), gap = distance(edge, p)
        guard gap <= 1.52 else { return nil }
        let grip = Grip(point: Vec2(seat.x, seat.z), edge: edge, top: pose.y + 0.71 * scale, floor: seat.y, heading: atan2(-s * side, c * side),
                        boat: true, helm: .pi / 2 - pose.yaw)
        let score = gap + 0.22 * (1 - cos(grip.heading - heading))
        return score < limit ? (grip, score) : nil
    }

    func secure() {
        deck.reset()
        pilot.secure()
        oars = Oars()
        wake = BoatWake()
        settle(0) { _, _ in 0 }
    }

    // MARK: Time

    /// The boat without him: on its ropes, or where he left it.
    func rest(_ dt: Double, time t: Double, _ wave: @escaping BoatPose.Wave) {
        guard !pilot.isActive else { return }
        time = t
        if pilot.phase == .floating { pilot.drift(dt) }
        settle(dt, wave)
        oars.rest(dt)
        wake.update(active: false, speed: 0, travelled: 0, pose, time: t)
    }

    /// He is on board. `yaw` is the camera, which follows the hull when he does not look around. Returns whether an oar splashed.
    func tick(_ hero: Walker, _ yaw: inout Double, _ input: Helm, idle: Double, _ dt: Double, time t: Double, _ wave: @escaping BoatPose.Wave) -> Bool {
        guard dt.isFinite, dt > 0, pilot.isActive else { return false }
        if deck.isActive && !deckAvailable { deck.reset() }
        let drive = deck.tick(input, dt, scale: Self.plan.scale)
        time = t
        pilot.tick(drive, dt)
        settle(dt, wave)
        place(hero)
        func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        if !deck.isActive && idle > 1.2 && (pilot.phase != .free || abs(pilot.speed) + abs(pilot.turn) > 0.05) {
            let target = pilot.phase == .land || !pilot.isActive ? 0 : pilot.heading
            yaw += angle(target - yaw) * (1 - exp(-dt * 2.28))
        }
        wake.update(active: pilot.isActive, speed: pilot.speed, travelled: pilot.travelled, pose, time: t)
        let dipped = oars.update(pilot, deck.isActive ? nil : pose, hero, y: seat.y, time: t, wave)
        guard dipped, t - lastSplash > 0.32 else { return false }
        lastSplash = t
        return true
    }

    private func place(_ hero: Walker) {
        func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        let seat = Vec2(self.seat.x, self.seat.z)
        guard pilot.isCrossing || !pilot.isActive else {
            hero.pos = seat
            hero.heading = .pi / 2 - pose.yaw + deck.facing
            return
        }
        let k = pilot.progress, s = ease(k), back = pilot.phase == .land || !pilot.isActive
        let approach = back ? 0 : distance(from.pos, threshold), gate = back ? spot : threshold
        let split = approach / (approach + distance(gate, seat)), step = split > 0 ? min(1, s / split) : 1, bridge = max(0, (s - split) / (1 - split))
        hero.pos.x = mix(mix(from.pos.x, gate.x, step), seat.x, bridge)
        hero.pos.z = mix(mix(from.pos.z, gate.z, step), seat.z, bridge)
        let walk = back ? Double.pi / 2 : -.pi / 2, start = back ? 0 : from.heading
        let first = approach > 0.38 ? atan2(gate.x - from.pos.x, from.pos.z - gate.z) : walk
        let toward = first + angle(walk - first) * ease((s - split + 0.07) / 0.16)
        let crossing = start + angle(toward - start) * ease(k * 5)
        hero.heading = crossing + angle(pilot.heading - crossing) * ease(k * 4 - 3)
    }

    // MARK: Guidance

    public var hint: Hint? {
        guard pilot.isActive else { return nil }
        if deck.isActive {
            return Hint(title: deck.isReturning ? "Voltando ao leme" : "No convés",
                        message: "Use o analógico para andar. Toque em Voltar ao leme para pilotar.", distance: nil)
        }
        let title: String
        switch (pilot.alert, pilot.phase) {
        case (.fleet, _): title = "Passagem de barcos"
        case (.edge, _): title = pilot.isShallow ? "Águas rasas" : "Limite da região"
        case (_, .board): title = "Embarcando"
        case (_, .launch): title = "Saindo do cais"
        case (_, .brake), (_, .return): title = "De volta ao cais"
        case (_, .dock): title = "Atracando"
        case (_, .moored): title = "Barco atracado"
        case (_, .land): title = "Desembarcando"
        default: title = "Remando no lago"
        }
        let message: String
        switch pilot.phase {
        case .return, .brake: message = "O barco refaz a rota segura. Retome os remos para mudar de rumo."
        case .dock: message = "O barco está entrando de ré no canal de atracação."
        case .moored: message = "Escolha Desembarcar para voltar à vila."
        default:
            if let alert = pilot.alert { message = alert == .edge ? "Vire para o lago ou reme de ré." : "Dê passagem aos barcos. Vire ou reme de ré." }
            else if pilot.phase == .free && pilot.canSwim { message = "Pule no convés ou incline o analógico para o lado e toque em Nadar." }
            else { message = "Mova o analógico para remar e vire para os lados. A distância indica o cais." }
        }
        return Hint(title: title, message: message, distance: pilot.isSecured ? nil : distance(Vec2(seat.x, seat.z), spot))
    }

    /// The safe way back, for the map; empty on the ropes.
    public var route: [Vec2] {
        if pilot.isSecured { return [] }
        return [pilot.pos] + (pilot.isRolling ? pilot.waypoints.reversed() : []) + [Self.plan.pos, spot]
    }
}
