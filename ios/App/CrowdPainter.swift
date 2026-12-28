import GTACore
import Metal

/// Draws people and what they have in their hands.
final class CrowdPainter {
    enum Stage { case scene, shadow, mirror }
    /// Two whole loaves in his hands are four halves.
    private static let mostBread = 4
    /// The stride is `personStride` of Shaders.metal in matrices.
    private static let most = 256, stride = 40 * 64, place = 31 * 64, hem = PersonSurface.hem * 64, basketOffset = most * stride

    private let assets: PeopleAssets
    private let whole, fading, basket, mirrorWhole, mirrorBasket, shadow, basketShadow: MTLRenderPipelineState
    private let ring: [MTLBuffer]
    private var crowd: [DrawnPerson] = []
    /// The room that each of them takes up in the pose of this frame.
    private var rooms: [BodyRoom.Pose] = []
    /// Where the matrices of each kind of basket and of tool start, and those of the bread. Nobody has two of them.
    private var baskets: [(mesh: DrawMesh, start: Int, count: Int)] = []
    private var index = 0

    init(_ assets: PeopleAssets, _ make: PipelineMaker) throws {
        self.assets = assets
        whole = try make.scene("personVertex", "personFragment")
        fading = try make.scene("personVertex", "personFragment", cutout: true)
        basket = try make.scene("basketVertex", "basketFragment")
        mirrorWhole = try make.mirror("personVertex", "personFragment")
        mirrorBasket = try make.mirror("basketVertex", "basketFragment")
        shadow = try make.shadow("skinnedShadow")
        basketShadow = try make.shadow("staticShadow")
        ring = try make.ring(Self.basketOffset + (Self.most + Self.mostBread) * 64)
    }

    /// `joints` gives the 31 matrices of each. Who kneels or sits in a scene has four more, for the lower edge of the tunic.
    /// `bread` places the halves of the loaf that he holds.
    /// `gust` is `Air.chop`, which lifts the skirts.
    func write(_ people: [DrawnPerson], bread: [Mat4] = [], gust: Double = 1, frame: Int, joints: (Int) -> [Mat4]) {
        index = frame
        rooms.removeAll(keepingCapacity: true)
        // `inTheWind` of Shaders.metal moves cloth by at most 1.24 times this.
        let blown = 0.02 + 1.25 * min(0.0042 * pow(1.26 * Float(gust) * 1.09, 2), 0.11)
        // Those of one mesh stand side by side, the near ones first: one call draws them all.
        crowd = people.prefix(Self.most).sorted { a, b in
            if a.level != b.level { return a.level < b.level }
            return a.figure != b.figure ? a.figure < b.figure : Self.isWhole(a) && !Self.isWhole(b)
        }
        let start = ring[frame].contents()
        var held: [Cargo: [[Mat4]]] = [:], tools: [Tool: [Mat4]] = [:], loaves = Array(bread.prefix(Self.mostBread))
        for (i, p) in crowd.enumerated() {
            let at = start + i * Self.stride
            let bones = joints(p.id)
            bones.withUnsafeBytes { if let from = $0.baseAddress { at.copyMemory(from: from, byteCount: min($0.count, Self.place)) } }
            if bones.count >= 31 {
                for (k, j) in PersonSurface.skirt.enumerated() { at.storeBytes(of: bones.count >= 35 ? bones[31 + k] : bones[Int(j)], toByteOffset: Self.hem + k * 64, as: Mat4.self) }
            }
            at.storeBytes(of: p.root, toByteOffset: Self.place, as: Mat4.self)
            // As `personVertex` of Shaders.metal reads them.
            let figure = assets.figures[p.figure]
            if let figure, bones.count >= 31 {
                rooms.append(figure.room.taken(root: p.root, more: blown) { k in
                    k < 31 ? bones[k] : bones.count >= 35 ? bones[31 + k - PersonSurface.hem] : bones[Int(PersonSurface.skirt[k - PersonSurface.hem])]
                })
            } else { rooms.append(.init(Bulk(p.position.float3 + Float3(0, 0.9, 0), 1.3))) }
            let c = clothLook(figure: p.figure, palette: p.palette, male: figure?.male ?? true, id: p.id, tones: figure?.tones)
            at.storeBytes(of: Float4(c.gain.x, c.gain.y, c.gain.z, p.fade), toByteOffset: Self.place + 64, as: Float4.self)
            at.storeBytes(of: Float4(c.band.x, c.band.y, c.band.z, c.hasBands ? 1 : 0), toByteOffset: Self.place + 80, as: Float4.self)
            at.storeBytes(of: Float4(c.hue.x, c.hue.y, c.hue.z, c.mean), toByteOffset: Self.place + 96, as: Float4.self)
            at.storeBytes(of: Float4(c.scarf.x, c.scarf.y, c.scarf.z, c.scarfMean), toByteOffset: Self.place + 112, as: Float4.self)
            at.storeBytes(of: Float4(1 / Float(figure?.height ?? 1.7), 0, 0, 0), toByteOffset: Self.place + 128, as: Float4.self)
            at.storeBytes(of: Float4(c.skin, c.grey, c.limb, c.lift), toByteOffset: Self.place + 144, as: Float4.self)
            at.storeBytes(of: p.marks.packed, toByteOffset: Self.place + 160, as: Float4.self)
            if p.fade < 0.4 { continue }
            if let b = p.basket { held[b.kind, default: [[], [], []]][b.level].append(b.transform) }
            else if let t = p.tool { tools[t.kind, default: []].append(t.transform) }
            else if let b = p.bread { loaves.append(b) }
        }
        baskets = []
        var count = 0
        let all = (start + Self.basketOffset).bindMemory(to: Mat4.self, capacity: Self.most + Self.mostBread)
        func add(_ mesh: DrawMesh?, _ list: [Mat4]) {
            guard let mesh, !list.isEmpty else { return }
            for (i, m) in list.enumerated() { all[count + i] = m }
            baskets.append((mesh, count, list.count))
            count += list.count
        }
        for kind in Cargo.allCases {
            for (level, list) in (held[kind] ?? []).enumerated() { add(assets.baskets[kind]?[level], list) }
        }
        for kind in Tool.allCases { add(assets.tools[kind], tools[kind] ?? []) }
        add(assets.loaf, loaves)
    }

