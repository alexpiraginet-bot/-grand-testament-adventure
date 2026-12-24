// The ten modelled residents: catalogue, mesh archives and cloth dyes (src/portrait-geometry.ts).
// An archive that fails any check is an error. There is never a substitute body.
import Foundation

public struct PersonJoint: Decodable, Sendable {
    public let name: String
    /// Index of the parent, always smaller than the joint's own index. -1 for the hips.
    public let parent: Int
    /// Bind position in metres, in the model's space (not relative to the parent). The bind pose has no rotation.
    public let pivot: [Double]
}

public struct PersonRig: Decodable, Sendable {
    public let height: Double
    public let male: Bool
    public let armEase: Double?
    public let joints: [PersonJoint]
}

public struct PersonArchive: Decodable, Sendable {
    public struct Surface: Decodable, Sendable { public let vertices: Int; public let faces: Int }
    /// Path below `public/`.
    public let url: String
    public let bytes: Int
    public let sha256: String
    public let decodedBytes: Int
    /// Body and face alternate, from the finest level to the coarsest.
    public let surfaces: [Surface]
}

public struct PersonPicture: Decodable, Sendable {
    /// Path below `public/`, always WebP.
    public let url: String
    public let bytes: Int
    public let sha256: String
    public let size: Int
}

public struct PersonMaps: Decodable, Sendable {
    /// sRGB, 1024 and 512 pixels.
    public let face, smallFace: PersonPicture
    /// The clothed body in sRGB, 1024, 2048 and 4096 pixels.
    public let light, high, ultra: PersonPicture
    /// Linear, for the body only. `orm` holds occlusion in red and roughness in green.
    public let normal, orm: PersonPicture
}

/// Linear colours of a person's own texture: the mean of the great cloth, and how bright the skin is (10, 50 and 90 % of its area, and the mean).
public struct PersonTones: Decodable, Sendable {
    public struct Skin: Decodable, Sendable { public let face: [Float]; public let arms, shins, hands: [Float]? }
    public let tunic: [Float]?
    public let skin: Skin
}

/// The cut of the tunic of a figure. The ten of the web version share one cut for men and one for women.
public struct PersonClothes: Decodable, Sendable {
    /// Where it ends and begins, in body heights.
    public let hem, neckline: Double
    /// How much of the left and of the right arm is bare, in metres from the wrist up.
    public var sleeve: [Double]?
}

/// Where the arms of a figure are and how far its sleeves go down.
struct PersonSleeves {
    private let side: [Int: Int]
    /// Shoulder, elbow and wrist of each arm.
    private let bones: [[Double3]]
    private let bare: [Double]

    /// Metres of bare arm of the ten figures of the web version, read off their textures along the bones of the arm (ios/tools/oficina/mangas.py).
    static let measured: [String: Double] = [
        "padeira": 0.179, "pescador": 0.309, "oleiro": 0.158, "feirante": 0.296, "cordoeiro": 0.356, "tecela": 0.142, "escriba": 0.163, "viajante": 0.307, "hortela": 0.0, "anciao": 0.148,
    ]

    init?(_ rig: PersonRig, _ clothes: PersonClothes?) { self.init(rig, bare: clothes?.sleeve) }

    init?(_ rig: PersonRig, bare: [Double]?) {
        guard let bare, bare.count == 2 else { return nil }
        var side: [Int: Int] = [:], bones: [[Double3]] = []
        for (i, name) in ["Left", "Right"].enumerated() {
            for (k, j) in rig.joints.enumerated() where j.name.hasPrefix(name + "Arm") || j.name.hasPrefix(name + "ForeArm") || j.name.hasPrefix(name + "Hand") { side[k] = i }
            let own = [name + "Arm", name + "ForeArm", name + "Hand"].compactMap { n in rig.joints.first { $0.name == n } }
            guard own.count == 3 else { return nil }
            bones.append(own.map { Double3($0.pivot[0], $0.pivot[1], $0.pivot[2]) })
        }
        (self.side, self.bones, self.bare) = (side, bones, bare)
    }

    /// How much of this belongs to an arm, and how far above the end of the sleeve it is, in metres. Below 0 it is bare.
    func place(_ v: SkinnedVertex) -> (arm: Double, above: Double) {
        var weight = [0.0, 0.0]
        for (j, w) in [(v.joints.x, v.weights.x), (v.joints.y, v.weights.y), (v.joints.z, v.weights.z), (v.joints.w, v.weights.w)] {
            if let s = side[Int(j)] { weight[s] += Double(w) }
        }
        let s = weight[0] >= weight[1] ? 0 : 1, b = bones[s], p = Double3(Double(v.px), Double(v.py), Double(v.pz))
        let lower = b[1] - b[2], upper = b[0] - b[1], length = (lower * lower).sum().squareRoot()
        let onLower = ((p - b[2]) * lower).sum() / length, onUpper = ((p - b[1]) * upper).sum() / (upper * upper).sum().squareRoot()
        let along = onLower < length ? onLower : length + max(0, onUpper)
        return (smoothstep(weight[s], 0.3, 0.6), along - bare[s])
    }
}

