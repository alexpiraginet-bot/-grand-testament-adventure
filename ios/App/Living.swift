import Foundation
import GTACore
import Metal

/// The private animals on the GPU. A kind without its file does not live here, and nothing takes its place.
struct AnimalAssets {
    struct Pad {
        let source: DonkeyPad
        let vertices, indices, shades: MTLBuffer
        let picture: MTLTexture
    }

    struct Kind {
        let model: AnimalModel
        let mesh: DrawMesh
        /// Fewer triangles over the same vertices.
        let shadow: (indices: MTLBuffer, count: Int)
        let baseColor, normalMap, roughness: MTLTexture
        let pad: Pad?
    }

    let kinds: [AnimalKind: Kind]
    var models: [AnimalModel] { kinds.values.map(\.model) }

    init(_ files: [AnimalKind: Data], size: Int, images: TextureLoader, buffer: (UnsafeRawBufferPointer) throws -> MTLBuffer) throws {
        var found: [AnimalKind: Kind] = [:]
        for (kind, data) in files {
            let model = try AnimalModel(kind, glb: data), tall: Float = kind == .donkey ? 1.8 : 0.5
            let pad = try model.pad.map { p in
                Pad(source: p, vertices: try p.vertices.withUnsafeBytes(buffer), indices: try p.indices.withUnsafeBytes(buffer), shades: try p.shades.withUnsafeBytes(buffer),
                    picture: try images.foam(DonkeyPad.image(), width: DonkeyPad.imageSize.width, height: DonkeyPad.imageSize.height))
            }
            let few = model.shadowIndices
            found[kind] = Kind(model: model, mesh: DrawMesh(vertices: try model.vertices.withUnsafeBytes(buffer), indices: try model.indices.withUnsafeBytes(buffer),
                                                            count: model.indices.count, center: Float3(0, tall / 2, 0), radius: tall),
                               shadow: (try few.withUnsafeBytes(buffer), few.count),
                               baseColor: try images.texture(model.baseColor, width: size, height: size, color: true),
                               normalMap: try images.texture(model.normalMap, width: size, height: size, color: false),
                               roughness: try images.texture(model.roughness, width: size, height: size, color: false), pad: pad)
        }
        kinds = found
    }
}

/// The meshes that bones move and only this app may carry: the hero and the animals. All use the shader of the hero.
final class LivingBodies {
    /// `leaving` is `scene` for who stands in front of the lens.
    struct Look { let scene, leaving, shadow, mirror, hair, hairMirror, pad, padMirror: MTLRenderPipelineState }
    enum Stage { case scene, shadow, mirror }
    private struct Drawn { let slot: Int; let kind: AnimalAssets.Kind; let room: BodyRoom.Pose; let rope: Double? }

    /// The most that the folds of wool stand out from the skin of a robe (`folded` of Shaders.metal).
    private static let fold: Float = 0.12
    private static let most = 24, maxJoints = 640, placeOffset = maxJoints * 64, stride = placeOffset + 256

    private let device: MTLDevice, look: Look
    private let hero: HeroAssets?, friends: [Disciple.Name: HeroAssets], animals: AnimalAssets?
    /// Which of the four this frame shows, and in which slot.
    private var called: [(slot: Int, body: HeroAssets, room: BodyRoom.Pose, seen: Float)] = []
    private var showsHero = true, seated = 0.0, heroSeen = Float(1)
    /// How far each body reaches from its joints, and the room that he takes up in this frame.
    private let rooms: (friends: [Disciple.Name: BodyRoom], animals: [AnimalKind: BodyRoom], hero: BodyRoom?)
    private var own = BodyRoom.Pose(Bulk(Float3(0, 0, 0), .infinity))
    private let ring: [MTLBuffer]
    /// Copies of the hero's vertices for the folds over the saddle, made when he first rides, and which vertices are out of their place there.
    private var cloth: [(buffer: MTLBuffer, moved: [Int])?]
    private var pads: [(buffer: MTLBuffer, lift: Double)?]
    private var isDraped = false
    private var drawn: [Drawn] = []
    private var index = 0

    init(_ device: MTLDevice, hero: HeroAssets?, friends: [Disciple.Name: HeroAssets] = [:], animals: AnimalAssets?, look: Look, frames: Int) throws {
        (self.device, self.look, self.hero, self.friends, self.animals) = (device, look, hero, friends, animals)
        ring = (0..<frames).compactMap { _ in device.makeBuffer(length: Self.most * Self.stride, options: .storageModeShared) }
        rooms = (friends.mapValues { BodyRoom([$0.model.vertices]) }, (animals?.kinds ?? [:]).mapValues { BodyRoom([$0.model.vertices, $0.pad?.source.vertices ?? []]) }, hero.map { BodyRoom([$0.model.vertices]) })
        guard ring.count == frames else { throw LoadError("Memória insuficiente para o herói e os animais.") }
        cloth = .init(repeating: nil, count: frames)
        pads = .init(repeating: nil, count: frames)
    }

