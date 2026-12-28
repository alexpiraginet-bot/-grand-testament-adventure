// Reader for a skinned GLB with a walk. Fails with a reason; there is never a substitute body.
import Foundation

public enum ModelError: Error, Equatable, CustomStringConvertible {
    case invalid(String)
    public var description: String { if case .invalid(let why) = self { return why } else { return "" } }
}

private struct GLTF: Decodable {
    struct Accessor: Decodable { let bufferView: Int?; let byteOffset: Int?; let componentType: Int; let count: Int; let type: String }
    struct View: Decodable { let byteOffset: Int?; let byteLength: Int; let byteStride: Int? }
    struct Node: Decodable {
        let name: String?; let children: [Int]?; let mesh: Int?; let skin: Int?
        let translation: [Float]?; let rotation: [Float]?; let scale: [Float]?; let matrix: [Float]?
    }
    struct Skin: Decodable { let joints: [Int]; let inverseBindMatrices: Int }
    struct Extras: Decodable { let hair: Int? }
    struct Primitive: Decodable { let attributes: [String: Int]; let indices: Int; let material: Int?; let extras: Extras? }
    struct Mesh: Decodable { let primitives: [Primitive] }
    struct Sampler: Decodable { let input: Int; let output: Int; let interpolation: String? }
    struct Target: Decodable { let node: Int?; let path: String }
    struct Channel: Decodable { let sampler: Int; let target: Target }
    struct Animation: Decodable { let name: String?; let channels: [Channel]; let samplers: [Sampler] }
    struct Scene: Decodable { let nodes: [Int] }
    struct Source: Decodable { let source: Int }
    struct TextureExtensions: Decodable { let EXT_texture_webp: Source? }
    struct Texture: Decodable { let source: Int?; let extensions: TextureExtensions? }
    struct Image: Decodable { let bufferView: Int }
    struct TextureRef: Decodable { let index: Int }
    struct PBR: Decodable { let baseColorTexture: TextureRef?; let metallicRoughnessTexture: TextureRef? }
    struct Material: Decodable { let pbrMetallicRoughness: PBR?; let normalTexture: TextureRef? }
    let accessors: [Accessor]; let bufferViews: [View]; let nodes: [Node]; let skins: [Skin]; let meshes: [Mesh]
    let animations: [Animation]; let scenes: [Scene]; let scene: Int?
    let textures: [Texture]?; let images: [Image]?; let materials: [Material]?
}

public struct SkinnedVertex: Sendable {
    public var px, py, pz, nx, ny, nz, u, v: Float
    /// Wide enough for a robe of some hundred joints.
    public var joints: SIMD4<UInt16>
    public var weights: Float4Packed
}
/// Four floats with 4-byte alignment, so the vertex stays at 56 bytes.
public struct Float4Packed: Sendable { public var x, y, z, w: Float }

/// Keyframes of a walk, and the standing pose that the original derives from it: the running mean of 24 samples.
public struct WalkClip {
    public enum Path: String { case position = "translation", turn = "rotation", scale }
    public struct Track {
        /// Index in `Rig.joints`.
        public let joint: Int
        public let path: Path
        let times: [Double], values: [SIMD4<Double>]
        let stepped: Bool
        let standing: SIMD4<Double>

        public init(joint: Int, path: Path, times: [Double], values: [SIMD4<Double>], stepped: Bool = false) {
            self.joint = joint; self.path = path; self.times = times; self.values = values; self.stepped = stepped
            let end = times[times.count - 1]
            var mean = Self.sample(path, times, values, 0, stepped)
            for i in 1..<24 {
                mean = Self.blend(path, mean, Self.sample(path, times, values, end * Double(i) / 24, stepped), 1 / Double(i + 1))
            }
            standing = mean
        }

