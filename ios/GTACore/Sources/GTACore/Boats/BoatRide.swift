// Boarding, steering and leaving a boat, and with the region the passages to the other towns: port of src/harbor-ride.ts. The
// skiff of the second pier has its own pilot; the others are in FreeBoats and, at the first pier, in PierHelm.
import Foundation

public final class BoatRide {
    public enum Action: Equatable, Sendable {
        case board, home, manual, land, deck
        /// At the first pier and in its marked water.
        case pier(Int), moor, hold, assist, abort
        /// Over the free side: 1 is starboard.
        case off(Double)
        /// To a port of the region, and to the one that is meant now: marked on the map or right ahead.
        case travel(String), bound(String)
        /// The sail, first in line or after the way home; home from a passage; back on board at a port.
        case canvas, sail, turnback, reboard

        private static let plain: [(Action, String)] = [(.board, "board"), (.home, "home"), (.manual, "manual"), (.land, "land"), (.deck, "deck"),
                                                        (.moor, "moor"), (.hold, "hold"), (.assist, "assist"), (.abort, "abort"),
                                                        (.pier(0), "pier-0"), (.pier(1), "pier-1"), (.pier(2), "pier-2"), (.off(1), "off-1"), (.off(-1), "off--1"),
                                                        (.canvas, "canvas"), (.sail, "sail"), (.turnback, "turnback"), (.reboard, "reboard")]
        public init?(_ name: String) {
            if let known = Self.plain.first(where: { $0.1 == name }) {
                self = known.0
            } else if let port = PortSite.all.first(where: { name.hasSuffix("-" + $0.id) })?.id, name == "travel-" + port || name == "bound-" + port {
                self = name.hasPrefix("travel") ? .travel(port) : .bound(port)
            } else {
                return nil
            }
        }
        public var name: String {
            switch self {
            case .travel(let port): return "travel-" + port
            case .bound(let port): return "bound-" + port
            default: return Self.plain.first { $0.0 == self }?.1 ?? ""
            }
        }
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
    /// Strength of the wind of the lake for every sail, 1 in the breeze.
    var blow = 1.0 { didSet { pilot.blow = blow; others.blow = blow } }
    public private(set) var deck = DeckWalk() { didSet { others.deck = deck } }

    /// Where a scene puts him in the skiff instead of at the oars, in metres from the middle of the hull: towards the bow, up, to
    /// starboard. `facing` is clockwise from the bow.
    public struct Berth: Equatable, Sendable {
        public var ahead, up, aside, facing: Double
        /// How far he sits, and how high the seat is over his feet.
        public var sit = 0.0, seat = 0.45
        /// How far he lies on his back, his feet where he stood, and whether he sleeps.
        public var lie = 0.0, sleeps = false
        /// Metres a second of his own steps, while the scene moves him along the boat.
        public var pace = 0.0
        public init(ahead: Double, up: Double, aside: Double = 0, facing: Double = 0) { self.ahead = ahead; self.up = up; self.aside = aside; self.facing = facing }
    }
    /// Counts on the open water only. Whoever sits there does not steer, unless somebody else rows for him.
    public var berth: Berth?
    /// Somebody else stands at the oars, and the stick is his.
    public var isRowedForHim = false
    public var isPlaced: Bool { berth != nil && pilot.phase == .free && others.active == nil }
    /// The place of the rower, for somebody who takes the oars.
    public var thwart: (at: Point3, heading: Double) { (bench, .pi / 2 - pose.yaw) }
    /// A point of the skiff in the world, in metres from the middle of its hull: towards the bow, up, to starboard.
    public func point(_ ahead: Double, _ up: Double, _ aside: Double = 0) -> Point3 {
        let p = pose.rotation.turning(Point3(x: ahead, y: up, z: aside))
        return Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
    }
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
    /// The port that is marked on the map, or home; and the one he has just left, which is not offered first.
    private var wanted: RegionalPort?, wantsHome = false, left: RegionalPort?
    /// How far beside the pier of a port he started to walk, and where his feet are.
    private var entry = 0.0, foot = Vec2(0, 0)
    private let sites: [Site], story: Vec2?

    private static let plan = SkiffPilot.berth, station = Floatation.station

