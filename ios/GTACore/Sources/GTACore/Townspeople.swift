// Who is drawn now, at which detail and in which pose: port of src/crowd-scene.ts and src/portage.ts without the drawing.
import Foundation

public struct DrawnBasket: Sendable {
    public let kind: Cargo
    /// See `BasketMesh(_:level:)`.
    public let level: Int
    /// Basket mesh to world.
    public let transform: Mat4
}

/// What somebody at work holds.
public struct DrawnTool: Sendable {
    public let kind: Tool
    /// `ToolMesh` to world.
    public let transform: Mat4
}

/// One person to draw in this frame.
public struct DrawnPerson: Sendable {
    /// The same person in every session.
    public let id: Int
    /// Key of the figure in `PersonCatalog.people`: which mesh and which pictures.
    public let figure: String
    /// Colour of the clothes for `clothLook`. −1 leaves them as the figure was made.
    public let palette: Int
    /// Feet, in the coordinates of the world: x east, y up, z south.
    public let position: Point3
    /// 0 is north (−z) and π/2 is east. Already inside `root`.
    public let heading: Double
    /// 0 is the only level of the portrait file; 1, 2 and 3 are `levels[0...2]` of the street file.
    public let level: Int
    /// Model to world. The mesh faces +z and is scaled to the height and breadth of the person.
    public let root: Mat4
    public let basket: DrawnBasket?
    public var tool: DrawnTool?
    /// From `LoafMesh` to the world, for the piece of bread in his right hand. It leaves the picture with him.
    public var bread: Mat4?
    /// Below 1 while he comes into view from far away.
    public var fade: Float = 1
    /// What suffering has left on the body and the clothes of somebody of a scene.
    public var marks = BodyMarks()
    /// The original drops the shadow of the farthest level.
    public var castsShadow: Bool { level < 3 }
}

public final class Townspeople {
    public let crowd: StreetCrowd
    /// Stalls, wells and benches where they sell and rest.
    public let market: [Station]
    /// Where one stands at the workshop tables.
    let tables: [Vec2]
    let worktops: [Worktop]
    /// Figures whose portrait file is already on the GPU. Until then their closest people wear the best street level.
    public var portraits: Set<String> = []
    /// In the order of `crowd.near`, nearest first, without the ones hidden behind walls.
    public private(set) var drawn: [DrawnPerson] = []
    /// Only this one is drawn: to film how somebody walks.
    public var alone: Int?

    /// The hour that the people live by, and who was asked last. Nil: always the hours of the day.
    var hour: Double?, turn = 0
    /// False until everybody is where the hour wants him.
    var isSettled = false
    private(set) lazy var wayHome = WayHome(physics)
    private(set) lazy var circle = StreetCircle(physics, crowd)

    private struct Entry { let actor: PersonActor; var visible = true; var next = 0.0 }
    private let physics: VillagePhysics
    private let figures: [PersonFigure], later: [String: PersonFigure]
    private let costumes: [Int: Costume]?
    private var active: [Int: Entry] = [:]
    private var lastEye = Point3(x: .infinity, y: .infinity, z: .infinity)
    private var time = 0.0

    /// `physics` answers whether a wall hides somebody. Pass the one the hero walks in.
    let catalog: PersonCatalog

    public init(_ plan: StreetPlan, catalog: PersonCatalog, physics: VillagePhysics, activity: StreetActivity = .light) {
        self.catalog = catalog
        market = plan.market
        tables = plan.work
        worktops = plan.worktops
        crowd = plan.region == nil ? StreetCrowd(plan, activity: activity) : StreetCrowd(region: plan, activity: activity)
        figures = PersonCatalog.cast.indices.map { PersonFigure(catalog.person(model: $0), walks: catalog.walks) }
        later = Dictionary(uniqueKeysWithValues: catalog.later.compactMap { id in catalog.people[id].map { (id, PersonFigure($0, walks: catalog.walks)) } })
        costumes = StreetCasting.costumes(crowd.people, catalog)
        self.physics = physics
        // Nobody is sent faster than his legs go.
        if catalog.walks != nil {
            crowd.hasMass = true
            for r in crowd.people where !r.loop { r.pace = Manner.fitting(r).pace(r.pace) }
        }
    }