        fileprivate static func blend(_ path: Path, _ a: SIMD4<Double>, _ b: SIMD4<Double>, _ t: Double) -> SIMD4<Double> {
            guard path == .turn else { return a + (b - a) * t }
            let q = Rotation3(a).slerp(to: Rotation3(b), t)
            return SIMD4(q.x, q.y, q.z, q.w)
        }
        private static func sample(_ path: Path, _ times: [Double], _ values: [SIMD4<Double>], _ time: Double, _ stepped: Bool) -> SIMD4<Double> {
            // Halve the range until `next` is the first key after `time`.
            var low = 0, next = times.count
            while low < next {
                let middle = (low + next) / 2
                if times[middle] > time { next = middle } else { low = middle + 1 }
            }
            if next == times.count { return values[next - 1] }
            if next == 0 { return values[0] }
            if stepped { return values[next - 1] }
            return blend(path, values[next - 1], values[next], (time - times[next - 1]) / (times[next] - times[next - 1]))
        }
        fileprivate func value(_ time: Double, _ walk: Double) -> SIMD4<Double> {
            walk > 0 ? Self.blend(path, standing, Self.sample(path, times, values, time, stepped), walk) : standing
        }
    }

    public let duration: Double
    private let tracks: [Track]
    public init(_ tracks: [Track]) {
        self.tracks = tracks
        duration = tracks.map { $0.times[$0.times.count - 1] }.max() ?? 0
    }

    /// The same steps with the time of the hero's clip: two strides of `strideSeconds`, the right foot in front at `contact`.
    /// Every layer of the body counts on that. A clip that already has it stays as it is.
    func inStep(with rig: Rig) -> WalkClip {
        let whole = 2 * strideSeconds, contact = 0.24
        guard abs(duration - whole) > 0.05, let right = rig["RightFoot"], let left = rig["LeftFoot"], let toe = rig["RightToeBase"] else { return self }
        rig.root.refresh()
        let ahead = (toe.world.position - right.world.position).across(.up).unit
        var front = 0.0, most = -Double.infinity
        for i in 0..<120 {
            let t = duration * Double(i) / 120
            pose(rig, time: t, walk: 1)
            rig.root.refresh()
            let reach = (right.world.position - left.world.position).dot(ahead)
            if reach > most { (most, front) = (reach, t) }
        }
        let keys = 70
        return WalkClip(tracks.map { track in
            let times = (0...keys).map { whole * Double($0) / Double(keys) }
            let values = times.map { t -> SIMD4<Double> in
                let old = ((t - contact) / strideSeconds * duration + front).truncatingRemainder(dividingBy: duration)
                return track.value(old < 0 ? old + duration : old, 1)
            }
            return Track(joint: track.joint, path: track.path, times: times, values: values)
        })
    }

    /// Writes the local transforms. `walk` 0 stands, 1 walks. The caller refreshes the rig.
    func pose(_ rig: Rig, time: Double, walk: Double) {
        let t = time.truncatingRemainder(dividingBy: duration)
        for track in tracks {
            let v = track.value(t, walk), joint = rig.joints[track.joint]
            switch track.path {
            case .position: joint.position = Triple(v.x, v.y, v.z)
            case .turn: joint.turn = Rotation3(v)
            case .scale: joint.scale = v.x
            }
        }
    }
}

private extension Rotation3 { init(_ v: SIMD4<Double>) { self.init(x: v.x, y: v.y, z: v.z, w: v.w) } }

public final class SkinnedModel {
    public private(set) var vertices: [SkinnedVertex] = []
    public private(set) var indices: [UInt32]
    /// How many of his triangles are drawn as he sits on the ground, without his hair.
    private var covered = (down: 0, shins: 0)
    /// From here on the indices are hair on cards, which has a shader of its own. The end of them for who has none.
    public let hair: Int
    public let jointCount: Int
    public let duration: Float
    public let baseColor, normalMap, roughness: Data?
    /// Vertices whose stray finger weights were redirected to the thigh (freeTunic of the original).
    public private(set) var repairedVertices = 0
    /// Vertices of a lining that hung on the legs and now hangs with the robe.
    public private(set) var linedVertices = 0
    /// Lifts the neutral pose until its lowest vertex touches the ground.
    public private(set) var standingOffset: Float = 0
    public private(set) var standingHeight: Float = 0

    public let clip: WalkClip
    /// Joint of the skin to index in `Rig.joints`.
    let joints: [Int]
    let inverseBind: [Mat4]
    /// In the order of the skin.
    var jointNames: [String] { joints.map { nodes[$0].name } }
    private let nodes: [Rig.Node]
    private let own: Rig
    private(set) var legs: [String: RobeLining.Limb] = [:]
    /// Where a woven robe ends, as high as the file has it, and 0 for who wears none.
    private(set) var hem: Float = 0

