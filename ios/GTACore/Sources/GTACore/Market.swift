// Stalls, wells and benches of Capernaum: port of src/market-layout.ts without the regional towns.
import Foundation

public enum Service: String, Sendable { case bakery, grains, potter, fruit, fish, well, seat }

public final class Station: Placed {
    public let id: Int
    public let kind: Service
    public let x, y, z, rot: Double
    /// Where the vendor stands. Wells and benches have none.
    public let merchant: Vec2?
    /// Where a customer stands.
    public let approach: Vec2
    /// The table first, then the posts. They belong in `VillagePhysics` when the station is drawn.
    public let colliders: [Obstacle]
    public let canopy: Bool
    public let district: String

    init(id: Int, kind: Service, frame: Frame, y: Double, merchant: Vec2?, approach: Vec2, colliders: [Obstacle], canopy: Bool, district: String) {
        self.id = id; self.kind = kind; x = frame.x; z = frame.z; rot = frame.rot; self.y = y
        self.merchant = merchant; self.approach = approach; self.colliders = colliders; self.canopy = canopy; self.district = district
    }
    public var at: Vec2 { Vec2(x: x, z: z) }

    public var name: String {
        switch kind {
        case .bakery: return "Mesa do pão"
        case .grains: return "Banca de grãos"
        case .potter: return "Oficina de cerâmica"
        case .fruit: return "Banca de frutas"
        case .fish: return "Mesa de pescados"
        case .well: return "Poço"
        case .seat: return "Banco"
        }
    }
}

private let services: [Service] = [.bakery, .grains, .potter, .fruit, .fish]

/// Two oriented rectangles closer than `pad`.
func collide(_ a: Footprint, _ b: Footprint, _ pad: Double) -> Bool {
    let c = cos(a.rot), s = sin(a.rot), d = cos(b.rot), t = sin(b.rot)
    let dx = a.x - b.x, dz = a.z - b.z
    let reach = a.hx + a.hz + b.hx + b.hz + pad
    if abs(dx) > reach || abs(dz) > reach { return false }
    let p = abs(c * d + s * t), q = abs(c * t - s * d)
    return abs(dx * c - dz * s) < a.hx + p * b.hx + q * b.hz + pad && abs(dx * s + dz * c) < a.hz + p * b.hz + q * b.hx + pad &&
        abs(dx * d - dz * t) < b.hx + p * a.hx + q * a.hz + pad && abs(dx * t + dz * d) < b.hz + p * a.hz + q * a.hx + pad
}

/// `solids` are the footprints of the houses, their steps and the household fittings, in the original's order.
public func marketLayout(_ t: Terrain, homes: [Dwelling], routes: [Segment], solids: [Obstacle]) -> [Station] {
    var random = SeededRandom(3507)
    var stations: [Station] = []
    var clear = solids.map { Footprint(x: $0.x, z: $0.z, hx: $0.hx, hz: $0.hz, rot: $0.rot) }
    let start = WorldMeta.point(t.meta.points.start)
    let reserved = routes + districtStreets.prefix(3)

    @discardableResult
    func place(_ kind: Service, _ x: Double, _ z: Double, _ rot: Double, _ district: String, cover: Bool = true) -> Bool {
        let well = kind == .well, seat = kind == .seat
        let frame = Frame(x: x, z: z, rot: rot)
        let width = well ? 1.86 : seat ? 1.8 : 2.78, depth = well ? 1.86 : seat ? 0.55 : 2.34
        let area = Footprint(x: x, z: z, hx: width / 2, hz: depth / 2, rot: rot)
        if hypot(x - start.x, z - start.z) < 3.8 || reserved.contains(where: { pathIntersects($0, area) }) ||
            clear.contains(where: { collide(area, $0, 0.36) }) { return false }
        let range = footprintHeightRange(t, Building(x: x, z: z, w: width, d: depth, rot: rot))
        if range.min < 0.16 || range.max - range.min > (seat ? 0.185 : 0.33) { return false }
        let y = range.max + 0.014
        let approach = buildingPoint(frame, 0, well ? 1.54 : seat ? 0.97 : 1.22)
        func standing(_ hx: Double, _ hz: Double) -> Footprint { Footprint(x: approach.x, z: approach.z, hx: hx, hz: hz, rot: rot) }
        if clear.contains(where: { collide(standing(0.39, 0.39), $0, 0.02) }) { return false }
        func solid(_ p: Vec2, _ hx: Double, _ hz: Double, _ bottom: Double, _ top: Double) -> Obstacle {
            Obstacle(x: p.x, z: p.z, hx: hx, hz: hz, rot: rot, bottom: bottom, top: top)
        }
        var colliders = [solid(Vec2(x, z), well ? 0.832 : seat ? 0.858 : 1.107, well ? 0.832 : seat ? 0.24 : 0.464,
                               range.min - 0.09, y + (well ? 0.94 : seat ? 0.474 : 0.879))]
        let canopy = !well && !seat && cover
        if canopy {
            for i in [-1.0, 1] { for j in [-1.0, 1] {
                colliders.append(solid(buildingPoint(frame, i * 1.236, j * 0.94), 0.069, 0.069, range.min, y + 2.44))
            } }
        }
        if well { for side in [-1.0, 1] { colliders.append(solid(buildingPoint(frame, 0.823 * side, 0), 0.094, 0.094, range.min, y + 2.29)) } }
        stations.append(Station(id: stations.count, kind: kind, frame: frame, y: y, merchant: well || seat ? nil : buildingPoint(frame, 0, -0.951),
                                approach: approach, colliders: colliders, canopy: canopy, district: district))
        clear.append(area)
        clear.append(standing(0.52, 0.43))
        return true
    }

    // The first block has a bread stall within a short walk.
    for x in [-4.78, -4.52, -4.13] where place(.bakery, x, 40.16, -1.45, "Rua do lago") { break }
    for y in yards {
        place(.well, y.x, y.z, 0.12, y.name)
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 + 0.035
            let kind = i % 4 == 3 ? .seat : services[(i + stations.count) % 5]
            place(kind, y.x + sin(angle) * 6.18, y.z + cos(angle) * 6.18, angle + .pi, y.name, cover: i % 3 != 2)
        }
    }
    // Pockets beside the lane, never on the mission line.
    var step = 0
    for s in routes {
        let dx = s.bx - s.ax, dz = s.bz - s.az, length = hypot(dx, dz)
        var d = 9.0
        while d < length - 4 {
            let x = s.ax + dx * d / length, z = s.az + dz * d / length
            let side = step % 2 != 0 ? 1.0 : -1.0
            step += 1
            for sign in [side, -side] {
                let kind = step % 6 == 5 ? .seat : services[step % 5]
                let off = sign * (kind == .seat ? 3.17 : 3.98)
                if place(kind, x + off * dz / length, z - off * dx / length, atan2(-sign * dz, sign * dx), "Rua do lago", cover: step % 4 != 2) { break }
            }
            d += 9 + random.next() * 7
        }
    }
    for h in homes where h.id % 2 == 0 {
        let b = h.plan
        let kind: Service = h.id % 14 == 0 ? .well : h.id % 4 == 0 ? .seat : services[(h.id + 1) % 5]
        let p = buildingPoint(b, (h.id % 3 == 0 ? -1 : 1) * (b.w / 2 + 1.83), b.d * 0.1)
        place(kind, p.x, p.z, b.rot, "Viela de Cafarnaum", cover: h.id % 10 != 0)
    }
    return stations
}
