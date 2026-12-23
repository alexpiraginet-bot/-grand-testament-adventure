// What stands in the rooms of a house: port of src/interiores-layout.ts and of the fixed parts of src/village-furnishings.ts.
// The rooms of the village and of the five towns around the lake are in the baked files; the houses of the wider land and the
// farms on its roads are furnished here, with the same shapes, so that everything solid in a room can also be seen.
import Foundation

struct RoomPart: Equatable {
    /// The shape without `Interior / `.
    let kind: String
    /// Inside the house; +z of the part faces the room.
    let x, y, z: Double
    var rot = 0.0, width = 1.0, height = 1.0

    static let stock: Set = ["potter", "grains", "bakery", "fruit"], fabrics = ["flax", "madder", "sage"]
    var isStock: Bool { Self.stock.contains(kind) }
    var isCloth: Bool { Self.fabrics.contains(kind) }
}

extension Dwelling {
    /// Floor, washed walls, cloths, racks and shelves. The order of the random draws is that of the web version.
    var room: [RoomPart] {
        let w = plan.w / 2, d = plan.d / 2, side = w - wallThickness, back = -d + wallThickness, inner = partition - wallThickness / 2
        let length = inner - back, center = (back + inner) / 2, lamp = id % 2 != 0 ? 1.0 : -1.0
        var parts: [RoomPart] = [], r = SeededRandom(UInt32(truncatingIfNeeded: 8831 + id * 1727))
        func cloth(_ i: Int) -> String { RoomPart.fabrics[(id + i) % 3] }
        for sign in [-1.0, 1] {
            let x = sign * side, rot = -sign * .pi / 2
            // The floor is cut around the wall between twin rooms.
            if style == .twin { parts.append(RoomPart(kind: "floor", x: sign * (side + 0.135) / 2, y: 0.003, z: center, width: side - 0.135, height: length)) }
            parts.append(RoomPart(kind: "wash", x: x, y: 0, z: center, rot: rot, width: length - 0.012, height: plan.h - 0.174))
            if sign == lamp {
                let y = 1.89 + 0.13 * r.next(), wide = 0.93 + 0.19 * r.next()
                parts.append(RoomPart(kind: id % 4 == 2 ? "tray" : "herbs", x: x, y: y, z: center, rot: rot, width: wide, height: 0.93 + 0.16 * r.next()))
            } else {
                let y = 2.01 + 0.18 * r.next(), wide = 1.04 + 0.18 * r.next()
                parts.append(RoomPart(kind: cloth(1), x: x, y: y, z: center, rot: rot, width: wide, height: 1.07 + 0.23 * r.next()))
            }
        }
        if style == .twin {
            parts.append(RoomPart(kind: cloth(0), x: lamp * 0.135, y: 2.02, z: center, rot: lamp * .pi / 2, width: 1.02, height: 1.2))
        } else {
            parts.append(RoomPart(kind: "floor", x: 0, y: 0.003, z: center, width: 2 * side, height: length))
            // A cloth seen from the threshold, beside the window at the back.
            let window = openings.first { $0.kind == .window && $0.z < partition }, limit = window.map { abs($0.x) - $0.width / 2 - 0.24 } ?? 1
            let x = -lamp * (0.1 + 0.17 * r.next()), y = 2.01 + 0.14 * r.next()
            parts.append(RoomPart(kind: cloth(0), x: x, y: y, z: back, width: min(1.16, limit * 1.42), height: 1.13 + 0.13 * r.next()))
        }
        if let mat = fixtures.first(where: { $0.kind == .mat }) { parts.append(RoomPart(kind: "bedding", x: mat.x, y: 0, z: mat.z)) }
        parts.append(RoomPart(kind: id % 3 == 1 ? "grains" : "potter", x: lamp * (w - 1.847), y: 0.918, z: back, width: 0.95))
        let job = fixtures[0].kind, trade = job == .oven ? "bakery" : job == .mill ? "grains" : job == .water ? "potter" : "fruit"
        for wall in walls where wall.z == partition && wall.bottom <= 0 && wall.top >= 2 {
            let width = min(1.21, wall.w - 0.44), z = partition + wallThickness / 2
            guard width >= 0.77 else { continue }
            if style == .twin ? abs(wall.x) < 0.4 : wall.x * lamp > 0 {
                parts.append(RoomPart(kind: trade, x: wall.x, y: 0.87 + r.next() * 0.14, z: z, width: width))
                parts.append(RoomPart(kind: id % 5 == 3 ? "tray" : "herbs", x: wall.x, y: 2.075 + 0.096 * r.next(), z: z, width: width, height: 0.91))
            } else {
                let y = 2.05 + 0.15 * r.next()
                parts.append(RoomPart(kind: cloth(2), x: wall.x, y: y, z: z, width: width, height: 1.05 + 0.23 * r.next()))
            }
        }
        // Over the place of work before the rooms, above the oven and the mill.
        let fore = d - wallThickness, sideZ = fore - min(1.31, (fore - (partition + wallThickness / 2)) * 0.54), hook = lamp * (id % 4 == 2 ? -1 : 1)
        parts.append(RoomPart(kind: id % 3 == 0 ? "herbs" : "tray", x: hook * side, y: 2.025 + 0.09 * r.next(), z: sideZ, rot: -hook * .pi / 2, width: 1.11, height: 1.12))
        return parts
    }
}

