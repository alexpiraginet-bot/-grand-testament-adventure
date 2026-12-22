import Foundation
import GTACore
import Metal

/// The ropes and the water of the well beside him, made again whenever the winch turns.
final class WellView {
    struct Look { let rope, ropeShadow, water: MTLRenderPipelineState }
    private struct Copy { var vertices, indices: MTLBuffer }

    private let device: MTLDevice, look: Look
    private let picture: WellPicture
    /// The baked material of the ropes.
    private let material: Int
    private var copies: [Copy?]
    private var ropes = 0, water = 0, waterStart = 0, waterVertex = 0
    private var index = 0

    init(_ assets: SceneAssets, look: Look, frames: Int) {
        (device, self.look, picture, material) = (assets.device, look, assets.well, assets.wellRope)
        copies = .init(repeating: nil, count: frames)
    }

    /// Once per frame. Returns the baked pieces that give way to the moving ones, or come back.
    func follow(_ s: FrameState, frame: Int) -> [(index: Int, instance: SceneryInstance)] {
        index = frame
        let changes = picture.update(hero: Vec2(s.hero.position.x, s.hero.position.z), rig: s.winch)
        (ropes, water) = (picture.ropes.indices.count, picture.water.indices.count)
        (waterStart, waterVertex) = (ropes, picture.ropes.vertices.count)
        if ropes + water > 0 { store() }
        return changes
    }

    func drawn(limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) { picture.drawn(limit: limit) }

    private func store() {
        let a = picture.ropes, b = picture.water, vertex = MemoryLayout<WellVertex>.stride
        let need = ((a.vertices.count + b.vertices.count) * vertex, (a.indices.count + b.indices.count) * 2)
        if copies[index].map({ $0.vertices.length < need.0 || $0.indices.length < need.1 }) ?? true {
            // Some room to spare: the water grows and shrinks as the pail tips.
            guard let v = device.makeBuffer(length: need.0 + 512 * vertex, options: .storageModeShared), let i = device.makeBuffer(length: need.1 + 6144, options: .storageModeShared)
            else { (ropes, water) = (0, 0); return }
            copies[index] = Copy(vertices: v, indices: i)
        }
        guard let copy = copies[index] else { return }
        func put<T>(_ list: [T], _ buffer: MTLBuffer, _ offset: Int) { list.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + offset, $0.baseAddress!, $0.count) } } }
        put(a.vertices, copy.vertices, 0)
        put(b.vertices, copy.vertices, a.vertices.count * vertex)
        put(a.indices, copy.indices, 0)
        put(b.indices, copy.indices, a.indices.count * 2)
    }

    /// Needs the materials of the village in slot 5 and its maps for the ropes.
    func drawRopes(_ e: MTLRenderCommandEncoder, shadow: Bool = false, maps: (Int) -> Void) {
        guard ropes > 0, let copy = copies[index] else { return }
        e.setRenderPipelineState(shadow ? look.ropeShadow : look.rope)
        if !shadow { maps(material) }
        var which = UInt32(material)
        e.setVertexBytes(&which, length: 4, index: 4)
        draw(e, copy, start: 0, count: ropes, vertex: 0)
    }

    func drawWater(_ e: MTLRenderCommandEncoder) {
        guard water > 0, let copy = copies[index] else { return }
        e.setRenderPipelineState(look.water)
        e.setCullMode(.none)
        draw(e, copy, start: waterStart, count: water, vertex: waterVertex)
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ copy: Copy, start: Int, count: Int, vertex: Int) {
        e.setVertexBuffer(copy.vertices, offset: vertex * MemoryLayout<WellVertex>.stride, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint16, indexBuffer: copy.indices, indexBufferOffset: start * 2, instanceCount: 1)
    }
}
