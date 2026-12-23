// The house where he lives in Capernaum. Matthew 4:13 says that he came to live there and Mark 2:1 that he was at home; which house
// it was nobody knows, so the game takes the one nearest to where he starts. Its walls are those of its neighbours: one long room
// behind a yard with a porch. Everything in it stands in the metres of its plan, x along the front and z towards the street.
import Foundation

public enum HomeHouse {
    public static let name = "Casa de Jesus"

    /// Where he lies. His head is towards +x, his right side to the wall.
    enum Bed {
        /// Ends of the frame, its middle across, half of its width, and the top of the mattress over the floor.
        static let foot = 1.14, head = 3.2, z = -2.3, half = 0.43, top = 0.45
        /// Before the edge, where he turns around and sits down.
        static let feet = Vec2(2.3, -1.53)
    }
    static let table = Vec2(-2.35, -1.36), chest = Vec2(3.62, -0.86), basin = Vec2(2.55, 0.3)

    /// The nearest house with a porch whose room and yard are deep enough for a bed, a table and a bench of tools.
    static func choose(_ homes: [Dwelling], start: Vec2) -> Int? {
        homes.indices.filter { homes[$0].style == .portico && homes[$0].plan.d > 6 && homes[$0].plan.w > 8 }.min { squared(Vec2(homes[$0].plan.x, homes[$0].plan.z), start) < squared(Vec2(homes[$1].plan.x, homes[$1].plan.z), start) }
    }

    /// The same walls with his own hearth, water and light. The place of the mat is that of the table where he breaks bread.
    static func settled(_ h: Dwelling) -> Dwelling {
        let fixtures = h.fixtures.filter { [.mill, .grain].contains($0.kind) } + [
            Fixture(kind: .oven, x: 3.3, z: 0.66, radius: 0.46, h: 1.04), Fixture(kind: .water, x: 1.62, z: 0.36, radius: 0.296, h: 0.76),
            Fixture(kind: .lamp, x: 3.55, z: -2.46, radius: 0.225, h: 0.86), Fixture(kind: .mat, x: table.x, z: table.z, radius: 0, h: 0.04),
        ]
        var own = Dwelling(id: h.id, plan: h.plan, style: h.style, walls: h.walls, roofs: h.roofs, posts: h.posts, openings: h.openings, fixtures: fixtures, gate: h.gate,
                           partition: h.partition, steps: h.steps)
        own.isHis = true
        return own
    }

    /// Furniture that stops feet, from the floor up.
    static func solids(_ h: Dwelling) -> [Obstacle] {
        let boxes: [(x: Double, z: Double, w: Double, d: Double, top: Double)] = [
            ((Bed.foot + Bed.head) / 2, Bed.z, Bed.head - Bed.foot, Bed.half * 2, Bed.top), (table.x, table.z, 0.94, 0.58, 0.37), (-2.35, -2.5, 1.66, 0.42, 0.47),
            (chest.x, chest.z, 0.4, 0.72, 0.48), (-3.5, 0.82, 0.5, 1.44, 0.76), (basin.x, basin.z, 0.44, 0.4, 0.5), (3.52, 1.5, 0.44, 0.62, 0.42),
        ]
        return boxes.map { solid(h.plan, Block(x: $0.x, z: $0.z, w: $0.w, d: $0.d, bottom: 0, top: $0.top)) }
    }

    /// What the baked village keeps in this room, which his own things replace.
    static func isReplaced(_ c: SceneryChunk) -> Bool { c.name.hasPrefix("Interior /") || c.name.hasPrefix("Casa / mat") || c.name.hasPrefix("Casa / lamp") }

