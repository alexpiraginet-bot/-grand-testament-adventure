import GTACore
import Metal

/// The cold shade on the ground around somebody who is tormented and the dust that goes round his feet. They lie over everything
/// solid and end with the torment.
struct GloomView {
    /// Of the shader: veils of dust for each of them.
    private static let veils = 16, most = 8
    private let shade, dust: MTLRenderPipelineState

    init(_ make: PipelineMaker) throws {
        shade = try make.scene("gloomVertex", "gloomFragment", blend: true)
        dust = try make.scene("swirlVertex", "swirlFragment", blend: true)
    }

    /// Changes the culling. After the ground, and without writing the depth.
    func draw(_ e: MTLRenderCommandEncoder, _ glooms: [Gloom], visible: (Float3, Float) -> Bool) {
        let seen = Array(glooms.filter { visible(Float3($0.at.x, $0.at.y + 0.5, $0.at.z), 2.2) }.prefix(Self.most))
        if seen.isEmpty { return }
        e.setCullMode(.none)
        e.setVertexBytes(seen, length: seen.count * MemoryLayout<Gloom>.stride, index: 2)
        for (look, count) in [(shade, seen.count), (dust, seen.count * Self.veils)] {
            e.setRenderPipelineState(look)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: count)
        }
    }
}
