// Geometry built when the game opens, on the CPU and testable: terrain, distant hills and the lake surface.
import Foundation

public enum Surface: Int, CaseIterable, Sendable { case ground, distant }

/// 48 bytes, twelve floats. Colour is linear.
public struct StaticVertex: Equatable, Sendable {
    public var px, py, pz, nx, ny, nz, u, v, r, g, b, surface: Float
}

public struct MeshChunk: Sendable {
    public var vertices: [StaticVertex] = []
    public var indices: [UInt32] = []
    public var center = Float3(0, 0, 0)
    public var radius: Float = 0
    public init() {}

    public mutating func updateBounds() {
        guard let first = vertices.first else { return }
        var lo = Float3(first.px, first.py, first.pz), hi = lo
        for v in vertices {
            let p = Float3(v.px, v.py, v.pz)
            lo = lo.min(p)
            hi = hi.max(p)
        }
        center = (lo + hi) / 2
        let half = (hi - lo) / 2
        radius = dot(half, half).squareRoot()
    }
}

private extension SIMD3 where Scalar == Float {
    func min(_ o: Self) -> Self { Self(Swift.min(x, o.x), Swift.min(y, o.y), Swift.min(z, o.z)) }
    func max(_ o: Self) -> Self { Self(Swift.max(x, o.x), Swift.max(y, o.y), Swift.max(z, o.z)) }
}

