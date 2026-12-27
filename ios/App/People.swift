import Foundation
import GTACore
import Metal

/// The residents on the GPU: the figures shared by everybody in the streets, and the baskets and the tools they carry.
struct PeopleAssets {
    struct Surface {
        let vertices, indices, dye: MTLBuffer
        let count: Int
    }

    struct Figure {
        let male: Bool
        /// Of the mesh, in metres.
        let height: Double
        /// Indexed by `DrawnPerson.level`: the portrait, if this level of quality has it, then the three of the street.
        let levels: [(body: Surface, face: Surface)?]
        let body, face, normal, orm: MTLTexture
        let tones: PersonTones?
        let room: BodyRoom
    }

    let catalog: PersonCatalog
    let figures: [String: Figure]
    /// By kind and level.
    let baskets: [Cargo: [DrawMesh]]
    let tools: [Tool: DrawMesh]
    let loaf: DrawMesh
    let blank, flat: MTLTexture
    /// Figures whose nearest people are drawn with the portrait mesh.
    let portraits: Set<String>

    init(tier: QualityTier, catalog: PersonCatalog, images: TextureLoader, buffer: @escaping (UnsafeRawBufferPointer) throws -> MTLBuffer) throws {
        let cast = (PersonCatalog.cast + catalog.later).compactMap { catalog.people[$0] }, fine = tier >= .ultra
        self.catalog = catalog
        let lock = NSLock()
        var meshes = [Result<[PersonLevel?], Error>?](repeating: nil, count: cast.count)
        DispatchQueue.concurrentPerform(iterations: cast.count) { i in
            let r = Result { () throws -> [PersonLevel?] in
                let spec = cast[i], street = try PersonMesh(file: Resource.data(spec.street.url), spec: spec, detail: .street).levels
                return [fine ? try PersonMesh(file: Resource.data(spec.full.url), spec: spec, detail: .portrait).levels[0] : nil] + street
            }
            lock.withLock { meshes[i] = r }
        }
        func map(_ p: PersonPicture, _ size: Int, color: Bool) throws -> TextureLoader.Picture {
            .init(data: try Resource.data(p.url), width: min(size, p.size), height: min(size, p.size), color: color)
        }
        let blank = try images.plain([255, 255, 255, 255]), flat = try images.plain([128, 128, 255, 255])
        let pictures = try images.many(cast.flatMap { s in
            [try map(fine ? s.maps.high : s.maps.light, 2048, color: true), try map(fine ? s.maps.face : s.maps.smallFace, 1024, color: true)]
                + (fine ? [try map(s.maps.normal, tier == .maximo ? 2048 : 1024, color: false), try map(s.maps.orm, tier == .maximo ? 1024 : 512, color: false)] : [])
        })
        func upload(_ s: PersonSurface) throws -> Surface {
            // A face has no cloth. It still needs a buffer to bind.
            let dye = s.cover.isEmpty ? [Float(0)] : s.cover
            return Surface(vertices: try SurfaceNormals.mended(s.vertices, s.indices).withUnsafeBytes(buffer), indices: try s.indices.withUnsafeBytes(buffer),
                           dye: try dye.withUnsafeBytes(buffer), count: s.indices.count)
        }
        let each = fine ? 4 : 2
        figures = Dictionary(uniqueKeysWithValues: try cast.enumerated().map { i, spec in
            let shapes = try meshes[i]!.get().map { l in l.map { (body: $0.body.hemmed(spec.rig), face: $0.face) } }
            let levels = try shapes.map { l in try l.map { (body: try upload($0.body), face: try upload($0.face)) } }
            return (spec.id, Figure(male: spec.rig.male, height: spec.rig.height, levels: levels, body: pictures[i * each], face: pictures[i * each + 1],
                                    normal: fine ? pictures[i * each + 2] : flat, orm: fine ? pictures[i * each + 3] : blank, tones: spec.tones,
                                    room: BodyRoom(shapes.compactMap { $0 }.flatMap { [$0.body.vertices, $0.face.vertices] })))
        })
        portraits = fine ? Set(figures.keys) : []
        (self.blank, self.flat) = (blank, flat)
        baskets = Dictionary(uniqueKeysWithValues: try Cargo.allCases.map { kind in
            (kind, try (0..<3).map { level in
                let b = BasketMesh(kind, level: level)
                let vertices = zip(b.positions, zip(b.normals, b.colors)).map { p, rest in
                    StaticVertex(px: p.x, py: p.y, pz: p.z, nx: rest.0.x, ny: rest.0.y, nz: rest.0.z, u: 0, v: 0, r: rest.1.x, g: rest.1.y, b: rest.1.z, surface: 0)
                }
                return DrawMesh(vertices: try vertices.withUnsafeBytes(buffer), indices: try b.indices.withUnsafeBytes(buffer), count: b.indices.count,
                                center: Float3(0, 0, 0), radius: 1)
            })
        })
        func small(_ positions: [Float3], _ normals: [Float3], _ colors: [Float3], _ indices: [UInt32]) throws -> DrawMesh {
            let vertices = positions.indices.map { i in
                let p = positions[i], n = normals[i], c = colors[i]
                return StaticVertex(px: p.x, py: p.y, pz: p.z, nx: n.x, ny: n.y, nz: n.z, u: 0, v: 0, r: c.x, g: c.y, b: c.z, surface: 0)
            }
            return DrawMesh(vertices: try vertices.withUnsafeBytes(buffer), indices: try indices.withUnsafeBytes(buffer), count: indices.count,
                            center: Float3(0, 0, 0), radius: 0.4)
        }
        tools = Dictionary(uniqueKeysWithValues: try Tool.allCases.map { kind in
            let t = ToolMesh(kind)
            return (kind, try small(t.positions, t.normals, t.colors, t.indices))
        })
        let half = LoafMesh()
        loaf = try small(half.positions, half.normals, half.colors, half.indices)
    }
}
