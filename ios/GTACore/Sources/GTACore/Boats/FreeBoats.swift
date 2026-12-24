// Every boat that he can steer besides the skiff: port of src/free-boat-play.ts. A boat stays where he left it until the
// end of the visit; only one that he ties again at the pier goes back to its ropes.
import Foundation

extension Fleet {
    private static let names = [0: "Poente", 1: "Enseada", 2: "Madrugada", 3: "Garça", 5: "Junco", 6: "Barlavento", 7: "Brisa", 8: "Cedro", 9: "Duna", 10: "Figueira",
                                11: "Lírio", 12: "Oliveira", 13: "Andorinha", 14: "Canela", 15: "Orvalho", 16: "Amanhecer", 17: "Estrela", 18: "Zéfiro"]
    /// Names of the game, not of real boats of the time.
    static func givenName(_ id: Int) -> String? { names[id] }
    public static func name(_ id: Int) -> String {
        if id == skiff { return "Barco de pesca" }
        guard plans.indices.contains(id) else { return "Barco" }
        let kind = plans[id].sail == .full ? "Veleiro" : plans[id].sail == .reefed ? "Veleiro de pesca" : "Barco a remo"
        return names[id].map { kind + " " + $0 } ?? kind
    }
}

public final class FreeBoats {
    public enum State: String, Sendable { case protected, free, tied, anchored, landing, docking, channel }
    /// Where he stands at the helm, in a boat of scale 1.
    static let station = Point3(x: -0.4, y: 0.176, z: 0)

    let pool = BoatPool()
    let water: FreeBoatWater
    public let loan = FisherLoan()
    private let home: SkiffPilot
    /// The boat that he steers now, and the last one that he left.
    public private(set) var active: FreeBoatPilot?
    public private(set) var latest = Fleet.skiff
    /// The marked way at the pier, while he is on it.
    public private(set) var channel: PierChannel?
    private var poses: [Int: BoatPose] = [:]
    private var wave: BoatPose.Wave = { _, _ in 0 }
    private var skiff: BoatPose?
    private var time = 0.0
    private(set) var seat = Point3(x: 0, y: 0, z: 0)
    private var normal = Point3(x: 0, y: 1, z: 0)
    /// His steps on the boards.
    var deck = DeckWalk()

    init(_ terrain: Terrain, _ home: SkiffPilot, piers: [BoatRide.Site], solids: [Obstacle], story: BoatPose?) {
        self.home = home
        water = FreeBoatWater(terrain, pool, piers: piers, solids: solids, story: story)
        home.fleet = SkiffGuard(water)
    }

    // MARK: Where they are

    private func original(_ id: Int) -> BoatPose { .moored(Fleet.plans[id], id, time: time, wave) }
    private func seat(_ id: Int, _ pose: BoatPose) -> Point3 {
        let s = Fleet.plans[id].scale, walks = deck.isActive && id == active?.id, at = Self.station
        let p = pose.rotation.turning(Point3(x: at.x * s + (walks ? deck.x : 0), y: at.y * s, z: at.z * s + (walks ? deck.z : 0)))
        return Point3(x: p.x + pose.x, y: p.y + pose.y, z: p.z + pose.z)
    }
    private func refresh(_ boat: FreeBoatPilot) {
        var pose = boat.pose(wave)
        if boat === active {
            if deck.isActive { pose.roll += deck.roll; pose.pitch += deck.pitch }
            seat = seat(boat.id, pose)
            normal = pose.rotation.turning(Point3(x: 0, y: 1, z: 0))
        }
        poses[boat.id] = pose
    }
    var blow = 1.0 { didSet { active?.blow = blow } }
    /// The place at its helm.
    func point(_ id: Int) -> Point3 { seat(id, pose(id)) }
    func pose(_ id: Int) -> BoatPose { poses[id] ?? original(id) }
    /// Nil while it is still in its place.
    func moved(_ id: Int) -> BoatPose? {
        // The skiff can push it between two frames.
        if let p = pool[id], let q = poses[id], p.x != q.x || p.z != q.z { refresh(p) }
        return pool[id] == nil ? nil : poses[id]
    }
    var activePose: BoatPose? { active.flatMap { poses[$0.id] } }

