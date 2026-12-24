// What the pastimes of the beach add to a frame: the foam around him, its drops and the stone he throws.
import Foundation

public struct ShorePicture {
    public var foam: [BoatWake.Vertex] = []
    /// Where feet struck the water, and the spray that they threw up.
    public var lace: [BoatWake.Vertex] = [], spray: [WaterPuff] = []
    /// Colour of the foam in the light of the hour, from the tint of the lake (src/swim-wake.ts).
    public var tint = Float3(1, 1, 1)
    public var drops: [SceneryInstance] = []
    public var stone: SceneryInstance?
}

extension GameSimulation {
    public var shore: ShorePicture {
        let w = light.water
        return ShorePicture(foam: wake.foam, lace: wake.lace, spray: wake.spray, tint: Float3(min(1.22, 0.021 + w.x * 6.2), min(1, 0.033 + w.y * 4.35), min(1, 0.042 + w.z * 3.2)),
                            drops: wake.droplets, stone: skipping.stone.map { SceneryInstance(at: $0, skipping.turn) })
    }
}

public struct ShoreShapes {
    private let pebble, drop: Int

    public init(_ s: SceneryFile) throws {
        func find(_ name: String) throws -> Int {
            guard let i = s.chunks.firstIndex(where: { $0.isPlaced && $0.name == name }) else { throw SceneryError.damaged(name) }
            return i
        }
        (pebble, drop) = (try find("Praia / Seixo"), try find("Praia / Gota"))
    }

    public func drawn(_ p: ShorePicture, limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Int: [SceneryInstance]] = [:]
        if let stone = p.stone { lists[pebble] = [stone] }
        if !p.drops.isEmpty { lists[drop] = p.drops }
        return LoosePieces.runs(lists, limit: limit)
    }
}