    static func furnish(_ h: Dwelling, _ d: inout Dressing) {
        let plan = h.plan
        func at(_ x: Double, _ y: Double, _ z: Double) -> Point3 { Point3(buildingPoint(plan, x, z), y: plan.y + y) }
        func lay(_ name: String, _ x: Double, _ y: Double, _ z: Double, turn: Double = 0, scale: Double = 1, tone: UInt32 = 0xffffff, far: Double = 22) {
            d.lay(name, at: at(x, y, z), Rotation3(yaw: plan.rot + turn), scale: scale, tone: tone, far: far)
        }
        func shade(_ x: Double, _ z: Double, _ w: Double, _ deep: Double) {
            d.lay("Ofício / Contato", at: at(x, 0.016, z), Rotation3(yaw: plan.rot), size: Float3(Float(w), 1, Float(deep)), far: 22)
        }
        d.settle(h)
        d.raise(Monument(kind: .home, frame: Building(x: plan.x, z: plan.z, y: plan.y, w: plan.w, d: plan.d, h: plan.h, rot: plan.rot)))
        for o in solids(h) { d.stop(o) }

        // ---- the room
        shade((Bed.foot + Bed.head) / 2, Bed.z + 0.04, 2.9, 1.5)
        shade(table.x, table.z, 1.4, 1.0)
        shade(chest.x - 0.04, chest.z, 0.8, 1.2)
        // Clay smoothed by hand on the floor and up the walls, and herbs that dry over the table.
        let side = plan.w / 2 - wallThickness, back = wallThickness - plan.d / 2, inner = h.partition - wallThickness / 2, deep = inner - back
        func surface(_ name: String, _ x: Double, _ y: Double, _ z: Double, turn: Double = 0, _ w: Double, _ tall: Double, _ long: Double = 1, tone: UInt32) {
            d.lay(name, at: at(x, y, z), Rotation3(yaw: plan.rot + turn), size: Float3(Float(w), Float(tall), Float(long)), tone: tone, far: 24)
        }
        surface("Interior / floor", 0, 0.012, (back + inner) / 2, 2 * side, 1, deep, tone: 0xebecdf)
        for s in [-1.0, 1] { surface("Interior / wash", s * side, 0, (back + inner) / 2, turn: -s * .pi / 2, deep - 0.012, plan.h - 0.174, tone: 0xfff4d3) }
        if let o = h.openings.first(where: { $0.kind == .window && $0.z < h.partition }) {
            for (a, b) in [(-side, o.x - o.width / 2 - 0.12), (o.x + o.width / 2 + 0.12, side)] where b - a > 0.6 {
                surface("Interior / wash", (a + b) / 2, 0, back, b - a - 0.012, plan.h - 0.174, tone: 0xfff4d3)
            }
        }
        surface("Interior / herbs", -side, 1.98, (back + inner) / 2, turn: .pi / 2, 1.02, 0.98, tone: 0xffffff)
        lay("Casa / mat", 2.2, 0.014, -1.3, scale: 0.6, tone: 0xe9dcc2)
        lay("Casa / mat", table.x, 0.014, table.z + 0.06, scale: 0.96, tone: 0xf3e6cf)
        lay("Casa / lamp", 3.55, 0, -2.46, turn: 0.5)
        lay("Mercado / seat", -2.35, 0, -2.5, scale: 0.94)
        lay("Mesa do pão · 1", table.x + 0.14, 0.37, table.z + 0.02, turn: 0.35, scale: 0.72)
        lay("Ofício / bowl próximo", table.x - 0.3, 0.37, table.z + 0.12, scale: 0.72, tone: 0xe8cdb4)
        lay("Ofício / jar próximo", table.x - 0.26, 0.37, table.z - 0.14, turn: 1.1, scale: 0.5)
        lay("Interior / shelf", 3.7, 1.52, -0.98, turn: -.pi / 2)
        lay("Ofício / bowl próximo", 3.68, 1.52, -1.3, scale: 0.8, tone: 0xd9b99e)
        lay("Ofício / bowl próximo", 3.68, 1.6, -1.3, scale: 0.66, tone: 0xf3dfca)
        lay("Ofício / jar próximo", 3.7, 1.52, -0.98, turn: 2.2, scale: 0.62, tone: 0xe8cdb4)
        lay("Ofício / basket próximo", 3.69, 1.52, -0.66, scale: 0.6)
        lay("Interior / grains", -3.4, 0, -2.42, turn: 0.4)
        lay("Interior / madder", 0.98, 0, -2.72)
        lay("Interior / flax", -3.8, 0, -0.95, turn: .pi / 2)
        lay("Nicho com lucerna", -0.62, 1.42, -2.72, scale: 0.9)

        // ---- the yard
        shade(3.3, 0.66, 1.5, 1.5)
        shade(1.62, 0.36, 1.0, 0.9)
        shade(-3.5, 0.82, 1.1, 2.1)
        lay("Casa / oven", 3.3, 0, 0.66, turn: atan2(-3.3, -0.66), far: 40)
        lay("Casa / water", 1.62, 0, 0.36, far: 40)
        lay("Feira / lenha", 3.52, 0, 1.5, turn: .pi / 2, scale: 0.52, far: 30)
        lay("Ofício / bowl próximo", basin.x, 0.44, basin.z, scale: 1.22, tone: 0xe8cdb4)
        lay("Feira / feixe", 3.5, 0, 2.62, turn: 1.3, scale: 0.4, far: 30)

        // ---- what he can take in his hands
        func set(_ kind: ObjectKind, _ x: Double, _ y: Double, _ z: Double, yaw: Double, _ half: Point3, stops: Bool = true, _ parts: [Dressing.Part]) {
            d.set(kind, at: at(x, y, z), yaw: plan.rot + yaw, half: half, stops: stops, parts)
        }
        set(.pitcher, 1.05, 0, 0.3, yaw: 0.6, Point3(x: 0.19, y: 0.25, z: 0.18), [.init(name: "Oficina de cerâmica · 2", scale: 1.12, tone: 0xe8cdb4)])
        set(.basket, -0.6, 0, -2.47, yaw: 0.4, Point3(x: 0.27, y: 0.155, z: 0.27), [.init(name: "Feira / cesto", scale: 0.98)])
        set(.fruit, -1.25, 0, -2.46, yaw: 1.1, Point3(x: 0.27, y: 0.155, z: 0.27),
            [.init(name: "Feira / cesto", scale: 0.98), .init(name: "Banca de frutas · 1", lift: 0.2, scale: 0.74, far: 30)])
        set(.sack, 2.62, 0, 2.42, yaw: 0.2, Point3(x: 0.24, y: 0.26, z: 0.2), [.init(name: "Feira / saco", scale: 0.8, tone: 0xeadcc2)])
    }
}

extension Dressing {
    /// Baked things that leave the house of `settle`, with their places in the list of the file.
    public func cleared(_ file: SceneryFile) -> [(index: Int, instance: SceneryInstance)] {
        guard let plan = house?.plan else { return [] }
        var out: [(index: Int, instance: SceneryInstance)] = []
        file.body.withUnsafeBytes { raw in
            for c in file.chunks where HomeHouse.isReplaced(c) {
                for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                    let one = raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self)
                    let q = localPoint(plan, Double(one.x), Double(one.z))
                    if abs(q.x) < plan.w / 2 && abs(q.z) < plan.d / 2 { out.append((i, one.hidden)) }
                }
            }
        }
        return out
    }
}