extension Dressing {
    private static let dyes: [UInt32] = [0xfaf3e7, 0xd6cec4, 0xebecdf, 0xeee6d6, 0xe9e1d5], threads: [UInt32] = [0xfff4d3, 0xe1ded4, 0xffeadd, 0xdce0cb]
    /// From how far the things of a room and those of its trades are seen.
    static let indoors = 13.0, trades = 39.0

    /// Everything that a house of the baked files has inside. What turns and burns is placed by whoever works there.
    mutating func furnish(_ h: Dwelling) {
        let b = h.plan, tone = Self.dyes[h.id % 5], thread = Self.threads[h.id % 4]
        func put(_ shape: String, _ p: RoomPart, _ y: Double, out: Double = 0, _ size: (Double, Double, Double) = (1, 1, 1), _ tone: UInt32 = 0xffffff) {
            let rot = b.rot + p.rot, at = buildingPoint(b, p.x, p.z)
            lay("Interior / " + shape, at: Point3(x: at.x + sin(rot) * out, y: b.y + y, z: at.z + cos(rot) * out), Rotation3(yaw: rot),
                size: Float3(Float(size.0), Float(size.1), Float(size.2)), tone: tone, far: Self.indoors)
        }
        for p in h.room {
            switch p.kind {
            case "floor": put(p.kind, p, p.y, (p.width, 1, p.height), tone)
            case "wash": put(p.kind, p, p.y, (p.width, p.height, 1), thread)
            case "bedding": put(p.kind, p, p.y, (1, 1, 1), thread)
            case _ where p.isStock:
                put("contact", p, p.y - 0.092, out: 0.018, (p.width * 1.23, 0.508, 1))
                put("shelf", p, p.y, (p.width, p.height, 1))
                put(p.kind, p, p.y, (p.width, p.height, 1))
            default:
                put("contact", p, p.y - p.height * (p.isCloth ? 0.514 : 0.302), out: 0.018, (p.width * 1.17, (p.isCloth ? 1.24 : 0.87) * p.height, 1))
                put("rail", p, p.y, (p.width, p.height, 1))
                put(p.kind, p, p.y, out: p.isCloth ? 0.094 : 0, (p.width, p.height, 1), thread)
            }
        }
        for f in h.fixtures {
            let at = buildingPoint(b, f.x, f.z), rot = b.rot + (f.kind == .mat ? 0 : atan2(-f.x, -f.z))
            lay("Casa / " + f.kind.rawValue, at: Point3(at, y: b.y), Rotation3(yaw: rot), far: Self.trades)
            guard f.radius > 0 else { continue }
            let wide = Float(f.radius * 4.7)
            lay("Casa / shade", at: Point3(at, y: b.y + 0.008), Rotation3(yaw: rot), size: Float3(wide, wide, wide), far: Self.trades)
        }
    }
}
