// The drawn pieces of the things that can be pushed and carried. They rest in the baked list; one that moves leaves it
// and joins a short list that is written again in every frame.
import Foundation

/// Same layout as `SceneryInstance` in Shaders.metal, 32 bytes.
public struct SceneryInstance: Equatable, Sendable {
    public var x, y, z: Float
    /// Four bytes; the drawn colour is the square of each one.
    public var color: UInt32 = 0xffffff
    public var rotation: SIMD4<Int16> = [0, 0, 0, 32767]
    /// Three half floats, then the index of the loose object plus one, or 0.
    public var scale: SIMD4<UInt16> = [0x3c00, 0x3c00, 0x3c00, 0]

    public init(x: Float, y: Float, z: Float, turn: Float) {
        (self.x, self.y, self.z) = (x, y, z)
        rotation = [0, Int16(sin(turn / 2) * 32767), 0, Int16(cos(turn / 2) * 32767)]
    }

    /// `tone` is multiplied by the colours of the shape.
    public init(at p: Point3, _ turn: Rotation3, scale s: Float3 = Float3(1, 1, 1), tone: UInt32 = 0xffffff) {
        (x, y, z) = (Float(p.x), Float(p.y), Float(p.z))
        rotation = turn.packed
        scale = [halfFloat(s.x), halfFloat(s.y), halfFloat(s.z), 0]
        color = tone == 0xffffff ? tone : colorBytes(tone)
    }

    /// Where it stands, as the vertex function reads it.
    public var matrix: Mat4 {
        let turn = Rotation3(x: Double(rotation.x), y: Double(rotation.y), z: Double(rotation.z), w: Double(rotation.w)).normalized
        return Mat4(translation: Float3(x, y, z), rotation: turn.float4, scale: Float3(halfValue(scale.x), halfValue(scale.y), halfValue(scale.z)))
    }

    var hidden: SceneryInstance {
        var i = self
        i.scale = [0, 0, 0, scale.w]
        return i
    }

    /// The same piece after its object went from `rest` to `now`.
    func carried(from rest: ObjectView, to now: ObjectView) -> SceneryInstance {
        let turn = now.rotation * rest.rotation.inverse
        let own = Rotation3(x: Double(rotation.x) / 32767, y: Double(rotation.y) / 32767, z: Double(rotation.z) / 32767, w: Double(rotation.w) / 32767)
        let p = turn.turning(Point3(x: Double(x) - rest.position.x, y: Double(y) - rest.position.y, z: Double(z) - rest.position.z))
                var i = self
        (i.x, i.y, i.z) = (Float(now.position.x + p.x), Float(now.position.y + p.y), Float(now.position.z + p.z))
        i.rotation = (turn * own).packed
        return i
    }
}

extension SceneryFile {
    /// Grass, bushes and stones that were baked where a synagogue stands now, as pieces of no size at their places in the list.
    public func cleared(under halls: [Hall]) -> [(Int, SceneryInstance)] {
        guard !halls.isEmpty else { return [] }
        let isUnder = Hall.cover(of: halls)
        return body.withUnsafeBytes { raw in
            chunks.filter { !$0.isMovable && !$0.isCover && !$0.isPlaced }.flatMap { c in
                (c.instanceStart..<c.instanceStart + c.instanceCount).compactMap { i in
                    let own = raw.loadUnaligned(fromByteOffset: instances.lowerBound + i * Self.instanceStride, as: SceneryInstance.self)
                    return isUnder(Vec2(Double(own.x), Double(own.z))) ? (i, own.hidden) : nil
                }
            }
        }
    }
}

/// A colour of the web, as four bytes whose squares are the linear channels.
func colorBytes(_ hex: UInt32) -> UInt32 {
    let c = linearColor(hex)
    func byte(_ v: Float) -> UInt32 { UInt32((v.squareRoot() * 255).rounded()) }
    return byte(c.x) | byte(c.y) << 8 | byte(c.z) << 16
}

public final class LoosePieces {
    private struct Piece { let chunk, at: Int; let rest: SceneryInstance }
    /// Consecutive instances of one chunk.
    public struct Run: Equatable, Sendable {
        public let chunk: Int
        public let instances: Range<Int>
        /// The same run after `n` other instances.
        public func after(_ n: Int) -> Run { Run(chunk: chunk, instances: instances.lowerBound + n..<instances.upperBound + n) }
    }

