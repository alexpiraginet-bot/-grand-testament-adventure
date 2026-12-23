// Things that the app lays in the baked village with shapes of cenario.bin: the market of the street and the gear of the beach.
// They join the baked draws when the scenery is loaded. Goods, jars and benches are loose objects of the physics.
import Foundation

public struct Dressing {
    /// A shape and the distances between which it is drawn.
    struct Shape: Hashable { let name: String; let near, far: Float; var moves = false }
    /// One of the shapes of a loose thing, from the ground it stands on.
    struct Part { let name: String; var lift = 0.0, spin = 0.0, scale = 1.0; var tone: UInt32 = 0xffffff; var far = 40.0 }

    public init() {}

    private(set) var lists: [Shape: [SceneryInstance]] = [:]
    /// What stops feet, sight and the camera.
    public private(set) var solids: [Obstacle] = []
    /// Cloths, which only the camera avoids.
    public private(set) var screens: [Obstacle] = []

    mutating func lay(_ name: String, at p: Point3, _ turn: Rotation3, scale: Double = 1, tone: UInt32 = 0xffffff, near: Double = 0, far: Double = 60) {
        let s = Float(scale)
        lists[Shape(name: name, near: Float(near), far: Float(far)), default: []].append(SceneryInstance(at: p, turn, scale: Float3(s, s, s), tone: tone))
    }
    mutating func lay(_ name: String, at p: Point3, _ turn: Rotation3, size: Float3, tone: UInt32 = 0xffffff, near: Double = 0, far: Double = 60) {
        lists[Shape(name: name, near: Float(near), far: Float(far)), default: []].append(SceneryInstance(at: p, turn, scale: size, tone: tone))
    }
    /// A shape of the workshop, which has a plainer copy for the distance.
    mutating func layBoth(_ name: String, at p: Point3, _ turn: Rotation3, size: Float3, tone: UInt32 = 0xffffff, change: Double, far: Double) {
        lay(name, at: p, turn, size: size, tone: tone, far: change)
        lay(name + " longe", at: p, turn, size: size, tone: tone, near: change, far: far)
    }

    public private(set) var monuments: [Monument] = []
    mutating func raise(_ m: Monument) { monuments.append(m) }

    /// Boats on the sand, whose hulls Shipwright.swift builds.
    public private(set) var hulls: [Shipwright.Beached] = []
    mutating func beach(_ kind: Shipwright.Kind, at p: Point3, _ turn: Rotation3, scale: Double, tone: UInt32) {
        let s = Float(scale)
        hulls.append(.init(kind: kind, instance: SceneryInstance(at: p, turn, scale: Float3(s, s, s), tone: tone)))
    }

    /// A cloth that the wind moves up to `change` metres away. From there on it is a still shape.
    public struct Awning: Sendable { let instance: SceneryInstance, change: Double }
    public private(set) var awnings: [Awning] = []
    /// `kind` chooses among the folds that the distance shows.
    mutating func hang(_ kind: Int, at p: Point3, _ turn: Rotation3, size: Float3, tone: UInt32, change: Double, far: Double) {
        lay(["Feira / toldo", "Feira / toldo 2", "Feira / toldo 3"][kind % 3] + " longe", at: p, turn, size: size, tone: tone, near: change, far: far)
        awnings.append(Awning(instance: SceneryInstance(at: p, turn, scale: size, tone: tone), change: change))
    }

    /// Things that can be pushed, lifted and dropped, after those of the village.
    public private(set) var loose: [ObjectPlacement] = []
    private static let before = (try? ObjectLayout.cafarnaum().placements.count) ?? 0

    /// `p` is the ground or the board under the middle of the thing. `stops` keeps feet out of it.
    mutating func set(_ kind: ObjectKind, at p: Point3, yaw: Double, half: Point3, stops: Bool = true, _ parts: [Part]) {
        let link = Self.before + loose.count + 1
        guard link < 65535 else { return }
        var placed = ObjectPlacement(id: "feira:\(loose.count)", kind: kind, center: Point3(x: p.x, y: p.y + half.y, z: p.z), half: half, angle: yaw)
        if stops { placed.box = Obstacle(x: p.x, z: p.z, hx: half.x * 0.9, hz: half.z * 0.9, rot: yaw, bottom: p.y - 0.1, top: p.y + half.y * 2) }
        loose.append(placed)
        for part in parts {
            let size = Float(part.scale)
            var one = SceneryInstance(at: Point3(x: p.x, y: p.y + part.lift, z: p.z), Rotation3(yaw: yaw + part.spin), scale: Float3(size, size, size), tone: part.tone)
            one.scale.w = UInt16(link)
            lists[Shape(name: part.name, near: 0, far: Float(part.far), moves: true), default: []].append(one)
        }
    }

    /// Everything that keeps walkers away.
    var footing: [Obstacle] { solids + loose.compactMap(\.box) }

    mutating func stop(_ o: Obstacle) { solids.append(o) }
    mutating func screen(_ o: Obstacle) { screens.append(o) }

    /// The draws to add to those of the file, with their instances after `first`. Neighbours are drawn together. A shape that an
    /// older file does not have is left out.
    public func chunks(_ file: SceneryFile, first: Int) -> (chunks: [SceneryChunk], instances: [SceneryInstance]) {
        var known: [String: SceneryChunk] = [:]
        for c in file.chunks where known[c.name] == nil { known[c.name] = c }
        var chunks: [SceneryChunk] = [], all: [SceneryInstance] = []
        struct Cell: Hashable { let x, z: Int }
        for (shape, list) in lists.sorted(by: { ($0.key.name, $0.key.near, $0.key.far, $0.key.moves ? 1 : 0) < ($1.key.name, $1.key.near, $1.key.far, $1.key.moves ? 1 : 0) }) {
            guard let model = known[shape.name] else { continue }
            let size = min(120, max(26, Double(shape.far) * 0.8))
            let cells = Dictionary(grouping: list) { Cell(x: Int((Double($0.x) / size).rounded(.down)), z: Int((Double($0.z) / size).rounded(.down))) }
            for cell in cells.keys.sorted(by: { ($0.x, $0.z) < ($1.x, $1.z) }) {
                let own = cells[cell]!
                chunks.append(model.laid(own, start: first + all.count, near: shape.near, far: shape.far, moves: shape.moves))
                all += own
            }
        }
        return (chunks, all)
    }
}

extension ObjectLayout {
    /// The loose things of the village and those of the fairs and houses of the whole world.
    public static func everywhere(_ world: Cafarnaum) throws -> ObjectLayout {
        var all = try cafarnaum()
        all.placements += world.dressing.loose
        return all
    }
}
