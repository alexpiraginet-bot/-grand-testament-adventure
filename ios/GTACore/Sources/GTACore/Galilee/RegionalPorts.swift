// The four piers beyond the village: port of src/lake-voyage-ports.ts. The names come from the catalogue of the region; the
// piers themselves are not historical quays.
import Foundation

public struct PortSite: Equatable, Sendable {
    public let id, label: String
    public let at: Vec2
    fileprivate let turn, length: Double

    public static let all = [
        PortSite(id: "port-gennesaret", label: "Porto de Genesaré", at: Vec2(-4296, 3768), turn: 1, length: 38),
        PortSite(id: "port-magdala", label: "Porto de Magdala", at: Vec2(-5256, 5952), turn: 0, length: 44),
        PortSite(id: "port-tiberias", label: "Porto de Tibérias", at: Vec2(-2544, 11760), turn: -1, length: 38),
        PortSite(id: "port-bethsaida", label: "Porto de Betsaida", at: Vec2(3384, -840), turn: 2, length: 44),
    ]
}

/// A pier with its walkway along `forward` from the dry entrance, and the water where the boat stops.
public struct RegionalPort: Equatable, Sendable {
    public static let cargoScale = 0.79, width = 1.86, end = 1.28, berthOffset = 2.35, channel = 12.0

    public let site: PortSite
    public let start, heading, length: Double
    public let forward, right: Vec2
    /// Where he sits when moored, the middle of the hull there, and the last mark before it.
    public private(set) var gate = Vec2(0, 0), berth = Vec2(0, 0), approach = Vec2(0, 0)

    public func point(_ u: Double, _ v: Double = 0) -> Vec2 {
        Vec2(site.at.x + u * forward.x + v * right.x, site.at.z + u * forward.z + v * right.z)
    }
    public func coords(_ x: Double, _ z: Double) -> (u: Double, v: Double) {
        let dx = x - site.at.x, dz = z - site.at.z
        return (dx * forward.x + dz * forward.z, dx * right.x + dz * right.z)
    }
    /// The smaller fishing boat that lies opposite the side where he boards.
    public var mooring: (at: Vec2, scale: Double, rot: Double, u: Double, v: Double) {
        let u = length - 9, v = -2.58
        return (point(u, v), Self.cargoScale, .pi / 2 - heading, u, v)
    }
    public func top(_ u: Double) -> Double { start + (0.60 - start) * min(1, max(0, u / 7)) }

    private func isNear(_ x: Double, _ z: Double) -> Bool {
        let r = length + Self.end + 1
        return abs(x - site.at.x) <= r && abs(z - site.at.z) <= r
    }
    /// Height of the boards, or nil beside them.
    public func deck(_ x: Double, _ z: Double) -> Double? {
        guard isNear(x, z) else { return nil }
        let (u, v) = coords(x, z)
        return u >= 0 && u <= length + Self.end - 0.14 && abs(v) <= Self.width / 2 - 0.14 ? top(u) : nil
    }
    /// The ropes at the sides and the end. The entrance is open; over the beach the ropes go on where one could still wade.
    public func blocked(_ x: Double, _ z: Double) -> Bool {
        guard isNear(x, z) else { return false }
        let (u, v) = coords(x, z), side = abs(v)
        return u > 0.25 && u < length + Self.end + 0.3 && side < Self.width / 2 + 0.37 && (side > Self.width / 2 - 0.27 || u > length + Self.end - 0.28)
    }

    /// Only the piers that stand on this ground: dry at the entrance, never through a rise of the bank, with room to turn a hull.
    public static func plans(height: (Double, Double) -> Double, blocked: (Double, Double) -> Bool, seatOffset: Double) -> [RegionalPort] {
        PortSite.all.compactMap { site in
            let a = site.turn * .pi / 4, forward = Vec2(cos(a), sin(a)), h = height(site.at.x, site.at.z)
            var p = RegionalPort(site: site, start: h + 0.035, heading: atan2(forward.x, -forward.z), length: site.length, forward: forward, right: Vec2(-forward.z, forward.x))
            guard h > 0.10, h < 0.55, !blocked(site.at.x, site.at.z), !blocked(site.at.x - forward.x, site.at.z - forward.z) else { return nil }
            func safe(_ u: Double, _ v: Double, _ limit: Double) -> Bool {
                let q = p.point(u, v)
                return height(q.x, q.z) < limit
            }
            guard (0...Int(site.length) + 1).allSatisfy({ safe(Double($0), 0, 0.60) }),
                  (Int(site.length) - 5...Int(site.length + channel) + 5).allSatisfy({ u in (-5...5).allSatisfy { safe(Double(u), berthOffset + Double($0), -0.88) } })
            else { return nil }
            p.gate = p.point(site.length + seatOffset)
            p.berth = p.point(site.length, berthOffset)
            p.approach = p.point(site.length + channel, berthOffset)
            return p
        }
    }
}
