// The outer court of the Temple as numbers: where the walls, columns, tables, seats, cages and people are. Port of
// src/templo/layout.ts, and of the camera boom in src/templo/camera.ts, which stops at the same walls. The physics, the
// people, the camera and the baked scene all read this court. Heading 0 looks north and grows clockwise.
import Foundation

/// The same angle from −π up to, not including, π: half a turn always goes to the left, as in the original.
func wrapped(_ a: Double) -> Double {
    let turn = (a + .pi).truncatingRemainder(dividingBy: 2 * .pi)
    return (turn < 0 ? turn + 2 * .pi : turn) - .pi
}

public struct TempleCourt: Sendable {
    public enum Kind: String, Sendable { case table = "mesa", chair = "cadeira" }
    public enum Role: String, Sendable { case changer = "cambista", seller = "vendedor", buyer = "comprador", pilgrim = "peregrino" }

    /// A table of a money changer, or the seat of somebody who sold doves.
    public struct Furniture: Sendable {
        public let id: String
        public let kind: Kind
        public let at: Vec2
        public let yaw: Double
        /// A point in its own frame: `along` its length, `across` it. A seat looks to −across.
        func point(_ along: Double, _ across: Double) -> Vec2 {
            Vec2(at.x + along * cos(yaw) - across * sin(yaw), at.z + along * sin(yaw) + across * cos(yaw))
        }
    }
    public struct Goods: Sendable { public let id: String, owner: String, at: Vec2, yaw: Double }
    public struct Column: Sendable { public let at: Vec2, radius: Double }
    public struct Person: Sendable {
        public let id: String
        public let role: Role
        public let at: Vec2
        public let heading: Double
        public let seated: Bool
        /// The table or the seat where this person is.
        public let anchor: String?
        /// Figure, 0...9, and one of twelve wardrobes: neighbours never share both.
        public let model, palette: Int
        public let height, build: Double
        /// Pilgrims walk slowly between their place and this point.
        public let stroll: Vec2?
    }

    enum Table { static let length = 1.56, depth = 0.78, height = 0.78, top = 0.06, leg = 0.07, reach = 1.75 }
    enum Chair { static let width = 0.46, depth = 0.44, seat = 0.46, back = 0.96, reach = 1.45 }

    /// Half width, half depth and height of the walls.
    static let hx = 22.0, hz = 15.0, wall = 9.0
    /// The way in is on the south wall; those who sold and bought leave by the east one.
    static let gate = (at: Vec2(0, 15), half: 2.6), exit = (at: Vec2(22, -2), half: 2.4)
    static let start = Vec2(0, 21.5), centre = Vec2(0, 2)
    /// Inner faces of the timber threshold and of the stone parapet.
    static let eastStop = 25.0, southStop = 24.82
    /// North of this he is in the court.
    static let inside = 12.6
    /// Depth of the covered walk along the north, east and west walls.
    static let portico = 4.5

    public let tables, chairs: [Furniture]
    public let cages, stools: [Goods]
    public let people: [Person]
    public let columns: [Column]

    /// x, z, degrees, and the short end where the changer sits.
    private static let tablePlaces: [(Double, Double, Double, Double)] = [
        (-2.5, 7.0, 8, 1), (4.6, 4.2, -16, -1), (-6.8, 1.6, 24, 1), (1.4, -1.8, 5, -1), (8.6, -0.6, -30, 1), (-1.6, -6.4, -10, 1),
    ]
    private static let chairPlaces: [(Double, Double, Double)] = [(-12.5, 6.0, 78), (-14.2, 1.2, 96), (-12.0, -3.6, 104), (-9.4, -7.6, 128), (-15.0, 9.4, 70)]
    /// Where the pilgrims stand and how far they stroll.
    private static let pilgrimPlaces: [(Double, Double, Double, Double)] = [
        (-19.2, -11.6, 9, 0), (-7.5, -12.4, 0, 0), (6.5, -12.2, -8, 0), (18.8, -8.5, 0, 7), (19.0, 6.5, 0, -6),
        (13.5, 9.5, -5, 1.5), (-18.6, -4.5, 0, 6), (10.5, -9.0, 0, 0), (11.4, -8.6, 0, 0), (5.5, 11.2, 0, 0),
    ]

