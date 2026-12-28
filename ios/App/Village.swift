import Foundation
import GTACore
import Metal

/// Changes that wait until no frame in flight reads the list, and the ball around each copy of the repeated pieces.
/// The scenery keeps them, because it outlives the renderer when he goes to the Temple.
private final class LateChanges {
    private var waiting: [(frame: Int, index: Int, instance: SceneryInstance)] = [], frame = 0
    /// One after the other, piece by piece. `Draw.balls` is where those of a piece begin.
    var balls: [SIMD4<Float>] = []
    /// The pieces with things that can move, by the copies that they own.
    var movable: [Village.Draw] = []

    func add(_ changes: [(Int, SceneryInstance)], to list: MTLBuffer) {
        frame += 1
        waiting += changes.map { (frame, $0.0, $0.1) }
        let baked = list.contents().bindMemory(to: SceneryInstance.self, capacity: list.length / SceneryFile.instanceStride)
        let ready = waiting.prefix { frame - $0.frame >= Screen.inFlight }
        for c in ready {
            baked[c.index] = c.instance
            for d in movable where c.index >= d.baseInstance && c.index < d.baseInstance + d.instances { balls[d.balls + c.index - d.baseInstance] = d.chunk.ball(c.instance) }
        }
        waiting.removeFirst(ready.count)
    }
}

/// A baked scene on the GPU, the village or the region around it: one buffer of each kind and a list of draws ordered by pass and material.
struct Village {
    /// Same layout as `SceneryPiece` in Shaders.metal.
    struct Piece: Hashable {
        var low, size, range: Float4
        var kind: SIMD4<UInt32>
    }

    /// Same layout as `SceneryMaterial` in Shaders.metal.
    private struct Material {
        var color, emissive, surface: Float4
        var flags: SIMD4<UInt32>
    }

    typealias Instance = SceneryInstance

    enum Pass: Int { case opaque, twoSided, cutout, blended, added }

    struct Draw {
        let piece: Int
        /// Its entry in `pieces`. The same shape in another place has the same one.
        let look: Int
        let chunk: SceneryChunk
        let pass: Pass
        let baseInstance, instances: Int
        /// Where the balls around its copies begin.
        let balls: Int
    }

    /// Those of the file that stand where they were baked.
    let draws: [Draw]
    let door: Draw?
    /// Pieces of the things that can be moved, by their index in the file.
    let movable: [Int: Draw]
    /// What gives the shadow of a piece that is drawn with every straw.
    let outlines: [Int: Draw]
    /// Shapes of the ground cover, in the order of `CoverKind`. Only the village has them.
    let cover: [Draw]
    /// Every piece in the order of drawing, by pass and material, and where the pieces of the file are in it.
    private let sorted: [Draw]
    let order: [Int]
    let vertices, indices, instances, pieces, materials: MTLBuffer
    let maps: [(color: MTLTexture, normal: MTLTexture, roughness: MTLTexture)]
    private let late = LateChanges()

    private static let side = 160.0
    private static func cell(_ x: Double, _ z: Double) -> Int { Int((x / side).rounded(.down)) + Int((z / side).rounded(.down)) * 65536 }
    /// The furniture of the region by place, and what is always asked, both as places in `sorted`.
    private let laid: [Int: [Int32]], still: [Int32], laidReach: Double

    /// A piece by its index in the file.
    func piece(_ i: Int) -> Draw { sorted[order[i]] }

    /// The draws that exist from there, in the order of drawing.
    func near(x: Float, z: Float, detail: Float) -> [Draw] {
        var seen: [Int32] = []
        func ask(_ list: [Int32]) { for i in list where sorted[Int(i)].chunk.exists(x: x, z: z, detail: detail) { seen.append(i) } }
        ask(still)
        if !laid.isEmpty {
            let n = Int((laidReach / Self.side).rounded(.up))
            for j in -n...n { for i in -n...n { ask(laid[Self.cell(Double(x) + Double(i) * Self.side, Double(z) + Double(j) * Self.side)] ?? []) } }
            seen.sort()
        }
        return seen.map { sorted[Int($0)] }
    }