    /// How much of the skin around his eyes goes with the neck and not with the head. The balls have to go along: they hang from the head alone, and come out of the
    /// face as soon as it turns. Nil where the eyes are painted on the skin, as on the bodies for the distance, which have the joints too.
    var neckAtEyes: Double? {
        let names = jointNames, neck = names.firstIndex { $0.hasSuffix("Neck") }
        var sum = 0.0, count = 0.0
        for (eye, name) in names.enumerated() where name.hasPrefix("face_eye_") {
            func away(_ v: SkinnedVertex) -> Float { let p = inverseBind[eye].point(Float3(v.px, v.py, v.pz)); return (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() }
            func isBall(_ v: SkinnedVertex) -> Bool { Int(v.joints.x) == eye && v.weights.x > 0.5 }
            guard let ball = vertices.lazy.filter(isBall).map(away).max() else { continue }
            for v in vertices where away(v) < ball * 1.4 && !isBall(v) {
                let parts = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]
                for k in 0..<4 where Int(v.joints[k]) == neck { sum += Double(parts[k]) }
                count += 1
            }
        }
        return count > 0 ? sum / count : nil
    }

    /// `walk` is the name of the walk clip. A skeleton without fingers gets joints for them, which move no vertex.
    public init(glb: Data, walk wanted: String = "walk") throws {
        let b = [UInt8](glb)
        guard b.count > 28, b.word(0) == 0x4654_6C67, b.word(4) == 2, b.word(8) == b.count else { throw ModelError.invalid("GLB header") }
        let jsonLength = b.word(12)
        guard b.word(16) == 0x4E4F_534A, 28 + jsonLength <= b.count, b.word(24 + jsonLength) == 0x004E_4942 else { throw ModelError.invalid("GLB chunks") }
        let g: GLTF
        do { g = try JSONDecoder().decode(GLTF.self, from: Data(b[20..<(20 + jsonLength)])) } catch { throw ModelError.invalid("glTF JSON") }
        let base = 28 + jsonLength
        guard base + b.word(20 + jsonLength) <= b.count else { throw ModelError.invalid("GLB buffer") }

        func read(_ index: Int, _ width: Int) throws -> [Float] {
            guard g.accessors.indices.contains(index), let vi = g.accessors[index].bufferView, g.bufferViews.indices.contains(vi)
            else { throw ModelError.invalid("accessor \(index)") }
            let a = g.accessors[index], v = g.bufferViews[vi]
            let sizes = [5121: 1, 5123: 2, 5125: 4, 5126: 4], widths = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16]
            guard let size = sizes[a.componentType], widths[a.type] == width, a.count > 0 else { throw ModelError.invalid("accessor \(index) type") }
            let stride = v.byteStride ?? size * width
            let first = base + (v.byteOffset ?? 0) + (a.byteOffset ?? 0)
            guard first >= base, stride >= size * width, first + (a.count - 1) * stride + size * width <= b.count
            else { throw ModelError.invalid("accessor \(index) range") }
            var out = [Float]()
            out.reserveCapacity(a.count * width)
            for i in 0..<a.count {
                for k in 0..<width {
                    let o = first + i * stride + k * size
                    switch a.componentType {
                    case 5121: out.append(Float(b[o]))
                    case 5123: out.append(Float(Int(b[o]) | Int(b[o + 1]) << 8))
                    case 5125: out.append(Float(b.word(o)))
                    default: out.append(Float(bitPattern: UInt32(b.word(o))))
                    }
                }
            }
            guard out.allSatisfy(\.isFinite) else { throw ModelError.invalid("accessor \(index) values") }
            return out
        }

