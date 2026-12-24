// What the renderer draws of the court in every frame besides the walls: the baked shapes that move, and the bodies of the
// people. Port of the drawing in src/templo/main.ts and of the turning leaves in src/templo/east-door.ts.
import Foundation

/// The baked shapes that the app places: furniture, goods, money, the two leaves of the east door and the shade under the feet.
public final class TempleShapes {
    private static let silver = colorBytes(0xf4f1e8), bronze = colorBytes(0xd9974a), worn = colorBytes(0xcfcbc0)
    private let furniture: [TemplePhysics.Kind: Int]
    private let coin, contact: Int
    /// North, then south: wood and bronze of each leaf.
    private let leaves: [[Int]]

    /// `s` is ios/Assets/templo.bin.
    public init(_ s: SceneryFile) throws {
        let named = Dictionary(s.chunks.enumerated().filter { $1.isPlaced }.map { ($1.name, $0) }) { first, _ in first }
        func find(_ name: String) throws -> Int {
            guard let i = named["Templo / " + name] else { throw SceneryError.damaged("Templo / " + name) }
            return i
        }
        furniture = Dictionary(uniqueKeysWithValues: try TemplePhysics.Kind.allCases.map { ($0, try find($0.rawValue)) })
        (coin, contact) = (try find("moeda"), try find("contato"))
        leaves = try ["norte", "sul"].map { side in try ["Travessas e pranchas", "Ferragens e argola"].map { try find("folha \(side) \($0)") } }
    }

    public func drawn(_ g: TempleSimulation, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Int: [SceneryInstance]] = [:]
        for p in g.physics.pieces { lists[furniture[p.kind]!, default: []].append(SceneryInstance(at: p.position, p.rotation)) }
        // A little over their size: at four metres a true coin is a single pixel.
        let size = Float3(1.3, 1.5, 1.3)
        lists[coin] = g.physics.coins.enumerated().map { i, c in
            var one = SceneryInstance(at: c.position, c.rotation, scale: size)
            one.color = i % 5 == 3 ? Self.bronze : i % 7 == 2 ? Self.worn : Self.silver
            return one
        }
        for (i, hinge) in TempleDoor.hinges.enumerated() {
            let turn = Rotation3(yaw: (i == 0 ? 1 : -1) * g.door.open * TempleDoor.swing)
            for shape in leaves[i] { lists[shape] = [SceneryInstance(at: Point3(hinge, y: 0), turn)] }
        }
        lists[contact] = ([g.hero.pos] + g.people.people.filter { $0.mode != .gone }.map(\.pos) + g.pilgrims.map(\.pos)).map {
            SceneryInstance(at: Point3($0, y: 0.004), Rotation3())
        }
        return LoosePieces.runs(lists, limit: limit)
    }
}

extension TempleSimulation {
    var pilgrims: [GalleryPilgrim] { GalleryPilgrim.places.map { GalleryPilgrim($0.side, $0.index, time: time) } }
}

/// The bodies of the court, in the figures of the village.
public final class TempleCrowd {
    /// Figures whose close-up mesh is on the GPU.
    public var portraits: Set<String> = []
    private let bodies: [(proxy: Resident, actor: PersonActor)]
    private let costumes: [Int: Costume]
    private var seats: [Int: [Mat4]] = [:]
    /// A robe that hangs below the knee when its wearer sits: how much of its length is left, gathered on the lap, and how far its
    /// front and its back fall over the knees. More than this and the seat of a chair would show through; the weaver has a stool.
    private static let robes: [String: (left: Double, front: Double, back: Double)] = [
        "anciao": (0.776, 0.45, 0), "tecela": (0.578, 0.9, 0.45), "feirante": (0.652, 0.45, 0), "hortela": (0.628, 0.45, 0),
    ]

    public init(_ g: TempleSimulation, catalog: PersonCatalog) {
        // Who sits is measured on the formulas; who stands or walks does it as recorded.
        let figures = catalog.people.mapValues { PersonFigure($0) }, lively = catalog.people.mapValues { PersonFigure($0, walks: catalog.walks) }
        func body(_ id: Int, _ model: Int, _ palette: Int, _ height: Double, _ build: Double, at: Vec2, phase: Double) -> Resident {
            Resident(id: id, model: model, palette: palette % 8, occupation: 0, purpose: .neighbour, station: nil, watch: nil, deck: false, route: [],
                     pos: at, y: 0, heading: 0, height: height, build: build, stride: 0, phase: phase, pace: 0, wait: 0)
        }
        let court = g.people.people.enumerated().map { i, p in
            body(i, p.spot.model, p.spot.palette, p.spot.height, p.spot.build, at: p.pos, phase: Double(p.spot.model) * 1.3)
        }
        let outside = zip(GalleryPilgrim.places, g.pilgrims).enumerated().map { i, one in
            let (place, p) = one, seed = (place.side == .south ? 1 : 6) + place.index
            return body(court.count + i, 3 * seed % PersonCatalog.cast.count, seed * 7 % 12, p.height, p.build, at: p.pos, phase: 1.9 * Double(place.index))
        }
        // Only the robes of the ten are measured for a seat.
        let standing = zip(court, g.people.people).filter { !$1.spot.seated }.map(\.0) + outside
        let worn = StreetCasting.costumes(standing, catalog) ?? [:]
        costumes = worn
        let seated = Set(zip(court, g.people.people).filter { $1.spot.seated }.map(\.0.id))
        bodies = (court + outside).map { r in (r, PersonActor((seated.contains(r.id) ? figures : lively)[worn[r.id]?.figure ?? PersonCatalog.cast[r.model]]!)) }
    }

