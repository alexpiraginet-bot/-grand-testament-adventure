// Port of src/terrain.ts. y = 0 is the surface of the lake.
import Foundation

public struct WorldMeta: Decodable, Sendable {
    public struct Points: Decodable, Sendable {
        public let start, beach, simao, barco, barco_margem: [Double]
    }
    public struct Place: Decodable, Sendable {
        public let id: String
        public let nome: String
        public let tipo: String
        public let x: Double
        public let z: Double
    }
    public struct LevelDesign: Decodable, Sendable { public let empregados: Int }

    public let id: String
    public let size: Double
    public let n: Int
    public let step: Double
    public let relief_range_m: [Double]
    public let shoreline: [[Double]]
    public let points: Points
    public let level_design: LevelDesign
    public let places: [Place]

    public static func point(_ p: [Double]) -> Vec2 { Vec2(x: p[0], z: p[1]) }
}

public struct HeightsFile: Decodable, Sendable {
    public let unit: String
    public let n: Int
    public let sha256: String
    public let b64: String
}

public enum WorldError: Error, Equatable {
    case badHeights(String)
    case noRoute(String)
}

/// Little-endian int16 grid stored as base64.
public func decodeHeights(_ f: HeightsFile) throws -> [Int16] {
    guard let bytes = Data(base64Encoded: f.b64) else { throw WorldError.badHeights("base64") }
    guard bytes.count == f.n * f.n * 2 else {
        throw WorldError.badHeights("\(bytes.count / 2) values, expected \(f.n * f.n)")
    }
    let raw = [UInt8](bytes)
    var out = [Int16](repeating: 0, count: raw.count / 2)
    for i in 0..<out.count {
        out[i] = Int16(bitPattern: UInt16(raw[2 * i]) | (UInt16(raw[2 * i + 1]) << 8))
    }
    return out
}

public final class Terrain {
    public let meta: WorldMeta
    public let n: Int
    public let size: Double
    public let step: Double
    /// Metres, row-major, row 0 = north. Float, as the Float32Array of the original.
    public let h: [Float]
    /// The open region around this square, when it has been loaded.
    public private(set) var region: GalileeField?
    /// The land around the region, when it has been loaded. With it the world has no edge.
    public private(set) var wider: WiderField?

    public convenience init(meta: WorldMeta, cm: [Int16]) throws {
        try self.init(meta: meta, n: meta.n, size: meta.size, step: meta.step, cm: cm)
    }

    /// Explicit grid, for small synthetic terrains in tests.
    public init(meta: WorldMeta, n: Int, size: Double, step: Double, cm: [Int16]) throws {
        guard cm.count == n * n else { throw WorldError.badHeights("\(cm.count) heights, expected \(n * n)") }
        self.meta = meta
        self.n = n
        self.size = size
        self.step = step
        h = cm.map { Float(Double($0) / 100) }
    }

    /// Opens the region: heights outside the square and `inside` then come from it.
    public func extend(_ field: GalileeField) { region = field }
    /// Opens the land around the region.
    public func widen(_ field: WiderField) { wider = field }

    /// Side of the land that has its own shape and things. With `wider` one can go on beyond it.
    public var extent: Double { wider != nil ? WiderField.size : region == nil ? size : GalileeField.size }

    /// Bilinear between grid points, clamped at the edge.
    public func heightAt(_ x: Double, _ z: Double) -> Double {
        let far = max(abs(x), abs(z))
        if far > size / 2, let region {
            if far > GalileeField.size / 2, let wider { return wider.heightAt(x, z) }
            return region.heightAt(x, z)
        }
        let limit = Double(n) - 1.0001
        let gx = min(limit, max(0, (x + size / 2) / step))
        let gz = min(limit, max(0, (z + size / 2) / step))
        let i = Int(gx), j = Int(gz)
        let fx = gx - Double(i), fz = gz - Double(j)
        let k = j * n + i
        let a = Double(h[k]), b = Double(h[k + 1])
        let c = Double(h[k + n]), d = Double(h[k + n + 1])
        let north = a * (1 - fx) + b * fx
        let south = c * (1 - fx) + d * fx
        return north * (1 - fz) + south * fz
    }

    public func heightAt(_ p: Vec2) -> Double { heightAt(p.x, p.z) }

    /// Rise over run.
    public func slopeAt(_ x: Double, _ z: Double) -> Double {
        let e = step * 0.5
        let dx = heightAt(x + e, z) - heightAt(x - e, z)
        let dz = heightAt(x, z + e) - heightAt(x, z - e)
        return hypot(dx, dz) / (2 * e)
    }

    /// The wider land goes on without an edge, but nobody is farther out than this, a thousand kilometres: his way there on foot
    /// would take weeks. Numbers beyond it come from a damaged save or from a finger beside the map, and no grid can hold them.
    public static let farthest = 1e6
    static func holds(_ p: Vec2) -> Bool { abs(p.x) <= farthest && abs(p.z) <= farthest }

    /// Whether there is ground to go on. Only a map without the wider land has an edge.
    public func inside(_ x: Double, _ z: Double, margin: Double = 0) -> Bool {
        if wider != nil { return Self.holds(Vec2(x, z)) }
        let r = extent / 2 - margin
        return abs(x) <= r && abs(z) <= r
    }
}