public func linearColor(_ hex: UInt32) -> Float3 {
    func channel(_ shift: UInt32) -> Float {
        let v = Float((hex >> shift) & 255) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    return Float3(channel(16), channel(8), channel(0))
}

private func blend(_ a: Float3, _ b: Float3, _ t: Double) -> Float3 { a + (b - a) * Float(clamp(t)) }

private func noise(_ x: Double, _ z: Double) -> Double {
    func hash(_ x: Double, _ z: Double) -> Double {
        let n = sin(x * 127.1 + z * 311.7) * 43758.5453
        return n - floor(n)
    }
    let ix = floor(x), iz = floor(z)
    let u = ease(x - ix), v = ease(z - iz)
    return mix(mix(hash(ix, iz), hash(ix + 1, iz), u), mix(hash(ix, iz + 1), hash(ix + 1, iz + 1), u), v)
}

public enum WorldMeshes {
    private static let sand = linearColor(0xcdb68c), wetSand = linearColor(0x8d7b5e), grass = linearColor(0x8b8a52)
    private static let dry = linearColor(0xb3a06c), rock = linearColor(0x5a5048), bed = linearColor(0x6f6550)

    static func groundColor(_ y: Double, slope: Double, x: Double, z: Double) -> Float3 {
        let n = noise(x * 0.02, z * 0.02), n2 = noise(x * 0.11 + 7, z * 0.11)
        var c: Float3
        if y < -0.05 { c = blend(wetSand, bed, -y / 2) }
        else if y < 1.1 { c = blend(wetSand, sand, y / 0.5) }
        else {
            c = blend(sand, dry, (y - 1.1) / 2.5)
            c = blend(c, grass, clamp((y - 3) / 6) * (0.35 + 0.55 * n))
        }
        c = blend(c, rock, clamp((slope - 0.18) / 0.25) * 0.85 + (n2 > 0.78 ? 0.25 : 0))
        return c * Float(0.92 + 0.16 * n2)
    }

    /// Triangles a,c,b and c,d,b, the ones renderedGroundHeight() walks on. Chunks of 32 cells.
    public static func ground(_ t: Terrain) -> [MeshChunk] {
        var chunks: [MeshChunk] = []
        let cells = 32
        for cz in stride(from: 0, to: t.n - 1, by: cells) {
            for cx in stride(from: 0, to: t.n - 1, by: cells) {
                let w = min(cells, t.n - 1 - cx), d = min(cells, t.n - 1 - cz)
                var chunk = MeshChunk()
                for j in 0...d {
                    for i in 0...w {
                        let x = Double(cx + i) * t.step - t.size / 2, z = Double(cz + j) * t.step - t.size / 2
                        let y = Double(t.h[(cz + j) * t.n + cx + i])
                        let e = t.step
                        let nx = t.heightAt(x - e, z) - t.heightAt(x + e, z), nz = t.heightAt(x, z - e) - t.heightAt(x, z + e)
                        let normal = normalized(Float3(Float(nx), Float(2 * e), Float(nz)))
                        let c = groundColor(y, slope: t.slopeAt(x, z), x: x, z: z)
                        chunk.vertices.append(StaticVertex(px: Float(x), py: Float(y), pz: Float(z), nx: normal.x, ny: normal.y, nz: normal.z,
                                                           u: Float(x / 3.6), v: Float(z / 3.6), r: c.x, g: c.y, b: c.z,
                                                           surface: Float(Surface.ground.rawValue)))
                    }
                }
                appendGrid(&chunk.indices, columns: w, rows: d)
                chunk.updateBounds()
                chunks.append(chunk)
            }
        }
        return chunks
    }

    private static func appendGrid(_ indices: inout [UInt32], columns w: Int, rows d: Int) {
        for j in 0..<d {
            for i in 0..<w {
                let a = UInt32(j * (w + 1) + i), b = a + 1, c = a + UInt32(w + 1), e = c + 1
                indices += [a, c, b, c, e, b]
            }
        }
    }

    /// The 30 km of hills around. The shader drops the part covered by the surveyed square.
    public static func distant(_ decimetres: [Int16], n: Int, size: Double) -> MeshChunk {
        var chunk = MeshChunk()
        let step = size / Double(n - 1)
        func h(_ i: Int, _ j: Int) -> Double { Double(decimetres[min(n - 1, max(0, j)) * n + min(n - 1, max(0, i))]) / 10 }
        for j in 0..<n {
            for i in 0..<n {
                let x = Double(i) * step - size / 2, z = Double(j) * step - size / 2, y = h(i, j)
                let nx = h(i - 1, j) - h(i + 1, j), nz = h(i, j - 1) - h(i, j + 1)
                let normal = normalized(Float3(Float(nx), Float(2 * step), Float(nz)))
                let c = groundColor(max(y, -2), slope: hypot(nx, nz) / (2 * step), x: x, z: z)
                chunk.vertices.append(StaticVertex(px: Float(x), py: Float(y - 0.3), pz: Float(z), nx: normal.x, ny: normal.y, nz: normal.z,
                                                   u: Float(x / 40), v: Float(z / 40), r: c.x, g: c.y, b: c.z,
                                                   surface: Float(Surface.distant.rawValue)))
            }
        }
        appendGrid(&chunk.indices, columns: n - 1, rows: n - 1)
        chunk.updateBounds()
        return chunk
    }

    /// Rings around the viewer, dense nearby and 16 km wide. x and z only; the shader adds the waves.
    public static func lake(rings: Int = 88, sides: Int = 128) -> (points: [SIMD2<Float>], indices: [UInt32]) {
        var points = [SIMD2<Float>(0, 0)]
        for k in 1...rings {
            let u = Double(k) / Double(rings)
            let r = 0.35 * Double(k) + 16000 * pow(u, 9)
            for i in 0..<sides {
                let a = 2 * Double.pi * Double(i) / Double(sides)
                points.append(SIMD2(Float(r * cos(a)), Float(r * sin(a))))
            }
        }
        var indices: [UInt32] = []
        let s = UInt32(sides)
        for i in 0..<s { indices += [0, 1 + (i + 1) % s, 1 + i] }
        for k in 0..<UInt32(rings - 1) {
            for i in 0..<s {
                let j = (i + 1) % s
                let a = 1 + k * s + i, b = 1 + k * s + j, c = a + s, d = b + s
                indices += [a, b, c, b, d, c]
            }
        }
        return (points, indices)
    }
}

/// Analytic swell of src/lake-surface.ts, damped near the shore. Metres above the lake datum.
public func lakeElevation(_ x: Double, _ z: Double, time t: Double, depth: Double) -> Double {
    let swell = 0.028 * sin(0.54 * x + 0.21 * z - 1.1 * t) + 0.017 * sin(-0.29 * x + 0.41 * z - 0.77 * t)
    return swell * (0.39 + 0.61 * ease((depth + 0.08) / 0.163))
}

/// Beaten earth along the walking routes and the district streets, 0.75 m per texel.
public struct PathMask: Sendable {
    public static let pixels = 1024
    public static let metres = 768.0
    /// North-west corner.
    public let x0 = -480.0, z0 = -170.0
    public private(set) var texels = [UInt8](repeating: 0, count: pixels * pixels)

    public init(_ routes: [Segment]) {
        let n = Self.pixels, scale = Self.metres / Double(n)
        for s in routes + districtStreets {
            let reach = s.r + 2.6
            let i0 = max(0, Int((min(s.ax, s.bx) - reach - x0) / scale)), i1 = min(n - 1, Int((max(s.ax, s.bx) + reach - x0) / scale))
            let j0 = max(0, Int((min(s.az, s.bz) - reach - z0) / scale)), j1 = min(n - 1, Int((max(s.az, s.bz) + reach - z0) / scale))
            guard i0 <= i1, j0 <= j1 else { continue }
            for j in j0...j1 {
                for i in i0...i1 {
                    let x = x0 + (Double(i) + 0.5) * scale, z = z0 + (Double(j) + 0.5) * scale
                    let edge = distanceToSegment(x, z, s) + 1.3 * (noise(x * 0.45, z * 0.45) - 0.5)
                    let v = UInt8(255 * (1 - ease((edge - s.r) / 1.7)))
                    texels[j * n + i] = max(texels[j * n + i], v)
                }
            }
        }
    }

    public func contains(_ x: Double, _ z: Double) -> Bool { x > x0 && z > z0 && x < x0 + Self.metres && z < z0 + Self.metres }
    public func value(_ x: Double, _ z: Double) -> Double {
        guard contains(x, z) else { return 0 }
        let scale = Self.metres / Double(Self.pixels)
        return Double(texels[Int((z - z0) / scale) * Self.pixels + Int((x - x0) / scale)]) / 255
    }
}
