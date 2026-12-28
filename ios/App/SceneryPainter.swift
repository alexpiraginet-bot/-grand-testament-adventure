import GTACore
import Metal

/// Draws baked scenes: the village, the region and the court of the Temple. The slots are the same in every pass.
struct SceneryPainter {
    let solid, leaf, blend, add, mirrorSolid, mirrorLeaf, solidShadow, leafShadow: MTLRenderPipelineState
    let writeDepth, testDepth: MTLDepthStencilState
    let sieve: Sieve, strainer: Strainer

    /// `reflecting` lets the photographed sky shine on stone and metal.
    init(_ make: PipelineMaker, reflecting: Bool = false) throws {
        func scene(blend: Bool = false, add: Bool = false, cutout: Bool = false) throws -> MTLRenderPipelineState {
            try make.scene("sceneryVertex", "sceneryFragment", blend: blend, add: add, cutout: cutout, reflecting: reflecting)
        }
        solid = try scene()
        leaf = try scene(cutout: true)
        blend = try scene(blend: true)
        add = try scene(blend: true, add: true)
        mirrorSolid = try make.mirror("sceneryVertex", "sceneryFragment")
        mirrorLeaf = try make.mirror("sceneryVertex", "sceneryFragment", cutout: true)
        solidShadow = try make.shadow("sceneryShadow")
        leafShadow = try make.shadow("sceneryShadow", "sceneryShadowCutout")
        writeDepth = try make.depth(.greater, write: true)
        testDepth = try make.depth(.greaterEqual, write: false)
        sieve = Sieve(try make.ring(Sieve.most * SceneryFile.instanceStride))
        strainer = Strainer(try make.ring(Strainer.room))
    }

    func bind(_ v: Village, _ e: MTLRenderCommandEncoder) {
        e.setVertexBuffer(v.vertices, offset: 0, index: 0)
        e.setVertexBuffer(v.instances, offset: 0, index: 2)
        e.setVertexBuffer(v.pieces, offset: 0, index: 3)
        e.setVertexBuffer(v.materials, offset: 0, index: 5)
        e.setFragmentBuffer(v.materials, offset: 0, index: 5)
    }

    /// One white instance at the origin, for what is built where it stands.
    func bindStill(_ e: MTLRenderCommandEncoder, _ v: Village) {
        e.setVertexBuffer(v.instances, offset: v.instances.length - SceneryFile.instanceStride, index: 2)
    }

    func bindMaps(_ e: MTLRenderCommandEncoder, _ material: Int, of scene: Village) {
        let maps = scene.maps[material]
        e.setFragmentTexture(maps.color, index: 0)
        e.setFragmentTexture(maps.normal, index: 1)
        e.setFragmentTexture(maps.roughness, index: 3)
    }

    /// Draws a piece, and of a repeated one only the copies that this pass can see. `sieved` tells which of both lists is bound.
    private func encode(_ d: Village.Draw, _ copies: Range<Int>?, _ e: MTLRenderCommandEncoder, of scene: Village, _ sieved: inout Bool) {
        if sieved != (copies != nil) {
            sieved = copies != nil
            e.setVertexBuffer(sieved ? sieve.list : scene.instances, offset: 0, index: 2)
        }
        scene.encode(d, e, instances: copies?.count, first: copies?.lowerBound ?? 0)
    }

    /// Hands over the pieces in their order with the copies that are seen, nil for all of a piece. The copies of one shape in several places
    /// follow each other in `draws`, and go together.
    private func gather(_ draws: some Sequence<Village.Draw>, of scene: Village, visible: (Bulk) -> Bool, send: (Village.Draw, Range<Int>?) -> Void) {
        var held: (draw: Village.Draw, copies: Range<Int>, isWhole: Bool)?
        func close() {
            guard let h = held else { return }
            held = nil
            if h.isWhole { sieve.giveBack(h.copies) }
            if !h.copies.isEmpty { send(h.draw, h.isWhole ? nil : h.copies) }
        }
        for d in draws where visible(d.chunk.bulk) {
            guard d.chunk.instanceCount > 0 else { close(); send(d, nil); continue }
            if let h = held, h.draw.look == d.look, let more = sieve.pick(d, of: scene, visible: visible) {
                held = (h.draw, h.copies.lowerBound..<more.copies.upperBound, false)
                continue
            }
            close()
            if let own = sieve.pick(d, of: scene, visible: visible) { held = (d, own.copies, own.isWhole) } else { send(d, nil) }
        }
        close()
    }

