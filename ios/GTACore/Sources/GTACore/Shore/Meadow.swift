// Where the spring grass grows, as `meadowAt` of Shaders.metal decides it: the ear needs the same answer as the eye.
import Foundation

public struct Meadow {
    private let terrain: Terrain
    /// Metres to the water for every height of the square and of the region around it.
    public let near: [Float], far: [Float]
    /// How bare the ground is trodden at a place, from 0 to 1.
    private let trodden: (Vec2) -> Double

    public init(_ terrain: Terrain, trodden: @escaping (Vec2) -> Double) {
        self.terrain = terrain
        self.trodden = trodden
        near = metresInland(terrain.h, side: terrain.n, step: terrain.step)
        far = terrain.region.map { metresInland($0.h, side: GalileeField.n, step: GalileeField.size / Double(GalileeField.n - 1)) } ?? []
    }

    /// Metres to the lake.
    public func inland(_ p: Vec2) -> Double {
        let outside = max(abs(p.x), abs(p.z)) > terrain.size / 2 && !far.isEmpty
        let list = outside ? far : near, n = outside ? GalileeField.n : terrain.n
        let size = outside ? GalileeField.size : terrain.size, step = outside ? size / Double(n - 1) : terrain.step
        let u = min(Double(n) - 1.0001, max(0, (p.x + size / 2) / step)), v = min(Double(n) - 1.0001, max(0, (p.z + size / 2) / step))
        let i = Int(u), j = Int(v), k = j * n + i, fx = u - Double(i), fz = v - Double(j)
        let north = mix(Double(list[k]), Double(list[k + 1]), fx)
        let south = mix(Double(list[k + n]), Double(list[k + n + 1]), fx)
        return mix(north, south, fz)
    }

    /// From 0, bare, to 1, all grown over.
    public func grown(_ p: Vec2) -> Double {
        let y = terrain.heightAt(p), water = inland(p)
        guard y > 0, water > 9 else { return 0 }
        let slope = terrain.slopeAt(p.x, p.z), steep = 1 - 1 / (1 + slope * slope).squareRoot()
        let broad = Self.noise(p, 0.0137, 7) * 0.48, patches = Self.noise(p, 0.057, 41) * 0.32
        let drift = broad + patches + Self.noise(p, 0.26, 13) * 0.2
        let rich = smooth(0.27, 0.56, drift + 0.05 * smooth(2, 30, y)), shore = smooth(13, 34, water + (drift - 0.5) * 22)
        return rich * shore * (1 - smooth(0.05, 0.24, steep)) * (1 - smooth(0.03, 0.5, trodden(p)))
    }

    private func smooth(_ lo: Double, _ hi: Double, _ t: Double) -> Double { ease((t - lo) / (hi - lo)) }

    /// The noise of the shader, with its numbers of 32 bits.
    static func noise(_ p: Vec2, _ scale: Float, _ shift: Float) -> Double {
        let x = Float(p.x) * scale + shift, z = Float(p.z) * scale + shift
        let i = x.rounded(.down), j = z.rounded(.down)
        let s = x - i, t = z - j
        let u = s * s * (3 - 2 * s), v = t * t * (3 - 2 * t)
        let a = hash(i, j), b = hash(i + 1, j), c = hash(i, j + 1), d = hash(i + 1, j + 1)
        let north = a + (b - a) * u, south = c + (d - c) * u
        return Double(north + (south - north) * v)
    }

    private static func hash(_ x: Float, _ z: Float) -> Float {
        func fract(_ v: Float) -> Float { v - v.rounded(.down) }
        var a = fract(x * 0.1031), b = fract(z * 0.1031), c = a
        let sum = a * (b + 33.33) + b * (c + 33.33) + c * (a + 33.33)
        a += sum; b += sum; c += sum
        return fract((a + b) * c)
    }
}