    /// Once a frame, after the simulation. `eye` is the camera.
    public func update(_ g: TempleSimulation, _ dt: Double, eye: Point3) -> [DrawnPerson] {
        var drawn: [DrawnPerson] = []
        func draw(_ i: Int, seated: Double = 0) {
            let (r, actor) = bodies[i], figure = actor.figure.spec
            r.time = g.time
            r.lod = distance(r.pos, g.hero.pos) < 9 ? 0 : 1
            actor.update(r, dt: dt, distance: hypot(r.pos.x - eye.x, r.pos.z - eye.z), portrait: portraits.contains(figure.id))
            seats[i] = seated > 0.001 ? Self.sit(actor.joints, figure, seated) : nil
            drawn.append(DrawnPerson(id: r.id, figure: figure.id, palette: costumes[r.id]?.isNatural == true ? -1 : r.palette, position: Point3(r.pos, y: 0), heading: r.heading,
                                     level: actor.level, root: actor.root, basket: nil))
        }
        for (i, p) in g.people.people.enumerated() where p.mode != .gone {
            let r = bodies[i].proxy
            (r.pos, r.heading, r.stride, r.speed, r.look, r.gesture) = (p.pos, p.heading, p.stride, p.speed, p.look, p.gesture)
            draw(i, seated: p.seated)
        }
        for (i, p) in g.pilgrims.enumerated() {
            let r = bodies[g.people.people.count + i].proxy
            (r.pos, r.heading, r.stride, r.speed, r.look) = (p.pos, p.heading, p.stride, p.speed, p.look)
            draw(g.people.people.count + i)
        }
        return drawn
    }

    /// 31 skinning matrices in the space of the mesh, as `Townspeople.joints(of:)`.
    public func joints(of id: Int) -> [Mat4] { seats[id] ?? bodies[id].actor.joints }

    /// The standing pose, sat down: hips on the seat, thighs forward, shins down. `k` is 1 on the seat.
    static func sit(_ standing: [Mat4], _ figure: PersonSpec, _ k: Double) -> [Mat4] {
        var joints = standing
        func pivot(_ j: Int) -> Float3 {
            let p = figure.rig.joints[j].pivot
            return Float3(Float(p[0]), Float(p[1]), Float(p[2]))
        }
        /// How far a joint is bent forward from its parent.
        func bend(_ j: Int, _ parent: Int) -> Double {
            let along = joints[j].c1, up = joints[parent].c1, front = joints[parent].c2
            return Double(atan2((along * front).sum(), (along * up).sum()))
        }
        for leg in [7, 19] {
            let hems = [leg + 10, leg + 11]
            for (j, parent, to, carried) in [(leg, 0, -1.45, [leg + 1, leg + 2, leg + 3] + hems), (leg + 1, leg, 1.5, [leg + 2, leg + 3]), (leg + 2, leg + 1, -0.05, [leg + 3])] {
                // What the joint carries turns with it, about its pivot.
                let turn = joints[j].turning(by: (to - bend(j, parent)) * k, about: pivot(j))
                for i in [j] + carried { joints[i] = turn * joints[i] }
            }
            guard let robe = robes[figure.id] else { continue }
            let shorter = Mat4(translation: Float3(0, 0, 0), rotation: Float4(0, 0, 0, 1), scale: Float3(1, Float(1 + (robe.left - 1) * k), 1))
            for (h, fall) in zip(hems, [robe.front, robe.back]) {
                let at = pivot(h), turn = joints[h].turning(by: (fall - bend(h, leg)) * k, about: at)
                joints[h] = turn * joints[h] * .translation(at) * shorter * .translation(-at)
            }
        }
        // The original lowers its own residents 0.42. These have other legs: this puts their soles on the floor and their hips on the seat.
        let down = Float(0.372 * k * figure.rig.height / 1.73)
        for i in joints.indices { joints[i].c3.y -= down }
        return joints
    }
}

private extension Mat4 {
    /// The motion of the world that turns this rigid joint about its own x axis at `pivot`.
    func turning(by angle: Double, about pivot: Float3) -> Mat4 {
        let at = point(pivot), back = Mat4(Float4(c0.x, c1.x, c2.x, 0), Float4(c0.y, c1.y, c2.y, 0), Float4(c0.z, c1.z, c2.z, 0), Float4(0, 0, 0, 1))
        let own = Mat4(Float4(c0.x, c0.y, c0.z, 0), Float4(c1.x, c1.y, c1.z, 0), Float4(c2.x, c2.y, c2.z, 0), Float4(0, 0, 0, 1))
        return .translation(at) * own * Mat4(translation: Float3(0, 0, 0), rotation: Rotation3.aroundX(angle).float4, scale: Float3(1, 1, 1)) * back * .translation(-at)
    }
}
