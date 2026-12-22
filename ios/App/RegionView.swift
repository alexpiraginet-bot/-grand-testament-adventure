import Foundation
import GTACore
import Metal

/// The region around the village on the GPU, as it was loaded.
final class RegionAssets: @unchecked Sendable {
    /// Walls or outline of a few houses, built from their plans by the core.
    struct House {
        let vertices, indices: MTLBuffer
        let count, material: Int
        let center: Float3, radius: Float
        let castsShadow: Bool
        fileprivate let piece: Village.Piece

        fileprivate init?(_ m: HouseMesh, material: Int, device: MTLDevice) {
            guard let v = m.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
                  let i = m.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { return nil }
            (vertices, indices, count, self.material) = (v, i, m.indices.count, material)
            (center, radius, castsShadow) = (m.center, m.radius, m.castsShadow)
            piece = Village.Piece(low: Float4(m.low.x, m.low.y, m.low.z, 0), size: Float4(m.size.x, m.size.y, m.size.z, m.brightness), range: Float4(0, 0, 1, 1),
                                  kind: [UInt32(material), 0, 0, 0])
        }
    }

    let scenery: GalileeScenery
    /// The things of the towns, the shapes of what grows and those of the piers.
    let baked: Village
    let landings: LandingShapes
    let land: GalileeLand
    let houses: HouseSectors
    /// Outlines of every block, seen from afar.
    let outlines: [[House]]
    let sail: (indices: MTLBuffer, count: Int)
    let mobile: Bool

    init(_ scenery: GalileeScenery, _ galilee: Galilee, floor: [MeshChunk], device: MTLDevice, images: TextureLoader, halfTextures: Bool, mobile: Bool,
         buffer: (UnsafeRawBufferPointer) throws -> MTLBuffer) throws {
        self.scenery = scenery
        self.mobile = mobile
        baked = try Village(scenery.file, images: images, halfTextures: halfTextures, buffer: buffer)
        landings = try LandingShapes(scenery)
        land = GalileeLand(galilee, village: floor, mobile: mobile)
        let sectors = HouseSectors(galilee.homes, mobile: mobile), lock = NSLock()
        houses = sectors
        var made = [[House]?](repeating: nil, count: sectors.blocks.count)
        DispatchQueue.concurrentPerform(iterations: made.count) { i in
            let list = sectors.blocks[i].silhouette().compactMap { House($0, material: scenery.material($0.surface), device: device) }
            lock.withLock { made[i] = list }
        }
        outlines = made.map { $0 ?? [] }
        let faces = VoyageSail.indices(mobile: mobile)
        sail = (try faces.withUnsafeBytes(buffer), faces.count)
    }
}

/// What is drawn of the region in each frame. The renderer calls it from the main thread only.
final class RegionView {
    struct Look {
        let grove, groveLeaf, groveBlend, groveShadow, groveLeafShadow, mirrorGrove, mirrorLeaf: MTLRenderPipelineState
    }
    private struct Section { var vertices, indices: MTLBuffer?; var count = 0, center = Float3(0, 0, 0), radius: Float = 0 }
    private struct Growth { var buffer: MTLBuffer?; var version = -1; var runs: [Range<Int>] = [] }

    let assets: RegionAssets
    private let device: MTLDevice, look: Look
    private var sections: [Section]
    /// A buffer that a frame in flight may still read is kept until all of them are over.
    private var retired: [(frame: Int, buffers: [MTLBuffer])] = []
    private var shapes: [[Int]] = []
    private var batches: [GalileeGrove.Batch] = []
    private var growth: [Growth]
    private var whole: [Int: [RegionAssets.House]] = [:], building = Set<Int>()
    private let builder = DispatchQueue(label: "casas da regiao", qos: .userInitiated)
    private var asked: Vec2?, seen: [Village.Draw] = []
    private var frame = 0, index = 0
    private let frames: Int

