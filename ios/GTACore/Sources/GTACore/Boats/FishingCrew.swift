// The fishermen on the boats at work and on one at anchor: port of src/harbor-ride-crew.ts. They haul a line, look at who
// comes near and answer a greeting from the water.
import Foundation

public final class FishingCrew {
    struct Watch { let boat: Int; let figure: String; let palette: Int; let height: Double }
    static let watch = [
        Watch(boat: 5, figure: "pescador", palette: 3, height: 1.71), Watch(boat: 7, figure: "oleiro", palette: 5, height: 1.67),
        Watch(boat: 8, figure: "pescador", palette: 2, height: 1.79), Watch(boat: 9, figure: "oleiro", palette: 0, height: 1.74),
        Watch(boat: 11, figure: "pescador", palette: 6, height: 1.69), Watch(boat: 14, figure: "oleiro", palette: 7, height: 1.77),
        Watch(boat: 15, figure: "pescador", palette: 4, height: 1.73),
    ]
    static let answer = 1.96, settle = 2.65
    private static let stern = -1.79, boards = 0.174, callRange = 7.5, horizon = 143.0
    private static let replies = [
        "Paz pra você! Boa travessia.", "Olá! Cuidado com a linha de pesca.", "Bom te ver por aqui! Vá com calma.", "Que o vento sopre a seu favor!",
    ]
    private static let cord = colorBytes(0xb89059)

    private final class Sailor {
        let actor: PersonActor
        let began: Double
        var elapsed = 0.14, look = 0.0, work = 0.0, greet = 0.0
        var reply: (start: Double, work: Double, raised: Bool)?
        var ready = 0.0, near = false, fade = 0.0, isShown = false, gesture = Gesture.idle
        /// Model to the planks of his boat, and what the boat does to it.
        var hull = Mat4.identity
        var line: [CordSegment] = []
        init(_ figure: PersonFigure, _ time: Double) { actor = PersonActor(figure); began = time }
    }

    private let figures: [String: PersonFigure]
    private var active: [Int: Sailor] = [:]
    private var last = 0.0, quietUntil = 0.0
    private(set) var spoken = 0
    /// Figures whose portrait is ready, as for the people of the streets.
    var portraits: Set<String> = []
    private(set) var poses: [BoatPose] = []

    public private(set) var drawn: [DrawnPerson] = []
    /// The lines in their hands.
    public private(set) var lines: [CordSegment] = []

    init(_ catalog: PersonCatalog) {
        figures = Dictionary(uniqueKeysWithValues: Set(Self.watch.map(\.figure)).compactMap { id in catalog.people[id].map { (id, PersonFigure($0)) } })
    }

    private static func aft(_ pose: BoatPose, _ scale: Double) -> Point3 {
        let p = pose.rotation.turning(Point3(x: stern * scale, y: boards * scale, z: 0))
        return Point3(x: pose.x + p.x, y: pose.y + p.y, z: pose.z + p.z)
    }

    /// Where the fisherman of a boat stands, even when he is too far to be drawn.
    func place(_ boat: Int) -> Vec2? {
        guard poses.indices.contains(boat), Self.watch.contains(where: { $0.boat == boat }) else { return nil }
        let p = Self.aft(poses[boat], Fleet.plans[boat].scale)
        return Vec2(p.x, p.z)
    }

    struct Person: Equatable { let boat: Int; let at: Vec2; let height: Double }

    /// Who can be greeted from here. `errand` asks for one of them, who also hears a second call.
    func target(_ p: Vec2, time: Double, errand: Int? = nil) -> Person? {
        guard (p.x + p.z + time).isFinite, errand != nil || time >= quietUntil else { return nil }
        var nearest = Self.callRange, pick: Person?
        for w in Self.watch {
            guard let a = active[w.boat], errand.map({ $0 == w.boat }) ?? (time >= a.ready), a.isShown, a.fade >= 0.6, a.actor.level >= 0 else { continue }
            let at = Self.aft(poses[w.boat], Fleet.plans[w.boat].scale), d = hypot(p.x - at.x, p.z - at.z)
            if d > nearest { continue }
            nearest = d
            pick = Person(boat: w.boat, at: Vec2(at.x, at.z), height: at.y)
        }
        return pick
    }

    /// He turns and raises a hand. False when he is no longer within reach.
    func acknowledge(_ boat: Int, _ p: Vec2, time: Double, errand: Bool = true) -> Bool {
        guard let a = active[boat], target(p, time: time, errand: errand ? boat : nil)?.boat == boat else { return false }
        a.reply = (time, a.work, a.greet > 0)
        a.actor.beginAnswer()
        (a.near, a.greet, a.ready) = (true, 0, time + 7)
        quietUntil = time + Self.settle
        return true
    }

    func greet(_ boat: Int, _ p: Vec2, time: Double) -> String? {
        guard acknowledge(boat, p, time: time, errand: false) else { return nil }
        defer { spoken += 1 }
        return Self.replies[spoken % Self.replies.count]
    }

