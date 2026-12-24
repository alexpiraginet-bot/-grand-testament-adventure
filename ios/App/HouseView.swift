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

    init(_ homes: [Dwelling], monuments built: [Monument], halls: [Hall] = [], device: MTLDevice, images: TextureLoader, size: Int, mobile: Bool) throws {
        let own = HouseSectors(homes, mobile: mobile), lock = NSLock()
        sectors = own
        var made = [Mesh?](repeating: nil, count: own.blocks.count)
        DispatchQueue.concurrentPerform(iterations: made.count) { i in
            let mesh = Mesh(HouseBuilder.build(own.blocks[i].homes, .far), device)
            lock.withLock { made[i] = mesh }
        }
        outlines = made
        func pair(_ build: (Bool) -> HouseMesh) -> (plain: Mesh, fine: Mesh)? {
            guard let plain = Mesh(build(false), device), let fine = Mesh(build(true), device) else { return nil }
            return (plain, fine)
        }
        monuments = built.compactMap { m in pair { m.build(isFine: $0) } } + halls.compactMap { h in pair { h.build(isFine: $0) } }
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
    /// A roof that a scene has opened, as it is drawn now.
    private var hatch: RoofHatch?

    init(_ assets: HouseAssets, device: MTLDevice, look: Look, frames: Int) { (self.assets, self.device, self.look, self.frames) = (assets, device, look, frames) }

    /// Once per frame, before anything is encoded. What he may reach soon is built outside the frame; until then the coarser walls stay.
    func follow(_ hero: Vec2, hatch: RoofHatch? = nil) {
        frame += 1
        self.hero = hero
        retired.removeAll { frame - $0.frame > frames }
        if hatch != self.hatch {
            let changed = [hatch?.home, self.hatch?.home]
            self.hatch = hatch
            // The house as it was is drawn until the new one is ready.
            for need in walls.keys where !building.contains(need) && assets.sectors.blocks[need.block].homes.contains(where: { changed.contains($0.id) }) { build(need) }
        }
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
                let made = HouseAssets.Mesh(HouseBuilder.build(blocks[missing[i].block].homes, missing[i].detail, hatch: hatch), device)
                lock.withLock { walls[missing[i]] = made }
            }
            return
        }
        for need in missing { build(need) }
    }

    /// Outside the frame. A roof that was opened meanwhile is built once more.
    private func build(_ need: HouseSectors.Need) {
        building.insert(need)
        let homes = assets.sectors.blocks[need.block].homes, device = device, hatch = homes.contains { $0.id == self.hatch?.home } ? self.hatch : nil
        let settle = { [weak self] (made: HouseAssets.Mesh?) in
            guard let self else { return }
            building.remove(need)
            if let old = walls[need] { retired.append((frame, old)) }
            walls[need] = made
            if (homes.contains { $0.id == self.hatch?.home } ? self.hatch : nil) != hatch { build(need) }
        }
        builder.async {
            let made = HouseAssets.Mesh(HouseBuilder.build(homes, need.detail, hatch: hatch), device)
            DispatchQueue.main.async { settle(made) }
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
        func put(_ mesh: HouseAssets.Mesh, _ what: @autoclosure () -> String) {
            var piece = mesh.piece
            e.note(what())
            e.setVertexBytes(&piece, length: MemoryLayout<HouseAssets.Piece>.stride, index: 3)
            e.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint32, indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: 1)
        }
        for m in assets.monuments where visible(m.plain.center, m.plain.radius) {
            let away = hypot(Double(m.plain.center.x) - hero.x, Double(m.plain.center.z) - hero.z)
            if away < (stage.isShadow ? 150 : assets.sectors.reach) { put(away < 60 && !stage.isCoarse ? m.fine : m.plain, "muro") }
        }
        if stage != .mirror, let blanket, hypot(Double(blanket.center.x) - hero.x, Double(blanket.center.z) - hero.z) < 24, visible(blanket.center, blanket.radius) { put(blanket, "manta") }
        for (i, b) in assets.sectors.blocks.enumerated() {
            guard let level = b.detail, !stage.isShadow || level != .far else { continue }
            func own(_ d: HouseDetail) -> HouseAssets.Mesh? { walls[.init(block: i, detail: d)] }
            // One of the two is always there; the other may still be in the making.
            let mesh = level == .far ? assets.outlines[i] : level == .fine && !stage.isCoarse ? own(.fine) ?? own(.plain) ?? assets.outlines[i] : own(.plain) ?? own(.fine) ?? assets.outlines[i]
            guard let mesh, visible(mesh.center, mesh.radius) else { continue }
            put(mesh, "casa/\(level)")
        }
    }
}
