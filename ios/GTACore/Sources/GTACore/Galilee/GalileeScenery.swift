// Reads ios/Assets/galileia.bin, written by ios/tools/assar-galileia.mjs: the contents of the towns, one shape of everything
// that grows, and the four landings. The records are those of the village (Scenery.swift); two things are added here: an index
// of the chunks by place, and the materials of what the app builds by itself.
import Foundation

public final class GalileeScenery {
    /// Neighbouring chunks: their rectangle and the longest distance at which one of them is seen.
    private struct Area: Decodable { let first, count: Int; let box: [Float]; let far: Float }
    private struct Extra: Decodable { let areas: [Area]; let surfaces: [String: Int] }

    public let file: SceneryFile
    private let areas: [Area], surfaces: [String: Int], shapes: [String: Int]
    /// Material of the sailcloth, for the sail that the app moves.
    public let linen: Int

    public init(_ data: Data, inflate: (Data, Int) throws -> Data) throws {
        let data = Data(data), file = try SceneryFile(data, inflate: inflate)
        let size = data.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self))) }
        let extra = try JSONDecoder().decode(Extra.self, from: data[16..<16 + size])
        guard extra.areas.allSatisfy({ $0.first >= 0 && $0.count > 0 && $0.first + $0.count <= file.chunks.count && $0.box.count == 4 }) else { throw SceneryError.damaged("lugares") }
        guard (HouseSurface.allCases.map(\.rawValue) + ["linen"]).allSatisfy({ extra.surfaces[$0].map(file.materials.indices.contains) ?? false }) else { throw SceneryError.damaged("superfícies") }
        var named: [String: Int] = [:]
        for (i, c) in file.chunks.enumerated() where c.isPlaced || c.isCover { named[c.name] = i }
        (self.file, areas, surfaces, shapes, linen) = (file, extra.areas, extra.surfaces, named, extra.surfaces["linen"]!)
    }

    public func material(_ s: HouseSurface) -> Int { surfaces[s.rawValue]! }

    /// Chunks that can be seen from here, as `SceneryChunk.exists`. Only the squares around are asked, not all 25,000 chunks.
    public func visible(x: Float, z: Float, detail: Float) -> [Int] {
        areas.flatMap { a -> [Int] in
            let b = a.box, dx = max(b[0] - x, 0, x - b[2]), dz = max(b[1] - z, 0, z - b[3])
            if (dx * dx + dz * dz).squareRoot() >= a.far * detail { return [] }
            return (a.first..<a.first + a.count).filter { file.chunks[$0].exists(x: x, z: z, detail: detail) }
        }
    }

    func shape(_ name: String) throws -> Int {
        guard let i = shapes[name] else { throw SceneryError.damaged(name) }
        return i
    }
    /// The chunks that draw a batch of `GalileeGrove`, each with all its pieces: the wood or the stone, and the crown of a tree.
    public func shapes(of b: GalileeGrove.Batch) throws -> [Int] { try [shape(b.name)] + (b.kind.isTree ? [shape(b.name + " copa")] : []) }
}

/// The moving things of the landings: windlass, load and cargo boats.
public final class LandingShapes {
    private let cord, wheel: Int
    private let loads: [[Int]]
    private let near, far: [Int: [Int]]

    public init(_ s: GalileeScenery) throws {
        cord = try s.shape("Cais / cabo")
        wheel = try s.shape("Cais / manivela")
        // Only the first yard lifts figs.
        loads = try (0..<4).map { i in try (["cesto", "estropos"] + (i == 0 ? ["figos"] : [])).map { try s.shape("Cais / carga \(i) \($0)") } }
        func boats(_ range: String) throws -> [Int: [Int]] {
            Dictionary(uniqueKeysWithValues: try CargoBoat.ids.values.map { id in (id, try ["casco", "vela"].map { try s.shape("Cais / barca \(id) \(range) \($0)") }) })
        }
        (near, far) = (try boats("perto"), try boats("longe"))
    }

    /// Instances for the chunks of galileia.bin, in the form of `BoatShapes.drawn`. `detail` stretches the distances.
    public func drawn(_ yards: LakeQuays, _ boats: [(boat: CargoBoat, pose: BoatPose)], hero: Vec2, detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Int: [SceneryInstance]] = [:]
        for q in yards.quays where distance(q.at, hero) < 192 * detail {
            guard let parts = q.movingParts else { continue }
            lists[cord, default: []].append(parts.rope)
            lists[wheel, default: []].append(parts.wheel)
            for i in loads[q.index] { lists[i, default: []].append(parts.load) }
        }
        for (boat, p) in boats {
            let away = hypot(p.x - hero.x, p.z - hero.z), s = Float(boat.plan.scale)
            if away >= 318 * detail { continue }
            for i in (away < 68 * detail ? near : far)[boat.id]! { lists[i, default: []].append(SceneryInstance(at: p.at, p.rotation, scale: Float3(s, s, s))) }
        }
        return LoosePieces.runs(lists, limit: limit)
    }
}
