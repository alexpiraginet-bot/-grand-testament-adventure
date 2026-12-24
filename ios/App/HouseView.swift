import Foundation
import GTACore
import Metal

/// The houses of the village and of the towns on the GPU: their outlines, and the photographed materials of their walls.
final class HouseAssets: @unchecked Sendable {
    /// Corner of the box, and its size with the brightest tint: `HousePiece` of Shaders.metal.
    typealias Piece = (low: Float4, size: Float4)
    struct Mesh {
        let vertices, indices: MTLBuffer
        let count: Int, center: Float3, radius: Float
        let piece: Piece

        init?(_ m: HouseMesh, _ device: MTLDevice) {
            guard !m.indices.isEmpty, let v = m.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
                  let i = m.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { return nil }
            (vertices, indices, count, center, radius) = (v, i, m.indices.count, m.center, m.radius)
            piece = (Float4(m.low.x, m.low.y, m.low.z, 0), Float4(m.size.x, m.size.y, m.size.z, m.brightness))
        }
    }

    let sectors: HouseSectors
    let outlines: [Mesh?]
    /// Each with its straight walls and with every stone.
    let monuments: [(plain: Mesh, fine: Mesh)]
    /// One layer for each `Matter`: colour with the height of the grain, and normal with roughness and hollows.
    let colors, forms: MTLTexture

    init(_ homes: [Dwelling], monuments built: [Monument], device: MTLDevice, images: TextureLoader, size: Int, mobile: Bool) throws {
        let own = HouseSectors(homes, mobile: mobile), lock = NSLock()
        sectors = own
        var made = [Mesh?](repeating: nil, count: own.blocks.count)
        DispatchQueue.concurrentPerform(iterations: made.count) { i in
            let mesh = Mesh(HouseBuilder.build(own.blocks[i].homes, .far), device)
            lock.withLock { made[i] = mesh }
        }
        outlines = made
        monuments = built.compactMap { m in
            guard let plain = Mesh(m.build(isFine: false), device), let fine = Mesh(m.build(isFine: true), device) else { return nil }
            return (plain, fine)
        }
        (colors, forms) = try images.layers(Matter.allCases.map(\.file), size: size)
    }
}

/// What is drawn of the houses in each frame. The renderer calls it from the main thread only.
final class HouseView {
    struct Look { let scene, mirror, shadow: MTLRenderPipelineState }

    private let assets: HouseAssets, device: MTLDevice, look: Look, frames: Int
    private var walls: [HouseSectors.Need: HouseAssets.Mesh] = [:], building = Set<HouseSectors.Need>()
    /// A buffer that a frame in flight may still read is kept until all of them are over.
    private var retired: [(frame: Int, mesh: HouseAssets.Mesh)] = []
    private let builder = DispatchQueue(label: "casas", qos: .userInitiated)
    private var frame = 0, isFirst = true, hero = Vec2(0, 0)
    /// The blanket of his bed, which changes its shape.
    var blanket: HouseAssets.Mesh? { didSet { if let oldValue { retired.append((frame, oldValue)) } } }

    init(_ assets: HouseAssets, device: MTLDevice, look: Look, frames: Int) { (self.assets, self.device, self.look, self.frames) = (assets, device, look, frames) }

    /// Once per frame, before anything is encoded. What he may reach soon is built outside the frame; until then the coarser walls stay.
    func follow(_ hero: Vec2) {
        frame += 1
        self.hero = hero
        retired.removeAll { frame - $0.frame > frames }
        guard let needs = assets.sectors.update(hero) else { return }
        let wanted = Set(needs), blocks = assets.sectors.blocks, device = device
        for need in Array(walls.keys) where !wanted.contains(need) && walls.count > assets.sectors.limit {
            if let old = walls.removeValue(forKey: need) { retired.append((frame, old)) }
        }
        let missing = needs.filter { walls[$0] == nil && !building.contains($0) }
        if isFirst {
            // The first picture already has the street around him.
            isFirst = false
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: missing.count) { i in
                let made = HouseAssets.Mesh(HouseBuilder.build(blocks[missing[i].block].homes, missing[i].detail), device)
                lock.withLock { walls[missing[i]] = made }
            }
            return
        }
        for need in missing {
            building.insert(need)
            let homes = blocks[need.block].homes
            let settle = { [weak self] (made: HouseAssets.Mesh?) in
                self?.building.remove(need)
                self?.walls[need] = made
            }
            builder.async {
                let made = HouseAssets.Mesh(HouseBuilder.build(homes, need.detail), device)
                DispatchQueue.main.async { settle(made) }
            }
        }
    }

    enum Stage {
        case scene, mirror, shadow, wideShadow
        var isShadow: Bool { self == .shadow || self == .wideShadow }
        /// The lake and the wide map of shadows, where a texel is as large as a hand, need no single stones.
        var isCoarse: Bool { self == .mirror || self == .wideShadow }
    }

    /// Outlines cast no shadow: they begin beyond the shadow map.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, visible: (Float3, Float) -> Bool) {
        e.setRenderPipelineState(stage == .scene ? look.scene : stage == .mirror ? look.mirror : look.shadow)
        if !stage.isShadow {
            e.setFragmentTexture(assets.colors, index: 0)
            e.setFragmentTexture(assets.forms, index: 1)
        }
        func put(_ mesh: HouseAssets.Mesh) {
            var piece = mesh.piece
            e.setVertexBytes(&piece, length: MemoryLayout<HouseAssets.Piece>.stride, index: 3)
            e.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint32, indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: 1)
        }
        for m in assets.monuments where visible(m.plain.center, m.plain.radius) {
            let away = hypot(Double(m.plain.center.x) - hero.x, Double(m.plain.center.z) - hero.z)
            if away < (stage.isShadow ? 150 : assets.sectors.reach) { put(away < 60 && !stage.isCoarse ? m.fine : m.plain) }
        }
        if stage != .mirror, let blanket, hypot(Double(blanket.center.x) - hero.x, Double(blanket.center.z) - hero.z) < 24, visible(blanket.center, blanket.radius) { put(blanket) }
        for (i, b) in assets.sectors.blocks.enumerated() {
            guard let level = b.detail, !stage.isShadow || level != .far else { continue }
            func own(_ d: HouseDetail) -> HouseAssets.Mesh? { walls[.init(block: i, detail: d)] }
            // One of the two is always there; the other may still be in the making.
            let mesh = level == .far ? assets.outlines[i] : level == .fine && !stage.isCoarse ? own(.fine) ?? own(.plain) ?? assets.outlines[i] : own(.plain) ?? own(.fine) ?? assets.outlines[i]
            guard let mesh, visible(mesh.center, mesh.radius) else { continue }
            put(mesh)
        }
    }
}