    init?(_ terrain: Terrain, piers: [(x: Double, z: Double, length: Double, half: Double, top: Double)], story: Vec2?,
          solids: [Obstacle] = []) {
        guard piers.count > 1 else { return nil }
        let p = Site(x: piers[1].x, z: piers[1].z, length: piers[1].length, half: piers[1].half, top: piers[1].top)
        sites = piers.map { Site(x: $0.x, z: $0.z, length: $0.length, half: $0.half, top: $0.top) }
        self.story = story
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

    // MARK: The ports of the region

    /// Opens the way to the piers that stand on the ground of the region, before the first outing. False when none can be reached.
    @discardableResult
    public func openLake(_ plans: [RegionalPort]) -> Bool {
        if hasPorts { return true }
        guard pilot.phase == .tied else { return false }
        let chart = LakeChart(pilot.chart.terrain, gate: SkiffPilot.gate, piers: sites.map { ($0.x, $0.z, $0.length, $0.half) }, story: story, ports: plans)
        guard !chart.ports.isEmpty else { return false }
        pilot.chart = chart
        return true
    }
    private var hasPorts: Bool { !pilot.chart.ports.isEmpty }
    /// The piers that he can reach, in the order of `PortSite.all`.
    public var ports: [RegionalPort] { pilot.chart.ports }
    /// The boards of their piers and what stops a walker there.
    public func deck(_ x: Double, _ z: Double) -> Double? {
        for p in ports { if let y = p.deck(x, z) { return y } }
        return nil
    }
    public func blocked(_ x: Double, _ z: Double) -> Bool { ports.contains { $0.blocked(x, z) } }
    /// The port where the boat lies while he is on land, for the place that is saved.
    public var landed: RegionalPort? { pilot.phase == .ashore ? pilot.port : nil }

    /// A mark on the map puts its port first in the list. He still has to board and to confirm it.
    @discardableResult
    public func setDestination(_ p: Vec2?) -> Bool {
        wanted = p.flatMap { p in ports.first { distance(p, $0.site.at) < 30 } }
        if pilot.isOnPier || pilot.isAuto, wanted == pilot.port { wanted = nil }
        wantsHome = hasPorts && p.map { distance($0, spot) < 3 } ?? false
        return wantsHome || wanted != nil
    }
    /// The boat lies where an earlier visit left it.
    public func restore(at port: String) -> Bool {
        guard pilot.restore(at: port) else { return false }
        (wanted, wantsHome) = (nil, false)
        settle(0) { _, _ in 0 }
        return true
    }

    // MARK: What others ask

    public var isActive: Bool { pilot.isActive || others.active != nil || helm.isBoarding }
    /// The boat that he steers, its place on the water and its size.
    public var vessel: Int? { others.active?.id ?? (pilot.isActive ? Fleet.skiff : nil) }
    public var helmPose: BoatPose { others.activePose ?? pose }
    public var helmScale: Double { others.active?.plan.scale ?? Self.plan.scale }
    /// Where he stands or sits.
    public var seat: Point3 {
        if isPlaced, let b = berth { return point(b.ahead, b.up, b.aside) }
        return others.active == nil ? bench : others.seat
    }
    public var velocity: Vec2 { others.active?.velocity ?? pilot.velocity }
    /// He has the helm and nothing moves the boat for him.
    public var isManual: Bool { others.active != nil ? others.channel == nil : pilot.phase == .free }
    /// Where it goes: its place at the pier, or the port of this passage.
    public var home: Vec2 { bound.at }
    public var bound: (at: Vec2, label: String) {
        guard let p = pilot.port else { return (spot, "Barco de pesca") }
        switch pilot.phase {
        case .reboard: return (p.berth, "Barco de pesca")
        case .depart: return (p.approach, "Canal de saída")
        default: return (p.site.at, p.site.label)
        }
    }
    /// Where he boards the skiff.
    public var landing: Vec2 { landed?.site.at ?? spot }
    public var isAnchored: Bool { pilot.phase == .floating }
    /// Where the skiff is when he has left it somewhere else than on its ropes at home, and how he gets on board there.
    public var strayed: (at: Vec2, hint: String)? {
        if isAnchored { return (Vec2(pose.x, pose.z), "O barco ficou no lago. Nade até ele, encoste e toque em Subir.") }
        return landed.map { ($0.site.at, "O barco ficou no \($0.site.label). Embarque lá.") }
    }
    public var isCrossing: Bool { pilot.isCrossing || helm.isBoarding }
    /// It left its ropes, so its place at the pier is free.
    public var isAway: Bool { !pilot.isSecured }
    /// 0 on land, 1 at the oars: the camera draws back.
    public var zoom: Double { helm.isBoarding ? 0.12 : others.active != nil ? 1 : ease(pilot.progress) }
    public var canHop: Bool { isPlaced ? false : others.active != nil ? others.channel == nil : pilot.canHop }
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
            // Over a steep crest the hull goes up before the lake shows above its boards.
            let over = [-2.3, 0, 2.3].map { a -> Double in let p = point(a, 0.1); return wave(p.x, p.z) - p.y }.max()!
            if over > 0 { pose.y += over }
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
        guard pilot.isActive else { return deck(x, z) }
        let plane = seat.y - ((x - seat.x) * normal.x + (z - seat.z) * normal.z) / normal.y
        if !pilot.isCrossing { return plane }
        if pilot.isBoardingAway, let port = pilot.port {
            let (u, v) = port.coords(x, z)
            if pilot.phase == .reboard && entry > 0 && u < 1.4 && deck(x, z) == nil { return pilot.chart.terrain.heightAt(x, z) }
            let lip = mix(port.top(u), 0.727, ease((v - 0.76) / 0.58))
            return mix(lip, plane, ease((v - (RegionalPort.berthOffset - 0.99)) / 0.76))
        }
        let gangway = mix(0.733, pier.top, ease((x - 22.69) / 0.94))
        return mix(plane, gangway, ease((x - 21.79) / 0.75))
    }