    public init(_ level: TempleData.Level) {
        precondition((1...Self.tablePlaces.count).contains(level.mesas) && (1...Self.chairPlaces.count).contains(level.cadeiras))
        var random = SeededRandom(2112)
        var people: [Person] = [], tables: [Furniture] = [], chairs: [Furniture] = [], cages: [Goods] = [], stools: [Goods] = []
        func add(_ role: Role, _ id: String, at p: Vec2, looking heading: Double, seated: Bool = false, anchor: String?, stroll: Vec2? = nil) {
            let i = people.count, first: [Role: Int] = [.changer: 0, .seller: 4, .buyer: 7, .pilgrim: 2]
            let model = (i * 3 + first[role]!) % 10
            people.append(Person(id: id, role: role, at: p, heading: heading, seated: seated, anchor: anchor, model: model,
                                 palette: (i * 5 + model + (role == .pilgrim ? 3 : 0)) % 12, height: 1.62 + random.next() * 0.16,
                                 build: 0.96 + random.next() * 0.1, stroll: stroll))
        }
        for i in 1...level.mesas {
            let (x, z, degrees, end) = Self.tablePlaces[i - 1]
            let t = Furniture(id: "mesa\(i)", kind: .table, at: Vec2(x, z), yaw: degrees * .pi / 180), half = Table.length / 2
            tables.append(t)
            func stand(_ role: Role, _ id: String, _ p: Vec2, seated: Bool = false) {
                add(role, id, at: p, looking: GTACore.heading(from: p, to: t.at), seated: seated, anchor: t.id)
            }
            // Clear of both long sides: whichever way the table goes over, nobody is under it.
            let seat = t.point(end * (half + 0.52), 0)
            stools.append(Goods(id: "banco\(i)", owner: t.id, at: seat, yaw: 0))
            stand(.changer, "cambista\(i)", seat, seated: true)
            stand(.buyer, "comprador\(i)a", t.point(-end * (half + 0.62), 0.1))
            if i % 2 == 1 { stand(.buyer, "comprador\(i)b", t.point(-end * (half + 0.3), -(Table.depth / 2 + 0.95))) }
        }
        for i in 1...level.cadeiras {
            let (x, z, degrees) = Self.chairPlaces[i - 1]
            let c = Furniture(id: "cadeira\(i)", kind: .chair, at: Vec2(x, z), yaw: degrees * .pi / 180)
            chairs.append(c)
            add(.seller, "vendedor\(i)", at: c.at, looking: GTACore.heading(from: c.at, to: c.point(0, -1)), seated: true, anchor: c.id)
            // At the sides of the seller, out of the way a seat falls.
            for (name, along, across) in [("a", 1.5, -0.25), ("b", -1.45, -0.1), ("c", 2.25, 0.35)] {
                cages.append(Goods(id: "gaiola\(i)\(name)", owner: c.id, at: c.point(along, across), yaw: random.next() * .pi))
            }
            let p = c.point(0.85, -1.75)
            if i % 2 == 1 { add(.buyer, "comprador-p\(i)", at: p, looking: GTACore.heading(from: p, to: c.at), anchor: c.id) }
        }
        for (i, (x, z, dx, dz)) in Self.pilgrimPlaces.enumerated() {
            let p = Vec2(x, z), end = dx != 0 || dz != 0 ? Vec2(x + dx, z + dz) : nil
            add(.pilgrim, "peregrino\(i + 1)", at: p, looking: GTACore.heading(from: p, to: end ?? Self.centre), anchor: nil, stroll: end)
        }

        // One row carries the covered walk along the north, east and west walls. The way out stays open.
        let inX = Self.hx - Self.portico, inZ = Self.hz - Self.portico
        var columns = (0...10).map { Column(at: Vec2(-inX + 3.5 * Double($0), -inZ), radius: 0.46) }
        for z in stride(from: -inZ + 3.5, through: Self.hz - 3, by: 3.5) {
            columns.append(Column(at: Vec2(-inX, z), radius: 0.46))
            if abs(z - Self.exit.at.z) >= Self.exit.half + 0.4 { columns.append(Column(at: Vec2(inX, z), radius: 0.46)) }
        }
        (self.tables, self.chairs, self.cages, self.stools, self.people, self.columns) = (tables, chairs, cages, stools, people, columns)
    }

