import Foundation
import GTACore
import Metal

/// The houses of the village and of the towns on the GPU: their outlines, and the photographed materials of their walls.
final class HouseAssets: @unchecked Sendable {
    /// Corner of the box, and its size with the brightest tint: `HousePiece` of Shaders.metal.
    typealias Piece = (low: Float4, size: Float4)
    /// A class: handing it round in every frame costs one count and not five.
    final class Mesh: @unchecked Sendable {
        let vertices, indices: MTLBuffer
        let parts: MeshParts, center: Float3, bulk: Bulk
        /// Two bytes for each index where they reach all the vertices.
        let type: MTLIndexType
        let piece: Piece
        /// Indices of all of it.
        var count: Int { parts.parts.last?.indices.upperBound ?? 0 }
        /// What nothing shows through.
        let blinds: [Blind]

        /// The walls of a block of houses, as `detail` shows them.
        convenience init?(_ homes: [Dwelling], _ detail: HouseDetail, hatch: RoofHatch? = nil, _ device: MTLDevice) {
            self.init(HouseBuilder.build(homes, detail, hatch: hatch), blinds: homes.flatMap { Blind.of($0.walls, in: $0.plan) }, device)
        }

        init?(_ m: HouseMesh, blinds: [Blind] = [], _ device: MTLDevice) {
            func buffer(_ raw: UnsafeRawBufferPointer) -> MTLBuffer? { device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared) }
            let short = m.shortIndices
            guard !m.indices.isEmpty, let v = m.vertices.withUnsafeBytes(buffer), let i = short?.withUnsafeBytes(buffer) ?? m.indices.withUnsafeBytes(buffer) else { return nil }
            (vertices, indices, parts, center, bulk, type) = (v, i, m.parts, m.center, Bulk(m.center, half: m.size / 2), short == nil ? .uint32 : .uint16)
            self.blinds = blinds
            piece = (Float4(m.low.x, m.low.y, m.low.z, 0), Float4(m.size.x, m.size.y, m.size.z, m.brightness))
        }

        func draw(_ e: MTLRenderCommandEncoder, _ run: Range<Int>, instances: Int = 1) {
            e.drawIndexedPrimitives(type: .triangle, indexCount: run.count, indexType: type, indexBuffer: indices, indexBufferOffset: run.lowerBound * (type == .uint16 ? 2 : 4), instanceCount: instances)
        }
    }

    let sectors: HouseSectors
    /// How many meshes with walls there may be while memory is not short.
    let fullLimit: Int
    let outlines: [Mesh?]
    /// Each with its straight walls, and what makes the one with every stone.
    let monuments: [(plain: Mesh, fine: @Sendable () -> HouseMesh)]
    /// One layer for each `Matter`: colour with the height of the grain, and normal with roughness and hollows.
    let colors, forms: MTLTexture

    init(_ homes: [Dwelling], monuments built: [Monument], halls: [Hall] = [], device: MTLDevice, images: TextureLoader, size: Int, mobile: Bool) throws {
        let own = HouseSectors(homes, mobile: mobile), lock = NSLock()
        (sectors, fullLimit) = (own, own.limit)
        var made = [Mesh?](repeating: nil, count: own.blocks.count)
        DispatchQueue.concurrentPerform(iterations: made.count) { i in
            let mesh = Mesh(HouseBuilder.build(own.blocks[i].homes, .far), device)
            lock.withLock { made[i] = mesh }
        }
        outlines = made
        monuments = built.compactMap { m in Mesh(m.build(isFine: false), device).map { ($0, { m.build(isFine: true) }) } } + halls.compactMap { h in
            Mesh(h.build(isFine: false), blinds: h.blinds, device).map { ($0, { h.build(isFine: true) }) }
        }
        (colors, forms) = try images.layers(Matter.allCases.map(\.file), size: size)
    }
}

/// What is drawn of the houses in each frame. The renderer calls it from the main thread only.
final class HouseView {
    struct Look { let scene, mirror, shadow: MTLRenderPipelineState }

    private let assets: HouseAssets, device: MTLDevice, look: Look, frames: Int
    private var walls = HouseWalls<HouseAssets.Mesh>() { didSet { changes &+= 1 } }
    private var room: WallRoom
    private var building = Set<HouseSectors.Need>()
    /// Goes on whenever `fill` may give other walls for the same place.
    private(set) var changes = 0
    /// The monuments with every stone, which are drawn up to 60 m from him.
    private var carved: [Int: HouseAssets.Mesh] = [:], around: NearThings
    /// A buffer that a frame in flight may still read is kept until all of them are over.
    private var retired: [(frame: Int, mesh: HouseAssets.Mesh)] = []
    private let builder = DispatchQueue(label: "casas", qos: .userInitiated)
    private var frame = 0, isFirst = true, hero = Vec2(0, 0)
    /// The blanket of his bed, which changes its shape.
    var blanket: HouseAssets.Mesh? { didSet { if let oldValue { retired.append((frame, oldValue)) } } }
    /// A roof that a scene has opened, as it is drawn now.
    private var hatch: RoofHatch?

    init(_ assets: HouseAssets, device: MTLDevice, look: Look, frames: Int) {
        (self.assets, self.device, self.look, self.frames) = (assets, device, look, frames)
        around = NearThings(assets.monuments.map { Vec2(Double($0.plain.center.x), Double($0.plain.center.z)) }, near: 90, far: 120)
        room = WallRoom(assets.fullLimit)
        // Also when he comes back from the Temple to where he was, there is a list at once.
        assets.sectors.limit = room.limit
    }