public struct PersonSpec: Decodable, Sendable {
    public let id: String
    public let rig: PersonRig
    /// `street` has three levels. `full` has one, for a person within about five metres.
    public let full, street: PersonArchive
    public let maps: PersonMaps
    /// Measured by the workshop. The ten of the web version have theirs in Cloth.swift.
    public var tones: PersonTones?
    public var clothes: PersonClothes?

    /// Every file, for whoever has to check them.
    public var files: [(url: String, bytes: Int, sha256: String)] {
        [full, street].map { ($0.url, $0.bytes, $0.sha256) }
            + [maps.face, maps.smallFace, maps.light, maps.high, maps.ultra, maps.normal, maps.orm].map { ($0.url, $0.bytes, $0.sha256) }
    }
}

public enum PersonDetail: Sendable { case street, portrait }

public struct PersonCatalog: Sendable {
    /// Which figure plays each of the ten wardrobes of the street plan (STREET_PORTRAITS in src/crowd-scene.ts).
    public static let cast = ["pescador", "padeira", "oleiro", "feirante", "cordoeiro", "tecela", "escriba", "viajante", "hortela", "anciao"]
    public let people: [String: PersonSpec]
    /// Figures made after the web version, which only some apps have. See `StreetCasting`.
    public let later: [String]
    /// Recorded walks. Without them people walk by the formulas of the web version.
    public var walks: WalkLibrary?

    /// `json` is src/data/portraits.json.
    public init(json: Data, later added: [PersonSpec] = []) throws {
        let list: [PersonSpec]
        do { list = try JSONDecoder().decode([PersonSpec].self, from: json) } catch { throw ModelError.invalid("people catalogue") }
        for s in list + added {
            guard s.rig.joints.count == 31, s.rig.height > 1,
                  s.rig.joints.enumerated().allSatisfy({ $1.pivot.count == 3 && $1.parent < $0 && ($1.parent >= 0) == ($0 > 0) })
            else { throw ModelError.invalid("rig of \(s.id)") }
        }
        people = Dictionary((list + added).map { ($0.id, $0) }) { first, _ in first }
        later = added.map(\.id).filter { !Self.cast.contains($0) }
        guard Self.cast.allSatisfy({ people[$0] != nil }) else { throw ModelError.invalid("missing people") }
    }

    /// The figure for `Resident.model` (0...9).
    public func person(model: Int) -> PersonSpec { people[Self.cast[model]]! }
}

public enum PersonPart: Sendable { case body, face }

public struct PersonSurface: Sendable {
    public let part: PersonPart
    /// Same 56-byte layout as the hero, so the same vertex function skins both. The model faces +Z, feet at y = 0.
    public let vertices: [SkinnedVertex]
    public let indices: [UInt32]
    /// How much of the cloth dye each vertex takes, 0...1. Skin, hair and sleeves' ends stay 0. Empty for a face.
    /// The web version multiplies the texture by 1 + (dye − 1) × strength; here `clothLook` gives the colour.
    public let dye: [Float]
    /// The same for the painter, and down to −1 where only a bare arm can be: some of these figures have skin of the colour of their cloth.
    public let cover: [Float]
}

public extension PersonSurface {
    /// Where the four matrices of the cloth below the knees are in the shader's array, after the 31 joints and what `personVertex` reads.
    public static let hem = 36
    /// The joints of the long tunic whose lower half goes to them, in the same order.
    static let skirt: [UInt16] = [17, 18, 29, 30]