    func update(_ time: Double, _ p: Vec2, _ poses: [BoatPose]) {
        self.poses = poses
        let dt = clamp(time - last, 0, 0.5)
        last = time
        drawn.removeAll(keepingCapacity: true)
        lines.removeAll(keepingCapacity: true)
        for w in Self.watch where poses.indices.contains(w.boat) {
            let pose = poses[w.boat], scale = Fleet.plans[w.boat].scale, d = hypot(p.x - pose.x, p.z - pose.z)
            guard d < Self.horizon, let figure = figures[w.figure] else {
                active[w.boat]?.isShown = false
                active[w.boat]?.near = false
                continue
            }
            let a = active[w.boat] ?? Sailor(figure, time)
            active[w.boat] = a
            a.fade = (1 - smoothstep(d, Self.horizon * 0.73, Self.horizon)) * smoothstep(time - a.began, 0, 0.89)
            a.isShown = a.fade > 0.001
            if !a.isShown { continue }
            let size = Float(scale)
            a.hull = Mat4(translation: Float3(Float(pose.x), Float(pose.y), Float(pose.z)), rotation: pose.rotation.float4, scale: Float3(size, size, size))
            a.elapsed += dt
            if d <= 22 || a.elapsed >= (d > 51 ? 0.135 : 0.072) { move(a, w, pose, scale, time, p, d) }
            drawn.append(DrawnPerson(id: -w.boat, figure: w.figure, palette: w.palette, position: Self.aft(pose, scale), heading: .pi / 2 - pose.yaw,
                                     level: a.actor.level, root: a.hull * a.actor.root, basket: nil, fade: Float(a.fade)))
            for s in a.line {
                let u = a.hull.point(Float3(s.ax, s.ay, s.az)), v = a.hull.point(Float3(s.bx, s.by, s.bz))
                var world = s
                (world.ax, world.ay, world.az, world.bx, world.by, world.bz, world.radius) = (u.x, u.y, u.z, v.x, v.y, v.z, s.radius * size)
                lines.append(world)
            }
        }
    }

    private func move(_ a: Sailor, _ w: Watch, _ pose: BoatPose, _ scale: Double, _ time: Double, _ p: Vec2, _ d: Double) {
        let step = a.elapsed, phase = Double(w.boat) * 1.986
        a.elapsed = 0
        let age = a.reply.map { time - $0.start } ?? .infinity
        if age >= Self.settle || age < 0 || d > 16 { a.reply = nil }
        let replying = a.reply != nil && age < Self.answer
        a.greet = max(0, a.greet - step)
        if !a.near && d < 13.4 { (a.near, a.greet) = (true, 1.38) }
        if d > 19 { a.near = false }
        let working = sin((time + phase * 2) * (0.47 + 0.022 * Double(w.boat % 5))) > -0.16
        a.gesture = replying || a.greet > 0 ? .greet : working ? .work : .idle
        var bearing = 0.17 * sin(phase + time * 0.78)
        if a.near {
            let at = Self.aft(pose, scale), v = atan2(p.x - at.x, at.z - p.z) + pose.yaw - .pi / 2
            bearing = atan2(sin(v), cos(v))
            // He keeps looking over the same shoulder when a swimmer crosses the stern.
            if abs(bearing) > 2.68 { bearing = (a.look < -0.23 ? -1 : 1) * abs(bearing) }
        }
        func damp(_ v: Double, _ t: Double, _ rate: Double) -> Double { let k = 1 - exp(-rate * step); return (1 - k) * v + k * t }
        a.look = damp(a.look, clamp(bearing, -1, 1), 4.8)
        a.actor.update(FigureState(at: Point3(x: Self.stern, y: Self.boards, z: 0), height: w.height / scale, build: 0.945 + Double(w.boat % 4) * 0.035,
                                   heading: .pi / 2 + 0.24 * a.look, time: time, phase: phase, look: a.look, gesture: a.gesture,
                                   attention: a.greet > 0 ? 3.4 : 0, isNear: d < 10),
                       dt: step, distance: d, portrait: portraits.contains(w.figure))
        if let r = a.reply { a.actor.answer(work: r.work, raised: r.raised, age: age, dt: step, time: time + phase, look: a.look, bearing: bearing) }
        a.work = damp(a.work, a.gesture == .work ? 1 : 0, 7)
        haul(a, (replying ? 1 - smoothstep(age, 0, 0.15) : 1) * a.work * (1 - smoothstep(d, 14, 22)))
    }

    /// The line from the rail through both palms to the coil on the boards, in the space of the boat.
    private func haul(_ a: Sailor, _ blend: Double) {
        a.line.removeAll(keepingCapacity: true)
        if blend < 0.03 { return }
        func palm(_ j: Int) -> Point3 {
            let u = a.actor.joint(j), v = a.actor.joint(j + 1)
            return Point3(x: 0.35 * u.x + 0.65 * v.x, y: 0.35 * u.y + 0.65 * v.y, z: 0.35 * u.z + 0.65 * v.z)
        }
        let chain = [Point3(x: -1.48, y: 0.759, z: -0.991), palm(14), palm(26), Point3(x: -1.12, y: 0.474, z: 0.43)]
        for i in 0..<3 {
            var from = chain[i]
            for j in 1...6 {
                let u = Double(j) / 6, a0 = chain[i], b0 = chain[i + 1]
                let to = Point3(x: mix(a0.x, b0.x, u), y: mix(a0.y, b0.y, u) - (i == 1 ? 0.081 : 0.103) * 4 * u * (1 - u), z: mix(a0.z, b0.z, u))
                a.line.append(CordSegment(from, to, 0.012 * blend, color: Self.cord))
                from = to
            }
        }
    }

    /// 31 skinning matrices, as `Townspeople.joints(of:)`.
    public func joints(of id: Int) -> [Mat4] { active[-id]?.actor.joints ?? [] }
}
