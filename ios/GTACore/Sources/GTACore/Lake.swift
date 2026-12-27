// Port of the parts of src/lake-surface.ts and src/lake-ripple-depth.ts that run on the CPU.
import Foundation

public enum LakeWaves {
    public static let size = 256

    /// RGBA8: a periodic normal with more energy along the wind, and four scales of turbulence in alpha.
    public static func texels() -> [UInt8] {
        let n = size, side = Double(n)
        let waves: [(Double, Double, Double, Double)] = [
            (2, 1, 0.5, 0.1), (5, 2, 0.25, 1.8), (9, 4, 0.12, 2.6), (15, 7, 0.06, 0.5), (7, -2, 0.14, 4.1), (21, -4, 0.04, 2.2), (35, 14, 0.02, 5.7),
            (-8, 11, 0.057, 2.2), (11, -14, 0.038, 3.1), (21, 19, 0.016, 1.3), (-27, 13, 0.018, 0.8), (-19, 32, 0.013, 3.9), (32, 9, 0.015, 0.2),
            (45, 29, 0.009, 1.3), (-31, 26, 0.01, 0.5),
        ]
        func byte(_ v: Double) -> UInt8 { UInt8(max(0, min(255, (v * 255 + 0.5).rounded(.down)))) }
        var data = [UInt8](repeating: 0, count: n * n * 4)
        // Each wave repeats along its phase, so one row of cosines serves the whole picture.
        for y in 0..<n {
            for x in 0..<n {
                var nx = 0.0, ny = 0.0
                for (kx, ky, a, phase) in waves {
                    let v = cos((Double(x) * kx + Double(y) * ky) * .pi * 2 / side + phase) * a * 0.065
                    nx -= v * kx
                    ny -= v * ky
                }
                let l = (nx * nx + ny * ny + 1).squareRoot(), i = (y * n + x) * 4
                data[i] = byte(nx / l * 0.5 + 0.5)
                data[i + 1] = byte(ny / l * 0.5 + 0.5)
                data[i + 2] = byte(1 / l * 0.5 + 0.5)
            }
        }
        var random = SeededRandom(1161), rough = [Float](repeating: 0, count: n * n)
        for (count, amp) in [(4, 0.42), (11, 0.31), (29, 0.19), (79, 0.08)] {
            let samples = (0..<count * count).map { _ in Double(Float(random.next())) }
            for j in 0..<n {
                let y = Double(j * count) / side, row = Int(y), v = y - Double(row), b = v * v * (3 - 2 * v)
                let ia = row * count, ib = ((row + 1) % count) * count
                for i in 0..<n {
                    let x = Double(i * count) / side, k = Int(x), l = (k + 1) % count, u = x - Double(k), a = u * u * (3 - 2 * u)
                    let first = samples[ia + k] * (1 - a) + samples[ia + l] * a, last = samples[ib + k] * (1 - a) + samples[ib + l] * a
                    rough[i + j * n] = Float(Double(rough[i + j * n]) + amp * (first * (1 - b) + last * b))
                }
            }
        }
        for i in rough.indices { data[i * 4 + 3] = byte(Double(rough[i])) }
        return data
    }
}

/// Rings that open where a foot, a hand or a stone touches the water: the last four.
public struct LakeContacts: Sendable {
    public static let life = 1.16
    /// x, z, time of the touch and strength.
    public private(set) var rings = [Float4](repeating: Float4(0, 0, -10, 0), count: 4)
    private var next = 0

    public init() {}

    public mutating func strike(_ x: Double, _ z: Double, strength: Double, time: Double) {
        guard (x + z + strength + time).isFinite, strength > 0 else { return }
        rings[next] = Float4(Float(x), Float(z), Float(time), Float(min(1, strength)))
        next = (next + 1) % rings.count
    }
}

/// Is there water close enough for its reflection to be seen, and does it show? Searched once per 12 m square, not per frame.
public final class LakeShore {
    public static let range = 144.0
    /// The sand shines up to this height over the water.
    private static let damp: Float = 0.05
    private let terrain: Terrain
    private var cell: (Int, Int)?, wet = false
    /// The squares that hold water, or would in a storm, each with its lowest ground. The nearest first, and cut into nine where a room may stand among them.
    private var squares: [(at: Bulk, low: Float)] = []

    public init(_ terrain: Terrain) { self.terrain = terrain }

    public func near(_ x: Double, _ z: Double) -> Bool {
        search(x, z)
        return wet
    }

    /// Whether any water or wet sand is in the picture and not behind walls. The waves leave the plane by `rough` metres.
    public func shows(from x: Double, _ z: Double, rough: Float, _ isSeen: (Bulk) -> Bool) -> Bool {
        let top = rough + Self.damp
        return near(x, z) && squares.contains { $0.low <= top && isSeen(Bulk($0.at.center, half: $0.at.half + Float3(0, top, 0))) }
    }

    private func search(_ x: Double, _ z: Double) {
        let step = terrain.step, margin = Self.range + 2.0.squareRoot() * step * 1.5, n = Int((margin / step).rounded(.up))
        let cx = Int((x / step).rounded()), cz = Int((z / step).rounded())
        if let cell, cell == (cx, cz) { return }
        (cell, wet, squares) = ((cx, cz), false, [])
        func add(_ x: Double, _ z: Double, _ side: Double) -> Bool {
            let low = [(0, 0), (side, 0), (0, side), (side, side)].map { terrain.heightAt(x + $0.0, z + $0.1) }.min()!, half = Float(side / 2)
            guard low < 0.6 else { return false }
            squares.append((Bulk(Float3(Float(x) + half, 0, Float(z) + half), half: Float3(half, 0, half)), Float(low)))
            return low <= 0
        }
        for r in 0...n {
            for j in -r - 1...r {
                for i in stride(from: -r - 1, through: r, by: j == -r - 1 || j == r ? 1 : 2 * r + 1) where hypot(Double(i) + 0.5, Double(j) + 0.5) * step <= margin {
                    let parts = r < 2 ? 3 : 1, side = step / Double(parts)
                    for k in 0..<parts * parts where add(Double(cx + i) * step + Double(k % parts) * side, Double(cz + j) * step + Double(k / parts) * side, side) { wet = true }
                }
            }
        }
    }
}
