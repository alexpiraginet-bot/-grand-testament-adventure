// Reads the village written by ios/tools/assar-cenario.mjs. The layout of every record is described there.
import Foundation

public enum SceneryError: Error { case damaged(String) }

public struct SceneryFile {
    public struct Material: Decodable, Sendable {
        public let map, normal, rough: Int
        public let color, emissive, normalScale: [Float]
        public let lit, twoSided, leaf: Bool
        public let roughness, metalness, opacity, alphaTest: Float
        public let blend: String
    }

    public struct Texture: Decodable, Sendable {
        /// Path in the app, or nil when the picture is inside this file.
        public let file: String?
        public let width, height: Int
        public let `repeat`, srgb: Bool
        public let offset, bytes: Int?
    }

    /// x, z, half width, half depth, turn, bottom and top; the roots are x, z and radius.
    public struct Solids: Decodable, Sendable {
        public let homes, village, trees, harbor, doors, roots: [[Double]]
        /// Boxes of the loose objects, which the physics adds by itself.
        public let loose: [[Double]]
        /// Only for the walking body: counters, rungs and awning beams. Only for the camera: awnings. Only for the ground: tables and ladders.
        public let bodies, screens, later: [[Double]]
        /// Dry-stone walls that can be climbed.
        public let stones: [[Double]]
        /// Ways that the story keeps clear: two ends and a radius.
        public let story: [[Double]]

        public func cover(_ routes: [Segment]) -> CoverSite {
            CoverSite(obstacles: homes + village + harbor + loose + later, doors: doors, roots: roots,
                      routes: routes + story.map { Segment(ax: $0[0], az: $0[1], bx: $0[2], bz: $0[3], r: $0[4]) })
        }

        fileprivate var isWhole: Bool {
            (homes + village + trees + harbor + doors + loose + bodies + screens + later + stones).allSatisfy { $0.count == 7 }
                && roots.allSatisfy { $0.count == 3 } && story.allSatisfy { $0.count == 5 }
        }
    }

    /// The piers with their posts (x, height of the rope, z, sag), moored hulls (x, z, turn, half length, half beam) and boxes.
    public struct Quay: Decodable, Sendable {
        public struct Pier: Decodable, Sendable {
            public let x, z, length, half, top, base: Double
            /// Length of the stone part, which begins at the shore. The rest is boards on piles.
            public let masonry: Double?
            public let knots: [[[Double]]]
        }
        public let piers: [Pier]
        public let hulls, walk, sight: [[Double]]
        /// For each boat, the first one that looks the same from afar.
        public let far: [Int]
        /// Flames of the oil lamps: x, y, z.
        public let lamps: [[Double]]
        /// Trees where birds sing (0) and places where the lake is heard (1): kind, x, y, z.
        public let habitats: [[Double]]

        fileprivate var isWhole: Bool {
            piers.allSatisfy { $0.knots.count == 2 && $0.knots.joined().allSatisfy { $0.count == 4 } } && hulls.allSatisfy { $0.count == 5 }
                && lamps.allSatisfy { $0.count == 3 } && habitats.allSatisfy { $0.count == 4 }
                && (walk + sight).allSatisfy { $0.count == 7 }
        }
    }

    /// Map of worn soil, two bytes a texel: soil and road, shelter of walls and roots.
    public struct Soil: Decodable, Sendable {
        public let x, z, width, depth: Double
        public let columns, rows: Int
    }

    struct Header: Decodable {
        let version, chunks, vertices, indices, instances: Int
        let names: [String]
        let materials: [Material]
        let textures: [Texture]
        let solids: Solids
        let quay: Quay
        let rock: Int
        let soil: Soil
    }

    public static let vertexStride = 24, instanceStride = 32
    static let chunkStride = 128

