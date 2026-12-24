// The land around the surveyed region: 61.44 km square, one height each 48 m, and no end. Made by ios/tools/mundo/relevo.mjs from known
// heights, not from a survey; ios/tools/mundo/LEIA-ME.md says how sure each part is.
import Foundation

public final class WiderField {
    public static let n = 1281, step = 48.0, size = 61440.0
    /// Half the side of the region, where its finer heights rule.
    static let inner = GalileeField.size / 2

    /// Decimetres above the lake, row-major, row 0 = north.
    let h: [Int16]
    private unowned let region: GalileeField

    public init(_ raw: Data, region: GalileeField) throws {
        let n = Self.n
        guard raw.count == n * n * 2 else { throw WorldError.badHeights("\(raw.count) bytes, expected \(n * n * 2)") }
        h = raw.withUnsafeBytes { bytes in (0..<n * n).map { Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: 2 * $0, as: Int16.self)) } }
        self.region = region
    }

    /// Beyond its edge the land goes on as its own mirror. The slopes there are level, so that no line shows, and nobody meets a wall.
    static func fold(_ v: Double) -> Double {
        let half = size / 2
        if abs(v) <= half || !v.isFinite { return v.isFinite ? v : 0 }
        let w = v + half, t = w - 2 * size * (w / (2 * size)).rounded(.down)
        return (t > size ? 2 * size - t : t) - half
    }

    private func sample(_ x: Double, _ z: Double) -> Double {
        let n = Self.n, half = Self.size / 2, gx = (Self.fold(x) + half) / Self.step, gz = (Self.fold(z) + half) / Self.step
        let i = min(n - 2, max(0, Int(gx))), j = min(n - 2, max(0, Int(gz))), fx = gx - Double(i), fz = gz - Double(j), k = j * n + i
        let north = Double(h[k]) * (1 - fx) + Double(h[k + 1]) * fx
        let south = Double(h[k + n]) * (1 - fx) + Double(h[k + n + 1]) * fx
        return (north * (1 - fz) + south * fz) / 10
    }

    /// For places outside the region.
    func heightAt(_ x: Double, _ z: Double) -> Double {
        let inner = Self.inner, step = Self.step, u = clamp(x, -inner, inner), v = clamp(z, -inner, inner), dx = abs(x - u), dz = abs(z - v), value = sample(x, z)
        if dx >= step || dz >= step { return value }
        // Meets the 24 m edge of the region at every point, also between its own posts.
        return value + (region.heightAt(u, v) - sample(u, v)) * (1 - dx / step) * (1 - dz / step)
    }

    /// Metres above the lake at every post, for the map and for the distance to the water.
    var metres: [Float] { h.map { Float(Double($0) / 10) } }
    /// As that of the region, for the map.
    public func picture() -> (side: Int, rgba: [UInt8]) { reliefPicture(metres, side: Self.n, step: Self.step) }
}
