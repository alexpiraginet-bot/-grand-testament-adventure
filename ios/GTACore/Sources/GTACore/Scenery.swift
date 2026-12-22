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

        public func cover(_ routes: [Segment]) -> CoverSite {
            CoverSite(obstacles: homes + village + harbor, doors: doors, roots: roots, routes: routes)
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
        let soil: Soil
    }

    public static let vertexStride = 24, instanceStride = 32
    static let chunkStride = 128

    public let materials: [Material]
    public let textures: [Texture]
    public let solids: Solids
    public let soil: Soil
    public let chunks: [SceneryChunk]
    /// Chunks, instances, vertices, indices and the texels of the soil, one after the other.
    public let body: Data
    public let instances, vertices, indices, soilTexels: Range<Int>
    private let images: Data

    /// `inflate` receives a raw deflate stream and the size of its contents.
    public init(_ file: Data, inflate: (Data, Int) throws -> Data) throws {
        let file = Data(file)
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
        guard header.version == 2, soilTexels.upperBound == full else { throw SceneryError.damaged("versão") }
        let body = Data(try inflate(file[16 + json..<16 + json + packed], full))
        guard body.count == full else { throw SceneryError.damaged("conteúdo") }
        self.body = body
        images = file[(16 + json + packed)...]
        (materials, textures, solids, soil) = (header.materials, header.textures, header.solids, header.soil)
        chunks = body.withUnsafeBytes { raw in
            (0..<header.chunks).map { SceneryChunk(raw, at: $0 * Self.chunkStride, names: header.names) }
        }
        for c in chunks where c.material >= materials.count || c.vertexStart + c.vertexCount > header.vertices
            || c.indexStart + c.indexCount > header.indices || c.instanceStart + c.instanceCount > header.instances {
            throw SceneryError.damaged(c.name)
        }
        guard (solids.homes + solids.village + solids.trees + solids.harbor + solids.doors).allSatisfy({ $0.count == 7 }), solids.roots.allSatisfy({ $0.count == 3 }) else { throw SceneryError.damaged("obstáculos") }
        for m in materials where max(m.map, m.normal, m.rough) >= textures.count { throw SceneryError.damaged("material") }
    }

    public func image(_ t: Texture) -> Data? {
        guard let offset = t.offset, let bytes = t.bytes, offset + bytes <= images.count else { return nil }
        return images[(images.startIndex + offset)..<(images.startIndex + offset + bytes)]
    }
}

/// One draw: a piece of geometry, alone or repeated, with the range of distances in which it exists.
public struct SceneryChunk: Sendable {
    public let name: String
    public let material, vertexStart, vertexCount, indexStart, indexCount, instanceStart, instanceCount: Int
    public let castsShadow, sways, floats, isDoor: Bool
    /// A shape of the ground cover, placed by the app.
    public let isCover: Bool
    public let low, size: Float3
    public let wind, brightness, instanceBrightness: Float
    public let near, far: Float
    public let center: Float3
    public let radius: Float
    /// Rectangle on the ground used for the distance, or nil when each instance measures its own.
    public let area: (minX: Float, minZ: Float, maxX: Float, maxZ: Float)?

    init(_ raw: UnsafeRawBufferPointer, at offset: Int, names: [String]) {
        func u(_ i: Int) -> Int { Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset + i * 4, as: UInt32.self))) }
        func f(_ i: Int) -> Float { Float(bitPattern: UInt32(u(i))) }
        material = u(0)
        castsShadow = u(1) & 1 != 0
        sways = u(1) & 4 != 0
        floats = u(1) & 8 != 0
        isDoor = u(1) & 16 != 0
        isCover = u(1) & 32 != 0
        (vertexStart, vertexCount, indexStart, indexCount, instanceStart, instanceCount) = (u(2), u(3), u(4), u(5), u(6), u(7))
        low = Float3(f(8), f(9), f(10))
        size = Float3(f(11), f(12), f(13))
        (wind, brightness, instanceBrightness, near, far) = (f(14), f(15), f(16), f(17), f(18))
        center = Float3(f(19), f(20), f(21))
        radius = f(22)
        area = f(23) <= f(25) ? (f(23), f(24), f(25), f(26)) : nil
        name = names.indices.contains(u(27)) ? names[u(27)] : ""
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
