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

    var hidden: SceneryInstance {
        var i = self
        i.scale = [0, 0, 0, scale.w]
        return i
    }

    /// The same piece after its object went from `rest` to `now`.
    func carried(from rest: ObjectView, to now: ObjectView) -> SceneryInstance {
        let turn = product(now.rotation, conjugate(rest.rotation))
        let own = Rotation3(x: Double(rotation.x) / 32767, y: Double(rotation.y) / 32767, z: Double(rotation.z) / 32767, w: Double(rotation.w) / 32767)
        let p = turned(Point3(x: Double(x) - rest.position.x, y: Double(y) - rest.position.y, z: Double(z) - rest.position.z), turn)
        let q = product(turn, own), size = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
        var i = self
        (i.x, i.y, i.z) = (Float(now.position.x + p.x), Float(now.position.y + p.y), Float(now.position.z + p.z))
        i.rotation = SIMD4([q.x, q.y, q.z, q.w].map { Int16(max(-1, min(1, $0 / size)) * 32767) })
        return i
    }
}

private func conjugate(_ q: Rotation3) -> Rotation3 { Rotation3(x: -q.x, y: -q.y, z: -q.z, w: q.w) }
private func product(_ a: Rotation3, _ b: Rotation3) -> Rotation3 {
    Rotation3(x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
              z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
}
private func turned(_ p: Point3, _ q: Rotation3) -> Point3 {
    let x = q.y * p.z - q.z * p.y + q.w * p.x, y = q.z * p.x - q.x * p.z + q.w * p.y, z = q.x * p.y - q.y * p.x + q.w * p.z
    return Point3(x: p.x + 2 * (q.y * z - q.z * y), y: p.y + 2 * (q.z * x - q.x * z), z: p.z + 2 * (q.x * y - q.y * x))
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

    /// Call it before anything moves: the places of the objects now are where the drawing was made.
    public init(_ s: SceneryFile, _ objects: ObjectPhysics) throws {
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
        pieces = list
        ranges = s.chunks.map { (Double($0.near), Double($0.far)) }
        rest = (0..<objects.count).map { objects[$0] }
    }

    public func pieceCount(_ object: Int) -> Int { pieces[object].count }
    /// How close the hero can be and still see it. It has to be 0.
    func nearest(_ object: Int) -> Double { pieces[object].map { ranges[$0.chunk].near }.min() ?? .infinity }

    /// Instances of the baked list to write again, because their object left its place or came back to it.
    public func follow(_ changes: [Int], _ objects: ObjectPhysics) -> [(index: Int, instance: SceneryInstance)] {
        changes.flatMap { i -> [(index: Int, instance: SceneryInstance)] in
            let now = objects[i], home = now.position == rest[i].position && now.rotation == rest[i].rotation && !now.carried
            if home { return moved.remove(i) == nil ? [] : pieces[i].map { ($0.at, $0.rest) } }
            return moved.insert(i).inserted ? pieces[i].map { ($0.at, $0.rest.hidden) } : []
        }
    }

    /// Everything that is out of its place, chunk by chunk, each piece at the detail of its distance to the hero.
    public func drawn(_ objects: ObjectPhysics, hero: Vec2, detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [Run]) {
        var found: [Int: [SceneryInstance]] = [:]
        for i in moved.sorted() {
            let now = objects[i], away = hypot(now.position.x - hero.x, now.position.z - hero.z)
            for p in pieces[i] where away >= ranges[p.chunk].near * detail && away < ranges[p.chunk].far * detail {
                found[p.chunk, default: []].append(p.rest.carried(from: rest[i], to: now))
            }
        }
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
