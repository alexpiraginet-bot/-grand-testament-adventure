// The bread in his hands while he blesses it and breaks it: a flat round loaf that comes apart in two halves, each on its palm.
// Built here and drawn as the baskets of the street are. Not in the web version.
import Foundation

/// Half of a loaf, in metres. The broken edge runs along z through the origin, the crust goes to +x and the underside lies at
/// y = 0. The other half is the same one, turned halfway around: the two edges fit.
public struct LoafMesh: Sendable {
    public static let radius: Float = 0.094
    public private(set) var positions: [Float3] = []
    public private(set) var normals: [Float3] = []
    /// Linear.
    public private(set) var colors: [Float3] = []
    public private(set) var indices: [UInt32] = []

    private static let sides = 22, rings = 9
    private static let flour = linearColor(0xDDB982), toast = linearColor(0xB07A40), scorch = linearColor(0x6B4122), crumb = linearColor(0xEBD6AC)

    public init() {
        let n = Self.sides, r = Self.rings
        // From the middle of the top over the edge to the middle of the underside.
        skin(rows: r + 4) { row, side in
            let a = (Float(side) / Float(n) - 0.5) * .pi
            switch row {
            case r + 1: return (Self.rim(a, 0.985, 0.0062), Self.toast)
            case r + 2: return (Self.rim(a, 0.9, 0), Self.scorch)
            case r + 3: return (Self.rim(a, 0.5, 0), Self.toast)
            case r + 4: return (Self.rim(a, 0, 0), Self.toast)
            default:
                let f = Float(row) / Float(r), p = Self.rim(a, f, 0), bubble = Self.bubble(p.x, p.z)
                let brown = max(0, min(1, bubble * 0.9 + (f > 0.86 ? 0.45 : 0)))
                return (Float3(p.x, Self.height(f, p.x, p.z), p.z), Self.flour + (Self.toast - Self.flour) * brown + (Self.scorch - Self.toast) * max(0, bubble - 0.72))
            }
        }
        inside()
    }

    /// Odd in z, so that the same edge fits itself after half a turn.
    private static func tear(_ z: Float) -> Float { 0.0042 * sin(z * 96) + 0.0024 * sin(z * 251) }
    private static func rim(_ a: Float, _ f: Float, _ y: Float) -> Float3 {
        let uneven = radius * (1 + 0.022 * sin(a * 4 + 0.7) + 0.012 * sin(a * 9))
        let x = uneven * f * cos(a), z = radius * f * sin(a)
        return Float3(x + tear(z) * max(0, 1 - x / 0.03), y, z)
    }
    private static func bubble(_ x: Float, _ z: Float) -> Float { max(0, sin(x * 118 + 1.1) * sin(z * 104 + 0.4) + 0.35 * sin(x * 223) * sin(z * 207)) }
    private static func height(_ f: Float, _ x: Float, _ z: Float) -> Float { 0.0225 - 0.0125 * f * f * f * f + 0.0034 * bubble(x, z) * (1 - f * f * f) }

    private mutating func skin(rows: Int, _ at: (Int, Int) -> (Float3, Float3)) {
        let n = Self.sides + 1
        for row in 0...rows { for side in 0..<n { let (p, c) = at(row, side); positions.append(p); normals.append(Float3(0, 0, 0)); colors.append(c) } }
        for row in 0..<rows {
            for side in 0..<(n - 1) {
                let a = UInt32(row * n + side), b = a + 1, c = a + UInt32(n), d = c + 1
                indices += [a, b, d, a, d, c]
            }
        }
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[i]), b = Int(indices[i + 1]), c = Int(indices[i + 2])
            let out = cross(positions[b] - positions[a], positions[c] - positions[a])
            normals[a] += out; normals[b] += out; normals[c] += out
        }
        for i in normals.indices { normals[i] = normalized(normals[i]) }
        // The middle of the top and of the underside is one place with many vertices.
        for side in 0..<n { normals[side] = Float3(0, 1, 0); normals[rows * n + side] = Float3(0, -1, 0) }
    }

    /// The soft bread where it was torn.
    private mutating func inside() {
        let parts = 26
        func edge(_ i: Int, up: Float) -> Float3 {
            let z = (Float(i) / Float(parts) * 2 - 1) * Self.radius * 0.985, f = abs(z) / Self.radius, x = Self.tear(z)
            return Float3(x - 0.0016 * sin(up * 3 + Float(i) * 2.4), Self.height(f, x, z) * up * 0.93, z)
        }
        for i in 0..<parts {
            for (low, high) in [(Float(0), Float(0.55)), (0.55, 1)] {
                let a = edge(i, up: low), b = edge(i + 1, up: low), c = edge(i + 1, up: high), d = edge(i, up: high)
                for (p, q, s) in [(a, b, c), (a, c, d)] {
                    let out = normalized(cross(q - p, s - p)), first = UInt32(positions.count)
                    positions += [p, q, s]
                    normals += [out, out, out]
                    colors += [p, q, s].map { Self.crumb * (0.8 + 0.2 * sin($0.z * 420 + $0.y * 300)) }
                    indices += [first, first + 1, first + 2]
                }
            }
        }
    }
}

