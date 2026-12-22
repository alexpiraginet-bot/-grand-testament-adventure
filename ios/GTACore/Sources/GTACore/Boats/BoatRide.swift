// Boarding, steering and leaving a boat: port of src/harbor-ride.ts for the lake in front of the village. The skiff of the
// second pier has its own pilot; the others are in FreeBoats and, at the first pier, in PierHelm.
import Foundation

public final class BoatRide {
    public enum Action: Equatable, Sendable {
        case board, home, manual, land, deck
        /// At the first pier and in its marked water.
        case pier(Int), moor, hold, assist, abort
        /// Over the free side: 1 is starboard.
        case off(Double)

        private static let plain: [(Action, String)] = [(.board, "board"), (.home, "home"), (.manual, "manual"), (.land, "land"), (.deck, "deck"),
                                                        (.moor, "moor"), (.hold, "hold"), (.assist, "assist"), (.abort, "abort"),
                                                        (.pier(0), "pier-0"), (.pier(1), "pier-1"), (.pier(2), "pier-2"), (.off(1), "off-1"), (.off(-1), "off--1")]
        public init?(_ name: String) {
            guard let known = Self.plain.first(where: { $0.1 == name }) else { return nil }
            self = known.0
        }
        public var name: String { Self.plain.first { $0.0 == self }?.1 ?? "" }
    }
    public struct Hint: Equatable, Sendable {
        public let title, message: String
        /// Metres to the pier, nil on the ropes.
        public let distance: Double?
        /// The boat and how fast it goes, over the title.
        public var activity: String?
    }
    struct Site { let x, z, length, half, top: Double }

    static let walking = "Caminhe de um bordo ao outro. Salte para o lado livre para mergulhar."
    static let returning = "Voltando ao leme."

    public let pilot: SkiffPilot
    public let others: FreeBoats
    let helm: PierHelm
    public private(set) var deck = DeckWalk() { didSet { others.deck = deck } }
    /// The skiff, and the place of its rower.
    public private(set) var pose: BoatPose
    private var bench = Point3(x: 0, y: 0, z: 0)
    public private(set) var oars = Oars()
    public private(set) var wake = BoatWake()
    private var buoyancy = SkiffBuoyancy()
    private var normal = Point3(x: 0, y: 1, z: 0)
    private let pier: Site
    let spot: Vec2
    private var from = (pos: Vec2(0, 0), heading: 0.0), threshold: Vec2
    private var time = 0.0, lastSplash = -1.0

    private static let plan = SkiffPilot.berth, station = Floatation.station

    init?(_ terrain: Terrain, piers: [(x: Double, z: Double, length: Double, half: Double, top: Double)], story: Vec2?,
          solids: [Obstacle] = []) {
        guard piers.count > 1 else { return nil }
        let sites = piers.map { Site(x: $0.x, z: $0.z, length: $0.length, half: $0.half, top: $0.top) }, p = sites[1]
        pier = p
        pilot = SkiffPilot(LakeChart(terrain, gate: SkiffPilot.gate, piers: piers.map { ($0.x, $0.z, $0.length, $0.half) }, story: story))
        others = FreeBoats(terrain, pilot, piers: sites, solids: solids, story: story.map { Self.beached($0, terrain.meta.shoreline) })
        helm = PierHelm(sites[0], others)
        spot = Vec2(p.x - 0.16, Self.plan.z + Self.station * Self.plan.scale)
        threshold = spot
        pose = BoatPose(x: Self.plan.x, y: 0, z: Self.plan.z, yaw: Self.plan.rot, pitch: 0, roll: 0)
        settle(0) { _, _ in 0 }
    }

    /// The boat of the last mission lies along the shore.
    private static func beached(_ p: Vec2, _ shore: [[Double]]) -> BoatPose {
        let near = shore.indices.min { hypot(shore[$0][0] - p.x, shore[$0][1] - p.z) < hypot(shore[$1][0] - p.x, shore[$1][1] - p.z) } ?? 0
        let a = shore[max(0, near - 3)], b = shore[min(shore.count - 1, near + 3)]
        return BoatPose(x: p.x, y: 0, z: p.z, yaw: -atan2(b[1] - a[1], b[0] - a[0]), pitch: 0, roll: 0)
    }