    init(_ assets: RegionAssets, device: MTLDevice, look: Look, frames: Int) {
        (self.assets, self.device, self.look, self.frames) = (assets, device, look, frames)
        sections = .init(repeating: Section(), count: assets.land.sections.count)
        growth = .init(repeating: Growth(), count: frames)
        for i in sections.indices { upload(i) }
    }

    /// Once per frame, before anything is encoded.
    func follow(_ region: OpenRegion, hero: Vec2, eye: Point3, detail: Double, index: Int) {
        frame += 1
        self.index = index
        retired.removeAll { frame - $0.frame > frames }
        for i in assets.land.update(Vec2(eye.x, eye.z)) { upload(i) }
        raise(hero)
        grow(region.grove)
        if asked.map({ distance($0, hero) > 2 }) ?? true {
            asked = hero
            seen = assets.scenery.visible(x: Float(hero.x), z: Float(hero.z), detail: Float(detail)).map { assets.baked.all[$0] }
                .filter { !$0.chunk.isDoor && !$0.chunk.isCover && !$0.chunk.isPlaced }
                .sorted { assets.baked.order[$0.piece] < assets.baked.order[$1.piece] }
        }
    }

    // MARK: Ground

    private func upload(_ i: Int) {
        let s = assets.land.sections[i]
        let old = [sections[i].vertices, sections[i].indices].compactMap { $0 }
        if !old.isEmpty { retired.append((frame, old)) }
        guard !s.indices.isEmpty, let v = s.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
              let f = s.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { sections[i] = Section(); return }
        let half = (s.high - s.low) / 2
        sections[i] = Section(vertices: v, indices: f, count: s.indices.count, center: (s.low + s.high) / 2, radius: GTACore.dot(half, half).squareRoot())
    }

    /// Needs the pipeline and the maps of the ground.
    func drawLand(_ e: MTLRenderCommandEncoder, near eye: Float3, within reach: Float = .infinity, visible: (Float3, Float) -> Bool) {
        for s in sections {
            guard s.count > 0, let v = s.vertices, let i = s.indices, visible(s.center, s.radius) else { continue }
            if reach < .infinity {
                let d = s.center - eye
                if GTACore.dot(d, d).squareRoot() > reach + s.radius { continue }
            }
            e.setVertexBuffer(v, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: s.count, indexType: .uint32, indexBuffer: i, indexBufferOffset: 0, instanceCount: 1)
        }
    }

    // MARK: Houses

    /// The blocks that he can reach soon are built outside the frame. Until then their outline stays.
    private func raise(_ hero: Vec2) {
        guard let next = assets.houses.update(hero) else { return }
        let needed = Set(next.needed)
        for i in Array(whole.keys) where !needed.contains(i) && whole.count > assets.houses.limit {
            if let old = whole.removeValue(forKey: i) { retired.append((frame, old.flatMap { [$0.vertices, $0.indices] })) }
        }
        for i in next.needed where whole[i] == nil && !building.contains(i) {
            building.insert(i)
            let block = assets.houses.blocks[i], assets = assets, device = device
            let settle = { [weak self] (made: [RegionAssets.House]) in
                self?.building.remove(i)
                self?.whole[i] = made
            }
            builder.async {
                let made = block.whole().compactMap { RegionAssets.House($0, material: assets.scenery.material($0.surface), device: device) }
                DispatchQueue.main.async { settle(made) }
            }
        }
    }

    private func eachHouse(_ visible: (Float3, Float) -> Bool, _ use: (RegionAssets.House) -> Void) {
        for (i, b) in assets.houses.blocks.enumerated() where b.isNear || b.isFar {
            for h in (b.isNear ? whole[i] : nil) ?? assets.outlines[i] where visible(h.center, h.radius) { use(h) }
        }
    }

    /// Needs the buffers of `baked` and one unmoved instance in slot 2. `maps` binds the pictures of a material.
    func drawHouses(_ e: MTLRenderCommandEncoder, shadow: Bool = false, maps: (Int) -> Void, visible: (Float3, Float) -> Bool) {
        var first = UInt32(0)
        e.setVertexBytes(&first, length: 4, index: 4)
        eachHouse(visible) { h in
            if shadow && !h.castsShadow { return }
            if !shadow { maps(h.material) }
            var piece = h.piece
            e.setVertexBytes(&piece, length: MemoryLayout<Village.Piece>.stride, index: 3)
            e.setVertexBuffer(h.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: h.count, indexType: .uint32, indexBuffer: h.indices, indexBufferOffset: 0, instanceCount: 1)
        }
    }

