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

public struct PersonSpec: Decodable, Sendable {
    public let id: String
    public let rig: PersonRig
    /// `street` has three levels. `full` has one, for a person within about five metres.
    public let full, street: PersonArchive
    public let maps: PersonMaps
    /// Measured by the workshop. The ten of the web version have theirs in Cloth.swift.
    public var tones: PersonTones?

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
    /// Same 52-byte layout as the hero, so the same vertex function skins both. The model faces +Z, feet at y = 0.
    public let vertices: [SkinnedVertex]
    public let indices: [UInt32]
    /// How much of the cloth dye each vertex takes, 0...1. Skin, hair and sleeves' ends stay 0. Empty for a face.
    /// The web version multiplies the texture by 1 + (dye − 1) × strength; here `clothLook` gives the colour.
    public let dye: [Float]
}

public extension PersonSurface {
    /// Where the four matrices of the cloth below the knees are in the shader's array, after the 31 joints and what `personVertex` reads.
    public static let hem = 36
    /// The joints of the long tunic whose lower half goes to them, in the same order.
    static let skirt: [UInt8] = [17, 18, 29, 30]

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
                    out.joints[slot] = UInt8(Self.hem + i)
                    w[slot] = w[k] * below
                    w[k] -= w[slot]
                }
                out.weights = Float4Packed(x: w[0], y: w[1], z: w[2], w: w[3])
            } else if below >= 0.5 {
                for k in cloth { out.joints[k] = UInt8(Self.hem + Self.skirt.firstIndex(of: v.joints[k])!) }
            }
            return out
        }, indices: indices, dye: dye)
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
                let j = SIMD4<UInt8>(b[at + 13], b[at + 14], b[at + 15], b[at + 16])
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
            let body = part % 2 == 0
            out.append(PersonSurface(part: body ? .body : .face, vertices: vertices, indices: indices,
                                     dye: body ? vertices.map { dyeStrength($0, spec.rig) } : []))
        }
        guard at == b.count else { throw ModelError.invalid("length of \(spec.id)") }
        return out
    }

    private static func dyeStrength(_ v: SkinnedVertex, _ rig: PersonRig) -> Float {
        let h = rig.height, male = rig.male
        let x = Double(abs(v.px)) / h, y = Double(v.py) / h, z = Double(v.pz) / h
        let sleeves = 1 - smoothstep(x, 0.105, 0.145) * (1 - smoothstep(y, male ? 0.682 : 0.598, male ? 0.72 : 0.636))
        let collar = 1 - smoothstep(y, male ? 0.795 : 0.776, 0.832)
        let front = smoothstep(z, -0.073, -0.046)
        let veil = male ? 1 : front + (1 - front) * (1 - smoothstep(y, 0.56, 0.726))
        return Float(smoothstep(y, male ? 0.304 : 0.11, male ? 0.35 : 0.16) * collar * sleeves * veil)
    }
}

@inlinable public func smoothstep(_ x: Double, _ lo: Double, _ hi: Double) -> Double {
    if x <= lo { return 0 }
    if x >= hi { return 1 }
    let t = (x - lo) / (hi - lo)
    return t * t * (3 - 2 * t)
}
