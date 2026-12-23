// Soft things with a skeleton: nets, sacks, awnings, rope. Written by ios/tools/oficina/moveis/exportar_moveis.py, where each block is described.
import Foundation

public enum SoftError: Error, Equatable { case damaged(String) }

/// One vertex for the GPU, 32 bytes: the 24 of a vertex of the village and then up to four joints with weights that add up to 255.
public struct SoftVertex: Sendable {
    public var x, y, z, wind: UInt16
    public var normalX, normalY: Int16
    public var red, green, blue, alpha: UInt8
    public var u, v: Float
    public var joints, weights: SIMD4<UInt8>
}

public struct SoftMesh: Sendable {
    public let vertices: [SoftVertex], indices: [UInt16]
    /// Box of the places at rest, and what the brightest vertex shines.
    public let low, size: Float3
    public let brightness: Float

    /// Where a vertex is at rest.
    public func place(_ i: Int) -> Float3 { let v = vertices[i]; return low + size * Float3(Float(v.x), Float(v.y), Float(v.z)) / 65535 }
}

public struct SoftClip: Sendable {
    public let name: String
    public let frames: Int, loops: Bool
    public let duration: Double
    /// Turns and places of the joints, frame after frame.
    let turns: [SIMD4<Int16>], places: [SIMD4<UInt16>]
    let low, step: Float3
    /// Of the net: how high its middle is, from the bed (0) to the water or the hands (1), and how much of the way to the hands is done.
    /// Of the sack that falls: how many metres its origin is above the ground.
    public let height, way: [Float]
}

public struct SoftPiece: Sendable {
    public let name: String
    /// A piece of the village whose material this one wears.
    public let like: String
    public let joints: [Float3]
    public let near: SoftMesh, far: SoftMesh?
    public let clips: [SoftClip]
    /// The box of everything that its clips do, to know whether it is in sight.
    public let low, high: Float3

    public func clip(_ name: String) -> Int? { clips.firstIndex { $0.name == name } }
}

public struct SoftFile: Sendable {
    static let rate = 30.0, mostJoints = 64

    private struct Book: Decodable {
        struct Mesh: Decodable { let vertices, triangles, offset: Int; let low, size, uv: [Float]; let bright: Float }
        struct Clip: Decodable { let name: String; let frames: Int; let loop: Bool; let offset: Int; let low, size: [Float]; let height, way: [Float]? }
        struct Piece: Decodable { let name, like: String; let joints: [[Float]]; let near: Mesh; let far: Mesh?; let clips: [Clip]; let reach: [Float] }
        let bytes: Int, sha256: String, fps: Double
        let pecas: [Piece]
    }

    public let pieces: [SoftPiece]
    public subscript(name: String) -> SoftPiece? { pieces.first { $0.name == name } }

    /// `hash` gives the SHA-256 of some bytes in small hexadecimal letters: CryptoKit in the app.
    public init(json: Data, body: Data, hash: (Data) -> String) throws {
        let book = try JSONDecoder().decode(Book.self, from: json), body = Data(body)
        guard book.bytes == body.count, book.fps == Self.rate else { throw SoftError.damaged("tamanho") }
        guard book.sha256 == hash(body) else { throw SoftError.damaged("hash") }
        pieces = try body.withUnsafeBytes { bytes in try book.pecas.map { try Self.piece($0, bytes) } }
    }

    private static func piece(_ p: Book.Piece, _ bytes: UnsafeRawBufferPointer) throws -> SoftPiece {
        guard (1...mostJoints).contains(p.joints.count), p.reach.count == 6 else { throw SoftError.damaged(p.name) }
        let joints = try p.joints.map(three), clips = try p.clips.map { try clip($0, joints: joints.count, bytes) }
        return SoftPiece(name: p.name, like: p.like, joints: joints, near: try mesh(p.near, joints: joints.count, bytes), far: try p.far.map { try mesh($0, joints: joints.count, bytes) }, clips: clips,
                         low: try three(Array(p.reach[0..<3])), high: try three(Array(p.reach[3..<6])))
    }

    private static func three(_ a: [Float]) throws -> Float3 {
        guard a.count == 3, a.allSatisfy(\.isFinite) else { throw SoftError.damaged("caixa") }
        return Float3(a[0], a[1], a[2])
    }