    private let pieces: [[Piece]]
    private let ranges: [(near: Double, far: Double)]
    private let rest: [ObjectView]
    private var moved: Set<Int> = []

    /// The pieces of the wells of the dressing that give way to the moving ones (WellPicture.swift).
    let wells: [(index: Int, rest: SceneryInstance)]

    /// Call it before anything moves: the places of the objects now are where the drawing was made. `dressing` is what the
    /// renderer draws after the instances of the file.
    public init(_ s: SceneryFile, _ dressing: Dressing = Dressing(), _ objects: ObjectPhysics) throws {
        var list = [[Piece]](repeating: [], count: objects.count)
        try s.body.withUnsafeBytes { raw in
            for (c, chunk) in s.chunks.enumerated() where chunk.isMovable {
                for i in chunk.instanceStart..<chunk.instanceStart + chunk.instanceCount {
                    let own = raw.loadUnaligned(fromByteOffset: s.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)
                    let link = Int(UInt16(littleEndian: own.scale.w))
                    if link == 0 { continue }
                    guard list.indices.contains(link - 1) else { throw SceneryError.damaged("objeto \(link) de \(chunk.name)") }
                    list[link - 1].append(Piece(chunk: c, at: i, rest: own))
                }
            }
        }
        let first = s.instances.count / SceneryFile.instanceStride, laid = dressing.chunks(s, first: first)
        var wells: [(index: Int, rest: SceneryInstance)] = []
        for chunk in laid.chunks where WellPicture.still.contains(chunk.name) {
            for i in chunk.instanceStart..<chunk.instanceStart + chunk.instanceCount { wells.append((i, laid.instances[i - first])) }
        }
        self.wells = wells
        for (c, chunk) in laid.chunks.enumerated() where chunk.isMovable {
            for i in chunk.instanceStart..<chunk.instanceStart + chunk.instanceCount {
                let own = laid.instances[i - first], link = Int(own.scale.w)
                if link > 0 && link <= list.count { list[link - 1].append(Piece(chunk: s.chunks.count + c, at: i, rest: own)) }
            }
        }
        pieces = list
        ranges = (s.chunks + laid.chunks).map { (Double($0.near), Double($0.far)) }
        rest = (0..<objects.count).map { objects[$0] }
    }

    public func pieceCount(_ object: Int) -> Int { pieces[object].count }
    /// How close the hero can be and still see it. It has to be 0.
    func nearest(_ object: Int) -> Double { pieces[object].map { ranges[$0.chunk].near }.min() ?? .infinity }

    /// Instances of the baked list to write again, because their object left its place or came back to it.
    public func follow(_ changes: [Int], _ objects: ObjectPhysics) -> [(index: Int, instance: SceneryInstance)] {
        changes.flatMap { i -> [(index: Int, instance: SceneryInstance)] in
            let now = objects[i], home = now.position == rest[i].position && now.rotation == rest[i].rotation && !now.carried && !now.isBroken
            if home { return moved.remove(i) == nil ? [] : pieces[i].map { ($0.at, $0.rest) } }
            return moved.insert(i).inserted ? pieces[i].map { ($0.at, $0.rest.hidden) } : []
        }
    }

    /// Everything that is out of its place, chunk by chunk, each piece at the detail of its distance to the hero.
    public func drawn(_ objects: ObjectPhysics, hero: Vec2, detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [Run]) {
        var found: [Int: [SceneryInstance]] = [:]
        for i in moved.sorted() {
            let now = objects[i], away = hypot(now.position.x - hero.x, now.position.z - hero.z)
            if now.isBroken { continue }
            for p in pieces[i] where away >= ranges[p.chunk].near * detail && away < ranges[p.chunk].far * detail {
                found[p.chunk, default: []].append(p.rest.carried(from: rest[i], to: now))
            }
        }
        return Self.runs(found, limit: limit)
    }

    /// One list for the GPU from the instances of each chunk.
    static func runs(_ found: [Int: [SceneryInstance]], limit: Int) -> (instances: [SceneryInstance], runs: [Run]) {
        var all: [SceneryInstance] = [], runs: [Run] = []
        for (chunk, list) in found.sorted(by: { $0.key < $1.key }) {
            let n = min(list.count, limit - all.count)
            if n <= 0 { break }
            runs.append(Run(chunk: chunk, instances: all.count..<all.count + n))
            all += list.prefix(n)
        }
        return (all, runs)
    }
}