    public let materials: [Material]
    public let textures: [Texture]
    public let solids: Solids
    public let quay: Quay
    public let soil: Soil
    public var habitats: [NatureEmitter] {
        quay.habitats.enumerated().map { i, h in
            let bird = h[0] == 0
            return NatureEmitter(id: "habitat:\(bird ? "grove" : "shore")-\(i)", kind: bird ? .birds : .lake, x: h[1], y: h[2], z: h[3], radius: bird ? 48 : 40)
        }
    }
    public let chunks: [SceneryChunk]
    /// For the shapes of a craft that are drawn with every straw the plain ones, which give their shadow.
    public var outlines: [Int: Int] {
        let plain = Dictionary(chunks.enumerated().filter { $1.isPlaced && $1.name.hasSuffix(" distante") }.map { ($1.name.dropLast(9), $0) }) { a, _ in a }
        return Dictionary(uniqueKeysWithValues: chunks.enumerated().compactMap { i, c in
            c.isPlaced && c.name.hasSuffix(" próximo") ? plain[c.name.dropLast(8)].map { (i, $0) } : nil
        })
    }
    /// Chunks, instances, vertices, indices, the texels of the soil and the faces of rock on the shore, one after the other.
    public private(set) var body: Data
    public let instances, vertices, indices, soilTexels, rockFaces: Range<Int>
    private var images: Data

    /// Once vertices and pictures are with the graphics processor, only the lists are needed.
    public mutating func forgetBytes() { (body, images) = (Data(), Data()) }

    /// `inflate` receives a raw deflate stream and the size of its contents.
    public init(_ file: Data, inflate: (Data, Int) throws -> Data) throws {
        // A copy would undo that the file is mapped. Only a piece of other data needs one, to begin at 0.
        let file = file.startIndex == 0 ? file : Data(file)
        guard file.count > 16, String(decoding: file.prefix(4), as: UTF8.self) == "GTAC" else { throw SceneryError.damaged("assinatura") }
        func size(_ at: Int) -> Int { file.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self))) } }
        let (json, packed, full) = (size(4), size(8), size(12))
        guard 16 + json + packed <= file.count else { throw SceneryError.damaged("tamanho") }
        let header = try JSONDecoder().decode(Header.self, from: file[16..<16 + json])
        let chunkBytes = header.chunks * Self.chunkStride
        instances = chunkBytes..<chunkBytes + header.instances * Self.instanceStride
        vertices = instances.upperBound..<instances.upperBound + header.vertices * Self.vertexStride
        indices = vertices.upperBound..<vertices.upperBound + header.indices * 2
        soilTexels = indices.upperBound..<indices.upperBound + header.soil.columns * header.soil.rows * 2
        rockFaces = (soilTexels.upperBound + 3) & ~3..<((soilTexels.upperBound + 3) & ~3) + header.rock * 36
        guard header.version == 5, rockFaces.upperBound == full else { throw SceneryError.damaged("versão") }
        let body = Data(try inflate(file[16 + json..<16 + json + packed], full))
        guard body.count == full else { throw SceneryError.damaged("conteúdo") }
        self.body = body
        images = file[(16 + json + packed)...]
        (materials, textures, solids, quay, soil) = (header.materials, header.textures, header.solids, header.quay, header.soil)
        chunks = body.withUnsafeBytes { raw in
            (0..<header.chunks).map { SceneryChunk(raw, at: $0 * Self.chunkStride, names: header.names) }
        }
        for c in chunks where c.material >= materials.count || c.vertexStart + c.vertexCount > header.vertices
            || c.indexStart + c.indexCount > header.indices || c.instanceStart + c.instanceCount > header.instances {
            throw SceneryError.damaged(c.name)
        }
        guard solids.isWhole, quay.isWhole else { throw SceneryError.damaged("obstáculos") }
        for m in materials where max(m.map, m.normal, m.rough) >= textures.count { throw SceneryError.damaged("material") }
    }

    /// Three corners a face, nine numbers.
    public var rock: [Float] {
        body.withUnsafeBytes { raw in (0..<rockFaces.count / 4).map { raw.loadUnaligned(fromByteOffset: rockFaces.lowerBound + $0 * 4, as: Float.self) } }
    }

    public func image(_ t: Texture) -> Data? {
        guard let offset = t.offset, let bytes = t.bytes, offset + bytes <= images.count else { return nil }
        return images[(images.startIndex + offset)..<(images.startIndex + offset + bytes)]
    }
}