    init(_ file: SceneryFile, dressing: Dressing = Dressing(), images: TextureLoader, halfTextures: Bool, buffer: (UnsafeRawBufferPointer) throws -> MTLBuffer) throws {
        (vertices, indices) = try file.body.withUnsafeBytes { raw in
            (try buffer(UnsafeRawBufferPointer(rebasing: raw[file.vertices])), try buffer(UnsafeRawBufferPointer(rebasing: raw[file.indices])))
        }
        // Pieces that are not repeated use one more instance, at the origin.
        let baked = file.instances.count / SceneryFile.instanceStride, furniture = dressing.chunks(file, first: baked), alone = baked + furniture.instances.count
        let chunks = file.chunks + furniture.chunks
        var list = file.body.subdata(in: file.instances)
        furniture.instances.withUnsafeBytes { list.append(contentsOf: $0) }
        withUnsafeBytes(of: Instance(x: 0, y: 0, z: 0, turn: 0)) { list.append(contentsOf: $0) }
        // What his house replaces leaves the baked list.
        for c in dressing.cleared(file) {
            withUnsafeBytes(of: c.instance) { list.replaceSubrange(c.index * SceneryFile.instanceStride..<(c.index + 1) * SceneryFile.instanceStride, with: $0) }
        }
        instances = try list.withUnsafeBytes(buffer)

        let blank = try images.plain([255, 255, 255, 255]), flat = try images.plain([128, 128, 255, 255])
        let textures = try images.many(file.textures.map { t -> TextureLoader.Picture in
            guard let data = try t.file.map(Resource.data) ?? file.image(t) else { throw LoadError("Falta uma textura do cenário.") }
            let half = halfTextures && t.width > 256
            return .init(data: data, width: half ? t.width / 2 : t.width, height: half ? t.height / 2 : t.height, color: t.srgb)
        })
        maps = file.materials.map { m in
            (m.map < 0 ? blank : textures[m.map], m.normal < 0 ? flat : textures[m.normal], m.rough < 0 ? blank : textures[m.rough])
        }
        materials = try file.materials.map { m in
            let repeats = [m.map, m.normal, m.rough].contains { $0 >= 0 && file.textures[$0].repeat }
            let flags: UInt32 = (m.lit ? 1 : 0) | (m.leaf ? 2 : 0) | (repeats ? 4 : 0) | (m.blend == "none" ? 0 : 8)
            return Material(color: Float4(m.color[0], m.color[1], m.color[2], m.opacity),
                            emissive: Float4(m.emissive[0], m.emissive[1], m.emissive[2], m.alphaTest),
                            surface: Float4(m.roughness, m.metalness, m.normalScale[0], m.normalScale[1]), flags: [flags, 0, 0, 0])
        }.withUnsafeBytes(buffer)
        // The furniture of the region repeats a few hundred shapes in thousands of places.
        struct Shape: Hashable { let piece: Piece, first, count: Int }
        var known: [Shape: Int] = [:], own: [Piece] = []
        let looks = chunks.map { c -> Int in
            let measured = c.area == nil && c.instanceCount > 0
            let piece = Piece(low: Float4(c.low.x, c.low.y, c.low.z, c.sways ? c.wind : 0), size: Float4(c.size.x, c.size.y, c.size.z, c.brightness),
                         range: Float4(c.near, c.far, c.instanceBrightness, measured ? 0 : 1), kind: [UInt32(c.material), (c.hangs ? 1 : 0) | (c.isThin ? 2 : 0), UInt32(c.vertexStart), UInt32(c.glow)])
            let shape = Shape(piece: piece, first: c.indexStart, count: c.indexCount)
            if let look = known[shape] { return look }
            known[shape] = own.count
            own.append(piece)
            return own.count - 1
        }
        pieces = try own.withUnsafeBytes(buffer)

        var balls: [SIMD4<Float>] = []
        balls.reserveCapacity(alone)
        let placed = instances.contents().bindMemory(to: Instance.self, capacity: instances.length / SceneryFile.instanceStride)
        let all = chunks.enumerated().map { i, c in
            defer { for k in 0..<c.instanceCount { balls.append(c.ball(placed[c.instanceStart + k])) } }
            let m = file.materials[c.material]
            let pass: Pass = m.blend == "add" ? .added : m.blend == "alpha" ? .blended : m.alphaTest > 0 ? .cutout : m.twoSided ? .twoSided : .opaque
            return Draw(piece: i, look: looks[i], chunk: c, pass: pass, baseInstance: c.instanceCount > 0 ? c.instanceStart : alone, instances: max(1, c.instanceCount), balls: balls.count)
        }
        (late.balls, late.movable) = (balls, all.filter { $0.chunk.isMovable && $0.chunk.instanceCount > 0 })
        door = all.first { $0.chunk.isDoor }
        movable = Dictionary(uniqueKeysWithValues: all.filter { $0.chunk.isMovable || $0.chunk.isPlaced || StageGood.shapes.contains($0.chunk.name) }.map { ($0.piece, $0) })
        outlines = file.outlines.mapValues { all[$0] }
        cover = CoverKind.allCases.compactMap { kind in all.first { $0.chunk.isCover && $0.chunk.name == "ground-cover-" + kind.name } }
        let sorted = all.sorted { ($0.pass.rawValue, $0.chunk.material, $0.piece) < ($1.pass.rawValue, $1.chunk.material, $1.piece) }
        let still = sorted.indices.filter { let d = sorted[$0]; return !d.chunk.isDoor && !d.chunk.isCover && !d.chunk.isPlaced && d.piece < file.chunks.count && !Dressing.replaces(d.chunk) }
        draws = still.map { sorted[$0] }
        self.still = still.map { Int32($0) }
        var order = [Int](repeating: 0, count: all.count)
        for (i, d) in sorted.enumerated() { order[d.piece] = i }
        // The furniture of the whole region is looked up by place.
        var cells: [Int: [Int32]] = [:], reach = 0.0
        for d in all[file.chunks.count...] {
            cells[Self.cell(Double(d.chunk.center.x), Double(d.chunk.center.z)), default: []].append(Int32(order[d.piece]))
            reach = max(reach, Double(d.chunk.far + d.chunk.radius))
        }
        (laid, laidReach) = (cells, min(reach, 640))
        (self.sorted, self.order) = (sorted, order)
    }

    /// The balls around the copies of a repeated piece.
    func balls(of d: Draw) -> ArraySlice<SIMD4<Float>> { late.balls[d.balls..<d.balls + d.chunk.instanceCount] }

    /// Once a frame: what the baked list of instances has to learn.
    func rewrite(_ changes: [(Int, SceneryInstance)]) { late.add(changes, to: instances) }

    /// `count` copies from `first` on of the list that is bound, or else the piece as it was baked.
    func encode(_ d: Draw, _ e: MTLRenderCommandEncoder, instances count: Int? = nil, first: Int = 0) {
        var piece = UInt32(d.look)
        e.setVertexBytes(&piece, length: 4, index: 4)
        e.note("peça/" + (d.chunk.name.isEmpty ? "material \(d.chunk.material)" : d.chunk.name))
        e.drawIndexedPrimitives(type: .triangle, indexCount: d.chunk.indexCount, indexType: .uint16, indexBuffer: indices,
                                indexBufferOffset: d.chunk.indexStart * 2, instanceCount: count ?? d.instances,
                                baseVertex: 0, baseInstance: count == nil ? d.baseInstance : first)
    }
}