    /// Nobody is drawn as the hero while the camera looks through his eyes.
    func write(_ hero: FrameState.Hero?, _ friends: [Disciple] = [], _ others: [AnimalPicture], camera: CameraPose? = nil, frame: Int) {
        index = frame
        drawn.removeAll(keepingCapacity: true)
        isDraped = false
        (showsHero, seated) = (hero != nil, hero?.seated ?? 0)
        heroSeen = Float(1.13 * (hero?.seen ?? 1) - 0.13)
        if let model = self.hero?.model, let hero {
            let at = hero.position.float3
            if hero.joints.isEmpty {
                // Without the names that the poses need, he keeps his own walk. The mesh was delivered facing +Z; the game walks towards -Z at heading 0.
                put(model.jointMatrices(time: Float(hero.walkTime.truncatingRemainder(dividingBy: Double(model.duration))), walk: Float(hero.walkWeight)),
                    Mat4.translation(at + Float3(0, model.standingOffset, 0)) * Mat4.rotationY(.pi - Float(hero.heading)), slot: 0)
            } else {
                let place = Mat4.translation(at) * Mat4.rotationY(-Float(hero.heading)), joints = hero.joints
                put(joints, place, slot: 0)
                drape(model, hero.folds)
                // The folds over the saddle go their own way.
                own = hero.folds.isEmpty ? rooms.hero?.taken(root: place, more: Self.fold) { joints[$0] } ?? own : .init(Bulk(at + Float3(0, 1, 0), 2.5))
            }
        }
        called.removeAll(keepingCapacity: true)
        for d in friends {
            guard let body = self.friends[d.name], !d.joints.isEmpty else { continue }
            let slot = called.count + 1, at = Point3(d.pos, y: d.y).float3
            let place = Mat4.translation(at) * Mat4.rotationY(-Float(d.heading)), joints = d.joints
            put(joints, place, slot: slot)
            called.append((slot, body, rooms.friends[d.name]?.taken(root: place, more: Self.fold) { joints[$0] } ?? .init(Bulk(at + Float3(0, 0.9, 0), 1.3)), camera.map { Float(1.13 * $0.seen(Point3(d.pos, y: d.y)) - 0.13) } ?? 1))
        }
        for a in others.prefix(Self.most - 1 - called.count) {
            guard let kind = animals?.kinds[a.kind] else { continue }
            let slot = drawn.count + called.count + 1, joints = a.joints
            put(joints, a.place, slot: slot)
            // The rope of the bridle rises to the hands of the rider.
            let room = rooms.animals[a.kind]!.taken(root: a.place, more: a.rope ?? 0 > 0 ? 0.8 : 0.03) { joints[$0] }
            drawn.append(Drawn(slot: slot, kind: kind, room: room, rope: a.rope))
            if let lift = a.rope, lift > 0, let pad = kind.pad { raise(pad, lift) }
        }
    }

    private func put(_ joints: [Mat4], _ place: Mat4, slot: Int) {
        let at = ring[index].contents() + slot * Self.stride
        joints.withUnsafeBytes { at.copyMemory(from: $0.baseAddress!, byteCount: min($0.count, Self.placeOffset)) }
        at.storeBytes(of: place, toByteOffset: Self.placeOffset, as: Mat4.self)
    }

    /// The tunic over the back of the donkey. Whatever this copy had moved before goes back first.
    private func drape(_ model: SkinnedModel, _ folds: [HeroTunic.Fold]) {
        if folds.isEmpty && cloth[index]?.moved.isEmpty != false { return }
        var copy: (buffer: MTLBuffer, moved: [Int])
        if let made = cloth[index] { copy = made } else {
            guard let b = model.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { return }
            copy = (b, [])
        }
        let v = copy.buffer.contents().bindMemory(to: SkinnedVertex.self, capacity: model.vertices.count)
        for i in copy.moved { v[i] = model.vertices[i] }
        for f in folds { (v[f.vertex].px, v[f.vertex].py, v[f.vertex].pz) = (f.position.x, f.position.y, f.position.z) }
        copy.moved = folds.map(\.vertex)
        cloth[index] = copy
        isDraped = !folds.isEmpty
    }

    /// The rope of the bridle rises to the hands of the rider.
    private func raise(_ pad: AnimalAssets.Pad, _ lift: Double) {
        if let made = pads[index], made.lift == lift { return }
        let b = pads[index]?.buffer ?? pad.source.vertices.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
        guard let b else { return }
        let v = b.contents().bindMemory(to: SkinnedVertex.self, capacity: pad.source.vertices.count)
        for (i, n) in zip(pad.source.rope, pad.source.ropeVertices(lift: lift)) { v[i] = n }
        pads[index] = (b, lift)
    }