        guard let holder = g.nodes.first(where: { $0.mesh != nil && $0.skin != nil }), let mi = holder.mesh, let si = holder.skin,
              g.meshes.indices.contains(mi), g.skins.indices.contains(si), let part = g.meshes[mi].primitives.first,
              let pa = part.attributes["POSITION"], let na = part.attributes["NORMAL"], let ua = part.attributes["TEXCOORD_0"],
              let ja = part.attributes["JOINTS_0"], let wa = part.attributes["WEIGHTS_0"]
        else { throw ModelError.invalid("no skinned mesh") }
        let p = try read(pa, 3), n = try read(na, 3), uv = try read(ua, 2), j = try read(ja, 4), w = try read(wa, 4)
        let count = p.count / 3
        guard n.count == p.count, uv.count == count * 2, j.count == count * 4, w.count == count * 4 else { throw ModelError.invalid("attribute counts") }
        indices = try read(part.indices, 1).map { UInt32($0) }
        hair = part.extras?.hair ?? indices.count
        guard hair % 3 == 0, (0...indices.count).contains(hair) else { throw ModelError.invalid("hair") }
        joints = g.skins[si].joints
        jointCount = joints.count
        let limit = Float(jointCount)
        guard indices.allSatisfy({ Int($0) < count }), joints.allSatisfy({ g.nodes.indices.contains($0) }), j.allSatisfy({ $0 < limit })
        else { throw ModelError.invalid("index range") }
        vertices.reserveCapacity(count)
        for i in 0..<count {
            let bones = SIMD4<UInt16>(UInt16(j[4 * i]), UInt16(j[4 * i + 1]), UInt16(j[4 * i + 2]), UInt16(j[4 * i + 3]))
            let weights = Float4Packed(x: w[4 * i], y: w[4 * i + 1], z: w[4 * i + 2], w: w[4 * i + 3])
            vertices.append(SkinnedVertex(px: p[3 * i], py: p[3 * i + 1], pz: p[3 * i + 2], nx: n[3 * i], ny: n[3 * i + 1], nz: n[3 * i + 2],
                                          u: uv[2 * i], v: uv[2 * i + 1], joints: bones, weights: weights))
        }
        vertices = SurfaceNormals.mended(vertices, indices)
        let m = try read(g.skins[si].inverseBindMatrices, 16)
        guard m.count == jointCount * 16 else { throw ModelError.invalid("inverse binds") }
        inverseBind = Mat4.list(m)
        var parents = [Int](repeating: -2, count: g.nodes.count)
        let sceneIndex = g.scene ?? 0
        guard g.scenes.indices.contains(sceneIndex) else { throw ModelError.invalid("scene") }
        var stack = g.scenes[sceneIndex].nodes.map { (node: $0, parent: -1) }
        while let next = stack.popLast() {
            guard g.nodes.indices.contains(next.node), parents[next.node] == -2 else { throw ModelError.invalid("node tree") }
            parents[next.node] = next.parent
            for child in g.nodes[next.node].children ?? [] { stack.append((node: child, parent: next.node)) }
        }
        // Nodes outside the scene stay in the list, at the top, so that indices keep their meaning.
        var list = try zip(g.nodes, parents).map { node, parent -> Rig.Node in
            guard node.matrix == nil else { throw ModelError.invalid("matrix nodes are not supported") }
            let t = (node.translation ?? [0, 0, 0]).map(Double.init), r = (node.rotation ?? [0, 0, 0, 1]).map(Double.init)
            let s = node.scale ?? [1, 1, 1]
            guard t.count == 3, r.count == 4, s.count == 3 else { throw ModelError.invalid("node transform") }
            guard abs(s[0] - s[1]) + abs(s[0] - s[2]) < 1e-3 else { throw ModelError.invalid("uneven scale") }
            return Rig.Node(name: node.name ?? "", parent: max(-1, parent), position: Triple(t[0], t[1], t[2]),
                            turn: Rotation3(x: r[0], y: r[1], z: r[2], w: r[3]), scale: Double(s[0]))
        }
        faceSouth(&list)
        addFingers(to: &list)
        nodes = list

        guard let walk = g.animations.first(where: { $0.name?.lowercased() == wanted }), !walk.channels.isEmpty
        else { throw ModelError.invalid("missing walk clip") }
        var tracks: [WalkClip.Track] = []
        for channel in walk.channels {
            guard let node = channel.target.node, list.indices.contains(node), walk.samplers.indices.contains(channel.sampler),
                  let path = WalkClip.Path(rawValue: channel.target.path) else { continue }
            let sampler = walk.samplers[channel.sampler]
            let interpolation = sampler.interpolation ?? "LINEAR"
            guard interpolation == "LINEAR" || interpolation == "STEP" else { throw ModelError.invalid("interpolation") }
            let width = path == .turn ? 4 : 3
            let times = try read(sampler.input, 1), raw = try read(sampler.output, width).map(Double.init)
            guard raw.count == times.count * width else { throw ModelError.invalid("keyframes") }
            let values = (0..<times.count).map { i -> SIMD4<Double> in
                let o = i * width
                return SIMD4(raw[o], raw[o + 1], raw[o + 2], width == 4 ? raw[o + 3] : 0)
            }
            tracks.append(WalkClip.Track(joint: node, path: path, times: times.map(Double.init), values: values, stepped: interpolation == "STEP"))
        }
        let own = Rig(list), recorded = WalkClip(tracks)
        guard recorded.duration > 0 else { throw ModelError.invalid("empty walk clip") }
        clip = recorded.inStep(with: own)
        duration = Float(clip.duration)
        self.own = own

