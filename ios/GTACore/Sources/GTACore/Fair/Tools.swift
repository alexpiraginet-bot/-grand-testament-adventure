// What the people at work hold in the right hand: a sickle, a short hoe or a mallet. Small meshes with the colour in their vertices,
// drawn as the baskets are. Not in the web version.
import Foundation

public enum Tool: Int, CaseIterable, Sendable {
    case sickle, hoe, mallet

    private var period: Double { self == .mallet ? 1.15 : self == .hoe ? 1.7 : 2.1 }
    /// How many strokes have landed until then.
    func landed(_ time: Double) -> Int { Int((time / period + (self == .sickle ? 0.5 : 0.21)).rounded(.down)) }
    /// What is heard, how loud beside him, and from how far.
    var sound: (kind: Foley, gain: Double, rate: Double, range: Double) {
        switch self {
        case .sickle: return (.straw, 0.1, 1.25, 11)
        case .hoe: return (.dirt, 0.2, 0.78, 13)
        case .mallet: return (.wood, 0.3, 1.18, 26)
        }
    }

    /// One stroke: 0 at rest and 1 with the hand raised, slowly up and quickly down.
    func stroke(_ time: Double) -> Double {
        let u = time / period - (time / period).rounded(.down)
        return self == .sickle ? 0.5 - 0.5 * cos(2 * .pi * u) : smoothstep(u, 0, 0.56) * (1 - smoothstep(u, 0.64, 0.8))
    }
}

/// In metres. The fist is at the origin; the handle runs along z, forwards on the side of the thumb; the fingers point to −y and the
/// palm looks to +x.
public struct ToolMesh: Sendable {
    public private(set) var positions: [Float3] = []
    public private(set) var normals: [Float3] = []
    /// Linear.
    public private(set) var colors: [Float3] = []
    public private(set) var indices: [UInt32] = []

    public init(_ tool: Tool) {
        let wood = linearColor(0x9A7850), dark = linearColor(0x6E5236), iron = linearColor(0x55524E), edge = linearColor(0x9C988F)
        switch tool {
        case .sickle:
            tube([Float3(0, 0, -0.062), Float3(0, 0, -0.02), Float3(0, 0, 0.066)], [0.0165, 0.0135, 0.0145], wood)
            // The blade goes on from the handle and closes towards the reaper.
            var spine: [Float3] = [], inner: [Float3] = []
            for i in 0...9 {
                let t = Float(i) / 9, a = -0.55 + 3.0 * t, r: Float = 0.128, wide = 0.03 * (1 - t * t * 0.94)
                let c = Float3(0.105, 0, 0.142)
                let out = Float3(-cos(a), 0, sin(a))
                spine.append(c + out * r)
                inner.append(c + out * (r - wide))
            }
            blade(spine, inner, 0.0022, iron, edge)
        case .hoe:
            tube([Float3(0, 0, -0.12), Float3(0, 0, 0.1), Float3(0, 0, 0.36)], [0.0155, 0.0145, 0.0165], wood)
            tube([Float3(0, 0.034, 0.336), Float3(0, -0.03, 0.334)], [0.026, 0.023], iron)
            blade([Float3(-0.03, -0.02, 0.334), Float3(0.03, -0.02, 0.334)], [Float3(-0.055, -0.15, 0.292), Float3(0.055, -0.15, 0.292)], 0.0035, iron, edge)
        case .mallet:
            tube([Float3(0, 0, -0.07), Float3(0, 0, 0.05), Float3(0, 0, 0.2)], [0.0155, 0.0135, 0.0145], wood)
            tube([Float3(0, 0.074, 0.196), Float3(0, 0.06, 0.196), Float3(0, -0.06, 0.196), Float3(0, -0.074, 0.196)], [0.036, 0.043, 0.043, 0.037], dark)
        }
    }

    private mutating func triangle(_ a: Float3, _ b: Float3, _ c: Float3, _ colour: (Float3, Float3, Float3), smooth: (Float3, Float3, Float3)? = nil) {
        let flat = normalized(cross(b - a, c - a)), n = smooth ?? (flat, flat, flat), first = UInt32(positions.count)
        positions += [a, b, c]
        normals += [n.0, n.1, n.2]
        colors += [colour.0, colour.1, colour.2]
        indices += [first, first + 1, first + 2]
    }

    /// Six-sided, with closed ends. `line` is straight.
    private mutating func tube(_ line: [Float3], _ radius: [Float], _ colour: Float3) {
        let along = normalized(line[line.count - 1] - line[0])
        let u = normalized(cross(along, abs(along.x) > 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0))), v = cross(along, u)
        func side(_ k: Int) -> Float3 { let a = Float(k) / 6 * 2 * .pi; return u * cos(a) + v * sin(a) }
        for k in 0..<6 {
            let p = side(k), q = side(k + 1)
            for i in 1..<line.count {
                let a = line[i - 1] + p * radius[i - 1], b = line[i - 1] + q * radius[i - 1], c = line[i] + q * radius[i], d = line[i] + p * radius[i]
                triangle(a, b, c, (colour, colour, colour), smooth: (p, q, q))
                triangle(a, c, d, (colour, colour, colour), smooth: (p, q, p))
            }
            let last = line.count - 1
            triangle(line[0], line[0] + q * radius[0], line[0] + p * radius[0], (colour, colour, colour))
            triangle(line[last], line[last] + p * radius[last], line[last] + q * radius[last], (colour, colour, colour))
        }
    }

    /// A strip between a thick back and a sharp edge, seen from both sides.
    private mutating func blade(_ back: [Float3], _ sharp: [Float3], _ half: Float, _ colour: Float3, _ bright: Float3) {
        for i in 1..<back.count {
            let up = normalized(cross(back[i] - back[i - 1], sharp[i] - back[i])) * half
            for s in [Float(1), -1] {
                let a = back[i - 1] + up * s, b = back[i] + up * s, c = sharp[i], d = sharp[i - 1]
                if s > 0 {
                    triangle(a, b, c, (colour, colour, bright)); triangle(a, c, d, (colour, bright, bright))
                } else {
                    triangle(b, a, c, (colour, colour, bright)); triangle(c, a, d, (bright, colour, bright))
                }
            }
            triangle(back[i] + up, back[i - 1] + up, back[i - 1] - up, (colour, colour, colour))
            triangle(back[i] + up, back[i - 1] - up, back[i] - up, (colour, colour, colour))
        }
    }
}