    /// Once per frame, after the hero has moved. `eye` is the camera. With `dt` 0 nobody moves, as in a pause.
    @discardableResult
    public func update(player: Vec2, feetY: Double, dt: Double, eye: Point3, companions: [Companion] = [], way: Vec2? = nil) -> [DrawnPerson] {
        time += dt
        // A camera cut cannot wait for the next line-of-sight test.
        let dx = eye.x - lastEye.x, dy = eye.y - lastEye.y, dz = eye.z - lastEye.z
        let cut = dx * dx + dy * dy + dz * dz > (dt == 0 ? 0.03 * 0.03 : 1)
        lastEye = eye
        if let hour, dt > 0 { keepHours(hour, dt, player: player, eye: eye) }
        crowd.update(player: player, dt: dt, companions: companions, eye: Vec2(eye.x, eye.z), inLane: !crowd.isAbove(physics, player, feetY), way: way)
        let wanted = Set(crowd.near.map(\.id))
        for id in active.keys where !wanted.contains(id) { active[id] = nil }
        drawn.removeAll(keepingCapacity: true)
        keepOutOfStep()
        for r in crowd.near {
            var e = active[r.id] ?? Entry(actor: PersonActor(figure(r)))
            // People within 8 m are always drawn: nobody may become an invisible obstacle.
            if squared(r.pos, player) < 8 * 8 {
                e.visible = true
            } else if cut || time >= e.next {
                e.next = time + 0.13 + Double(r.id % 7) * 0.027
                e.visible = sees(eye, r, r.height) || sees(eye, r, 0.79)
            }
            active[r.id] = e
            if let alone, r.id != alone { continue }
            if e.visible {
                drawn.append(pose(r, e.actor, dt, hypot(r.pos.x - eye.x, r.pos.z - eye.z)))
                if let fade = wayHome.fade(r.id) { drawn[drawn.count - 1].fade = Float(fade) }
            }
        }
        return drawn
    }

    /// Whether recordings lead the steps of this one.
    func isLed(_ id: Int) -> Bool { active[id]?.actor.isLed ?? false }
    /// 0…1 from one foot that comes down to the next one, while recordings lead his steps.
    func beat(_ id: Int) -> Double? { active[id]?.actor.beat }

    /// Two who walk near each other never put their feet down together: each hurries or lingers a little until the steps of one fall between those of the other.
    private func keepOutOfStep() {
        beats.removeAll(keepingCapacity: true)
        for r in crowd.near {
            guard let actor = active[r.id]?.actor else { continue }
            actor.tempo = 1
            if let beat = actor.beat { beats.append((actor, r.pos, beat)) }
        }
        for i in beats.indices {
            for k in beats.indices.dropFirst(i + 1) {
                let far = squared(beats[i].at, beats[k].at)
                guard far < 8 * 8 else { continue }
                // Those who come towards each other pass within some seconds: it begins before they meet.
                let apart = beats[k].beat - beats[i].beat, push = 0.1 * min(1, 9 / far) * clamp(2.5 * cos(.pi * (apart - apart.rounded(.down))), -1, 1)
                beats[k].actor.tempo = clamp(beats[k].actor.tempo + push, 0.9, 1.1)
                beats[i].actor.tempo = clamp(beats[i].actor.tempo - push, 0.9, 1.1)
            }
        }
    }
    private var beats: [(actor: PersonActor, at: Vec2, beat: Double)] = []

    /// 31 skinning matrices in the space of the mesh: world = root × Σ weight × joints[joint] × vertex.
    /// Whoever sits has four more for the cloth over his knees.
    public func joints(of id: Int) -> [Mat4] { active[id].map { crowd.people[id].seat > 0 ? $0.actor.staged : $0.actor.joints } ?? [] }
    /// His closed right hand in the world, with the axes of `PersonActor.fist`. Nil when he is not drawn.
    func fist(of id: Int) -> Mat4? { active[id].flatMap { $0.actor.level < 0 ? nil : $0.actor.fist } }

    /// His two soles, the left one first. Empty for who is far away or hidden.
    func soles(of id: Int) -> [Sole] { active[id].flatMap { $0.visible ? $0.actor.soles : nil } ?? [] }