    public var isActive: Bool { pilot.isActive || others.active != nil || helm.isBoarding }
    /// The boat that he steers, its place on the water and its size.
    public var vessel: Int? { others.active?.id ?? (pilot.isActive ? Fleet.skiff : nil) }
    public var helmPose: BoatPose { others.activePose ?? pose }
    public var helmScale: Double { others.active?.plan.scale ?? Self.plan.scale }
    /// Where he stands or sits.
    public var seat: Point3 { others.active == nil ? bench : others.seat }
    public var velocity: Vec2 { others.active?.velocity ?? pilot.velocity }
    /// He has the helm and nothing moves the boat for him.
    public var isManual: Bool { others.active != nil ? others.channel == nil : pilot.phase == .free }
    /// Its place at the pier.
    public var home: Vec2 { spot }
    public var isAnchored: Bool { pilot.phase == .floating }
    public var isCrossing: Bool { pilot.isCrossing || helm.isBoarding }
    /// It left its ropes, so its place at the pier is free.
    public var isAway: Bool { !pilot.isSecured }
    /// 0 on land, 1 at the oars: the camera draws back.
    public var zoom: Double { helm.isBoarding ? 0.12 : others.active != nil ? 1 : ease(pilot.progress) }
    public var canHop: Bool { others.active != nil ? others.channel == nil : pilot.canHop }
    public var canSwim: Bool { others.active != nil ? others.landing != nil : pilot.canSwim }
    /// The plank and the rope that is lowered for it.
    public var bridge: PierGangway.Bridge? { helm.gangway.bridge }
    /// How fast he walks on the plank.
    var stride: Double? { helm.gangway.isActive ? helm.gangway.speed : nil }
    /// Someone stands there.
    var busy: (Double, Double) -> Bool {
        get { helm.gangway.busy }
        set { helm.gangway.busy = newValue }
    }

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
        bench = Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
    }

    /// The boards under his feet, nil on land.
    public func floor(_ x: Double, _ z: Double) -> Double? {
        if helm.gangway.isActive { return helm.gangway.floor(x, z) }
        if others.active != nil { return others.floor(x, z) }
        guard pilot.isActive else { return nil }
        let plane = seat.y - ((x - seat.x) * normal.x + (z - seat.z) * normal.z) / normal.y
        if !pilot.isCrossing { return plane }
        let gangway = mix(0.733, pier.top, ease((x - 22.69) / 0.94))
        return mix(plane, gangway, ease((x - 21.79) / 0.75))
    }

    // MARK: Actions

    private func atPier(_ p: Vec2) -> Bool { p.z > spot.z - 1.31 && p.z <= pier.z + pier.length && abs(p.x - pier.x) <= pier.half - 0.27 }
    private var deckAvailable: Bool { !helm.isBoarding && isManual }

    public func targets(_ p: Vec2) -> [(action: Action, label: String)] {
        var list: [(Action, String)] = deck.isActive ? [] : helm.targets(p)
        if !deck.isActive && list.isEmpty && !helm.isBoarding && others.active == nil {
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
        if !pilot.isActive, let said = helm.use(action, hero, loaded: loaded) { return said }
        if others.active != nil || helm.isBoarding { return "Saia do barco para usar o cais." }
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
        default: return nil
        }
    }

    // MARK: Leaving by the side

    public func clearSide(_ side: Double) -> Bool { (!deck.isActive || deck.z * side >= -0.12) && others.clearSide(side) }
    func dropAnchor(_ side: Double) -> Bool {
        guard !deck.isActive || deck.z * side >= -0.12, others.release(side) else { return false }
        deck.reset()
        return true
    }
    /// A swimmer has climbed to the seat.
    func takeHelm(_ id: Int = Fleet.skiff) -> Bool {
        if pilot.isActive || others.active != nil { return false }
        return id == Fleet.skiff ? pilot.climbAboard() : others.take(id)
    }

    /// The rail that a swimmer beside a boat can hold. The skiff on its ropes is boarded the same way.
    func ledge(_ p: Vec2, _ heading: Double, within limit: Double) -> (grip: Grip, score: Double)? {
        if isActive { return nil }
        var best: (grip: Grip, score: Double)?
        for (id, plan) in Fleet.plans.enumerated() {
            let at = others.pool[id]?.place.at ?? (id == Fleet.skiff ? Vec2(pose.x, pose.z) : plan.pos), reach = 3.5 + plan.drift
            guard abs(p.x - at.x) <= reach, abs(p.z - at.z) <= reach, id == Fleet.skiff || others.isSwimmable(id),
                  let g = ledge(id, p, heading), g.score < best?.score ?? limit else { continue }
            best = g
        }
        return best
    }
    private func ledge(_ id: Int, _ p: Vec2, _ heading: Double) -> (grip: Grip, score: Double)? {
        let own = id == Fleet.skiff, pose = own ? self.pose : others.pose(id), seat = own ? bench : others.point(id)
        guard abs(p.x - pose.x) <= 3.5, abs(p.z - pose.z) <= 3.5 else { return nil }
        let c = cos(pose.yaw), s = sin(pose.yaw), dx = p.x - pose.x, dz = p.z - pose.z, u = dx * c - dz * s, v = dx * s + dz * c, scale = Fleet.plans[id].scale
        guard abs(u) <= 2.12, abs(v) <= scale * 1.13 + 1.12, abs(v) >= 0.72 else { return nil }
        let side = (v < 0 ? -1 : 1) * scale * 1.1, reach = own ? clamp(u, -0.62, 1.24) : clamp(u, -1.28, 0.12)
        let edge = Vec2(pose.x + c * reach + s * side, pose.z - s * reach + c * side), gap = distance(edge, p)
        guard gap <= 1.52 else { return nil }
        let grip = Grip(point: Vec2(seat.x, seat.z), edge: edge, top: pose.y + 0.71 * scale, floor: seat.y, heading: atan2(-s * side, c * side),
                        boat: true, vessel: id, helm: .pi / 2 - pose.yaw)
        return (grip, gap + 0.22 * (1 - cos(grip.heading - heading)))
    }

    func secure() {
        deck.reset()
        helm.reset()
        others.secure()
        pilot.secure()
        oars = Oars()
        wake = BoatWake()
        settle(0) { _, _ in 0 }
    }

    // MARK: Time

    /// The boats without him: on their ropes, or where he left them. Every frame, before he moves.
    func rest(_ dt: Double, time t: Double, _ wave: @escaping BoatPose.Wave) {
        others.prepare(t, dt, skiff: pose, wave)
        guard !pilot.isActive else { return }
        time = t
        if pilot.phase == .floating { pilot.drift(dt) }
        settle(dt, wave)
        oars.rest(dt)
        wake.update(active: false, speed: 0, travelled: 0, pose, time: t)
    }

    /// He is on board. `yaw` is the camera, which follows the hull when he does not look around. Returns whether an oar splashed.
    func tick(_ hero: Walker, _ yaw: inout Double, _ input: Helm, idle: Double, _ dt: Double, time t: Double, _ wave: @escaping BoatPose.Wave) -> Bool {
        guard dt.isFinite, dt > 0, isActive else { return false }
        if deck.isActive && !deckAvailable { deck.reset() }
        let drive = deck.tick(input, dt, scale: helmScale, isRaised: others.active == nil)
        if others.active != nil || helm.isBoarding {
            helm.tick(hero, &yaw, drive, follows: !deck.isActive && idle > 1.05, dt, time: t, wave)
            return false
        }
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
        let seat = Vec2(bench.x, bench.z)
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
        guard isActive else { return nil }
        if deck.isActive {
            return Hint(title: deck.isReturning ? "Voltando ao leme" : "No convés",
                        message: "Use o analógico para andar. Toque em Voltar ao leme para pilotar.", distance: nil)
        }
        if let said = helm.hint ?? others.hint { return said }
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

    /// Where the way back leads, for the compass.
    public var goal: Vec2? {
        if let p = others.active { return Fleet.tied.contains(p.id) && others.channel == nil ? FirstPier.gate(p.id).at : nil }
        return isAway ? home : nil
    }
    /// Boats that he can swim to and the places of the first pier, for the map.
    public var marks: [(at: Vec2, label: String)] {
        others.marks + (isAnchored ? [(pilot.pos, "Barco de pesca fundeado")] : [])
    }
    public var tasks: [(at: Vec2, label: String, isDock: Bool)] { helm.tasks }

    /// The safe way back, for the map; empty on the ropes.
    public var route: [Vec2] {
        if pilot.isSecured || others.active != nil { return [] }
        return [pilot.pos] + (pilot.isRolling ? pilot.waypoints.reversed() : []) + [Self.plan.pos, spot]
    }
}