    /// Goes through the blocks one after the other, each padded to 4 bytes.
    private struct Reader {
        let bytes: UnsafeRawBufferPointer
        var at: Int
        mutating func block(_ size: Int) throws -> UnsafeRawBufferPointer {
            guard at >= 0, at % 4 == 0, size >= 0, at + size <= bytes.count else { throw SoftError.damaged("bloco") }
            defer { at += (size + 3) & ~3 }
            return UnsafeRawBufferPointer(rebasing: bytes[at..<at + size])
        }
    }
    private static func short(_ b: UnsafeRawBufferPointer, _ i: Int) -> UInt16 { UInt16(littleEndian: b.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self)) }

    private static func mesh(_ m: Book.Mesh, joints: Int, _ bytes: UnsafeRawBufferPointer) throws -> SoftMesh {
        guard (3..<65536).contains(m.vertices), (1..<200_000).contains(m.triangles), m.uv.count == 4, m.bright > 0 else { throw SoftError.damaged("malha") }
        let n = m.vertices
        var r = Reader(bytes: bytes, at: m.offset)
        let place = try r.block(n * 6), normal = try r.block(n * 4), uv = try r.block(n * 4), color = try r.block(n * 3), joint = try r.block(n * 4), weight = try r.block(n * 4), corner = try r.block(m.triangles * 6)
        let vertices = try (0..<n).map { i -> SoftVertex in
            let j = SIMD4(joint[i * 4], joint[i * 4 + 1], joint[i * 4 + 2], joint[i * 4 + 3]), w = SIMD4(weight[i * 4], weight[i * 4 + 1], weight[i * 4 + 2], weight[i * 4 + 3])
            guard (0..<4).allSatisfy({ Int(j[$0]) < joints }), (0..<4).reduce(0, { $0 + Int(w[$1]) }) == 255 else { throw SoftError.damaged("pesos") }
            return SoftVertex(x: short(place, i * 3), y: short(place, i * 3 + 1), z: short(place, i * 3 + 2), wind: 0, normalX: Int16(bitPattern: short(normal, i * 2)), normalY: Int16(bitPattern: short(normal, i * 2 + 1)),
                              red: color[i * 3], green: color[i * 3 + 1], blue: color[i * 3 + 2], alpha: 255,
                              u: m.uv[0] + m.uv[2] * Float(short(uv, i * 2)) / 65535, v: m.uv[1] + m.uv[3] * Float(short(uv, i * 2 + 1)) / 65535, joints: j, weights: w)
        }
        let indices = (0..<m.triangles * 3).map { short(corner, $0) }
        guard indices.allSatisfy({ Int($0) < n }) else { throw SoftError.damaged("triângulos") }
        return SoftMesh(vertices: vertices, indices: indices, low: try three(m.low), size: try three(m.size), brightness: m.bright)
    }

    private static func clip(_ c: Book.Clip, joints: Int, _ bytes: UnsafeRawBufferPointer) throws -> SoftClip {
        guard (2..<4000).contains(c.frames), c.height.map({ $0.count == c.frames }) ?? true, c.way.map({ $0.count == c.frames }) ?? true else { throw SoftError.damaged(c.name) }
        let n = c.frames * joints
        var r = Reader(bytes: bytes, at: c.offset)
        let turn = try r.block(n * 8), place = try r.block(n * 6)
        let turns = (0..<n).map { i in SIMD4((0..<4).map { Int16(bitPattern: short(turn, i * 4 + $0)) }) }
        // Four numbers that are together far from length 1 are not a turn.
        guard turns.allSatisfy({ q in let f = Float4(q) / 32767; return abs((f * f).sum() - 1) < 0.01 }) else { throw SoftError.damaged(c.name) }
        return SoftClip(name: c.name, frames: c.frames, loops: c.loop, duration: Double(c.loop ? c.frames : c.frames - 1) / rate, turns: turns,
                        places: (0..<n).map { SIMD4(short(place, $0 * 3), short(place, $0 * 3 + 1), short(place, $0 * 3 + 2), 0) },
                        low: try three(c.low), step: try three(c.size) / 65535, height: c.height ?? [], way: c.way ?? [])
    }
}
