// The private meshes of the hen and the donkey: skin, skeleton and clips. `SkinnedModel` reads only the hero, with one clip
// named "walk" and no access to single bones. Without its file an animal is not drawn and nothing is offered for it.
import Foundation

/// The parts of a GLB that a skinned figure needs.
struct FigureFile: Decodable {
    struct Accessor: Decodable { let bufferView, componentType, count: Int; let byteOffset: Int?; let type: String }
    struct View: Decodable { let byteLength: Int; let byteOffset, byteStride: Int? }
    struct Node: Decodable { let name: String?; let children: [Int]?; let mesh, skin: Int?; let translation, rotation, scale: [Double]? }
    struct Skin: Decodable { let joints: [Int]; let inverseBindMatrices: Int }
    struct Primitive: Decodable { let attributes: [String: Int]; let indices: Int }
    struct Mesh: Decodable { let primitives: [Primitive] }
    struct Sampler: Decodable { let input, output: Int }
    struct Target: Decodable { let node: Int; let path: String }
    struct Channel: Decodable { let sampler: Int; let target: Target }
    struct Animation: Decodable { let name: String?; let channels: [Channel]; let samplers: [Sampler] }
    struct Source: Decodable { let source: Int }
    struct Extensions: Decodable { let EXT_texture_webp: Source? }
    struct Texture: Decodable { let source: Int?; let extensions: Extensions? }
    struct Image: Decodable { let bufferView: Int }
    struct Reference: Decodable { let index: Int }
    struct Surface: Decodable { let baseColorTexture, metallicRoughnessTexture: Reference? }
    struct Material: Decodable { let pbrMetallicRoughness: Surface?; let normalTexture: Reference? }
    let accessors: [Accessor]; let bufferViews: [View]; let nodes: [Node]; let skins: [Skin]; let meshes: [Mesh]
    let animations: [Animation]; let materials: [Material]; let textures: [Texture]; let images: [Image]

    /// The bytes of the file, and where its binary part begins.
    struct Bytes {
        let b: [UInt8], base: Int
        func number(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 | Int(b[o + 2]) << 16 | Int(b[o + 3]) << 24 }
    }
    static func open(_ glb: Data) throws -> (FigureFile, Bytes) {
        let head = Bytes(b: [UInt8](glb), base: 0), size = head.b.count
        guard size > 28, head.number(0) == 0x4654_6C67, head.number(4) == 2, head.number(8) == size, head.number(16) == 0x4E4F_534A else { throw ModelError.invalid("GLB header") }
        let base = 28 + head.number(12)
        guard base <= size, head.number(base - 4) == 0x004E_4942 else { throw ModelError.invalid("GLB chunks") }
        do { return (try JSONDecoder().decode(FigureFile.self, from: Data(head.b[20..<(base - 8)])), Bytes(b: head.b, base: base)) } catch { throw ModelError.invalid("glTF JSON") }
    }

    func read(_ file: Bytes, _ index: Int, _ width: Int) throws -> [Float] {
        let a = accessors[index], v = bufferViews[a.bufferView], sizes = [5121: 1, 5123: 2, 5125: 4, 5126: 4], b = file.b
        guard let size = sizes[a.componentType] else { throw ModelError.invalid("accessor \(index)") }
        let stride = v.byteStride ?? size * width, first = file.base + (v.byteOffset ?? 0) + (a.byteOffset ?? 0)
        guard a.count > 0, first + (a.count - 1) * stride + size * width <= b.count else { throw ModelError.invalid("accessor \(index) range") }
        var out: [Float] = []
        out.reserveCapacity(a.count * width)
        for i in 0..<a.count {
            for k in 0..<width {
                let o = first + i * stride + k * size
                switch a.componentType {
                case 5121: out.append(Float(b[o]))
                case 5123: out.append(Float(Int(b[o]) | Int(b[o + 1]) << 8))
                case 5125: out.append(Float(file.number(o)))
                default: out.append(Float(bitPattern: UInt32(truncatingIfNeeded: file.number(o))))
                }
            }
        }
        return out
    }

