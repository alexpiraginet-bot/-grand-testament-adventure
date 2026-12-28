import CryptoKit
import Foundation
import GTACore
import Metal

/// The net and the awnings on the GPU: shapes with a skeleton (GTACore/Soft) that wear materials of the village.
struct SoftAssets {
    struct Mesh {
        let vertices, indices: MTLBuffer
        let count: Int
        fileprivate var piece: Village.Piece
    }
    let net, cloth: SoftPiece
    fileprivate let netNear, netFar, clothMesh: Mesh, clothRoom, netRoom: BodyRoom
    let awnings: [Dressing.Awning]

    init(_ scene: SceneryFile, awnings: [Dressing.Awning], buffer: (UnsafeRawBufferPointer) throws -> MTLBuffer) throws {
        let file = try SoftFile(json: Resource.data("moveis.json"), body: Resource.data("moveis.bin")) { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
        func piece(_ name: String) throws -> SoftPiece {
            guard let p = file[name] else { throw LoadError("Falta a peça \(name) da oficina.") }
            return p
        }
        func mesh(_ m: SoftMesh, like name: String) throws -> Mesh {
            guard let chunk = scene.chunks.first(where: { $0.name == name }) else { throw LoadError("Falta o material de \(name).") }
            return Mesh(vertices: try m.vertices.withUnsafeBytes(buffer), indices: try m.indices.withUnsafeBytes(buffer), count: m.indices.count,
                        piece: .init(low: Float4(m.low.x, m.low.y, m.low.z, 0), size: Float4(m.size.x, m.size.y, m.size.z, m.brightness),
                                     range: Float4(0, 0, 1, 1), kind: [UInt32(chunk.material), chunk.isThin ? 2 : 0, 0, 0]))
        }
        let thrown = try piece("rede"), awning = try piece("toldo"), near = try mesh(thrown.near, like: thrown.like)
        (net, cloth, netNear) = (thrown, awning, near)
        netFar = try thrown.far.map { try mesh($0, like: thrown.like) } ?? near
        clothMesh = try mesh(awning.near, like: awning.like)
        (clothRoom, netRoom) = (BodyRoom(awning.near), BodyRoom(thrown.near))
        self.awnings = awnings
    }
}

/// What is drawn of them in each frame.
final class SoftView {
    struct Look { let cloth, net, clothMirror, netMirror, clothShadow, netShadow: MTLRenderPipelineState }

    private struct Item { let mesh: SoftAssets.Mesh, isNet: Bool, body: SoftBody, instance: SceneryInstance, room: BodyRoom.Pose }
    private let assets: SoftAssets, look: Look
    private var awnings: Awnings, items: [Item] = []

    init(_ assets: SoftAssets, look: Look) { (self.assets, self.look, awnings) = (assets, look, Awnings(assets.cloth, assets.awnings)) }

    /// Once per frame. `cast` is the net that is being thrown.
    func pose(_ hero: Vec2, eye: Point3, detail: Double, air: Air, cast: SoftCast?) {
        items = awnings.now(hero, detail: detail, air: air).map { body, at in
            Item(mesh: assets.clothMesh, isNet: false, body: body, instance: at, room: assets.clothRoom.taken(root: at.matrix, more: 0.01) { body.joints[$0] })
        }
        guard let c = cast else { return }
        var body = SoftBody(assets.net)
        body.pose(c.from, c.to, share: c.share)
        let away = hypot(c.place.x - eye.x, c.place.z - eye.z)
        let at = SceneryInstance(at: c.place, Rotation3(yaw: c.yaw), scale: Float3(1, 1, 1))
        items.append(Item(mesh: away < 26 ? assets.netNear : assets.netFar, isNet: true, body: body, instance: at,
                          room: assets.netRoom.taken(root: at.matrix, more: 0.15) { body.joints[$0] }))
    }

    enum Stage { case scene, mirror, shadow }

    /// One call for all the awnings and one for the net, with their places and then their joints in `lists`.
    /// Leaves its own buffers in the slots 0, 2, 3, 7 and 8. `maps` binds the textures of a material.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, lists: Strainer, visible: (Bulk) -> Bool, maps: (Int) -> Void) {
        for isNet in [false, true] {
            let seen = items.filter { $0.isNet == isNet && $0.room.isSeen(visible) }
            guard let mesh = seen.first?.mesh, let bones = seen.first?.body.joints.count else { continue }
            switch stage {
            case .scene: e.setRenderPipelineState(isNet ? look.net : look.cloth)
            case .mirror: e.setRenderPipelineState(isNet ? look.netMirror : look.clothMirror)
            case .shadow: e.setRenderPipelineState(isNet ? look.netShadow : look.clothShadow)
            }
            if stage != .shadow { e.setCullMode(.none) }
            if stage != .shadow || isNet { maps(Int(mesh.piece.kind.x)) }
            var piece = mesh.piece, own = UInt32(bones)
            e.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            e.setVertexBytes(&piece, length: MemoryLayout<Village.Piece>.stride, index: 3)
            e.setVertexBytes(&own, length: 4, index: 8)
            func send(_ count: Int) {
                e.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint16, indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: count)
            }
            let places = seen.count * SceneryFile.instanceStride
            if let room = lists.take(places + seen.count * bones * 64) {
                for (i, item) in seen.enumerated() {
                    (room.to + i * SceneryFile.instanceStride).storeBytes(of: item.instance, as: SceneryInstance.self)
                    item.body.joints.withUnsafeBytes { (room.to + places + i * bones * 64).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
                }
                e.setVertexBuffer(room.buffer, offset: room.offset, index: 2)
                e.setVertexBuffer(room.buffer, offset: room.offset + places, index: 7)
                send(seen.count)
            } else {
                // The lists are full: each by itself.
                for item in seen {
                    var instance = item.instance
                    e.setVertexBytes(&instance, length: SceneryFile.instanceStride, index: 2)
                    item.body.joints.withUnsafeBytes { e.setVertexBytes($0.baseAddress!, length: $0.count, index: 7) }
                    send(1)
                }
            }
        }
    }
}
