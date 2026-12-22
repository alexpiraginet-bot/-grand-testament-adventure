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

/// Rings that open where a foot or a hand touches the water: the last four.
public struct LakeContacts: Sendable {
    public static let life = 1.16
    /// x, z, time of the touch and strength.
    public private(set) var rings = [Float4](repeating: Float4(0, 0, -10, 0), count: 4)
    private var next = 0, last = Vec2(0, 0), lastTime = -10.0, lastStroke = 0.0

    public init() {}

    public mutating func strike(_ x: Double, _ z: Double, strength: Double, time: Double) {
        guard strength > 0 else { return }
        rings[next] = Float4(Float(x), Float(z), Float(time), Float(min(1, strength)))
        next = (next + 1) % rings.count
    }

    /// Someone who wades leaves a ring at each step.
    public mutating func wade(_ p: Vec2, speed: Double, ground: Double, time: Double) {
        guard speed > 0.13, time - lastTime >= 0.16, ground < 0, ground >= -0.56 else { return }
        if time - lastTime < 0.72 && hypot(p.x - last.x, p.z - last.z) < 0.38 { return }
        strike(p.x, p.z, strength: 0.32 + speed * 0.29, time: time)
        (last, lastTime) = (p, time)
    }

    /// Both hands touch before the arms are fully stretched, both feet at the end of the kick. `stroke` in radians.
    public mutating func swim(_ p: Vec2, heading: Double, stroke: Double, speed: Double, swimming: Bool, entry: Double, time: Double) {
        let phase = stroke / (2 * .pi) - (stroke / (2 * .pi)).rounded(.down), before = lastStroke
        lastStroke = phase
        if entry > 0 { strike(p.x, p.z, strength: 0.1 + 0.9 * entry, time: time) }
        guard swimming else { return }
        let travel = phase - before - (phase - before).rounded(.down)
        func crossed(_ at: Double) -> Bool { travel < 0.72 && phase - at - (phase - at).rounded(.down) < travel }
        func pair(ahead: Double, aside: Double, _ strength: Double) {
            for side in [-aside, aside] {
                strike(p.x + sin(heading) * ahead + cos(heading) * side, p.z - cos(heading) * ahead + sin(heading) * side, strength: strength, time: time)
            }
        }
        if crossed(0.22) { pair(ahead: 0.62, aside: 0.34, 0.52) }
        if crossed(0.75) && speed > 0.08 { pair(ahead: -0.78, aside: 0.17, 0.4) }
    }
}

/// Is there water close enough for its reflection to be seen? Searched once per 12 m square, not per frame.
public final class LakeShore {
    public static let range = 144.0
    private let terrain: Terrain
    private var cell: (Int, Int)?, wet = false

    public init(_ terrain: Terrain) { self.terrain = terrain }

    public func near(_ x: Double, _ z: Double) -> Bool {
        let step = terrain.step, margin = Self.range + 2.0.squareRoot() * step * 1.5, cells = Int((margin / step).rounded(.up))
        let cx = Int((x / step).rounded()), cz = Int((z / step).rounded())
        if let cell, cell == (cx, cz) { return wet }
        cell = (cx, cz)
        wet = false
        search: for r in 0...cells {
            for j in -r...r {
                // Only the border of each square, from the middle outwards.
                for i in stride(from: -r, through: r, by: abs(j) == r ? 1 : max(1, 2 * r)) where Double(i * i + j * j) * step * step <= margin * margin {
                    if terrain.heightAt(Double(cx + i) * step, Double(cz + j) * step) <= 0 { wet = true; break search }
                }
            }
        }
        return wet
    }
}