    func inverseBinds(_ file: Bytes) throws -> [Mat4] {
        let m = try read(file, skins[0].inverseBindMatrices, 16)
        return (0..<(m.count / 16)).map { i in
            func column(_ c: Int) -> Float4 { let o = i * 16 + c * 4; return Float4(m[o], m[o + 1], m[o + 2], m[o + 3]) }
            return Mat4(column(0), column(1), column(2), column(3))
        }
    }
    /// No bone of these figures changes its size.
    func clip(_ file: Bytes, _ animation: Animation) throws -> AnimalRig.Clip {
        let tracks = try animation.channels.filter { $0.target.path != "scale" }.map { channel -> AnimalRig.Track in
            let s = animation.samplers[channel.sampler], turns = channel.target.path == "rotation", width = turns ? 4 : 3
            let times = try read(file, s.input, 1).map(Double.init), raw = try read(file, s.output, width).map(Double.init)
            let values = times.indices.map { i in SIMD4(raw[i * width], raw[i * width + 1], raw[i * width + 2], turns ? raw[i * width + 3] : 0) }
            return AnimalRig.Track(bone: channel.target.node, turns: turns, times: times, values: values)
        }
        return AnimalRig.Clip(duration: tracks.map { $0.times.last! }.max() ?? 0, tracks: tracks)
    }
    var parents: [Int] {
        var out = [Int](repeating: -1, count: nodes.count)
        for (i, node) in nodes.enumerated() { for child in node.children ?? [] { out[child] = i } }
        return out
    }
}

/// Names and hierarchy of bones. A pose is one frame for each bone, as seen from its parent.
protocol BoneTree {
    var names: [String] { get }
    /// -1 for the root.
    var parents: [Int] { get }
}
extension BoneTree {
    func bone(_ name: String) -> Int? { names.firstIndex(of: name) }
    func bones(_ list: [String]) -> [Int]? {
        let found = list.compactMap(bone)
        return found.count == list.count ? found : nil
    }

    /// A bone in the frame of the whole figure.
    func frame(_ i: Int, _ bones: [Frame3]) -> Frame3 {
        var f = bones[i], k = parents[i]
        while k >= 0 { f = bones[k] * f; k = parents[k] }
        return f
    }
    func parentFrame(_ i: Int, _ bones: [Frame3]) -> Frame3 { parents[i] < 0 ? Frame3() : frame(parents[i], bones) }
}

/// Bones with their rest and the two clips, all in the metres of the animal: it stands at the origin and looks to -z.
struct AnimalRig: BoneTree {
    struct Track {
        let bone: Int, turns: Bool, times: [Double], values: [SIMD4<Double>]

        static func mixed(_ a: SIMD4<Double>, _ b: SIMD4<Double>, _ u: Double, turns: Bool) -> SIMD4<Double> {
            guard turns else { return a + (b - a) * u }
            let q = Rotation3(x: a.x, y: a.y, z: a.z, w: a.w).slerped(to: Rotation3(x: b.x, y: b.y, z: b.z, w: b.w), u)
            return SIMD4(q.x, q.y, q.z, q.w)
        }
        func at(_ time: Double) -> SIMD4<Double> {
            let next = times.firstIndex { $0 > time } ?? times.count
            if next == 0 || next == times.count { return values[max(0, next - 1)] }
            return Self.mixed(values[next - 1], values[next], (time - times[next - 1]) / (times[next] - times[next - 1]), turns: turns)
        }
    }
    struct Clip {
        let duration: Double
        let tracks: [Track]

        /// One frame of another clip, held.
        init(holding clip: Clip) { self.init(duration: 1, tracks: clip.tracks.map { Track(bone: $0.bone, turns: $0.turns, times: [0], values: [$0.values[0]]) }) }
        init(duration: Double, tracks: [Track]) { (self.duration, self.tracks) = (duration, tracks) }

        /// Pulls the bones towards the moment `time`; weight 1 puts them there.
        func apply(_ bones: inout [Frame3], _ time: Double, weight: Double = 1) {
            for track in tracks {
                let v = track.at(time)
                if track.turns {
                    bones[track.bone].turn = bones[track.bone].turn.slerped(to: Rotation3(x: v.x, y: v.y, z: v.z, w: v.w), weight)
                } else {
                    bones[track.bone].at = bones[track.bone].at.mixed(Double3(v.x, v.y, v.z), weight)
                }
            }
        }
    }
    let names: [String], parents: [Int]
    let rest: [Frame3]
    let walk, idle: Clip

    /// `weight` 1 walks, 0 stands. The times are those of the two clips.
    func pose(walking weight: Double, _ time: Double, idle rest: Double) -> [Frame3] {
        var bones = self.rest
        if weight > 0 { walk.apply(&bones, time) }
        if weight < 1 { idle.apply(&bones, rest, weight: 1 - weight) }
        return bones
    }

    /// Turns a bone around an axis of the animal.
    func turn(_ i: Int, _ axis: Double3, _ angle: Double, _ bones: inout [Frame3]) {
        let own = parentFrame(i, bones).turn.inverse.turned(axis).unit
        bones[i].turn = (Rotation3(around: own, angle) * bones[i].turn).unit
    }
}

