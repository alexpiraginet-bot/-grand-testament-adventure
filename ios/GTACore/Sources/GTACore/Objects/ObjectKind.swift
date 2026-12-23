// Port of src/physics/materials.ts and of the data half of props.ts: what the loose things are and where they stand.
import Foundation

public enum ObjectKind: String, CaseIterable, Codable, Sendable {
    case basket, coil, jar, pitcher, bread, fruit, grain, fish, bench, stall, amphora, stone
    /// Not in the web version.
    case sack

    /// Kilograms, and kg/m³ with the trapped air included. `push` is how much of the walker's speed the thing takes.
    public struct Goods: Equatable, Sendable {
        public let name: String
        public let mass, friction, bounce, density, push: Double
    }

    /// What it sounds like when it hits the ground.
    var sound: String {
        switch self {
        case .jar, .amphora: return "jar"
        case .basket: return "basket"
        default: return "yarn"
        }
    }

    public var goods: Goods {
        switch self {
        case .basket: Goods(name: "cesto", mass: 1.25, friction: 0.61, bounce: 0.19, density: 190, push: 0.95)
        case .coil: Goods(name: "rolo de corda", mass: 2.35, friction: 0.73, bounce: 0.13, density: 760, push: 0.72)
        case .jar: Goods(name: "jarro", mass: 4.1, friction: 0.48, bounce: 0.24, density: 1680, push: 0.69)
        case .pitcher: Goods(name: "jarro de barro", mass: 2.7, friction: 0.54, bounce: 0.22, density: 1550, push: 0.72)
        case .bread: Goods(name: "cesto de pães", mass: 1.8, friction: 0.62, bounce: 0.12, density: 360, push: 0.86)
        case .fruit: Goods(name: "cesto de frutas", mass: 4.9, friction: 0.59, bounce: 0.1, density: 730, push: 0.58)
        case .grain: Goods(name: "cesto de grãos", mass: 4.7, friction: 0.64, bounce: 0.1, density: 810, push: 0.58)
        case .fish: Goods(name: "bandeja de peixe", mass: 3.2, friction: 0.47, bounce: 0.13, density: 880, push: 0.76)
        case .bench: Goods(name: "banco", mass: 14, friction: 0.52, bounce: 0.12, density: 690, push: 0.46)
        case .stall: Goods(name: "banca", mass: 94, friction: 0.8, bounce: 0.11, density: 720, push: 0.23)
        case .amphora: Goods(name: "ânfora cheia", mass: 32, friction: 0.7, bounce: 0.17, density: 1260, push: 0.31)
        case .sack: Goods(name: "saco de grãos", mass: 4.9, friction: 0.86, bounce: 0.02, density: 640, push: 0.5)
        case .stone: Goods(name: "pedra", mass: 0.26, friction: 0.51, bounce: 0.35, density: 2660, push: 1.08)
        }
    }

    /// Too heavy to leave its place: it only rocks.
    public var anchored: Bool { self == .stall || self == .amphora }
    public var carriable: Bool { goods.mass <= carryLimit }
    var isBox: Bool { self == .bench || self == .stall }

    /// Radius and height of each ring of the solid, as fractions of the half size. Twelve facets, because a perfect
    /// cylinder never stops rolling.
    var rings: [(radius: Double, height: Double)] {
        switch self {
        case .basket: [(0.69, -1), (1, 1)]
        case .jar, .pitcher, .amphora: [(0.47, -1), (0.96, -0.23), (1, 0.22), (0.47, 1)]
        default: [(0.83, -1), (1, 1)]
        }
    }
}

/// Heaviest thing the hero lifts, in kilograms.
public let carryLimit = 5.0

/// Unit quaternion.
public struct Rotation3: Equatable, Sendable {
    public var x, y, z, w: Double
    public init(x: Double = 0, y: Double = 0, z: Double = 0, w: Double = 1) { self.x = x; self.y = y; self.z = z; self.w = w }
    public init(yaw angle: Double) { self.init(y: sin(angle / 2), w: cos(angle / 2)) }

    /// Around `axis`, which has length 1.
    init(axis a: Point3, _ angle: Double) {
        let s = sin(angle / 2)
        self.init(x: a.x * s, y: a.y * s, z: a.z * s, w: cos(angle / 2))
    }
    /// Euler angles in the default order of three.js: first z, then y, then x.
    init(xyz x: Double, _ y: Double, _ z: Double) { self = .aroundX(x) * Rotation3(yaw: y) * .aroundZ(z) }
    static func aroundX(_ a: Double) -> Rotation3 { Rotation3(x: sin(a / 2), w: cos(a / 2)) }
    static func aroundZ(_ a: Double) -> Rotation3 { Rotation3(z: sin(a / 2), w: cos(a / 2)) }