    /// Inside the court or on one of its two ways, and outside every column.
    public func canStand(_ p: Vec2, radius: Double = TempleSimulation.bodyRadius) -> Bool {
        let inCourt = abs(p.x) <= Self.hx - radius && abs(p.z) <= Self.hz - radius
        let inGate = abs(p.x - Self.gate.at.x) <= Self.gate.half - radius && p.z >= Self.hz - radius && p.z <= Self.southStop - radius
        let inExit = abs(p.z - Self.exit.at.z) <= Self.exit.half - radius && p.x >= Self.hx - radius && p.x <= Self.eastStop - radius
        // The lower drum projects 60 cm from the middle, at the height of the ankles.
        let reach = (0.6 + radius) * (0.6 + radius)
        return (inCourt || inGate || inExit) && columns.allSatisfy { squared(p, $0.at) >= reach }
    }

    // MARK: Camera

    /// Walls with their jambs, and the timber doorposts: west, east, north and south. The low parapets do not hide Jerusalem.
    private static let screens: [(Double, Double, Double, Double)] = [
        (-hx - 1, -hx, -hz - 1, hz + 1), (-hx - 1, hx + 1, -hz - 1, -hz),
        (-hx - 1, -gate.half, hz - 0.15, hz + 1.36), (gate.half, hx + 1, hz - 0.15, hz + 1.36),
        (hx - 0.15, hx + 1.17, -hz - 1, exit.at.z - exit.half), (hx - 0.15, hx + 1.17, exit.at.z + exit.half, hz + 1),
        (-3.53, -3.01, hz + 1, hz + 3.45), (3.01, 3.53, hz + 1, hz + 3.45),
    ]

    /// How far the camera can go from his head in the unit direction (dx, dz), at most `length`.
    func boom(_ p: Vec2, dx: Double, dz: Double, length: Double) -> Double {
        let pad = 0.144
        let ix = 1 / (abs(dx) < 1e-10 ? 1e-10 : dx), iz = 1 / (abs(dz) < 1e-10 ? 1e-10 : dz)
        var limit = length
        for (west, east, north, south) in Self.screens {
            let u = (west - pad - p.x) * ix, v = (east + pad - p.x) * ix, s = (north - pad - p.z) * iz, t = (south + pad - p.z) * iz
            let near = max(min(u, v), min(s, t)), far = min(max(u, v), max(s, t))
            if near <= far && near >= 0 { limit = min(limit, near) }
        }
        for c in columns {
            let x = c.at.x - p.x, z = c.at.z - p.z, along = x * dx + z * dz, aside = x * dz - z * dx
            if along <= 0 || along > limit + 0.8 { continue }
            let half = (0.49 + pad) * (0.49 + pad) - aside * aside
            if half > 0 { limit = min(limit, along - half.squareRoot()) }
        }
        // The leaves of the east door swing away from the court: stay on this side of their hinges.
        if dx > 0 && abs(p.z - Self.exit.at.z) < Self.exit.half + 5 { limit = min(limit, (Self.eastStop - 0.17 - p.x) * ix) }
        return max(0, limit)
    }

    struct Orbit {
        var eye: Point3
        /// Length of the boom now: at once behind a wall, gently on the way out.
        var reach: Double
        /// False when the camera is so close that it looks through his eyes.
        var showsHero: Bool
    }

    func orbit(_ p: Vec2, yaw: Double, pitch: Double, distance: Double, last: Double, dt: Double) -> Orbit {
        let dx = -sin(yaw), dz = cos(yaw), wanted = distance * cos(pitch)
        let reach = min(boom(p, dx: dx, dz: dz, length: wanted), last + (wanted - last) * (1 - exp(-dt * 5)))
        // In a tight corner the view rises over his shoulders.
        let near = clamp((1.35 - reach) / 0.9), rise = 1.55 + max(-0.26, tan(pitch) * reach) + 0.42 * near
        return Orbit(eye: Point3(x: p.x + dx * reach, y: rise, z: p.z + dz * reach), reach: reach, showsHero: reach > 0.45)
    }
}
