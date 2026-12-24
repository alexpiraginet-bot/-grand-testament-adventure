// A hole that was made in the roof of a house: the mud broken, the reeds pulled away, the beams taken out of the way, wide enough
// for a bed. Light falls through it into the room. Afterwards it is mended, and fresh mud shows for a long time.
import Foundation

public struct RoofHatch: Equatable, Sendable {
    /// The house, and the hole in its own frame: the middle, and the size along the street and into the depth.
    public let home: Int
    public var x, z, w, d: Double
    /// New reeds and fresh mud close it.
    public var isMended = false

    public init(home: Int, x: Double, z: Double, w: Double, d: Double, isMended: Bool = false) {
        (self.home, self.x, self.z, self.w, self.d, self.isMended) = (home, x, z, w, d, isMended)
    }

    /// How much of the light of the sky reaches a place of the room through it.
    func light(at p: Triple, under roof: Double) -> Double {
        guard !isMended else { return 0 }
        let dx = max(0, abs(p.x - x) - w / 2), dz = max(0, abs(p.z - z) - d / 2), away = hypot(dx, dz), share = min(1, w * d / 2.4)
        return 0.95 * share * exp(-away / 1.6) * (0.8 + 0.2 * clamp(p.y / roof))
    }

    /// What is left of a level rectangle around the hole, or the rectangle itself.
    func around(_ x0: Double, _ x1: Double, _ z0: Double, _ z1: Double) -> [(x0: Double, x1: Double, z0: Double, z1: Double)] {
        let a = max(x0, x - w / 2), b = min(x1, x + w / 2), c = max(z0, z - d / 2), e = min(z1, z + d / 2)
        guard !isMended, a < b, c < e else { return [(x0, x1, z0, z1)] }
        return [(x0, a, z0, z1), (b, x1, z0, z1), (a, b, z0, c), (a, b, e, z1)].filter { $0.0 < $0.1 - 0.002 && $0.2 < $0.3 - 0.002 }
    }
}

extension Mason {
    /// The broken edge: the mud in its thickness, the ends of the reeds under it, and crumbs that lie on the roof.
    mutating func brokenEdge(_ t: RoofHatch, bottom: Double, bed: Double, top: Double, mud: Finish, reed: Finish) {
        guard !t.isMended else { return }
        let a = t.x - t.w / 2, b = t.x + t.w / 2, c = t.z - t.d / 2, e = t.z + t.d / 2
        // Seen from inside the hole.
        for (p, u) in [(Triple(a, bed, c), Triple(b - a, 0, 0)), (Triple(b, bed, e), Triple(a - b, 0, 0)), (Triple(a, bed, e), Triple(0, 0, c - e)), (Triple(b, bed, c), Triple(0, 0, e - c))] {
            sheet(p, u, Triple(0, top - bed, 0), mud, uneven: 0, uv: { ($0.x + $0.z, $0.y) }, light: { _ in 0.85 }, cover: { _ in 0 })
        }
        guard isFine else { return }
        var r = SeededRandom(UInt32(truncatingIfNeeded: t.home * 7919 + 13))
        for k in 0..<64 {
            let isAlong = k % 3 != 0, s = r.next() < 0.5 ? -1.0 : 1.0, u = r.next(), long = 0.05 + r.next() * 0.2, y = bottom + 0.01 + r.next() * 0.06, droop = -r.next() * 0.1
            // They lie along the house, so that most of them end at the two short sides; a few were bent down at the others.
            let from = isAlong ? Triple(t.x + s * t.w / 2 + s * 0.05, y, c + u * t.d) : Triple(a + u * t.w, y, t.z + s * t.d / 2 + s * 0.04)
            let to = isAlong ? Triple(t.x + s * (t.w / 2 - long), y + droop, c + u * t.d + (r.next() - 0.5) * 0.06) : Triple(a + u * t.w + (r.next() - 0.5) * 0.2, y + droop * 1.4, t.z + s * (t.d / 2 - long * 0.5))
            trunk(from, to, 0.005 + r.next() * 0.005, reed, sides: 3, taper: 0.6, sky: (0.9, 1))
        }
        for _ in 0..<26 {
            let s = r.next() < 0.5 ? -1.0 : 1.0, isEnd = r.next() < 0.4, out = 0.1 + r.next() * 0.42, size = 0.05 + r.next() * 0.13
            let x = isEnd ? t.x + s * (t.w / 2 + out) : a + r.next() * t.w, z = isEnd ? c + r.next() * t.d : t.z + s * (t.d / 2 + out)
            stone(Block(x: x, z: z, w: size, d: size * (0.7 + r.next() * 0.5), bottom: top - 0.02, top: top + size * 0.55), mud, sky: (0.8, 1), askew: 0.7, round: 0.03)
        }
    }

    /// Fresh mud over new reeds, a little higher than the old roof and still dark.
    mutating func patch(_ t: RoofHatch, top: Double, mud: Finish) {
        guard t.isMended else { return }
        var fresh = mud
        fresh.tint = mud.tint * 0.66
        stone(Block(x: t.x, z: t.z, w: t.w + 0.24, d: t.d + 0.22, bottom: top - 0.06, top: top + 0.035), fresh, sky: (0.9, 1), askew: 0.03, round: 0.03)
    }
}