    /// Leaves the culling as it found it only for `scene` and `mirror`, which draw them first.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, visible: (Bulk) -> Bool) {
        let shadow = stage == .shadow
        e.setRenderPipelineState(shadow ? look.shadow : stage == .mirror ? look.mirror : look.scene)
        // Hanging cloth has two sides, and their mantle was made with hardly any lining: a swing or a turn shows the inside.
        if !shadow { e.setCullMode(.none) }
        if let hero, showsHero, own.isSeen(visible), stage != .scene || heroSeen > -0.1 {
            let leaves = stage == .scene && heroSeen < 1
            if leaves {
                e.setRenderPipelineState(look.leaving)
                e.setFragmentBytes(&heroSeen, length: 4, index: 6)
            }
            bind(e, slot: 0)
            if !shadow { textures(e, hero.baseColor, hero.normalMap, hero.roughness) }
            e.note("Jesus")
            // His hair is cards that one sees through, the last triangles of the mesh. A shadow does not show the gaps, and is one piece unless he sits.
            let body = isDraped ? cloth[index]?.buffer ?? hero.mesh.vertices : hero.mesh.vertices
            let shown = hero.model.count(seated: seated), hair = hero.model.hair, isWhole = shadow && shown == hair
            draw(e, body, hero.mesh.indices, isWhole ? hero.mesh.count : shown)
            if hair < hero.mesh.count, !isWhole {
                if !shadow {
                    var seen = stage == .scene ? heroSeen : 1
                    e.setRenderPipelineState(stage == .mirror ? look.hairMirror : look.hair)
                    e.setFragmentBytes(&seen, length: 4, index: 6)
                }
                draw(e, body, hero.mesh.indices, hero.mesh.count - hair, from: hair)
                if !shadow { e.setRenderPipelineState(stage == .mirror ? look.mirror : look.scene) }
            } else if leaves {
                e.setRenderPipelineState(look.scene)
            }
        }
        for d in called where d.room.isSeen(visible) && (stage != .scene || d.seen > -0.1) {
            if stage == .scene, d.seen < 1 {
                var seen = d.seen
                e.setRenderPipelineState(look.leaving)
                e.setFragmentBytes(&seen, length: 4, index: 6)
            }
            bind(e, slot: d.slot)
            if !shadow { textures(e, d.body.baseColor, d.body.normalMap, d.body.roughness) }
            e.note("discípulo")
            draw(e, d.body.mesh.vertices, d.body.mesh.indices, d.body.mesh.count)
            if stage == .scene, d.seen < 1 { e.setRenderPipelineState(look.scene) }
        }
        if !shadow { e.setCullMode(.back) }
        let shown = drawn.filter { $0.room.isSeen(visible) }
        for a in shown {
            bind(e, slot: a.slot)
            if !shadow { textures(e, a.kind.baseColor, a.kind.normalMap, a.kind.roughness) }
            e.note("animal")
            if shadow { draw(e, a.kind.mesh.vertices, a.kind.shadow.indices, a.kind.shadow.count) } else { draw(e, a.kind.mesh.vertices, a.kind.mesh.indices, a.kind.mesh.count) }
        }
        let padded = shown.filter { $0.rope != nil && $0.kind.pad != nil }
        if padded.isEmpty { return }
        if !shadow {
            e.setRenderPipelineState(stage == .mirror ? look.padMirror : look.pad)
            e.setCullMode(.none)
        }
        for a in padded {
            guard let pad = a.kind.pad else { continue }
            bind(e, slot: a.slot)
            if !shadow {
                e.setVertexBuffer(pad.shades, offset: 0, index: 5)
                e.setFragmentTexture(pad.picture, index: 0)
            }
            e.note("animal")
            draw(e, a.rope ?? 0 > 0 ? pads[index]?.buffer ?? pad.vertices : pad.vertices, pad.indices, pad.source.indices.count)
        }
        if !shadow { e.setCullMode(.back) }
    }

    private func bind(_ e: MTLRenderCommandEncoder, slot: Int) {
        e.setVertexBuffer(ring[index], offset: slot * Self.stride, index: 4)
        e.setVertexBuffer(ring[index], offset: slot * Self.stride + Self.placeOffset, index: 2)
    }

    private func textures(_ e: MTLRenderCommandEncoder, _ color: MTLTexture, _ normal: MTLTexture, _ roughness: MTLTexture) {
        e.setFragmentTexture(color, index: 0)
        e.setFragmentTexture(normal, index: 1)
        e.setFragmentTexture(roughness, index: 3)
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ vertices: MTLBuffer, _ indices: MTLBuffer, _ count: Int, from first: Int = 0) {
        e.setVertexBuffer(vertices, offset: 0, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32, indexBuffer: indices, indexBufferOffset: first * 4, instanceCount: 1)
    }
}
