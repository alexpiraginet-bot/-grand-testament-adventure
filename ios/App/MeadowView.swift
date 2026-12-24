import GTACore
import Metal

/// The grass and the flowers of the spring around the eye. The graphics card grows them by itself from the map of the ground: near him in
/// thin blades, further away in fewer and wider ones. The processor only tells it which beds are in view.
final class MeadowView {
    private struct Field { var field, shape: SIMD4<Float> }
    private struct Kind { let uniforms: Field, vertices: Int, step, start, end: Double, blooms: Bool }
    /// Corners of a blade, and of a flower: its stem and two triangles for each of five petals.
    private static let blade = 9, flower = 33
    /// Tufts on a side of a bed, and the most beds that fit in the bytes of one command.
    private static let side = 8, most = 512

    private let grass, flowers: MTLRenderPipelineState
    private let kinds: [Kind]
    /// The beds of each kind that were asked for, and whether anything grows there.
    private var known: [[SIMD2<Int32>: Bool]]

    init(_ make: PipelineMaker, _ settings: QualitySettings) throws {
        grass = try make.scene("meadowVertex", "meadowFragment")
        flowers = try make.scene("flowerVertex", "meadowFragment")
        func kind(every step: Double, to end: Double, from start: Double, blades: Int, width: Double, low: Double, more: Double, blooms: Bool = false) -> Kind {
            Kind(uniforms: Field(field: SIMD4(Float(step), Float(Self.side), Float(end), Float(width)), shape: SIMD4(Float(blades), Float(low), Float(more), Float(start))),
                 vertices: blooms ? Self.flower : blades * Self.blade, step: step, start: start, end: end, blooms: blooms)
        }
        let reach = settings.plantRange, thick = settings.tier >= .ultra
        kinds = settings.tier == .essencial ? [] : [
            kind(every: 0.26, to: reach * 0.56, from: 0, blades: thick ? 6 : 4, width: 0.0052, low: 0.08, more: 0.27),
            // The wider blades begin before the thin ones end, so that no ring shows.
            kind(every: 0.52, to: reach * 2.3, from: reach * 0.45, blades: thick ? 4 : 3, width: 0.011, low: 0.12, more: 0.25),
            kind(every: 0.42, to: reach * 1.7, from: 0, blades: 1, width: 0, low: 0.16, more: 0.18, blooms: true)]
        known = kinds.map { _ in [:] }
    }

    /// Each bed is asked once: under a street, a house or the shore the shader would work out every blade only to leave it out.
    private func grows(_ i: Int, _ a: Double, _ b: Double, _ long: Double, _ meadow: Meadow) -> Bool {
        let key = SIMD2(Int32(a), Int32(b))
        if let answer = known[i][key] { return answer }
        if known[i].count > 6000 { known[i].removeAll(keepingCapacity: true) }
        let answer = meadow.grows(Vec2(a * long, b * long), long)
        known[i][key] = answer
        return answer
    }

    /// The first square of every bed between `start` and `end` that is in view and not under the lake, the nearest first.
    private func beds(_ i: Int, _ eye: Vec2, _ terrain: Terrain, _ meadow: Meadow, _ visible: (Float3, Float) -> Bool) -> [SIMD2<Float>] {
        let k = kinds[i], long = k.step * Double(Self.side), half = long / 2, reach = Int((k.end / long).rounded(.up)), ball = half * 1.5
        let x = (eye.x / long).rounded(.down), z = (eye.z / long).rounded(.down)
        var found: [(Double, SIMD2<Float>)] = []
        for j in -reach...reach {
            for h in -reach...reach {
                let a = x + Double(h), b = z + Double(j), at = Vec2(a * long + half, b * long + half), far = distance(at, eye)
                guard far - ball < k.end, far + ball > k.start else { continue }
                let ground = terrain.heightAt(at.x, at.z)
                guard ground > -0.4, visible(Float3(Float(at.x), Float(ground) + 0.3, Float(at.z)), Float(ball) + 0.8), grows(i, a, b, long, meadow) else { continue }
                found.append((far, SIMD2(Float(a), Float(b)) * Float(Self.side)))
            }
        }
        return found.sorted { $0.0 < $1.0 }.prefix(Self.most).map(\.1)
    }

    func draw(_ e: MTLRenderCommandEncoder, _ assets: SceneAssets, eye: Float3, visible: (Float3, Float) -> Bool) {
        let high = Double(eye.y) - assets.terrain.heightAt(Double(eye.x), Double(eye.z))
        guard let end = kinds.map(\.end).max(), high < end else { return }
        e.setCullMode(.none)
        for (i, map) in [(0, assets.heights), (1, assets.soilMap), (2, assets.roadPages), (3, assets.roadMap), (5, assets.regionHeights)] { e.setVertexTexture(map, index: i) }
        for (i, k) in kinds.enumerated() {
            let list = beds(i, Vec2(Double(eye.x), Double(eye.z)), assets.terrain, assets.meadow, visible)
            if list.isEmpty { continue }
            var own = k.uniforms
            e.setRenderPipelineState(k.blooms ? flowers : grass)
            e.setVertexBytes(&own, length: MemoryLayout<Field>.stride, index: 0)
            e.setVertexBytes(list, length: list.count * MemoryLayout<SIMD2<Float>>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: k.vertices, instanceCount: list.count * Self.side * Self.side)
        }
        e.setCullMode(.back)
    }
}