    /// `b` first, then `a`.
    static func * (a: Rotation3, b: Rotation3) -> Rotation3 {
        let x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x
        let z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
        return Rotation3(x: x, y: y, z: z, w: w)
    }
    var inverse: Rotation3 { Rotation3(x: -x, y: -y, z: -z, w: w) }
    func turning(_ p: Point3) -> Point3 {
        let a = y * p.z - z * p.y + w * p.x, b = z * p.x - x * p.z + w * p.y, c = x * p.y - y * p.x + w * p.z
        return Point3(x: p.x + 2 * (y * c - z * b), y: p.y + 2 * (z * a - x * c), z: p.z + 2 * (x * b - y * a))
    }
    /// The four numbers of an instance on the GPU.
    var packed: SIMD4<Int16> {
        let size = (x * x + y * y + z * z + w * w).squareRoot()
        func short(_ v: Double) -> Int16 { Int16(max(-1, min(1, v / size)) * 32767) }
        return [short(x), short(y), short(z), short(w)]
    }

    /// For `Mat4(translation:rotation:scale:)`.
    public var float4: Float4 { Float4(Float(x), Float(y), Float(z), Float(w)) }

    /// Normalised blend by the short way.
    func blended(to b: Rotation3, _ t: Double) -> Rotation3 {
        let u = x * b.x + y * b.y + z * b.z + w * b.w < 0 ? -t : t, v = 1 - t
        let q = Rotation3(x: v * x + u * b.x, y: v * y + u * b.y, z: v * z + u * b.z, w: v * w + u * b.w)
        let l = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
        return Rotation3(x: q.x / l, y: q.y / l, z: q.z / l, w: q.w / l)
    }
}

public struct ObjectPlacement {
    public var id: String
    public var kind: ObjectKind
    /// Middle of the thing, half its height above what it stands on.
    public var center, half: Point3
    public var angle: Double
    /// The rectangle that stops the hero's feet. It follows the thing.
    public var box: Obstacle?
    public init(id: String, kind: ObjectKind, center: Point3, half: Point3, angle: Double = 0, box: Obstacle? = nil) {
        self.id = id; self.kind = kind; self.center = center; self.half = half; self.angle = angle; self.box = box
    }
}

/// A ramp of 4.5 m and then a level deck, running towards +Z.
public struct ObjectPier: Equatable, Sendable {
    public var x, z, length, half, top, base: Double
    public init(x: Double, z: Double, length: Double, half: Double, top: Double, base: Double) {
        self.x = x; self.z = z; self.length = length; self.half = half; self.top = top; self.base = base
    }

    /// Height of the boards, or nil outside them.
    public func deck(_ x: Double, _ z: Double) -> Double? {
        guard abs(x - self.x) <= half, z >= self.z, z <= self.z + length else { return nil }
        return base + min(1, (z - self.z) / 4.5) * (top - base)
    }
}

/// The placements of the original village, market, piers and shore. `ios/tools/gerar-objetos.mjs` writes the file.
public struct ObjectLayout {
    public var placements: [ObjectPlacement]
    public var piers: [ObjectPier]
    public init(placements: [ObjectPlacement], piers: [ObjectPier] = []) { self.placements = placements; self.piers = piers }

    private struct File: Decodable {
        let kinds: [ObjectKind]
        let ids: [String]
        /// Kind, centre, half size and angle.
        let poses: [[Double]]
        /// Index of the object, x, z, hx, hz, rot, bottom, top.
        let boxes: [[Double]]
        let piers: [[Double]]
    }

    public init(json: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: json)
        func check(_ ok: Bool, _ what: String) throws {
            guard ok else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: what)) }
        }
        try check(f.ids.count == f.poses.count, "\(f.ids.count) ids, \(f.poses.count) poses")
        placements = try zip(f.ids, f.poses).map { id, p in
            try check(p.count == 8 && f.kinds.indices.contains(Int(p[0])), "pose of \(id)")
            return ObjectPlacement(id: id, kind: f.kinds[Int(p[0])], center: Point3(x: p[1], y: p[2], z: p[3]),
                                   half: Point3(x: p[4], y: p[5], z: p[6]), angle: p[7])
        }
        for b in f.boxes {
            try check(b.count == 8 && placements.indices.contains(Int(b[0])), "box")
            placements[Int(b[0])].box = Obstacle(x: b[1], z: b[2], hx: b[3], hz: b[4], rot: b[5], bottom: b[6], top: b[7])
        }
        piers = try f.piers.map {
            try check($0.count == 6, "pier")
            return ObjectPier(x: $0[0], z: $0[1], length: $0[2], half: $0[3], top: $0[4], base: $0[5])
        }
    }

    /// The copy inside the package.
    public static func cafarnaum() throws -> ObjectLayout {
        guard let url = Bundle.module.url(forResource: "objetos", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
        return try ObjectLayout(json: Data(contentsOf: url))
    }
}