/// One draw: a piece of geometry, alone or repeated, with the range of distances in which it exists.
public struct SceneryChunk: Sendable {
    public private(set) var name: String
    public private(set) var material, vertexStart, vertexCount, indexStart, indexCount, instanceStart, instanceCount: Int
    public private(set) var castsShadow, sways, isDoor: Bool
    /// A cloth tied by its upper edge at the height 0 of its shape. The wind turns it round that edge.
    public private(set) var hangs = false
    /// Linen or thin wool with air on both sides. The sun shows through it.
    public private(set) var isThin = false
    /// A shape of the ground cover, placed by the app.
    public private(set) var isCover: Bool
    /// Some of its instances belong to loose objects: their last two bytes hold the index of the object plus one.
    public private(set) var isMovable: Bool
    /// A shape that the app places: fire, turning stone, crafts and boats.
    public private(set) var isPlaced: Bool
    /// Burns at certain hours: 1 wick at a door, 2 its light on the wall, 3 lamp of a pier.
    public private(set) var glow: Int
    public private(set) var low, size: Float3
    public private(set) var wind, brightness, instanceBrightness: Float
    public private(set) var near, far: Float
    public private(set) var center: Float3
    public private(set) var radius: Float
    /// Rectangle on the ground used for the distance, or nil when each instance measures its own.
    public private(set) var area: (minX: Float, minZ: Float, maxX: Float, maxZ: Float)?