    /// Changes the culling, except in the shadows.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, visible: (Bulk) -> Bool) {
        if stage != .shadow { e.setCullMode(.none) }
        e.setRenderPipelineState(stage == .shadow ? shadow : stage == .mirror ? mirrorWhole : whole)
        draw(e, crowd.indices.filter { stage != .scene || Self.isWhole(crowd[$0]) }, stage, visible)
        if stage == .scene {
            let coming = crowd.indices.filter { !Self.isWhole(crowd[$0]) && crowd[$0].fade > -0.1 }
            if !coming.isEmpty {
                e.setRenderPipelineState(fading)
                draw(e, coming, stage, visible)
            }
        }
        if baskets.isEmpty { return }
        e.setRenderPipelineState(stage == .shadow ? basketShadow : stage == .mirror ? mirrorBasket : basket)
        for b in baskets {
            e.setVertexBuffer(ring[index], offset: Self.basketOffset + b.start * 64, index: 2)
            e.setVertexBuffer(b.mesh.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: b.mesh.count, indexType: .uint32, indexBuffer: b.mesh.indices, indexBufferOffset: 0, instanceCount: b.count)
        }
    }

    /// Who comes into view and who wears torn clothes need the shader that can leave out a part of them.
    private static func isWhole(_ p: DrawnPerson) -> Bool { p.fade >= 1 && p.marks.torn < 0.02 }

    private func draw(_ e: MTLRenderCommandEncoder, _ list: [Int], _ stage: Stage, _ visible: (Bulk) -> Bool) {
        let isShadow = stage == .shadow, seen = list.filter { (!isShadow || crowd[$0].castsShadow) && rooms[$0].isSeen(visible) }
        var next = 0
        while next < seen.count {
            let i = seen[next], p = crowd[i]
            var count = 1
            while next + count < seen.count, seen[next + count] == i + count, crowd[i + count].figure == p.figure, crowd[i + count].level == p.level { count += 1 }
            next += count
            // The map of shadows shows no fold of the cloth: one step coarser than what the eye sees, and never the portrait.
            // Water neither: whoever stands in it is twice as far from the eye, and it moves.
            let detail = stage == .scene ? p.level : min(3, max(p.level, 1) + 1)
            guard let figure = assets.figures[p.figure], let level = figure.levels[detail] else { continue }
            let at = i * Self.stride
            e.setVertexBuffer(ring[index], offset: at, index: 4)
            if isShadow { e.setVertexBuffer(ring[index], offset: at + Self.place, index: 2) }
            for (surface, isBody) in [(level.body, true), (level.face, false)] {
                if !isShadow {
                    var part = SIMD2<Float>(isBody ? 0.945 : 0.78, isBody ? 1 : 0)
                    e.setVertexBytes(&part, length: 8, index: 6)
                    e.setVertexBuffer(surface.dye, offset: 0, index: 5)
                    e.setFragmentTexture(isBody ? figure.body : figure.face, index: 0)
                    e.setFragmentTexture(isBody ? figure.normal : assets.flat, index: 1)
                    e.setFragmentTexture(isBody ? figure.orm : assets.blank, index: 3)
                }
                e.setVertexBuffer(surface.vertices, offset: 0, index: 0)
                e.note("gente/\(p.level)")
                e.drawIndexedPrimitives(type: .triangle, indexCount: surface.count, indexType: .uint32, indexBuffer: surface.indices,
                                        indexBufferOffset: 0, instanceCount: count)
            }
        }
    }
}