public final class AnimalModel {
    public let kind: AnimalKind
    /// The same vertex as the hero. The images are WebP.
    public let vertices: [SkinnedVertex]
    public let indices: [UInt32]
    public let baseColor, normalMap, roughness: Data
    public var jointCount: Int { joints.count }
    let rig: AnimalRig
    private let joints: [Int]
    private let inverseBind: [Mat4]
    /// Only the donkey carries one.
    public private(set) lazy var pad: DonkeyPad? = kind == .donkey ? DonkeyPad(self) : nil

    public init(_ kind: AnimalKind, glb: Data) throws {
        self.kind = kind
        let (g, file) = try FigureFile.open(glb)
        func read(_ index: Int, _ width: Int) throws -> [Float] { try g.read(file, index, width) }

        guard g.skins.count == 1, g.meshes.count == 1, let part = g.meshes[0].primitives.first, let pa = part.attributes["POSITION"],
              let na = part.attributes["NORMAL"], let ua = part.attributes["TEXCOORD_0"], let ja = part.attributes["JOINTS_0"], let wa = part.attributes["WEIGHTS_0"]
        else { throw ModelError.invalid("no skinned mesh") }
        let p = try read(pa, 3), n = try read(na, 3), uv = try read(ua, 2), j = try read(ja, 4), w = try read(wa, 4), count = p.count / 3
        joints = g.skins[0].joints
        indices = try read(part.indices, 1).map { UInt32($0) }
        let limit = Float(joints.count)
        guard n.count == p.count, uv.count == count * 2, j.count == count * 4, w.count == count * 4, j.allSatisfy({ $0 < limit }), indices.allSatisfy({ Int($0) < count })
        else { throw ModelError.invalid("attributes") }
        vertices = (0..<count).map { i in
            let a = 3 * i, c = 4 * i
            return SkinnedVertex(px: p[a], py: p[a + 1], pz: p[a + 2], nx: n[a], ny: n[a + 1], nz: n[a + 2], u: uv[2 * i], v: uv[2 * i + 1],
                                 joints: SIMD4(UInt8(j[c]), UInt8(j[c + 1]), UInt8(j[c + 2]), UInt8(j[c + 3])),
                                 weights: Float4Packed(x: w[c], y: w[c + 1], z: w[c + 2], w: w[c + 3]))
        }
        inverseBind = try g.inverseBinds(file)
        let rest = g.nodes.map { node -> Frame3 in
            let t = node.translation ?? [0, 0, 0], r = node.rotation ?? [0, 0, 0, 1]
            return Frame3(at: Double3(t[0], t[1], t[2]), turn: Rotation3(x: r[0], y: r[1], z: r[2], w: r[3]).unit, size: node.scale?[0] ?? 1)
        }
        func clip(_ name: String) throws -> AnimalRig.Clip {
            guard let animation = g.animations.first(where: { $0.name == name }) else { throw ModelError.invalid("missing clip " + name) }
            return try g.clip(file, animation)
        }
        // The hen was reviewed standing in the first frame of her walk; the donkey has a clip of its own.
        let walk = try clip(kind == .chicken ? "bird-walk-inplace-r8-r2" : "donkey-walk-inplace-r8")
        rig = AnimalRig(names: g.nodes.map { $0.name ?? "" }, parents: g.parents, rest: rest, walk: walk,
                        idle: kind == .chicken ? AnimalRig.Clip(holding: walk) : try clip("donkey-idle-r8"))

        func image(_ ref: FigureFile.Reference?) throws -> Data {
            guard let ref, let source = g.textures[ref.index].extensions?.EXT_texture_webp?.source ?? g.textures[ref.index].source else { throw ModelError.invalid("missing texture") }
            let view = g.bufferViews[g.images[source].bufferView], start = file.base + (view.byteOffset ?? 0)
            guard start + view.byteLength <= file.b.count else { throw ModelError.invalid("texture range") }
            return Data(file.b[start..<(start + view.byteLength)])
        }
        guard let material = g.materials.first else { throw ModelError.invalid("missing material") }
        baseColor = try image(material.pbrMetallicRoughness?.baseColorTexture)
        roughness = try image(material.pbrMetallicRoughness?.metallicRoughnessTexture)
        normalMap = try image(material.normalTexture)
    }

    /// For the vertex shader of the hero, in the frame of the animal.
    func matrices(_ bones: [Frame3]) -> [Mat4] { joints.indices.map { rig.frame(joints[$0], bones).matrix * inverseBind[$0] } }
}