    /// What `visible` tells of a ball holds for the pieces and for each copy of the repeated ones.
    func draw(_ e: MTLRenderCommandEncoder, _ draws: some Sequence<Village.Draw>, of scene: Village, mirror: Bool = false, visible: (Bulk) -> Bool) {
        bind(scene, e)
        var pass: Village.Pass?, material = -1, sieved = false
        gather(draws, of: scene, visible: visible) { d, copies in
            if d.pass != pass {
                pass = d.pass
                switch d.pass {
                case .opaque, .twoSided: e.setRenderPipelineState(mirror ? mirrorSolid : solid)
                case .cutout: e.setRenderPipelineState(mirror ? mirrorLeaf : leaf)
                case .blended: e.setRenderPipelineState(blend)
                case .added: e.setRenderPipelineState(add)
                }
                e.setCullMode(d.pass == .opaque ? .back : .none)
                e.setDepthStencilState(d.pass.isSolid ? writeDepth : testDepth)
            }
            if d.chunk.material != material { material = d.chunk.material; bindMaps(e, material, of: scene) }
            encode(d, copies, e, of: scene, &sieved)
        }
        if sieved { e.setVertexBuffer(scene.instances, offset: 0, index: 2) }
    }

    /// The pieces that keep the sun from others, as far as `reaches` the map of shadows.
    func cast(_ e: MTLRenderCommandEncoder, _ draws: [Village.Draw], of scene: Village, smallest: Float, reaches: (Bulk) -> Bool) {
        bind(scene, e)
        e.setRenderPipelineState(solidShadow)
        var cutting = false, material = -1, sieved = false
        let casting = draws.lazy.filter { $0.chunk.castsShadow && $0.pass.isSolid && max($0.chunk.size.x, $0.chunk.size.y, $0.chunk.size.z) >= smallest }
        gather(casting, of: scene, visible: reaches) { d, copies in
            if d.pass == .cutout {
                if !cutting { e.setRenderPipelineState(leafShadow); cutting = true }
                if d.chunk.material != material { material = d.chunk.material; e.setFragmentTexture(scene.maps[material].color, index: 0) }
            }
            encode(d, copies, e, of: scene, &sieved)
        }
        if sieved { e.setVertexBuffer(scene.instances, offset: 0, index: 2) }
    }

    enum Stage { case scene, blended, shadow, mirror }

    /// Pieces out of their place, whose instances start at `offset` of `buffer` and take up `rooms`. Needs `bind` of the same scene before.
    func draw(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ offset: Int, _ runs: [LoosePieces.Run], _ rooms: [Bulk], of scene: Village, _ stage: Stage = .scene, visible: (Bulk) -> Bool) {
        let shadow = stage == .shadow
        for run in runs {
            guard let d = (shadow ? scene.outlines[run.chunk] : nil) ?? scene.movable[run.chunk], !shadow || d.chunk.castsShadow, (d.pass == .blended) == (stage == .blended) else { continue }
            // Small things are not worth a second drawing.
            if stage == .mirror, max(d.chunk.size.x, d.chunk.size.y, d.chunk.size.z) < 0.6 { continue }
            let first = run.instances.lowerBound
            let count = strainer.bind(e, buffer, offset: offset + first * SceneryFile.instanceStride, stride: SceneryFile.instanceStride, count: run.instances.count) { visible(rooms[first + $0]) }
            if count == 0 { continue }
            switch stage {
            case .mirror: e.setRenderPipelineState(d.pass == .cutout ? mirrorLeaf : mirrorSolid)
            case .shadow: e.setRenderPipelineState(d.pass == .cutout ? leafShadow : solidShadow)
            case .blended: e.setRenderPipelineState(blend)
            case .scene: e.setRenderPipelineState(d.pass == .cutout ? leaf : solid)
            }
            if !shadow { e.setCullMode(d.pass == .opaque ? .back : .none) }
            if !shadow { bindMaps(e, d.chunk.material, of: scene) } else if d.pass == .cutout { e.setFragmentTexture(scene.maps[d.chunk.material].color, index: 0) }
            scene.encode(d, e, instances: count)
        }
    }
}

extension Village.Pass {
    /// Drawn with depth, and part of what gives shade.
    var isSolid: Bool { rawValue < Village.Pass.blended.rawValue }
}