    /// Before anyone moves: all hulls are where they are now, and the ones that he left come to rest.
    func prepare(_ t: Double, _ dt: Double, skiff: BoatPose, _ wave: @escaping BoatPose.Wave) {
        time = t
        self.wave = wave
        self.skiff = skiff
        water.begin(t) { [pool] id in
            if id == Fleet.skiff { return (Vec2(skiff.x, skiff.z), skiff.yaw) }
            return pool[id].map { ($0.place.at, $0.yaw) }
        }
        guard dt > 0 else { return }
        for boat in pool.all where boat.anchored {
            boat.drift(dt)
            refresh(boat)
        }
    }

    // MARK: Who can take which

    public func state(_ id: Int) -> State {
        guard Fleet.isSteered(id), !Fleet.fishers.contains(id) || loan.permits(id) else { return .protected }
        guard let boat = pool[id] else { return Fleet.loose.contains(id) ? .free : .tied }
        if active === boat, let channel { return channel.stage == .tied ? .landing : channel.isFromLake ? .docking : .channel }
        return boat.anchored ? .anchored : .free
    }
    func canBoard(_ id: Int) -> Bool { Fleet.tied.contains(id) && active == nil && !home.isActive && state(id) == .tied }
    /// A swimmer can climb into it.
    func isSwimmable(_ id: Int) -> Bool {
        if active != nil || home.isActive { return false }
        if !Fleet.fishers.contains(id) { return Fleet.loose.contains(id) || state(id) == .anchored }
        guard loan.permits(id), let p = pool[id] else { return false }
        return p.anchored && hypot(p.speed, p.sway) < 0.055
    }

    /// The fisherman gives the helm or takes it back. `answer` makes him turn to the swimmer.
    func handOver(_ offer: FisherLoan.Offer, _ answer: (Int) -> Bool) -> String? {
        if active != nil || home.isActive || channel != nil { return nil }
        return loan.use(offer) { id, isReturn in
            let prior = pool[id]
            if prior.map({ !$0.anchored }) ?? isReturn { return false }
            if prior == nil {
                let q = original(id), pilot = FreeBoatPilot(id, water, at: Vec2(q.x, q.z), yaw: q.yaw, time: time, anchored: true)
                if water.inspect(id, pilot.place) != nil || !answer(id) { return false }
                (pilot.speed, pilot.sway) = FisherLoan.coast(id, time, yaw: q.yaw)
                pool.add(pilot)
                refresh(pilot)
                water.track(id, pilot.place)
            } else if !answer(id) {
                return false
            }
            if isReturn && latest == id { latest = Fleet.skiff }
            return true
        }
    }

    func take(_ id: Int, fromPier: Bool = false) -> Bool {
        guard fromPier ? canBoard(id) : isSwimmable(id) else { return false }
        let helm: FreeBoatPilot
        if let known = pool[id] {
            guard known.takeHelm(time) else { return false }
            helm = known
        } else {
            let q = original(id)
            helm = FreeBoatPilot(id, water, at: Vec2(q.x, q.z), yaw: q.yaw, time: time)
            pool.add(helm)
        }
        helm.blow = blow
        (latest, active) = (id, helm)
        refresh(helm)
        return true
    }
    /// Back on its ropes.
    private func forget(_ id: Int) {
        pool.remove(id)
        poses[id] = nil
        (channel, active, latest) = (nil, nil, Fleet.skiff)
        let q = original(id)
        water.track(id, HullPlace(x: q.x, z: q.z, heading: .pi / 2 - q.yaw))
    }

    // MARK: A crew of a scene

    /// Somebody else brings it there. Nobody is at its helm, and he can come aboard.
    func put(_ id: Int, at p: Vec2, heading: Double) {
        guard Fleet.loose.contains(id), active?.id != id else { return }
        let boat = pool[id] ?? {
            let new = FreeBoatPilot(id, water, at: p, yaw: .pi / 2 - heading, time: time, anchored: true)
            pool.add(new)
            return new
        }()
        if !boat.anchored { boat.anchor() }
        (boat.x, boat.z, boat.heading) = (p.x, p.z, heading)
        refresh(boat)
        water.track(id, boat.place)
    }
    /// Where it was before anybody took it.
    func putBack(_ id: Int) { if active?.id != id, pool[id] != nil { forget(id) } }