        func image(_ ref: GLTF.TextureRef?) -> Data? {
            guard let ref, let textures = g.textures, textures.indices.contains(ref.index), let images = g.images else { return nil }
            let texture = textures[ref.index]
            guard let source = texture.extensions?.EXT_texture_webp?.source ?? texture.source, images.indices.contains(source) else { return nil }
            let view = g.bufferViews[images[source].bufferView]
            let start = base + (view.byteOffset ?? 0)
            guard start + view.byteLength <= b.count else { return nil }
            return Data(b[start..<(start + view.byteLength)])
        }
        let material = part.material.flatMap { i in g.materials.flatMap { $0.indices.contains(i) ? $0[i] : nil } }
        baseColor = image(material?.pbrMetallicRoughness?.baseColorTexture)
        roughness = image(material?.pbrMetallicRoughness?.metallicRoughnessTexture)
        normalMap = image(material?.normalTexture)

        freeTunic(names: joints.map { g.nodes[$0].name ?? "" })
        let lined = RobeLining.mended(vertices, names: joints.map { list[$0].name }, places: jointMatrices(of: own), bones: own)
        (vertices, linedVertices) = (lined.vertices, lined.moved)
        legs = RobeLining.legs(vertices, names: joints.map { list[$0].name }, places: jointMatrices(of: own), bones: own)
        hem = RobeLining.hem(vertices, names: joints.map { list[$0].name })
        let order = RobeLining.inOrder(Array(indices[..<hair]), vertices, names: joints.map { list[$0].name }, places: jointMatrices(of: own), bones: own)
        (indices, covered) = (order.indices + indices[hair...], (order.down, order.shins))
        let standing = jointMatrices(time: 0, walk: 0)
        var low = Float.infinity, high = -Float.infinity
        for v in vertices { let y = Self.skin(v, standing).y; low = min(low, y); high = max(high, y) }
        standingOffset = -low
        standingHeight = high - low
    }

    /// Fingers of the reviewed hero share stray weights with one thigh panel. Other revisions pass through.
    private func freeTunic(names: [String]) {
        guard names.count == 65, vertices.count == 13003, indices.count == 17481 * 3,
              let thigh = names.firstIndex(where: { $0.hasSuffix("LeftUpLeg") }) else { return }
        let hand = names.map { $0.contains("LeftHand") }
        func weight(_ v: SkinnedVertex, _ k: Int) -> Float { [v.weights.x, v.weights.y, v.weights.z, v.weights.w][k] }
        let panel = vertices.indices.filter { i in
            let v = vertices[i]
            guard Int(v.joints[0]) == thigh, v.weights.x >= 0.75 else { return false }
            return (1..<4).contains { hand[Int(v.joints[$0])] && weight(v, $0) > 0 }
        }
        guard panel.count == 515 else { return }
        for i in panel { for k in 1..<4 where hand[Int(vertices[i].joints[k])] { vertices[i].joints[k] = UInt16(thigh) } }
        repairedVertices = panel.count
    }

    /// So many of the indices are drawn, from the first on, when he is so far down on the ground: 0 on his feet, 1 seated. The rest up to `hair` is under his robe.
    public func count(seated u: Double) -> Int { u > 0.9 ? covered.down : u > 0.03 ? covered.shins : hair }

    /// A skeleton of its own for one figure, in the pose of the file.
    public func makeRig() -> Rig {
        let rig = Rig(nodes)
        rig.legs = legs
        return rig
    }

    /// What the vertex shader needs for a posed rig. The figure stands at the origin and looks where its root looks at turn 0.
    public func jointMatrices(of rig: Rig) -> [Mat4] { jointMatrices(of: rig, seenFrom: rig.root.world) }
    /// The same for a layer that moved the root: `place` is where the caller draws the figure.
    func jointMatrices(of rig: Rig, seenFrom place: Placement) -> [Mat4] {
        let home = place.inverse
        return zip(joints, inverseBind).map {
            let joint = rig.joints[$0]
            var m = (home * joint.world).matrix * $1
            // The lowest row of such a matrix is always 0 0 0 1. For who wears a robe it takes along what the picture has to know of the cloth.
            (m.c0.w, m.c2.w) = (joint.fold, hem)
            return m
        }
    }

    /// `walk` 0 stands, 1 walks. The model faces +Z; the caller turns it by π.
    public func jointMatrices(time: Float, walk: Float) -> [Mat4] {
        clip.pose(own, time: Double(time), walk: Double(walk))
        own.root.refresh()
        return jointMatrices(of: own)
    }

    /// CPU skinning of one vertex, for bounds and tests. The renderer does this in the vertex shader.
    public static func skin(_ v: SkinnedVertex, _ m: [Mat4]) -> Float3 {
        let p = Float3(v.px, v.py, v.pz)
        var out = m[Int(v.joints[0])].point(p) * v.weights.x
        out += m[Int(v.joints[1])].point(p) * v.weights.y
        out += m[Int(v.joints[2])].point(p) * v.weights.z
        out += m[Int(v.joints[3])].point(p) * v.weights.w
        return out
    }
}