    /// The same surface with a joint in the cloth at the height of the knees, so that a long tunic can fold when somebody kneels or
    /// sits. While the four matrices are those of `skirt`, nothing changes.
    func hemmed(_ rig: PersonRig) -> PersonSurface {
        guard part == .body else { return self }
        let knee = Float(rig.joints[8].pivot[1]), band = Float(0.018 * rig.height)
        return PersonSurface(part: part, vertices: vertices.map { v in
            let below = max(0, min(1, (knee + band - v.py) / (2 * band)))
            guard below > 0 else { return v }
            var out = v, w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]
            let used = w.filter { $0 > 0 }.count, cloth = (0..<4).filter { w[$0] > 0 && Self.skirt.contains(v.joints[$0]) }
            // In the narrow band about the knee both halves hold the vertex, when it has room for that.
            if below < 1, used + cloth.count <= 4 {
                var free = (0..<4).filter { w[$0] <= 0 }
                for k in cloth {
                    let slot = free.removeFirst(), i = Self.skirt.firstIndex(of: v.joints[k])!
                    out.joints[slot] = UInt16(Self.hem + i)
                    w[slot] = w[k] * below
                    w[k] -= w[slot]
                }
                out.weights = Float4Packed(x: w[0], y: w[1], z: w[2], w: w[3])
            } else if below >= 0.5 {
                for k in cloth { out.joints[k] = UInt16(Self.hem + Self.skirt.firstIndex(of: v.joints[k])!) }
            }
            return out
        }, indices: indices, dye: dye, cover: cover)
    }
}

public struct PersonLevel: Sendable { public let body, face: PersonSurface }

public struct PersonMesh: Sendable {
    /// Finest first: three levels for `.street` (near, middle, far), one for `.portrait`.
    public let levels: [PersonLevel]

    /// `file` holds the bytes of `spec.street.url` or `spec.full.url`.
    public init(file: Data, spec: PersonSpec, detail: PersonDetail) throws {
        let archive = detail == .street ? spec.street : spec.full
        guard file.count == archive.bytes, archive.decodedBytes <= 4_000_000, !archive.surfaces.isEmpty, archive.surfaces.count % 2 == 0
        else { throw ModelError.invalid("archive of \(spec.id)") }
        let raw: [UInt8]
        do { raw = try gunzip(file, size: archive.decodedBytes) } catch { throw ModelError.invalid("archive of \(spec.id): \(error)") }
        let surfaces = try raw.withUnsafeBytes { bytes in try Self.surfaces(bytes, spec, archive) }
        levels = stride(from: 0, to: surfaces.count, by: 2).map { PersonLevel(body: surfaces[$0], face: surfaces[$0 + 1]) }
    }

    private static func surfaces(_ b: UnsafeRawBufferPointer, _ spec: PersonSpec, _ archive: PersonArchive) throws -> [PersonSurface] {
        func u16(_ o: Int) -> UInt16 { UInt16(littleEndian: b.loadUnaligned(fromByteOffset: o, as: UInt16.self)) }
        func i16(_ o: Int) -> Int16 { Int16(bitPattern: u16(o)) }
        func u32(_ o: Int) -> UInt32 { UInt32(littleEndian: b.loadUnaligned(fromByteOffset: o, as: UInt32.self)) }
        let joints = spec.rig.joints.count
        var at = 0
        var out: [PersonSurface] = []
        for (part, s) in archive.surfaces.enumerated() {
            let n = s.vertices, corners = s.faces * 3, wide = n >= 65535
            guard n > 0, n <= 120_000, s.faces >= 0, s.faces <= 150_000, at + 8 + n * 22 + corners * (wide ? 4 : 2) <= b.count,
                  u32(at) == UInt32(n), u32(at + 4) == UInt32(corners) else { throw ModelError.invalid("topology of \(spec.id)") }
            at += 8
            var vertices: [SkinnedVertex] = []
            vertices.reserveCapacity(n)
            for _ in 0..<n {
                let j = SIMD4<UInt16>(UInt16(b[at + 13]), UInt16(b[at + 14]), UInt16(b[at + 15]), UInt16(b[at + 16]))
                let w = SIMD4<UInt8>(b[at + 17], b[at + 18], b[at + 19], b[at + 20])
                guard Int(j.max()) < joints, Int(w.x) + Int(w.y) + Int(w.z) + Int(w.w) == 255, Int(b[at + 21]) == part % 2
                else { throw ModelError.invalid("skin of \(spec.id)") }
                vertices.append(SkinnedVertex(
                    px: Float(i16(at)) / 12000, py: Float(i16(at + 2)) / 12000, pz: Float(i16(at + 4)) / 12000,
                    nx: Float(Int8(bitPattern: b[at + 10])) / 127, ny: Float(Int8(bitPattern: b[at + 11])) / 127, nz: Float(Int8(bitPattern: b[at + 12])) / 127,
                    u: Float(u16(at + 6)) / 65535, v: Float(u16(at + 8)) / 65535, joints: j,
                    weights: Float4Packed(x: Float(w.x) / 255, y: Float(w.y) / 255, z: Float(w.z) / 255, w: Float(w.w) / 255)))
                at += 22
            }
            var indices: [UInt32] = []
            indices.reserveCapacity(corners)
            for _ in 0..<corners {
                let i = wide ? u32(at) : UInt32(u16(at))
                guard i < UInt32(n) else { throw ModelError.invalid("index range of \(spec.id)") }
                indices.append(i)
                at += wide ? 4 : 2
            }
            let body = part % 2 == 0, sleeves = body ? PersonSleeves(spec.rig, spec.clothes) : nil
            // The dye of the web version has one length for all; the painter knows better.
            let own = sleeves ?? (body ? PersonSleeves(spec.rig, bare: PersonSleeves.measured[spec.id].map { [$0, $0] }) : nil)
            out.append(PersonSurface(part: body ? .body : .face, vertices: vertices, indices: indices,
                                     dye: body ? vertices.map { dyeStrength($0, spec.rig, spec.clothes, sleeves) } : [],
                                     cover: body ? vertices.map { max(dyeStrength($0, spec.rig, spec.clothes, own), shoulder($0, spec.rig, spec.clothes)) - bareArm($0, spec.rig, own) } : []))
        }
        guard at == b.count else { throw ModelError.invalid("length of \(spec.id)") }
        return out
    }