    // MARK: The pier

    func launch(_ id: Int) -> Bool {
        guard take(id, fromPier: true) else { return false }
        channel = .launch(id, time)
        return true
    }
    var capture: FirstPier.Capture? {
        guard let p = active, channel == nil, Fleet.tied.contains(p.id) else { return nil }
        return FirstPier.capture(p.id, p)
    }
    func dock() -> Bool {
        guard let p = active, channel == nil, Fleet.tied.contains(p.id), let way = PierChannel.dock(p.id, p, time) else { return false }
        channel = way
        p.stop()
        refresh(p)
        return true
    }
    func cancel() -> Bool {
        guard let way = channel, way.cancel() else { return false }
        active?.stop()
        if way.stage == .free { channel = nil }
        return true
    }
    /// He is on the pier again.
    func complete(_ id: Int) -> Bool {
        guard state(id) == .landing else { return false }
        forget(id)
        return true
    }

    // MARK: Leaving

    /// Only for a new beginning.
    func secure() {
        loan.reset()
        if let p = active, channel?.tackle.isAttached == true { forget(p.id); return }
        active?.anchor()
        (active, channel, latest) = (nil, nil, Fleet.skiff)
    }
    func clearSide(_ side: Double) -> Bool {
        if channel != nil { return false }
        return active.map { $0.landing(seat, side: side) != nil } ?? home.clearSide(side)
    }
    func release(_ side: Double) -> Bool {
        if channel != nil { return false }
        guard let p = active else {
            guard home.dropAnchor(side) else { return false }
            latest = Fleet.skiff
            return true
        }
        guard p.dropAnchor(side, seat) else { return false }
        (latest, active) = (p.id, nil)
        return true
    }
    /// The better side to leave.
    var landing: SideLanding? { channel == nil ? active?.landing(seat) : nil }

    // MARK: Time

    func tick(_ hero: Walker, _ yaw: inout Double, _ input: Helm, follows: Bool, _ dt: Double, time t: Double, _ wave: @escaping BoatPose.Wave) {
        guard let p = active else { return }
        time = t
        self.wave = wave
        if let way = channel {
            way.tick(input, dt, t) { [water] a, b in water.sweep(p.id, a, b).hit }
            way.sync(p, t)
            if way.stage == .free { channel = nil } else if way.stage == .tied { p.heading = .pi / 2 - original(p.id).yaw }
            water.track(p.id, p.place)
        } else {
            p.tick(input, dt)
        }
        refresh(p)
        hero.pos = Vec2(seat.x, seat.z)
        hero.heading = p.heading + deck.facing
        if follows {
            // The mast stays beside the way.
            let d = p.heading + (p.plan.sail == .bare ? 0.085 : 0.21) - yaw
            yaw += atan2(sin(d), cos(d)) * (1 - exp(-dt * 2.45))
        }
    }
    func floor(_ x: Double, _ z: Double) -> Double { seat.y - ((x - seat.x) * normal.x + (z - seat.z) * normal.z) / normal.y }

    // MARK: What the panel and the map say

    var hint: BoatRide.Hint? {
        guard let p = active else { return nil }
        let alert: String? = switch p.hit?.kind {
        case .edge: "Limite da região"
        case .bed: "Águas rasas"
        case .fleet: "Outra embarcação"
        case .pier: "Junto ao cais"
        case .rock: "Pedras à vista"
        case nil: nil
        }
        let guide = alert != nil ? "Dê ré e vire em direção à água livre." : "Use o analógico para pilotar. Para sair, toque em Desembarcar ou Saltar na água."
        let speed = String(format: "%.1f", abs(p.speed) * 3.6).replacingOccurrences(of: ".", with: ",")
        return .init(title: alert ?? Fleet.name(p.id), message: guide, distance: nil, activity: "GALILEIA · \(speed) km/h")
    }
    /// Boats that he can swim to, for the map.
    public var marks: [(at: Vec2, label: String)] {
        (Fleet.tied + Fleet.loose + (loan.id.map { [$0] } ?? [])).filter { active?.id != $0 && state($0) != .tied }.sorted().map { id in
            (pool[id]?.place.at ?? Fleet.plans[id].pos, Fleet.name(id))
        }
    }
}