extension Mat4 {
    /// A joint matrix without what its lowest row takes along of a robe (`SkinnedModel.jointMatrices`), for whoever multiplies it.
    var withoutCloth: Mat4 {
        var m = self
        (m.c0.w, m.c2.w) = (0, 0)
        return m
    }
}

/// The hero was delivered looking along +Z, and the body turns him to the north. The four were delivered the other way round.
private func faceSouth(_ nodes: inout [Rig.Node]) {
    let rig = Rig(nodes)
    guard let foot = rig["RightFoot"], let toe = rig["RightToeBase"], toe.world.position.z < foot.world.position.z else { return }
    let half = Rotation3(yaw: .pi)
    for i in nodes.indices where nodes[i].parent < 0 { (nodes[i].position, nodes[i].turn) = (half.turning(nodes[i].position), half * nodes[i].turn) }
}

/// Joints for the fingers of a skeleton that ends at the wrists, so that the layers with a goal for the hands can measure a palm.
/// The figure stands with its arms out and its palms down.
private func addFingers(to nodes: inout [Rig.Node]) {
    let rig = Rig(nodes)
    guard let foot = rig["RightFoot"], let toe = rig["RightToeBase"] else { return }
    let ahead = (toe.world.position - foot.world.position).across(.up).unit
    for side in ["Left", "Right"] where rig[side + "HandMiddle1"] == nil {
        guard let fore = rig[side + "ForeArm"], let hand = rig[side + "Hand"], let parent = rig.joints.firstIndex(where: { $0 === hand }) else { continue }
        let along = (hand.world.position - fore.world.position).unit, away = hand.world.inverse, prefix = hand.name.dropLast(side.count + 4)
        // Millimetres from the wrist along the hand, across it towards the thumb and up, then the length of the links.
        let fingers: [(name: String, at: Triple, links: [Double], way: Triple)] = [
            ("Index", Triple(88, 31, 0), [40, 25, 21], along), ("Middle", Triple(91, 9, 0), [43, 28, 22], along),
            ("Ring", Triple(86, -12, 0), [40, 26, 21], along), ("Pinky", Triple(78, -31, 0), [31, 20, 18], along),
            ("Thumb", Triple(27, 27, -12), [38, 30, 25], (along * 0.8 + ahead * 0.55 - Triple.up * 0.2).unit),
        ]
        for f in fingers {
            let first = hand.world.position + (along * f.at.x + ahead * f.at.y + Triple.up * f.at.z) * 0.001
            var above = parent, step = away.point(first)
            for i in 1...4 {
                nodes.append(Rig.Node(name: "\(prefix)\(side)Hand\(f.name)\(i)", parent: above, position: step, turn: Rotation3()))
                above = nodes.count - 1
                if i < 4 { step = away.turn.turning(f.way) * (f.links[i - 1] * 0.001 * away.scale) }
            }
        }
    }
}