    /// Beside the body and under the end of the sleeve.
    private static func bareArm(_ v: SkinnedVertex, _ rig: PersonRig, _ sleeves: PersonSleeves?) -> Float {
        if let sleeves {
            let p = sleeves.place(v)
            return Float(p.arm * (1 - smoothstep(p.above, -0.02, -0.005)))
        }
        let x = Double(abs(v.px)) / rig.height, y = Double(v.py) / rig.height, sleeve = rig.male ? 0.682 : 0.598
        return Float(smoothstep(x, 0.135, 0.155) * (1 - smoothstep(y, sleeve - 0.03, sleeve - 0.005)) * smoothstep(y, 0.36, 0.42))
    }

    /// The cloth on the shoulders goes up to the edge of the neckline, which lies around the neck and not at one height.
    private static func shoulder(_ v: SkinnedVertex, _ rig: PersonRig, _ clothes: PersonClothes?) -> Float {
        guard clothes == nil, let neck = rig.joints.count > 4 ? rig.joints[4].pivot : nil else { return 0 }
        let h = rig.height, x = Double(v.px) / h, y = Double(v.py) / h, z = Double(v.pz - Float(neck[2])) / h
        // In front the opening lies lower than behind.
        let away = hypot(x, 0.9 * z) + 0.25 * max(0, neck[1] / h - 0.012 - y)
        let place = smoothstep(away, 0.052, 0.064) * smoothstep(y, 0.77, 0.79) * (1 - smoothstep(y, 0.838, 0.85))
        // Hair and veil lie on the shoulders of the women behind.
        let veil = rig.male ? 1 : smoothstep(z, -0.03, -0.005)
        return Float(place * veil)
    }

    static func dyeStrength(_ v: SkinnedVertex, _ rig: PersonRig, _ clothes: PersonClothes? = nil, _ own: PersonSleeves? = nil) -> Float {
        let h = rig.height, male = rig.male
        let x = Double(abs(v.px)) / h, y = Double(v.py) / h, z = Double(v.pz) / h
        let sleeves = own.map { let p = $0.place(v); return 1 - p.arm * (1 - smoothstep(p.above, -0.005, 0.012)) }
            ?? 1 - smoothstep(x, 0.105, 0.145) * (1 - smoothstep(y, male ? 0.682 : 0.598, male ? 0.72 : 0.636))
        let collar = clothes.map { 1 - smoothstep(y, $0.neckline - 0.04, $0.neckline) } ?? 1 - smoothstep(y, male ? 0.795 : 0.776, 0.832)
        let hem = clothes.map { smoothstep(y, $0.hem - 0.01, $0.hem + 0.005) } ?? smoothstep(y, male ? 0.304 : 0.11, male ? 0.35 : 0.16)
        let front = smoothstep(z, -0.073, -0.046)
        let veil = male ? 1 : front + (1 - front) * (1 - smoothstep(y, 0.56, 0.726))
        return Float(hem * collar * sleeves * veil)
    }
}

/// Up between `a` and `b`, down between `c` and `d`.
func pulse(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { smoothstep(t, a, b) * (1 - smoothstep(t, c, d)) }
@inlinable public func smoothstep(_ x: Double, _ lo: Double, _ hi: Double) -> Double {
    if x <= lo { return 0 }
    if x >= hi { return 1 }
    let t = (x - lo) / (hi - lo)
    return t * t * (3 - 2 * t)
}
