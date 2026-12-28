// Reads ios/Assets/galileia.bin, written by ios/tools/assar-galileia.mjs: the contents of the towns, one shape of everything
// that grows, and the four landings. The records are those of the village (Scenery.swift); two things are added here: an index
// of the chunks by place, and the materials of what the app builds by itself.
import Foundation

public final class GalileeScenery {
    /// Neighbouring chunks: their rectangle and the longest distance at which one of them is seen.
    private struct Area: Decodable { let first, count: Int; let box: [Float]; let far: Float }
    private struct Extra: Decodable { let areas: [Area]; let surfaces: [String: Int] }

    public private(set) var file: SceneryFile
    private let areas: [Area], shapes: [String: Int]
    /// Material of the sailcloth, for the sail that the app moves.
    public let linen: Int

    public init(_ data: Data, inflate: (Data, Int) throws -> Data) throws {
        let data = data.startIndex == 0 ? data : Data(data), file = try SceneryFile(data, inflate: inflate)
        let size = data.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self))) }
        let extra = try JSONDecoder().decode(Extra.self, from: data[16..<16 + size])
        guard extra.areas.allSatisfy({ $0.first >= 0 && $0.count > 0 && $0.first + $0.count <= file.chunks.count && $0.box.count == 4 }) else { throw SceneryError.damaged("lugares") }
        guard let linen = extra.surfaces["linen"], file.materials.indices.contains(linen) else { throw SceneryError.damaged("superfícies") }
        var named: [String: Int] = [:]
        for (i, c) in file.chunks.enumerated() where c.isPlaced || c.isCover { named[c.name] = i }
        (self.file, areas, shapes, self.linen) = (file, extra.areas, named, linen)
    }

    public func forgetBytes() { file.forgetBytes() }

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

/// From where, and with how much detail, a list of what is near was made.
public struct Lookout: Sendable {
    private var place: Vec2?, detail = 0.0

    public init() {}

    /// True when the list has to be made again: he has gone more than two metres, or the phone shows more or less than before. Then this is the new place.
    public mutating func isOld(at p: Vec2, detail now: Double) -> Bool {
        if let place, distance(place, p) <= 2, detail == now { return false }
        (place, detail) = (p, now)
        return true
    }
}

/// The moving things of the landings: windlass, load and cargo boats, and what belongs to the skiff there: plank, ropes, mast and yard.
public final class LandingShapes {
    private let cord, wheel, plank, mast, yard: Int
    private let loads: [[Int]], warps: [Int]
    private let near, far: [Int: [Int]]

    public init(_ s: GalileeScenery) throws {
        cord = try s.shape("Cais / cabo")
        wheel = try s.shape("Cais / manivela")
        (plank, mast, yard) = (try s.shape("Cais / prancha"), try s.shape("Cais / mastro"), try s.shape("Cais / verga"))
        warps = try PortSite.all.indices.map { try s.shape("Cais / amarras \($0)") }
        // Only the first yard lifts figs.
        loads = try (0..<4).map { i in try (["cesto", "estropos"] + (i == 0 ? ["figos"] : [])).map { try s.shape("Cais / carga \(i) \($0)") } }
        func boats(_ range: String) throws -> [Int: [Int]] {
            Dictionary(uniqueKeysWithValues: try CargoBoat.ids.values.map { id in (id, try ["mastro", "vela"].map { try s.shape("Cais / barca \(id) \(range) \($0)") }) })
        }
        (near, far) = (try boats("perto"), try boats("longe"))
    }

    /// Instances for the chunks of galileia.bin, in the form of `BoatShapes.drawn`. `detail` stretches the distances.
    public func drawn(_ yards: LakeQuays, _ boats: [(boat: CargoBoat, pose: BoatPose)], _ ride: BoatRide? = nil, _ sail: VoyageSail? = nil, hero: Vec2,
                      detail: Double, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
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
        if let ride {
            for port in ride.ports where distance(port.site.at, hero) < 363 * detail {
                lists[plank, default: []].append(ride.gangplank(of: port))
                // These have their places on the lake already.
                if ride.pilot.port == port, ride.pilot.isOnPier, let i = PortSite.all.firstIndex(of: port.site) { lists[warps[i]] = [SceneryInstance(x: 0, y: 0, z: 0, turn: 0)] }
            }
        }
        if let sail { (lists[mast], lists[yard]) = ([sail.frame], [sail.yard]) }
        return LoosePieces.runs(lists, limit: limit)
    }
}