    // MARK: Actions

    private func atPier(_ p: Vec2) -> Bool { p.z > spot.z - 1.31 && p.z <= pier.z + pier.length && abs(p.x - pier.x) <= pier.half - 0.27 }
    private var deckAvailable: Bool { !helm.isBoarding && isManual && (others.active != nil || !pilot.canvas && pilot.hoist < 0.02) }
    private func atLanding(_ p: Vec2) -> Bool {
        guard let port = landed, !blocked(p.x, p.z) else { return false }
        let away = distance(p, port.site.at)
        return away <= 1.35 || away < port.length + 2 && deck(p.x, p.z) != nil
    }
    /// No boat asks for him where he stands, so the tools of a pier may.
    func leavesHands(at p: Vec2) -> Bool {
        guard !isActive, helm.targets(p).isEmpty else { return false }
        switch pilot.phase {
        case .floating: return true
        case .tied: return !atPier(p)
        case .ashore: return !atLanding(p)
        default: return false
        }
    }
    private func sail(to port: RegionalPort, first: Bool) -> (Action, String) {
        (first ? .bound(port.site.id) : .travel(port.site.id), "Navegar para " + port.site.label.dropFirst("Porto de ".count))
    }
    /// What the button says when it brings the boat back to its pier. Where there are other ports it names the town.
    public var homeward: String { hasPorts ? "Voltar a Cafarnaum" : "Voltar ao cais" }
    /// All that he can do at the oars on the open lake: what he most likely wants comes first.
    private var courses: [(Action, String)] {
        guard hasPorts else { return [(.home, homeward)] }
        var first: [(Action, String)] = [], others: [(Action, String)] = []
        for p in ports {
            let isMeant = wanted == p || wanted == nil && !wantsHome && p != left && distance(pilot.pos, p.approach) < 85
            if isMeant { first.insert(sail(to: p, first: true), at: 0) } else { others.append(sail(to: p, first: false)) }
        }
        let lead = first.first.map { [$0] } ?? [], rest = Array(first.dropFirst()) + others
        let home: [(Action, String)] = [(.home, homeward)], label = pilot.canvas ? "Recolher vela" : "Içar vela"
        guard pilot.canvas || pilot.canHoist else { return lead + home + rest }
        return lead + (wantsHome ? home + [(.sail, label)] : [(.canvas, label)] + home) + rest
    }
    private var passage: [(Action, String)] {
        let isAway = pilot.phase == .voyage
        var list: [(Action, String)] = [(.manual, isAway ? "Assumir o leme" : "Retomar remos")]
        if isAway { if wantsHome { list.insert((.home, homeward), at: 0) } else { list.append((.turnback, homeward)) } }
        if let wanted, wanted != pilot.port { list.insert(sail(to: wanted, first: true), at: 0) }
        return list
    }