    init(_ raw: UnsafeRawBufferPointer, at offset: Int, names: [String]) {
        func u(_ i: Int) -> Int { Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset + i * 4, as: UInt32.self))) }
        func f(_ i: Int) -> Float { Float(bitPattern: UInt32(u(i))) }
        material = u(0)
        castsShadow = u(1) & 1 != 0
        sways = u(1) & 4 != 0
        isDoor = u(1) & 16 != 0
        isCover = u(1) & 32 != 0
        isMovable = u(1) & 64 != 0
        isPlaced = u(1) & 128 != 0
        (vertexStart, vertexCount, indexStart, indexCount, instanceStart, instanceCount) = (u(2), u(3), u(4), u(5), u(6), u(7))
        low = Float3(f(8), f(9), f(10))
        size = Float3(f(11), f(12), f(13))
        (wind, brightness, instanceBrightness, near, far) = (f(14), f(15), f(16), f(17), f(18))
        center = Float3(f(19), f(20), f(21))
        radius = f(22)
        area = f(23) <= f(25) ? (f(23), f(24), f(25), f(26)) : nil
        name = names.indices.contains(u(27)) ? names[u(27)] : ""
        hangs = name.hasPrefix("Panos tingidos")
        isThin = hangs || ["Pano de sombra", "Panos no varal", "Toldo de pesca", "Mercado / canopy", "Mercado / cloth", "Feira / toldo", "Feira / tenda"].contains(where: name.hasPrefix) || name.hasSuffix(" vela")
        glow = (["Pavios ao entardecer", "Reflexo nas fachadas", "Lamparinas a óleo"].firstIndex(where: name.hasPrefix) ?? -1) + 1
    }

    /// The same shape somewhere else, repeated: `list` begins at `start` in the instances of the renderer.
    func laid(_ list: [SceneryInstance], start: Int, near: Float, far: Float, moves: Bool = false, light: Float = 1) -> SceneryChunk {
        var c = self, a = Float3(.infinity, .infinity, .infinity), b = -a, large: Float = 0
        for i in list {
            a = Float3(min(a.x, i.x), min(a.y, i.y), min(a.z, i.z))
            b = Float3(max(b.x, i.x), max(b.y, i.y), max(b.z, i.z))
            for s in 0..<3 { large = max(large, halfValue(i.scale[s])) }
        }
        func length(_ x: Float, _ y: Float, _ z: Float) -> Float { (x * x + y * y + z * z).squareRoot() }
        let ends = low + size
        c.center = (a + b) * 0.5
        c.radius = length(b.x - a.x, b.y - a.y, b.z - a.z) / 2 + length(max(abs(low.x), abs(ends.x)), max(abs(low.y), abs(ends.y)), max(abs(low.z), abs(ends.z))) * large
        (c.instanceStart, c.instanceCount, c.instanceBrightness, c.near, c.far, c.area) = (start, list.count, light, near, far, nil)
        (c.isMovable, c.isPlaced, c.isCover, c.isDoor, c.glow) = (moves, false, false, false, 0)
        return c
    }

    /// What is built where it stands lies in its box; around the copies of a repeated shape there is only a ball.
    public var bulk: Bulk {
        var b = Bulk(center, radius)
        if instanceCount == 0, !hangs { b = Bulk(low: low, high: low + size); b.half += Float3(repeating: sways ? wind * 9.2 + 0.02 : 0.02); b.radius = max(radius, dot(b.half, b.half).squareRoot()) }
        return b
    }

    /// The ball around one copy of the shape, wherever the strongest wind bends it: its centre, and its radius as the last number.
    /// The radius is 0 for a copy that is away, because its object moved.
    public func ball(_ i: SceneryInstance) -> SIMD4<Float> {
        let s = Float3(halfValue(i.scale[0]), halfValue(i.scale[1]), halfValue(i.scale[2]))
        guard max(s.x, s.y, s.z) > 0 else { return SIMD4(i.x, i.y, i.z, 0) }
        func length(_ x: Float, _ y: Float, _ z: Float) -> Float { (x * x + y * y + z * z).squareRoot() }
        if hangs {
            // A cloth swings round its rope.
            let ends = low + size
            return SIMD4(i.x, i.y, i.z, length(max(abs(low.x), abs(ends.x)) * s.x, max(abs(low.y), abs(ends.y)) * s.y, max(abs(low.z), abs(ends.z)) * s.z) * 1.15)
        }
        let half = Float3(size.x / 2 * s.x, size.y / 2 * s.y, size.z / 2 * s.z)
        let middle = Float3(low.x * s.x + half.x, low.y * s.y + half.y, low.z * s.z + half.z)
        let q = i.rotation, long = max(1, Double(length(Float(q.x), Float(q.y), Float(q.z)) * length(Float(q.x), Float(q.y), Float(q.z)) + Float(q.w) * Float(q.w)).squareRoot())
        let turn = Rotation3(x: Double(q.x) / long, y: Double(q.y) / long, z: Double(q.z) / long, w: Double(q.w) / long)
        let at = turn.turning(Point3(x: Double(middle.x), y: Double(middle.y), z: Double(middle.z)))
        // `sceneryPlace` of Shaders.metal moves the tips by at most 9.1 times their wind, when `Air.sway` is at its most.
        return SIMD4(i.x + Float(at.x), i.y + Float(at.y), i.z + Float(at.z), length(half.x, half.y, half.z) + (sways ? wind * 9.2 : 0) + 0.02)
    }

    /// The same with the box around it as it stands, for the copies that are few and move.
    public func room(_ i: SceneryInstance) -> Bulk {
        let b = ball(i)
        var room = Bulk(Float3(b.x, b.y, b.z), b.w)
        if hangs || b.w == 0 { return room }
        let q = i.rotation, turn = Rotation3(x: Double(q.x), y: Double(q.y), z: Double(q.z), w: Double(q.w)).normalized
        func long(_ k: Int) -> Double { Double(size[k] / 2 * halfValue(i.scale[k])) }
        var half = Float3(0, 0, 0)
        for side in [Point3(x: long(0), y: 0, z: 0), Point3(x: 0, y: long(1), z: 0), Point3(x: 0, y: 0, z: long(2))] {
            let v = turn.turning(side)
            half += Float3(abs(Float(v.x)), abs(Float(v.y)), abs(Float(v.z)))
        }
        room.half = half + Float3(repeating: 0.02 + (sways ? wind * 9.2 : 0))
        return room
    }

    /// Instances are tested one by one while drawing, so here only the ones that cannot appear are left out.
    public func exists(x: Float, z: Float, detail: Float) -> Bool {
        if let a = area {
            let dx = max(a.minX - x, 0, x - a.maxX), dz = max(a.minZ - z, 0, z - a.maxZ), d = (dx * dx + dz * dz).squareRoot()
            return d >= near * detail && d < far * detail
        }
        let dx = center.x - x, dz = center.z - z, d = (dx * dx + dz * dz).squareRoot()
        return d - radius < far * detail && d + radius >= near * detail
    }
}

extension Obstacle {
    convenience init(baked v: [Double]) {
        self.init(x: v[0], z: v[1], hx: v[2], hz: v[3], rot: v[4], bottom: v[5], top: v[6])
    }
}