extension GameSimulation {
    /// From `LoafMesh` to the world, for each half that he has in his hands. It comes out of the fold of his mantle with his right hand, and
    /// both hold it. When he has broken it half of it is in each. The pieces of the others lie in their own hands.
    public var breadInHands: [Mat4] {
        if let loaf = gestures.loafInHands { return halves(loaf.hold, left: loaf.left, right: loaf.right) + gestures.pieces }
        guard care.hasBread, let hold = care.pose(hero, y: motion.y), hold.gesture == .breakBread else { return gestures.pieces }
        return halves(hold)
    }

    /// `left` and `right`: how much of each half is left.
    private func halves(_ hold: CareHold, left: Double = 1, right: Double = 1) -> [Mat4] {
        // Before the hand is there, nothing is seen of it.
        guard hold.fetch > 0, hold.weight > 0.98, let b = body?.points, b.wrists.count == 2, b.knuckles.count == 2 else { return [] }
        let turn = Rotation3(yaw: -hero.heading), across = turn.turning(Triple(1, 0, 0)), open = hold.open, lies = smoothstep(hold.fetch, 0.3, 1), upright = Rotation3.aroundX((1 - lies) * .pi / 2)
        let hands = zip(b.wrists, b.knuckles).map { Triple($0).mixed(with: Triple($1), 0.86) }
        // On the skin, a finger thick over the bones. A half lies deeper in its hand than a loaf that both hold.
        let palms = hands.map { $0 + Triple(0, 0.028 - 0.012 * open, 0) }
        func half(_ side: Double, _ at: Triple, tilt: Double, _ share: Double) -> Mat4 {
            let own = turn * upright * Rotation3.aroundZ(side * tilt) * Rotation3(yaw: side > 0 ? 0 : .pi), size = share.squareRoot()
            return Mat4(translation: Float3(Float(at.x), Float(at.y), Float(at.z)), rotation: own.float4, scale: Float3(Float(size), Float(0.55 + 0.45 * size), Float(size)))
        }
        // In the mantle it lies upright behind the palm, and it turns with the hand until the other one is under it.
        let kept = hands[1] + (turn * upright).turning(Triple(0, 0.028 + 0.1 * (1 - smoothstep(hold.fetch, 0, 0.5)), 0))
        let middle = kept.mixed(with: palms[0].mixed(with: palms[1], 0.5), lies)
        return [(-1.0, palms[0], left), (1.0, palms[1], right)].compactMap { side, palm, share in
            share > 0.02 ? half(side, middle.mixed(with: palm - across * (side * 0.05), open), tilt: 0.46 * open, share) : nil
        }
    }
    /// Where his right hand offers the piece: the outer edge of it.
    var offered: Point3 {
        let ahead = Vec2(sin(hero.heading), -cos(hero.heading))
        guard let b = body?.points, b.wrists.count == 2, b.knuckles.count == 2 else {
            return Point3(x: hero.pos.x + ahead.x * 0.56 + 0.05 * cos(hero.heading), y: motion.y + 1.22, z: hero.pos.z + ahead.z * 0.56 + 0.05 * sin(hero.heading))
        }
        let palm = Triple(b.wrists[1]).mixed(with: Triple(b.knuckles[1]), 0.86)
        return Point3(x: palm.x + ahead.x * 0.05 - 0.05 * cos(hero.heading), y: palm.y + 0.03, z: palm.z + ahead.z * 0.05 - 0.05 * sin(hero.heading))
    }
}
