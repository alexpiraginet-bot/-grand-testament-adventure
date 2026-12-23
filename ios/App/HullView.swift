import GTACore
import Metal

/// The hulls of the boats on the GPU. They wear the photographed wood of the houses, so `HouseView` draws first and leaves it bound.
struct HullView {
    struct Look { let scene, mirror, shadow: MTLRenderPipelineState }
    enum Stage { case scene, mirror, shadow }

    private let look: Look, meshes: [[HouseAssets.Mesh]]
    /// What `setVertexBytes` takes at once.
    private static let most = 4096 / MemoryLayout<SceneryInstance>.stride
    private var hulls: [Shipwright.Placed] = []

    init(device: MTLDevice, look: Look) throws {
        self.look = look
        meshes = try Shipwright.Kind.allCases.map { kind in
            try [false, true].map { fine in
                guard let mesh = HouseAssets.Mesh(Shipwright.build(kind, isFine: fine), device) else { throw LoadError("Memória insuficiente para os barcos.") }
                return mesh
            }
        }
    }

    mutating func follow(_ hulls: [Shipwright.Placed]) { self.hulls = hulls }

    /// Leaves its own buffers in the slots 0, 2 and 3.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, visible: (Float3, Float) -> Bool) {
        let seen = hulls.filter { visible($0.center, Shipwright.Placed.radius) }
        if seen.isEmpty { return }
        e.setRenderPipelineState(stage == .scene ? look.scene : stage == .mirror ? look.mirror : look.shadow)
        for kind in Shipwright.Kind.allCases {
            for fine in [false, true] {
                let own = seen.filter { $0.kind == kind && ($0.isFine && stage != .mirror) == fine }.prefix(Self.most).map(\.instance)
                if own.isEmpty { continue }
                let mesh = meshes[kind.rawValue][fine ? 1 : 0]
                var piece = mesh.piece
                e.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
                own.withUnsafeBytes { e.setVertexBytes($0.baseAddress!, length: $0.count, index: 2) }
                e.setVertexBytes(&piece, length: MemoryLayout<HouseAssets.Piece>.stride, index: 3)
                e.drawIndexedPrimitives(type: .triangle, indexCount: mesh.count, indexType: .uint32, indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: own.count)
            }
        }
    }
}
