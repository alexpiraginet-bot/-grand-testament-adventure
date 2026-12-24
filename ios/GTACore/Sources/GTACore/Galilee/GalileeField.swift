// Heights of the open region: port of src/galilee-field.ts. 30.7 km square, one height each 24 m, in decimetres.
import Foundation

/// `public/world/galilee-r17.bin`, decoded once and kept whole. Everything that walks or is drawn asks this field through
/// `Terrain`, so no further file is read during a journey.
public final class GalileeField {
    public static let n = 1281, step = 24.0, size = 30720.0
    /// Half the side of the village square, where the finer heights of `Terrain` rule.
    static let inner = 1536.0

    /// Metres, row-major, row 0 = north.
    public let h: [Float]

    /// The relief for the map as rows of RGBA, one pixel for each square of the grid: `galileeRaster` of src/galilee-atlas.ts.
    public func picture() -> (side: Int, rgba: [UInt8]) { reliefPicture(h, side: Self.n, step: Self.step) }

    private unowned let core: Terrain

    /// The size of the file is the only check: the app ships it, so the digest of the web version is not repeated.
    public init(_ raw: Data, core: Terrain) throws {
        let n = Self.n
        guard raw.count == n * n * 2 else { throw WorldError.badHeights("\(raw.count) bytes, expected \(n * n * 2)") }
        guard core.size == 2 * Self.inner, core.step == Self.step / 2, core.n == 257 else { throw WorldError.badHeights("village grid") }
        var values = [Float](repeating: 0, count: n * n)
        raw.withUnsafeBytes { bytes in
            for i in 0..<values.count {
                let v = Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: 2 * i, as: Int16.self))
                values[i] = Float(Double(v) / 10)
            }
        }
        // The vertices shared with the village keep its centimetres, corners included.
        let start = Int((Self.size / 2 - Self.inner) / Self.step)
        for j in stride(from: 0, to: core.n, by: 2) {
            let row = (start + j / 2) * n + start
            for i in stride(from: 0, to: core.n, by: 2) { values[row + i / 2] = core.h[j * core.n + i] }
        }
        h = values
        self.core = core
    }

    private func sample(_ x: Double, _ z: Double) -> Double {
        let n = Self.n, last = Double(n - 1), half = Self.size / 2
        let gx = min(last, max(0, (x + half) / Self.step)), gz = min(last, max(0, (z + half) / Self.step))
        let i = min(n - 2, Int(gx)), j = min(n - 2, Int(gz))
        let fx = gx - Double(i), fz = gz - Double(j), k = j * n + i
        let a = Double(h[k]), b = Double(h[k + 1]), c = Double(h[k + n]), d = Double(h[k + n + 1])
        let north = a * (1 - fx) + b * fx
        let south = c * (1 - fx) + d * fx
        return north * (1 - fz) + south * fz
    }

    public func heightAt(_ x: Double, _ z: Double) -> Double {
        let inner = Self.inner, step = Self.step
        let dx = max(0, abs(x) - inner), dz = max(0, abs(z) - inner)
        if dx == 0 && dz == 0 { return core.heightAt(x, z) }
        let value = sample(x, z)
        if dx >= step || dz >= step { return value }
        // Meets the 12 m edge of the village at every point, also between the vertices of the coarser grid.
        let u = clamp(x, -inner, inner), v = clamp(z, -inner, inner)
        let residual = core.heightAt(u, v) - sample(u, v)
        return value + residual * (1 - dx / step) * (1 - dz / step)
    }
}

/// One pixel for each square of a grid of `n` by `n` heights.
func reliefPicture(_ h: [Float], side n: Int, step: Double) -> (side: Int, rgba: [UInt8]) {
    let side = n - 1
    var out = [UInt8](repeating: 255, count: side * side * 4)
    // The way a clamped array of the browser rounds: to the nearest, halves to even.
    func byte(_ v: Double) -> UInt8 { UInt8(clamp(v, 0, 255).rounded(.toNearestOrEven)) }
    for j in 0..<side {
        for i in 0..<side {
            let k = j * n + i, at = (j * side + i) * 4
            let a = Double(h[k]), b = Double(h[k + 1]), c = Double(h[k + n]), d = Double(h[k + n + 1])
            let y = 0.25 * (a + b + c + d)
            let east = (b - a + d - c) / step * 0.5, south = (c - a + d - b) / step * 0.5
            let sun = 134 * (0.59 * east + 0.65 * south) / (1 + east * east + south * south).squareRoot()
            let shade = max(-67, min(42, sun)), low = min(a, b, c, d), high = max(a, b, c, d)
            if y >= 0 {
                let slope = min(1, y / 560), line: Double = (low / 50).rounded(.down) != (high / 50).rounded(.down) ? 10 : 0
                let v = shade - line
                out[at] = byte(229 - 51 * slope + v)
                out[at + 1] = byte(207 - 53 * slope + v)
                out[at + 2] = byte(165 - 54 * slope + v)
            } else {
                let shallows = max(0, 1 + y / 11), edge: Double = high >= 0 ? 26 : 0
                let u = shade * 0.35 + edge
                out[at] = byte(48 + 65 * shallows + u)
                out[at + 1] = byte(102 + 51 * shallows + u)
                out[at + 2] = byte(105 + 39 * shallows + u)
            }
        }
    }
    return (side, out)
}