    /// Once per frame, before anything is encoded. What he may reach soon is built outside the frame; until then the walls that are there stay.
    func follow(_ hero: Vec2, hatch: RoofHatch? = nil, _ dt: Double) {
        frame += 1
        self.hero = hero
        retired.removeAll { frame - $0.frame > frames }
        if hatch != self.hatch {
            let changed = [hatch?.home, self.hatch?.home]
            self.hatch = hatch
            // The house as it was is drawn until the new one is ready.
            for need in walls.needs where !building.contains(need) && assets.sectors.blocks[need.block].homes.contains(where: { changed.contains($0.id) }) { build(need) }
        }
        carve()
        if room.passed(dt, free: { Phone.freeMegabytes }) { assets.sectors.limit = room.limit }
        guard let needs = assets.sectors.update(hero) else { return }
        let blocks = assets.sectors.blocks, device = device
        retire(walls.want(needs, limit: assets.sectors.limit))
        let missing = needs.filter { walls[$0] == nil && !building.contains($0) }
        if isFirst {
            // The first picture already has the street around him.
            isFirst = false
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: missing.count) { i in
                let made = HouseAssets.Mesh(blocks[missing[i].block].homes, missing[i].detail, hatch: hatch, device)
                lock.withLock { _ = walls.add(made, for: missing[i]) }
            }
            return
        }
        for need in missing { build(need) }
    }

    /// iOS says that memory is short, and closes the game if that does not end. For a while walls are built when he sees them.
    func economize() {
        room.warned()
        assets.sectors.limit = room.limit
    }

    private func retire(_ old: [HouseAssets.Mesh]) { for m in old { retired.append((frame, m)) } }

    private func carve() {
        let change = around.update(hero), device = device
        for i in change.old { if let old = carved.removeValue(forKey: i) { retired.append((frame, old)) } }
        for i in change.new {
            let make = assets.monuments[i].fine
            // The first picture is complete.
            if isFirst { carved[i] = HouseAssets.Mesh(make(), device); continue }
            let settle = { [weak self] (made: HouseAssets.Mesh?) in if let self, around.held.contains(i), carved[i] == nil { carved[i] = made } }
            builder.async {
                let made = HouseAssets.Mesh(make(), device)
                DispatchQueue.main.async { settle(made) }
            }
        }
    }

    /// Outside the frame. A roof that was opened meanwhile is built once more.
    private func build(_ need: HouseSectors.Need) {
        building.insert(need)
        let homes = assets.sectors.blocks[need.block].homes, device = device, hatch = homes.contains { $0.id == self.hatch?.home } ? self.hatch : nil
        let settle = { [weak self] (made: HouseAssets.Mesh?) in
            guard let self else { return }
            building.remove(need)
            retire(walls.add(made, for: need))
            if (homes.contains { $0.id == self.hatch?.home } ? self.hatch : nil) != hatch { build(need) }
        }
        builder.async {
            let made = HouseAssets.Mesh(homes, need.detail, hatch: hatch, device)
            DispatchQueue.main.async { settle(made) }
        }
    }

    #if PREVIA
    /// The preview waits here for what is being built, so that the same film comes out the same twice.
    func finish() { builder.sync {} }
    #endif

    enum Stage {
        case scene, mirror, shadow, wideShadow
        var isShadow: Bool { self == .shadow || self == .wideShadow }
        /// The lake and the wide map of shadows, where a texel is as large as a hand, need no single stones.
        var isCoarse: Bool { self == .mirror || self == .wideShadow }
    }

    /// The walls that stand up to `far` metres from him and that this pass shows, which hide what is behind them.
    func fill(_ veil: Veil, within far: Double, shows: (Bulk) -> Bool) {
        for m in assets.monuments where !m.plain.blinds.isEmpty && hypot(Double(m.plain.center.x) - hero.x, Double(m.plain.center.z) - hero.z) < far && shows(m.plain.bulk) {
            for b in m.plain.blinds { veil.add(b) }
        }
        for (i, b) in assets.sectors.blocks.enumerated() where b.distance < far && b.detail != nil && b.detail != .far {
            // Where only the outlines are ready, nothing is hidden yet.
            guard let mesh = walls.shown(i, .plain), shows(mesh.bulk) else { continue }
            for b in mesh.blinds { veil.add(b) }
        }
        veil.close()
    }

    /// Outlines cast no shadow: they begin beyond the shadow map.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, visible: (Bulk) -> Bool) {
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
            mesh.parts.runs(visible) { mesh.draw(e, $0) }
        }
        for (i, m) in assets.monuments.enumerated() where visible(m.plain.bulk) {
            let away = hypot(Double(m.plain.center.x) - hero.x, Double(m.plain.center.z) - hero.z)
            if away < (stage.isShadow ? 150 : assets.sectors.reach) { put(away < 60 && !stage.isCoarse ? carved[i] ?? m.plain : m.plain, away < 60 && carved[i] == nil ? "muro \(i), falta a pedra a \(Int(away)) m" : "muro \(i)") }
        }
        if stage != .mirror, let blanket, hypot(Double(blanket.center.x) - hero.x, Double(blanket.center.z) - hero.z) < 24, visible(blanket.bulk) { put(blanket, "manta") }
        for (i, b) in assets.sectors.blocks.enumerated() {
            guard let level = b.detail, !stage.isShadow || level != .far else { continue }
            // Until there are any walls, the outline stands for them.
            let wall = level == .far ? nil : walls.shown(i, stage.isCoarse ? .plain : level)
            guard let mesh = wall ?? assets.outlines[i], visible(mesh.bulk) else { continue }
            put(mesh, "casa/\(level) \(i)" + (level == .far || walls[.init(block: i, detail: level)] != nil ? "" : ", falta a \(wall == nil ? "parede" : "pedra") a \(Int(b.distance)) m"))
        }
    }
}