    // MARK: What grows

    private func grow(_ grove: GalileeGrove) {
        if shapes.isEmpty { shapes = grove.batches.map { (try? assets.scenery.shapes(of: $0)) ?? [] } }
        guard growth[index].version != grove.version else { return }
        batches = grove.batches
        let count = batches.reduce(0) { $0 + $1.pieces.count }, stride = MemoryLayout<CoverInstance>.stride
        if (growth[index].buffer?.length ?? 0) < count * stride { growth[index].buffer = device.makeBuffer(length: (count + 512) * stride, options: .storageModeShared) }
        guard let buffer = growth[index].buffer else { growth[index].runs = []; return }
        var start = 0
        growth[index].runs = batches.map { b in
            b.pieces.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + start * stride, $0.baseAddress!, $0.count) } }
            defer { start += b.pieces.count }
            return start..<start + b.pieces.count
        }
        growth[index].version = grove.version
    }

    enum Stage { case solid, blended, shadow, mirror }

    /// Needs the buffers of `baked`.
    func drawGrove(_ e: MTLRenderCommandEncoder, _ stage: Stage, maps: (Int) -> Void) {
        guard let buffer = growth[index].buffer else { return }
        for (k, run) in growth[index].runs.enumerated() where !run.isEmpty {
            let batch = batches[k]
            if stage == .shadow && !batch.castsShadow || stage == .mirror && !(batch.kind == .olive || batch.kind == .palm) { continue }
            for i in shapes[k] {
                let d = assets.baked.all[i], leaf = d.pass == .cutout
                if (d.pass.rawValue >= Village.Pass.blended.rawValue) != (stage == .blended) { continue }
                switch stage {
                case .solid: e.setRenderPipelineState(leaf ? look.groveLeaf : look.grove)
                case .blended: e.setRenderPipelineState(look.groveBlend)
                case .shadow: e.setRenderPipelineState(leaf ? look.groveLeafShadow : look.groveShadow)
                case .mirror: e.setRenderPipelineState(leaf ? look.mirrorLeaf : look.mirrorGrove)
                }
                if stage != .shadow { e.setCullMode(d.pass == .opaque ? .back : .none) }
                if stage != .shadow || leaf { maps(d.chunk.material) }
                e.setVertexBuffer(buffer, offset: run.lowerBound * MemoryLayout<CoverInstance>.stride, index: 2)
                assets.baked.encode(d, e, instances: run.count)
            }
        }
    }

    // MARK: Towns and piers

    /// The things of the towns within their distances, in the order of `Village.draws`.
    var draws: [Village.Draw] { seen }

    /// Needs the buffers of `baked`, and the vertices of the cloth and its instance at these places of `buffer`.
    func drawSail(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, cloth: Int, instance: Int, _ s: SailCloth) {
        var first = UInt32(0), piece = Village.Piece(low: Float4(s.low.x, s.low.y, s.low.z, 0), size: Float4(s.size.x, s.size.y, s.size.z, s.brightness), range: Float4(0, 0, 1, 1),
                                                     kind: [UInt32(assets.scenery.linen), 0, 0, 0])
        e.setVertexBytes(&first, length: 4, index: 4)
        e.setVertexBytes(&piece, length: MemoryLayout<Village.Piece>.stride, index: 3)
        e.setVertexBuffer(buffer, offset: cloth, index: 0)
        e.setVertexBuffer(buffer, offset: instance, index: 2)
        e.drawIndexedPrimitives(type: .triangle, indexCount: assets.sail.count, indexType: .uint16, indexBuffer: assets.sail.indices, indexBufferOffset: 0, instanceCount: 1)
    }
}