    public func targets(_ p: Vec2) -> [(action: Action, label: String)] {
        // The scene that took him from the oars also says how he gets back to them.
        if isPlaced || pilot.isMoored { return [] }
        var list: [(Action, String)] = deck.isActive ? [] : helm.targets(p)
        if !deck.isActive && list.isEmpty && !helm.isBoarding && others.active == nil {
            switch pilot.phase {
            case .tied: if atPier(p) { list = [(.board, "Embarcar")] }
            case .free: list = courses
            case .voyage, .return: list = passage
            case .ashore: if atLanding(p) { list = [(.reboard, "Embarcar")] }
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
        case .reboard:
            guard atLanding(hero.pos), let port = landed else { return nil }
            if loaded { return "Deixe a carga em terra antes de embarcar." }
            entry = deck(hero.pos.x, hero.pos.z) == nil ? distance(hero.pos, port.site.at) : 0
            guard pilot.reboard(approach: entry + distance(entry > 0 ? port.site.at : hero.pos, port.gate)) else { return nil }
            left = port
            from = (hero.pos, hero.heading)
            return "Embarcando. Ao soltar as amarras, escolha o próximo porto."
        case .home, .turnback:
            guard pilot.returnNow() else { return nil }
            (wanted, wantsHome) = (nil, false)
            return hasPorts ? "Voltando a Cafarnaum pelo canal livre." : "Voltando ao cais pelo canal livre."
        case .canvas, .sail:
            guard pilot.toggleSail() else { return nil }
            return pilot.canvas ? "Vela içada. Use o leme para virar." : "Vela recolhida."
        case .travel(let id), .bound(let id):
            guard let port = ports.first(where: { $0.site.id == id }), pilot.head(to: port) else { return nil }
            (wanted, wantsHome) = (nil, false)
            return "Rumo ao " + port.site.label + ". O piloto conduz a travessia."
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
        guard id == Fleet.skiff else { return others.take(id) }
        if let landed { left = landed }
        return pilot.climbAboard()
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

    /// Whoever touches the hull anywhere else goes along its side to the rail: on his own side, and round the end where that one is closed.
    func wayAboard(_ p: Vec2, clear: (Vec2, Int) -> Bool) -> Grip? {
        if isActive { return nil }
        for (id, plan) in Fleet.plans.enumerated() {
            let own = id == Fleet.skiff
            guard own || others.isSwimmable(id) else { continue }
            let pose = own ? self.pose : others.pose(id), dx = p.x - pose.x, dz = p.z - pose.z
            guard abs(dx) <= 5.5, abs(dz) <= 5.5 else { continue }
            let c = cos(pose.yaw), s = sin(pose.yaw), u = dx * c - dz * s, v = dx * s + dz * c, half = Fleet.length / 2 * plan.scale
            /// As far from the middle line as a swimmer is stopped.
            func breadth(_ u: Double) -> Double { Fleet.beam / 2 * plan.scale * pow(max(0, 1 - u * u / (half * half)), 0.66) + 0.34 }
            guard min(half + 0.31 - abs(u), breadth(u) - abs(v)) > -Self.touch else { continue }
            let near = v < 0 ? -1.0 : 1, end = u < 0 ? -1.0 : 1, rail = own ? clamp(u, -0.62, 1.24) : clamp(u, -1.28, 0.12)
            func along(_ side: Double, from a: Double, to b: Double) -> [(Double, Double)] {
                let n = max(1, Int(abs(a - b) / 0.5))
                return (0...n).map { let u = mix(a, b, Double($0) / Double(n)); return (u, side * (breadth(u) + 0.06)) }
            }
            func corner(_ side: Double) -> (Double, Double) { (end * (half + 0.37), side * 0.4) }
            let from = clamp(u, -half, half), tip = end * half
            let ways = [(near, (abs(u) > half - 0.1 && abs(v) < 0.4 ? [corner(near)] : []) + along(near, from: from, to: rail)),
                        (-near, along(near, from: from, to: tip) + [corner(near), corner(-near)] + along(-near, from: tip, to: rail))]
            for (side, way) in ways {
                let path = way.map { Vec2(pose.x + $0.0 * c + $0.1 * s, pose.z - $0.0 * s + $0.1 * c) }
                guard path.allSatisfy({ clear($0, id) }), var grip = ledge(id, path[path.count - 1], atan2(-s * side, c * side))?.grip else { continue }
                grip.way = path
                return grip
            }
        }
        return nil
    }
    /// How far from the hull he still touches it with his hand.
    private static let touch = 0.35

    /// Back on its ropes at once, at home or at a port.
    func secure(at port: String? = nil) {
        deck.reset()
        (berth, isRowedForHim) = (nil, false)
        helm.reset()
        others.secure()
        pilot.secure(at: port)
        (wanted, wantsHome, left) = (nil, false, nil)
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
        if deck.isActive && (!deckAvailable || isPlaced) { deck.reset() }
        let drive = isPlaced && !isRowedForHim ? Helm() : deck.tick(input, dt, scale: helmScale, isRaised: others.active == nil)
        if others.active != nil || helm.isBoarding {
            helm.tick(hero, &yaw, drive, follows: !deck.isActive && idle > 1.05, dt, time: t, wave)
            return false
        }
        time = t
        pilot.tick(drive, dt)
        if let port = left, distance(pilot.pos, port.approach) > 95 { left = nil }
        settle(dt, wave)
        if pilot.isOnPier, let port = pilot.port { walk(hero, on: port) } else { place(hero) }
        foot = hero.pos
        func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        if !deck.isActive && idle > 1.2 && (pilot.phase != .free || abs(pilot.speed) + abs(pilot.turn) > 0.05) {
            // Under sail he looks past the edge of the cloth.
            let target = pilot.isOnPier ? hero.heading : pilot.phase == .land || !pilot.isActive ? 0 : pilot.heading + 0.245 * ease(pilot.hoist)
            yaw += angle(target - yaw) * (1 - exp(-dt * 2.28))
        }
        wake.update(active: pilot.isActive, speed: pilot.speed, travelled: pilot.travelled, pose, time: t)
        let rower = isPlaced ? Walker(pos: Vec2(bench.x, bench.z), heading: thwart.heading) : hero
        let dipped = oars.update(pilot, deck.isActive || isPlaced && !isRowedForHim ? nil : pose, rower, y: bench.y, time: t, wave)
        guard dipped, t - lastSplash > 0.32 else { return false }
        lastSplash = t
        return true
    }

    /// Along the pier of a port and over the plank. Only the first and the last steps are slower: he would slide on 44 m.
    private func walk(_ hero: Walker, on port: RegionalPort) {
        func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        let back = pilot.phase != .reboard, entry = back ? 0 : entry, seat = Vec2(bench.x, bench.z)
        let start = back || entry > 0 ? port.site.at : from.pos, along = distance(start, port.gate), bridge = distance(port.gate, seat)
        let k = pilot.progress, edge = 0.045
        let raw = k < edge ? k * k / (2 * edge) : k > 1 - edge ? 1 - edge - (1 - k) * (1 - k) / (2 * edge) : k - edge / 2
        let way = (entry + along + bridge) * raw / (1 - edge) - entry
        let enter = entry > 0 ? min(1, 1 + way / entry) : 1, step = along > 1e-6 ? clamp(way / along) : 1, over = clamp((way - along) / bridge)
        hero.pos.x = mix(mix(mix(from.pos.x, start.x, enter), port.gate.x, step), seat.x, over)
        hero.pos.z = mix(mix(mix(from.pos.z, start.z, enter), port.gate.z, step), seat.z, over)
        let ahead = port.heading + (back ? .pi : 0), aside = port.heading + (back ? -1 : 1) * .pi / 2
        let facing = ahead + angle(aside - ahead) * ease((way - along + 0.55) / 1.1), first = back ? ahead : from.heading
        let toward = first + angle(facing - first) * ease(k / 0.06)
        hero.heading = toward + angle(port.heading - toward) * ease((over - 0.61) / 0.39)
    }

    private func place(_ hero: Walker) {
        func angle(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
        let seat = Vec2(bench.x, bench.z)
        guard pilot.isCrossing || !pilot.isActive else {
            if isPlaced, let b = berth {
                let p = point(b.ahead, b.up, b.aside)
                (hero.pos, hero.heading) = (Vec2(p.x, p.z), .pi / 2 - pose.yaw + b.facing)
                return
            }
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
        case (_, .brake), (_, .return), (_, .voyage): title = pilot.port?.site.label ?? (hasPorts ? "Voltando a Cafarnaum" : "De volta ao cais")
        case (_, .reboard), (_, .depart): title = "Embarcando"
        case (_, .quay): title = "Chegada ao " + (pilot.port?.site.label ?? "")
        case (_, .dock), (_, .anchor): title = "Atracando"
        case (_, .moored): title = "Barco atracado"
        case (_, .land): title = "Desembarcando"
        default: title = pilot.canvas ? "Navegando à vela" : "Remando no lago"
        }
        let line = route
        let way = pilot.isSecured ? nil : hasPorts && pilot.isAuto ? zip(line, line.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
            : distance(pilot.isOnPier ? foot : Vec2(seat.x, seat.z), home)
        return Hint(title: title, message: advice, distance: way)
    }

    private var advice: String {
        if pilot.phase == .free && pilot.alert == nil && pilot.canSwim { return "Pule no convés ou incline o analógico para o lado e toque em Nadar." }
        if hasPorts {
            if pilot.isAuto || pilot.phase == .brake {
                return (pilot.pace > 3.9 ? "Travessia acelerada 4×. " : "") + "O piloto conduz até o cais. Assuma o leme para mudar de rumo."
            }
            if pilot.isOnPier { return pilot.phase == .quay ? "Explore a margem. Volte a este cais para embarcar." : "Caminhando até a embarcação." }
            if pilot.alert == .edge { return pilot.isShallow ? "O fundo está raso. Vire para o lago ou reme de ré." : "Volte para o centro do lago ou escolha um porto." }
            if pilot.phase == .free && pilot.alert == nil {
                return pilot.canvas ? "Vire com o analógico. Puxe para trás para frear." : "Toque em Trocar ação para escolher outro porto ou voltar a Cafarnaum."
            }
        }
        switch pilot.phase {
        case .return, .brake: return "O barco refaz a rota segura. Retome os remos para mudar de rumo."
        case .dock: return "O barco está entrando de ré no canal de atracação."
        case .moored: return "Escolha Desembarcar para voltar à vila."
        default: break
        }
        if let alert = pilot.alert { return alert == .edge ? "Vire para o lago ou reme de ré." : "Dê passagem aos barcos. Vire ou reme de ré." }
        return "Mova o analógico para remar e vire para os lados. A distância indica o cais."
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

    /// The way ahead, for the map; empty on the ropes.
    public var route: [Vec2] {
        if pilot.isSecured || others.active != nil { return [] }
        guard let p = pilot.port else { return [pilot.pos] + (pilot.isRolling ? pilot.waypoints.reversed() : []) + [Self.plan.pos, spot] }
        switch pilot.phase {
        case .brake: return []
        case .depart: return [pilot.pos, p.approach]
        case .quay: return [foot, p.site.at]
        case .reboard, .ashore: return [foot, p.gate, p.berth]
        default: return [pilot.pos] + (pilot.phase == .voyage ? pilot.waypoints.reversed() : []) + [p.berth, p.gate, p.site.at]
        }
    }

    /// Where the wrists of the rower should be, in his own frame. While the yard fills they go over from the oars to the sheets.
    public var wrists: [Point3]? {
        if isPlaced { return nil }
        guard pilot.hoist > 0.025, others.active == nil, !helm.isBoarding, !deck.isActive, pilot.isActive, !pilot.isSecured, !pilot.isBoardingAway else { return oars.wrists }
        let trim = ease((pilot.hoist - 0.025) / 0.295), tug = 0.032 * sin(time * 1.61)
        return [-1.0, 1.0].map { side -> Point3 in
            let oar = Oars.wrist(pilot, side)
            return Point3(x: mix(oar.x, side < 0 ? -0.27 : 0.251, trim), y: mix(oar.y, side < 0 ? 1.16 + tug : 1.03 - tug, trim),
                          z: mix(oar.z, side < 0 ? -0.311 + tug : -0.25 - tug, trim))
        }
    }
}