    private func figure(_ r: Resident) -> PersonFigure {
        guard let id = costumes?[r.id]?.figure else { return figures[r.model] }
        return later[id] ?? PersonCatalog.cast.firstIndex(of: id).map { figures[$0] } ?? figures[r.model]
    }

    func sees(_ eye: Point3, _ r: Resident, _ up: Double) -> Bool { physics.ray(eye, Point3(r.pos, y: r.y + up), radius: 0.015) == 1 }

    private func pose(_ r: Resident, _ actor: PersonActor, _ dt: Double, _ distance: Double) -> DrawnPerson {
        let figure = actor.figure.spec.id
        if r.seat > 0 {
            let f = FigureState(at: Point3(r.pos, y: r.y), height: r.height, build: r.build, heading: r.heading, speed: r.speed, stride: r.stride, time: r.time, phase: r.phase, look: r.look,
                                gesture: r.gesture, isNear: r.lod == 0, manner: Manner.fitting(r))
            actor.act(f, StageBody(pose: .seat(r.seat, height: r.height)), dt: dt, distance: distance, portrait: portraits.contains(figure))
        } else { actor.update(r, dt: dt, distance: distance, portrait: portraits.contains(figure)) }
        // The ear hears the steps that the eye sees.
        if let steps = actor.steps { r.stride = steps }
        var basket: DrawnBasket?
        if let frame = actor.basket, let kind = cargo(for: r) {
            let level = actor.level == 0 && crowd.activity != .light ? 0 : actor.level < 3 ? 1 : 2
            basket = DrawnBasket(kind: kind, level: level, transform: actor.root * frame)
        }
        var tool: DrawnTool?
        if let kind = r.tool, let frame = actor.tool, actor.level < 3 { tool = DrawnTool(kind: kind, transform: actor.root * frame) }
        // The first merchant of the opening scene keeps the undyed cloth.
        let palette = costumes?[r.id]?.isNatural == true ? -1 : r.station?.id == 0 ? 0 : r.palette
        return DrawnPerson(id: r.id, figure: figure, palette: palette, position: Point3(r.pos, y: r.y),
                           heading: r.heading, level: actor.level, root: actor.root, basket: basket, tool: tool,
                           bread: r.piece > 0 && r.tool == nil && basket == nil ? FreeGestures.piece(in: actor.fist, r.piece) : nil)
    }
}

extension CameraPose {
    /// How much is seen of somebody with his feet there. Who comes between the eye and what it looks at leaves the picture, and at 0 nothing is left of him.
    /// Whoever only passes by does so all the way to him; one who has to do with him stays from a few steps off.
    public func seen(_ feet: Point3, height: Double = 1.75, passes: Bool = false) -> Double {
        let dx = target.x - eye.x, dz = target.z - eye.z, far = hypot(dx, dz)
        guard far > 0.6 else { return 1 }
        let x = feet.x - eye.x, z = feet.z - eye.z, along = (x * dx + z * dz) / far, side = abs(x * dz - z * dx) / far
        guard along > -0.5, along < (passes ? far : 3.6), side < 1.2 else { return 1 }
        let way = clamp(along / far), wide = 0.3 + 0.32 * way
        // The eye looks down on who is short enough. A head at the lower edge of the picture, before his feet, is too much already.
        let lowest = eye.y + (target.y - 1.6 - eye.y) * way - 0.25
        let between = (1 - ease((side - wide) / 0.34)) * (passes ? 1 : 1 - ease((along - 2.4) / 1.1)) * (1 - (passes ? ease((along - far + 0.6) / 0.35) : ease((along - far + 1.4) / 0.5))) * ease((feet.y + height - lowest) / 0.25)
        let close = (1 - ease((hypot(x, z) - 0.5) / 0.4)) * ease((feet.y + height + 0.3 - eye.y) / 0.25)
        return 1 - max(between * ease((along + 0.1) / 0.3), close)
    }
}

extension [DrawnPerson] {
    /// Without those who stand in front of the lens.
    public func clear(of camera: CameraPose, passes: Bool = false) -> [DrawnPerson] {
        map { p in
            let seen = camera.seen(p.position, passes: passes)
            guard seen < 1 else { return p }
            var q = p
            // The grain of the shader reaches an eighth to both sides.
            q.fade = Swift.min(p.fade, Float(1.13 * seen - 0.13))
            return q
        }
    }
}
