// Things that the app lays in the baked village with shapes of cenario.bin: the market of the street and the gear of the beach.
// They join the baked draws when the scenery is loaded. Goods, jars and benches are loose objects of the physics.
import Foundation

public struct Dressing {
    /// A shape and the distances between which it is drawn.
    struct Shape: Hashable { let name: String; let near, far: Float; var moves = false, light: Float = 1 }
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
        let isPale = Bedrock.isStone(name) && Bedrock.isPale(p.x, p.z)
        lists[Shape(name: name, near: Float(near), far: Float(far), light: isPale ? Bedrock.wallLight : 1), default: []]
            .append(SceneryInstance(at: p, turn, scale: size, tone: isPale ? Bedrock.wallTone : tone))
    }
    /// A shape of the workshop, which has a plainer copy for the distance.
    mutating func layBoth(_ name: String, at p: Point3, _ turn: Rotation3, size: Float3, tone: UInt32 = 0xffffff, change: Double, far: Double) {
        lay(name, at: p, turn, size: size, tone: tone, far: change)
        lay(name + " longe", at: p, turn, size: size, tone: tone, near: change, far: far)
    }

    /// Who works where (Labours.swift), and the solids that people walk on.
    private(set) var labours: [Labour] = [], floors: [Obstacle] = []
    mutating func labour(_ l: Labour) { labours.append(l) }
    mutating func pave(_ o: Obstacle) { floors.append(o) }
    /// What was planted: x, y, z and size (Plantings.swift).
    private(set) var plants: [PlantBed.Kind: [SIMD4<Float>]] = [:]
    mutating func grow(_ kind: PlantBed.Kind, _ p: SIMD4<Float>) { plants[kind, default: []].append(p) }
    mutating func forgetShapes() { (lists, plants) = ([:], [:]) }

    public private(set) var monuments: [Monument] = []
    mutating func raise(_ m: Monument) { monuments.append(m) }
    /// The house where he lives (Home/HomeHouse.swift).
    private(set) var house: Dwelling?
    mutating func settle(_ h: Dwelling) { house = h }

    public private(set) var halls: [Hall] = []
    mutating func found(_ h: Hall) { halls.append(h) }

    /// Stairs that lead to terraces. Their stones are drawn with the house.
    public private(set) var flights: [Flight] = []
    mutating func climb(_ f: Flight) {
        flights.append(f)
        solids += f.steps.map { solid(f.home, $0) }
    }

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
    /// The posts of the roofs of timber (`Madeiramento`, src/roof-life-art.ts). They stop nobody, but nobody sits down among them.
    private(set) var posts: [Vec2] = []
    mutating func posts(_ p: Vec2, _ rot: Double) {
        for u in [-1.306, 1.306] { for v in [-0.762, 0.762] { posts.append(buildingPoint(Frame(x: p.x, z: p.z, rot: rot), u, v)) } }
    }
    mutating func screen(_ o: Obstacle) { screens.append(o) }

    /// The draws to add to those of the file, with their instances after `first`. Neighbours are drawn together. A shape that an
    /// older file does not have is left out.
    public func chunks(_ file: SceneryFile, first: Int) -> (chunks: [SceneryChunk], instances: [SceneryInstance]) {
        var known: [String: SceneryChunk] = [:]
        for c in file.chunks where known[c.name] == nil { known[c.name] = c }
        var chunks: [SceneryChunk] = [], all: [SceneryInstance] = []
        struct Cell: Hashable { let x, z: Int }
        let lists = lists.merging(Self.boulders(file, known)) { $0 + $1 }
        func order(_ s: Shape) -> (String, Float, Float, Float, Int) { (s.name, s.near, s.far, s.light, s.moves ? 1 : 0) }
        func side(_ s: Shape) -> Double { min(120, max(26, Double(s.far) * 0.8)) }
        let shapes = lists.sorted { order($0.key) < order($1.key) }
        // A shape and its plainer copy for the distance often stand in the same places. Those are kept once: every cell of the copy
        // is a square of cells of the shape.
        var kept: [Shape: [Cell: Range<Int>]] = [:]
        for (shape, list) in shapes {
            guard let model = known[shape.name] else { continue }
            var places = kept[shape] ?? [:]
            if places.isEmpty {
                let copy = shapes.first { $0.key.name == shape.name + " longe" && $0.key.far > shape.far && $0.value == list }?.key
                let across = copy.map { max(1, Int((side($0) / side(shape)).rounded())) } ?? 1, size = copy.map { side($0) / Double(across) } ?? side(shape)
                func large(_ c: Cell) -> Cell { Cell(x: Int((Double(c.x) / Double(across)).rounded(.down)), z: Int((Double(c.z) / Double(across)).rounded(.down))) }
                let cells = Dictionary(grouping: list) { Cell(x: Int((Double($0.x) / size).rounded(.down)), z: Int((Double($0.z) / size).rounded(.down))) }
                var wide: [Cell: Range<Int>] = [:]
                for (cell, whole) in cells.keys.map({ ($0, large($0)) }).sorted(by: { ($0.1.x, $0.1.z, $0.0.x, $0.0.z) < ($1.1.x, $1.1.z, $1.0.x, $1.0.z) }) {
                    let start = all.count
                    all += cells[cell]!
                    places[cell] = start..<all.count
                    wide[whole] = (wide[whole]?.lowerBound ?? start)..<all.count
                }
                if let copy { kept[copy] = wide }
            }
            for (_, own) in places.sorted(by: { ($0.key.x, $0.key.z) < ($1.key.x, $1.key.z) }) {
                chunks.append(model.laid(Array(all[own]), start: first + own.lowerBound, near: shape.near, far: shape.far, moves: shape.moves, light: shape.light))
            }
        }
        return (chunks, all)
    }

    /// The shapes of the baked shore that the rocks of the workshop replace: balls of 80 and of 20 faces.
    private static let retired: Set<String> = ["Blocos da margem", "Seixos de basalto"]
    /// The loose stones of the fields have no name in the web version: black solids of twelve pentagons.
    private static func isFieldStone(_ c: SceneryChunk) -> Bool { c.name.isEmpty && c.indexCount == 108 }
    public static func replaces(_ c: SceneryChunk) -> Bool { retired.contains(c.name) || isFieldStone(c) || isShrub(c) }

    /// From this height on a stone has a body. It is more than a step, or he would hop up and down over a field.
    private static let lowest: Float = 0.24
    /// The bodies of those stones, which the web version only drew.
    static func bodies(_ file: SceneryFile, _ t: Terrain) -> [Obstacle] {
        var known: [String: SceneryChunk] = [:]
        for c in file.chunks where known[c.name] == nil { known[c.name] = c }
        var out: [Obstacle] = []
        for (shape, list) in boulders(file, known) where shape.near == 0 {
            guard let rock = known[shape.name] else { continue }
            for one in list {
                let p = Vec2(Double(one.x), Double(one.z)), ground = t.heightAt(p), high = Double(one.y + (rock.low.y + rock.size.y) * halfValue(one.scale.y)) - ground
                guard high > Double(lowest) * 0.9, ground > -1 else { continue }
                let half = 0.2 * Double(rock.size.x * halfValue(one.scale.x) + rock.size.z * halfValue(one.scale.z))
                out.append(Obstacle(x: p.x, z: p.z, hx: half, hz: half, rot: 0, bottom: ground - 0.6, top: ground + max(bodyStep + 0.04, high * 0.92)))
            }
        }
        return out.sorted { ($0.x, $0.z) < ($1.x, $1.z) }
    }

    /// A rock of the workshop in the place, the size and the turn of each of those.
    private static func boulders(_ file: SceneryFile, _ known: [String: SceneryChunk]) -> [Shape: [SceneryInstance]] {
        let rocks = (1...4).compactMap { known["Feira / rocha \($0)"] }
        guard rocks.count == 4 else { return [:] }
        var out: [Shape: [SceneryInstance]] = [:]
        file.body.withUnsafeBytes { raw in
            for c in file.chunks where replaces(c) && !isShrub(c) {
                let inField = isFieldStone(c)
                for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                    var one = raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)
                    let k = i % 4, rock = rocks[k], ends = rock.low + rock.size
                    let half = Float3(halfValue(one.scale.x), halfValue(one.scale.y), halfValue(one.scale.z))
                    // As wide as the ball was, and its middle where the ball had it.
                    let was = inField ? c.size : Float3(2, 2, 2)
                    var s = Float3(half.x * was.x / rock.size.x, half.y * was.y / rock.size.y, half.z * was.z / rock.size.z)
                    // Nothing between a pebble and a stone that he walks around: a foot goes over the one and not through the other.
                    if inField, rock.size.y * s.y < lowest { s.y = min(s.y, 0.1 / rock.size.y) }
                    // The stones of the fields stand on the ground instead.
                    one.y += inField ? c.low.y * half.y - rock.low.y * s.y : -(rock.low.y + ends.y) / 2 * s.y
                    one.scale = [halfFloat(s.x), halfFloat(s.y), halfFloat(s.z), 0]
                    one.color = colorBytes((inField ? [0xe6dccb, 0xc9c0b3, 0xf6eee0] : [0x9da0a3, 0x86898d, 0xaba79f])[i % 3])
                    let name = "Feira / rocha \(k + 1)", isLarge = half.x > 0.4
                    if inField {
                        out[Shape(name: name, near: 0, far: isLarge ? 34 : 13), default: []].append(one)
                        out[Shape(name: name + " longe", near: isLarge ? 34 : 13, far: isLarge ? 260 : 90), default: []].append(one)
                        continue
                    }
                    if isLarge { out[Shape(name: name, near: 0, far: 40), default: []].append(one) }
                    out[Shape(name: name + " longe", near: isLarge ? 40 : 0, far: isLarge ? 420 : 90), default: []].append(one)
                }
            }
        }
        return out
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
