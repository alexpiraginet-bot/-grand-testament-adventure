// The synagogue of Capernaum: one large room of black basalt that he can enter, with columns, benches along the walls and windows high
// over the middle. What was found there from the first century is a floor and walls of basalt under the white synagogue of a later
// time; whether they were this house of meeting is disputed. The plan follows them made smaller, the benches and the columns follow
// Gamla and Magdala, and the place in the village is where the game has room for it. Sources and doubts are in ios/REFERENCIAS.md.
import Foundation

/// A room for many people: a floor over the slope of its ground, walls with a door, steps before it and a roof.
public struct Hall: Sendable {
    /// Its middle, its floor in `y`, the outer walls, and how far they go down. The door looks to +z.
    public let plan: Building
    /// From the door down to the ground, the highest first.
    public let steps: [Block]
    let walls, columns, benches, roofs, things: [Block]

    static let wide = 14.4, deep = 17.2, wall = 0.8, stepWide = 4.6
    /// The middle is higher than its sides and has its windows there.
    static let nave = 3.3, low = 4.35, high = 6.2, slab = 0.3, architrave = 3.72
    static let door = (width: 2.4, top: 3.05), radius = 0.29
    static let bays = [-5.1, -1.7, 1.7, 5.1]
    /// Height and depth of the lower and of the upper row of the benches.
    static let seats = [(top: 0.42, from: 0.0, to: 1.0), (top: 0.84, from: 0.0, to: 0.5)]

    struct Cut { let from, to, bottom, top: Double }

    public init(_ t: Terrain, x: Double, z: Double, rot: Double) {
        var b = Building(x: x, z: z, w: Self.wide, d: Self.deep, h: Self.low, rot: rot)
        let range = footprintHeightRange(t, b, segments: t.n - 1, renderedOnly: true)
        b.y = range.max + 0.05
        b.foundation = b.y - range.min + 0.2
        plan = b
        let hx = Self.wide / 2, hz = Self.deep / 2, w = Self.wall, front = hz - w / 2, side = hx - w / 2
        var walls: [Block] = []
        // A wall between two places with holes in it, along x or along z.
        func raise(_ from: Double, _ to: Double, _ at: Double, alongX: Bool, _ bottom: Double, _ top: Double, _ cuts: [Cut], thick: Double = Self.wall) {
            func add(_ a: Double, _ c: Double, _ low: Double, _ high: Double) {
                guard c - a > 0.001, high - low > 0.001 else { return }
                let middle = (a + c) / 2, long = c - a
                walls.append(alongX ? Block(x: middle, z: at, w: long, d: thick, bottom: low, top: high) : Block(x: at, z: middle, w: thick, d: long, bottom: low, top: high))
            }
            var last = from
            for c in cuts {
                add(last, c.from, bottom, top)
                add(c.from, c.to, bottom, c.bottom)
                add(c.from, c.to, c.top, top)
                last = c.to
            }
            add(last, to, bottom, top)
        }
        let half = Self.door.width / 2, n = Self.nave
        for (z, cuts) in [(front, [Cut(from: -half, to: half, bottom: 0, top: Self.door.top)]), (-front, [])] {
            for s in [-1.0, 1] {
                let vent = z < 0 ? [Cut(from: s * 5 - 0.35, to: s * 5 + 0.35, bottom: 2.75, top: 3.45)] : []
                raise(min(s * n, s * hx), max(s * n, s * hx), z, alongX: true, 0, Self.low, vent)
            }
            raise(-n, n, z, alongX: true, 0, Self.low, cuts)
            // Over the door and over the far wall a wide window brings the day into the middle.
            raise(-n, n, z, alongX: true, Self.low, Self.high, [Cut(from: -0.85, to: 0.85, bottom: 4.75, top: 5.7)])
        }
        let bays = [-3.4, 0, 3.4]
        for s in [-1.0, 1] {
            raise(-hz + w, hz - w, s * side, alongX: false, 0, Self.low, bays.map { Cut(from: $0 - 0.36, to: $0 + 0.36, bottom: 2.75, top: 3.45) })
            raise(-hz + w, hz - w, s * n, alongX: false, Self.low - 0.24, Self.high, bays.map { Cut(from: $0 - 0.62, to: $0 + 0.62, bottom: 4.95, top: 5.75) }, thick: 0.5)
        }
        self.walls = walls
        let r = Self.radius
        columns = [-1.0, 1].flatMap { s in Self.bays.map { Block(x: s * Self.nave, z: $0, w: r * 2.6, d: r * 2.6, bottom: 0, top: Self.architrave) } }
        // Two rows of seats along both sides and the far end. The front keeps clear for whoever comes in.
        let inX = hx - w, inZ = hz - w
        benches = Self.seats.flatMap { q -> [Block] in
            let thick = q.to - q.from
            let sides = [-1.0, 1].map { s in Block(x: s * (inX - q.from - thick / 2), z: -0.9, w: thick, d: 2 * inZ - 1.8, bottom: 0, top: q.top) }
            return sides + [Block(x: 0, z: -(inZ - q.from - thick / 2), w: 2 * inX - 2 * q.to, d: thick, bottom: 0, top: q.top)]
        }
        // The table where the scroll is opened, and the chest where it is kept.
        things = [Block(x: 0, z: Self.table.z, w: 1.16, d: 0.66, bottom: 0, top: 0.86), Block(x: 2.15, z: -5.95, w: 1.0, d: 0.56, bottom: 0, top: 0.92)]
        let over = 0.18, inner = n + 0.25, broad = hx + over - inner
        let sides = [-1.0, 1].map { s in Block(x: s * (inner + broad / 2), z: 0, w: broad, d: 2 * hz + 2 * over, bottom: Self.low, top: Self.low + Self.slab) }
        roofs = [Block(x: 0, z: 0, w: 2 * n + 0.5 + 2 * over, d: 2 * hz + 2 * over, bottom: Self.high, top: Self.high + Self.slab)] + sides
        // No step is higher than those of the houses.
        var count = 1, rise = 0.0
        while count < 9 {
            let p = buildingPoint(b, 0, hz + stepRun * Double(count))
            rise = max(0, b.y - renderedGroundHeight(t, p.x, p.z, segments: t.n - 1))
            if rise / Double(count) <= 0.175 { break }
            count += 1
        }
        var steps: [Block] = []
        for i in 0..<count {
            steps.append(Block(x: 0, z: hz + stepRun * (Double(i) + 0.5), w: Self.stepWide, d: stepRun, bottom: -b.foundation - 0.4, top: -rise * Double(i) / Double(count)))
        }
        self.steps = steps
    }

    /// Where the scroll lies open, in the plan.
    public static let table = Vec2(0, -3.3)

    /// The one of Capernaum, in the open ground north-west of the house of Simon, with its door to the lake and to the street of the
    /// houses that look at it.
    static func capernaum(_ t: Terrain) -> Hall { Hall(t, x: -62.6, z: 174, rot: -0.1) }

    // MARK: The room

    /// A place of its plan in the world.
    public func at(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(plan, x, z) }
    /// Inside its outer walls.
    public func contains(_ p: Vec2) -> Bool {
        guard abs(p.x - plan.x) < 12, abs(p.z - plan.z) < 12 else { return false }
        let q = localPoint(plan, p.x, p.z)
        return abs(q.x) <= plan.w / 2 && abs(q.z) <= plan.d / 2
    }
    /// The floor inside and the steps before the door, nil elsewhere.
    func floor(_ x: Double, _ z: Double, ground: Double) -> Double? {
        guard abs(x - plan.x) < 14, abs(z - plan.z) < 14 else { return nil }
        let p = localPoint(plan, x, z), out = p.z - plan.d / 2
        if abs(p.x) <= plan.w / 2 && abs(p.z) <= plan.d / 2 { return plan.y }
        guard out >= 0, out <= stepRun * Double(steps.count), abs(p.x) <= Self.stepWide / 2 else { return nil }
        let u = out / stepRun, i = min(steps.count - 1, Int(u)), top = plan.y + steps[i].top
        let next = i + 1 < steps.count ? plan.y + steps[i + 1].top : ground
        return max(ground, top + (next - top) * clamp((u - Double(i) - 0.33) / 0.67))
    }
    /// The room as the picture knows a house, so that no rain falls in it.
    var shelter: Dwelling {
        let gate = Opening(kind: .gate, x: 0, z: plan.d / 2 - Self.wall / 2, width: Self.door.width, bottom: 0, top: Self.door.top)
        let roof = Block(x: 0, z: 0, w: plan.w, d: plan.d, bottom: Self.high, top: Self.high + Self.slab)
        return Dwelling(id: -7, plan: plan, style: .court, walls: walls, roofs: [roof], posts: [], openings: [gate], fixtures: [], gate: gate, partition: plan.d / 2, steps: steps)
    }

    /// How high the tread is that a foot at the height `feetY` meets there, nil beside the steps.
    func riser(_ x: Double, _ z: Double, feetY: Double, ground: Double) -> Double? {
        guard abs(x - plan.x) < 14, abs(z - plan.z) < 14 else { return nil }
        let p = localPoint(plan, x, z), u = (p.z - plan.d / 2) / stepRun
        guard u >= 0, u < Double(steps.count), abs(p.x) <= Self.stepWide / 2 else { return nil }
        let i = Int(u), top = plan.y + steps[i].top, bottom = i + 1 < steps.count ? plan.y + steps[i + 1].top : ground
        guard u - Double(i) >= 0.33, feetY <= top + 0.002, feetY >= bottom - 0.002 else { return nil }
        return top - bottom
    }

    /// The floor on its foundation and the steps, which feet know as heights.
    var ground: [Obstacle] {
        [Obstacle(x: plan.x, z: plan.z, hx: plan.w / 2, hz: plan.d / 2, rot: plan.rot, bottom: plan.y - plan.foundation, top: plan.y)] + steps.map { solid(plan, $0) }
    }

    /// How bare the ground is there: whole inside, trodden for some metres before the door.
    public func worn(_ p: Vec2) -> Double {
        guard abs(p.x - plan.x) < 24, abs(p.z - plan.z) < 24 else { return 0 }
        let q = localPoint(plan, p.x, p.z), dx = max(0, abs(q.x) - plan.w / 2), dz = max(0, abs(q.z) - plan.d / 2)
        return 1 - clamp((hypot(dx, dz) - 0.8) / (q.z > plan.d / 2 ? 9 : 2.2))
    }
    /// The map of the trodden ground with this place in it: two bytes for each point, the first one from 0 to 127.
    public static func tread(_ halls: [Hall], into texels: inout [UInt8], x: Double, z: Double, width: Double, depth: Double, columns: Int, rows: Int) {
        for h in halls {
            func span(_ c: Double, _ from: Double, _ size: Double, _ n: Int) -> ClosedRange<Int> {
                let a = Int((c - 24 - from) / size * Double(n)), b = Int((c + 24 - from) / size * Double(n))
                return max(0, min(n - 1, a))...max(0, min(n - 1, b))
            }
            for j in span(h.plan.z, z, depth, rows) {
                for i in span(h.plan.x, x, width, columns) {
                    let p = Vec2(x + (Double(i) + 0.5) / Double(columns) * width, z + (Double(j) + 0.5) / Double(rows) * depth), k = 2 * (j * columns + i)
                    texels[k] = max(texels[k], UInt8(127 * h.worn(p)))
                }
            }
        }
    }
    /// Where no blade grows: middle, half sizes, turn, bottom and top.
    public var cover: [[Double]] { footprint.map { [$0.x, $0.z, $0.hx, $0.hz, $0.rot, plan.y - plan.foundation, plan.y + 3] } }

    /// Its walls as they hide what is behind them.
    public var blinds: [Blind] { Blind.of(walls, in: plan) }
    var solids: [Obstacle] { (walls + columns + benches + things + leaves + roofs).map { solid(plan, $0) } }
    /// The two leaves of its door, open into the room. Nobody goes through them, and the camera does not look at their planks.
    var leaves: [Block] {
        [-1.0, 1].map { s in Block(x: s * (Self.door.width / 2 + 0.06), z: Self.deep / 2 - Self.wall - 0.62, w: 0.08, d: 1.14, bottom: 0.05, top: Self.door.top - 0.06) }
    }
    /// Its ground and that of its steps, for what must not stand or grow there.
    var footprint: [Footprint] {
        let long = stepRun * Double(steps.count) / 2, p = at(0, plan.d / 2 + long + 0.5)
        return [Footprint(x: plan.x, z: plan.z, hx: plan.w / 2 + 0.25, hz: plan.d / 2 + 0.25, rot: plan.rot), Footprint(x: p.x, z: p.z, hx: Self.stepWide / 2 + 0.3, hz: long + 0.6, rot: plan.rot)]
    }
    /// Whether something grew where one of them stands now, or a hand's breadth beside its walls: that is gone.
    static func cover(of halls: [Hall]) -> (Vec2) -> Bool {
        let grounds = halls.flatMap(\.footprint)
        return { p in grounds.contains { b in
            let q = localPoint(b, p.x, p.z)
            return abs(q.x) < b.hx + 0.3 && abs(q.z) < b.hz + 0.3
        } }
    }

    // MARK: Its picture

    public func build(isFine: Bool) -> HouseMesh {
        var m = Mason(fine: isFine)
        m.setFrame(plan, 2081)
        m.raise(self)
        return m.packed()
    }
}

extension Mason {
    private static let basalt = Triple(1.18, 1.15, 1.1), hewn = Triple(1.3, 1.26, 1.2), lime = Triple(1.42, 1.34, 1.2), band = Triple(0.86, 0.3, 0.2), line = Triple(1.25, 0.86, 0.4)

    /// How much of the day reaches a place of the room: from the door, from the windows of the middle and least under the low sides.
    private static func day(_ p: Triple) -> Double {
        let away = Triple(p.x, p.y - 1.4, p.z - Hall.deep / 2 + 0.8), door = exp(-away.dot(away).squareRoot() / 3.4)
        let middle = 1 - clamp((abs(p.x) - 2.6) / 2.4), height = clamp((p.y - 0.4) / 4.6)
        return min(0.9, 0.3 + 0.42 * door + middle * (0.16 + 0.2 * height) + 0.05 * height)
    }

    mutating func raise(_ h: Hall) {
        let deep = h.plan.foundation, hz = Hall.deep / 2, t = Hall.wall
        let trim = Finish(.dressed, Self.hewn), wood = Finish(.wood, Triple(0.92, 0.82, 0.7)), clay = Finish(.roof, Triple(0.98, 0.93, 0.85))
        for q in h.walls { wall(q, deep, trim) }
        paving(h)
        // The threshold inside the wall.
        stone(Block(x: 0, z: hz - t / 2, w: Hall.door.width + 0.02, d: t + 0.06, bottom: -0.4, top: 0.012), trim, sky: (0.6, 0.8), round: 0.02)
        pillars(h, trim)
        // Benches of long worn stones, the upper row against the wall.
        for q in h.benches {
            let isAlongX = q.w > q.d, from = isAlongX ? q.x - q.w / 2 : q.z - q.d / 2, to = from + max(q.w, q.d)
            stones(along: from, to, 1.35, over: .plaster) { at, long in
                isAlongX ? Block(x: at, z: q.z, w: long - 0.014, d: q.d, bottom: 0, top: q.top) : Block(x: q.x, z: at, w: q.w, d: long - 0.014, bottom: 0, top: q.top)
            }
        }
        scroll(h.things[0], trim, wood)
        chest(h.things[1], wood)
        roofs(h, clay, wood)
        front(h, trim, wood)
    }

    /// Bare basalt with a little plaster left outside, white over a red band within.
    private mutating func wall(_ q: Block, _ deep: Double, _ trim: Finish) {
        let x = q.x - q.w / 2, X = x + q.w, z = q.z - q.d / 2, Z = z + q.d, bottom = q.bottom == 0 ? -deep - 0.08 : q.bottom, isUpper = q.bottom > Hall.low - 0.3
        let rock = Finish(.basalt, over: .plaster, Self.basalt)
        let sides = [(Triple(x, 0, Z), Triple(q.w, 0, 0), Triple(0, 0, 1)), (Triple(X, 0, z), Triple(-q.w, 0, 0), Triple(0, 0, -1)),
                     (Triple(X, 0, Z), Triple(0, 0, -q.d), Triple(1, 0, 0)), (Triple(x, 0, z), Triple(0, 0, q.d), Triple(-1, 0, 0))]
        for (a, u, out) in sides {
            let away = Vec2(q.x + out.x * (q.w / 2 + 0.1), q.z + out.z * (q.d / 2 + 0.1))
            // The upper walls of the middle look over the low roofs with their outer side.
            let isRoom = abs(away.x) < Hall.wide / 2 - 0.05 && abs(away.z) < Hall.deep / 2 - 0.05 && !(isUpper && abs(away.x) > Hall.nave)
            let sign = u.x + u.z > 0 ? 1.0 : -1, alongX = u.x != 0
            func lay(_ low: Double, _ high: Double, _ tint: Triple, _ cover: Double) {
                guard high - low > 0.002 else { return }
                var f = rock
                f.tint = tint
                sheet(Triple(a.x, low, a.z), u, Triple(0, high - low, 0), f, uneven: isRoom ? 0.6 : 1, uv: { ((alongX ? $0.x : $0.z) * sign, $0.y) },
                      light: { isRoom ? Mason.day($0) : 0.55 + 0.45 * clamp(($0.y + deep) / 1.8) }, cover: { _ in cover })
            }
            guard isRoom else { lay(bottom, q.top, Self.basalt, isUpper ? 0.5 : 0.22); continue }
            let red = max(q.bottom, min(q.top, 1.62)), gold = max(q.bottom, min(q.top, 1.72))
            lay(q.bottom, red, Self.band, 0.96)
            lay(red, gold, Self.line, 1)
            lay(gold, q.top, Self.lime, 0.97)
        }
        // The sill of a window and the underside of what spans a hole.
        if q.top < Hall.low - 0.01 || (isUpper && q.top < Hall.high - 0.01) {
            sheet(Triple(x, q.top, Z), Triple(q.w, 0, 0), Triple(0, 0, -q.d), trim, uneven: 0.4, uv: { ($0.x, -$0.z) }, light: { _ in 0.8 }, cover: { _ in 0 })
        }
        if q.bottom > 0.5 {
            quad([Triple(x, q.bottom, z), Triple(X, q.bottom, z), Triple(X, q.bottom, Z), Triple(x, q.bottom, Z)], uv: [(x, z), (X, z), (X, Z), (x, Z)], trim, sky: [0.4, 0.4, 0.4, 0.4])
        }
    }

    /// Large slabs in the middle, small stones under the sides, and between them the kerb on which the columns stand.
    private mutating func paving(_ h: Hall) {
        let inX = Hall.wide / 2 - Hall.wall, inZ = Hall.deep / 2 - Hall.wall, n = Hall.nave
        func pave(_ x: (Double, Double), _ f: Finish, _ cover: Double) {
            sheet(Triple(x.0, 0, inZ), Triple(x.1 - x.0, 0, 0), Triple(0, 0, -2 * inZ), f, uneven: 0.35, uv: { ($0.x, -$0.z) }, light: { Mason.day($0) * 1.08 }, cover: { _ in cover })
        }
        pave((-n + 0.3, n - 0.3), Finish(.paving, over: .earth, Triple(0.92, 0.9, 0.88)), 0.12)
        for s in [-1.0, 1] {
            pave(s < 0 ? (-inX, -n - 0.3) : (n + 0.3, inX), Finish(.cobbles, over: .earth, Triple(1.05, 1.02, 0.98)), 0.34)
            stones(along: -inZ, inZ, 1.7, over: nil) { Block(x: s * n, z: $0, w: 0.62, d: $1 - 0.012, bottom: -0.3, top: 0.03) }
        }
    }

    /// Columns, plastered and painted red at the foot, and the long stones that they carry.
    private mutating func pillars(_ h: Hall, _ trim: Finish) {
        let r = Hall.radius, sides = isFine ? 20 : 9
        for q in h.columns {
            let top = q.top, s = Self.day(Triple(q.x * 0.8, 1.6, q.z))
            stone(Block(x: q.x, z: q.z, w: q.w, d: q.d, bottom: 0, top: 0.24), trim, sky: (s * 0.8, s), round: 0.03)
            for (tint, a, c) in [(Self.band, 0.24, 1.3), (Self.line, 1.3, 1.38), (Self.lime, 1.38, top - 0.34)] {
                round(q.x, q.z, [(r * (1 - 0.02 * a), a), (r * (1 - 0.02 * c), c)], Finish(.plaster, tint), sides: sides, uneven: 0.004, sky: s * 1.25)
            }
            round(q.x, q.z, [(r * 0.96, top - 0.35), (r * 1.08, top - 0.3), (r * 1.34, top - 0.16)], trim, sides: sides, uneven: 0.004, sky: s * 1.2)
            stone(Block(x: q.x, z: q.z, w: q.w * 1.06, d: q.d * 1.06, bottom: top - 0.17, top: top), trim, sky: (s, s), round: 0.02)
        }
        let end = Hall.deep / 2 - Hall.wall + 0.2, joints = [-end, -3.4, 0, 3.4, end]
        for s in [-1.0, 1] {
            for (a, c) in zip(joints, joints.dropFirst()) {
                stone(Block(x: s * Hall.nave, z: (a + c) / 2, w: 0.52, d: c - a - 0.01, bottom: Hall.architrave, top: Hall.low - 0.23), trim, sky: (0.32, 0.4), round: 0.02)
            }
        }
    }

    /// The table of stone, a red cloth and the scroll open on it.
    private mutating func scroll(_ q: Block, _ trim: Finish, _ wood: Finish) {
        let s = Self.day(Triple(q.x, 0.9, q.z)) * 1.35, top = q.top, sheepskin = Finish(.plaster, Triple(1.5, 1.32, 1.02))
        for k in [-1.0, 1] {
            for j in [-1.0, 1] {
                stone(Block(x: q.x + k * (q.w / 2 - 0.1), z: q.z + j * (q.d / 2 - 0.1), w: 0.17, d: 0.17, bottom: 0, top: top - 0.3), trim, sky: (s * 0.6, s * 0.8), round: 0.02)
            }
        }
        stone(Block(x: q.x, z: q.z, w: q.w, d: q.d, bottom: top - 0.32, top: top - 0.06), Finish(.dressed, Self.hewn * 1.25), sky: (s * 0.7, s), round: 0.03)
        stone(Block(x: q.x, z: q.z, w: q.w * 0.94, d: q.d * 0.86, bottom: top - 0.06, top: top - 0.036), Finish(.wool, Triple(0.62, 0.16, 0.14)), sky: (s, s), round: 0.008)
        stone(Block(x: q.x, z: q.z, w: 0.56, d: 0.34, bottom: top - 0.036, top: top - 0.03), sheepskin, sky: (s, s))
        for k in [-1.0, 1] {
            let x = q.x + k * 0.3, y = top - 0.002
            trunk(Triple(x, y, q.z - 0.18), Triple(x, y, q.z + 0.18), k < 0 ? 0.042 : 0.03, sheepskin, sides: isFine ? 12 : 6, taper: 1, sky: (s, s))
            trunk(Triple(x, y, q.z - 0.27), Triple(x, y, q.z + 0.27), 0.012, wood, sides: 6, taper: 1, sky: (s, s))
        }
    }

    private mutating func chest(_ q: Block, _ wood: Finish) {
        let s = Self.day(Triple(q.x, 0.9, q.z)) * 1.35
        stone(Block(x: q.x, z: q.z, w: q.w, d: q.d, bottom: 0.1, top: q.top - 0.08), wood, sky: (s * 0.7, s), round: 0.015)
        stone(Block(x: q.x, z: q.z, w: q.w + 0.07, d: q.d + 0.07, bottom: q.top - 0.08, top: q.top), wood, sky: (s, s), round: 0.02)
        for k in [-1.0, 1] { stone(Block(x: q.x + k * (q.w / 2 - 0.07), z: q.z, w: 0.12, d: q.d, bottom: 0, top: 0.1), wood, sky: (s * 0.6, s * 0.6)) }
    }

    /// A row of single stones about `size` long, no two alike.
    private mutating func stones(along from: Double, _ to: Double, _ size: Double, over: Matter?, _ place: (Double, Double) -> Block) {
        let n = isFine ? max(1, Int(((to - from) / size).rounded())) : 1, long = (to - from) / Double(n)
        var a = from
        for k in 0..<n {
            let c = k == n - 1 ? to : from + long * (Double(k + 1) + 0.16 * swell(Triple(Double(k) * 1.9, from, size), 1))
            let b = place((a + c) / 2, c - a), s = Self.day(Triple(b.x, b.top, b.z)), tone = 1 + 0.16 * swell(Triple(Double(k) * 2.7, 3, from), 1)
            stone(b, Finish(.dressed, over: over, Self.hewn * tone), sky: (s * 0.8, s * 1.15), askew: 0.004, round: 0.022, cover: over == nil ? 0 : 0.16)
            a = c
        }
    }

    private mutating func roofs(_ h: Hall, _ clay: Finish, _ wood: Finish) {
        let reed = Finish(.reed, Triple(0.92, 0.84, 0.7)), sides = isFine ? 9 : 5, count = isFine ? 15 : 8
        for (i, r) in h.roofs.enumerated() {
            let x = (r.x - r.w / 2, r.x + r.w / 2), z = (r.z - r.d / 2, r.z + r.d / 2), isMiddle = i == 0, under = isMiddle ? 0.5 : 0.3
            sheet(Triple(x.0, r.bottom, z.0), Triple(r.w, 0, 0), Triple(0, 0, r.d), reed, uneven: 0.3, uv: { ($0.z, $0.x) }, light: { abs($0.z) > Hall.deep / 2 ? 0.7 : under }, cover: { _ in 0 })
            mass(x, z, (r.bottom, r.top), Finish(.roof, over: .reed, clay.tint), cover: 0.35, uneven: 0.6)
            lid(x, z, r.top, clay)
            for s in [-1.0, 1] {
                stone(Block(x: r.x, z: s * (r.d / 2 - 0.14), w: r.w, d: 0.26, bottom: r.top - 0.02, top: r.top + 0.1), clay, sky: (0.9, 1), round: 0.04)
                guard isMiddle || s * r.x > 0 else { continue }
                stone(Block(x: r.x + s * (r.w / 2 - 0.14), z: 0, w: 0.26, d: r.d - 0.5, bottom: r.top - 0.02, top: r.top + 0.1), clay, sky: (0.9, 1), round: 0.04)
            }
            // Trunks from wall to wall, closer than a man is long.
            let outer = Hall.wide / 2 + 0.16, from = isMiddle ? -Hall.nave - 0.3 : r.x > 0 ? Hall.nave : -outer, to = isMiddle ? Hall.nave + 0.3 : r.x > 0 ? outer : -Hall.nave
            let radius = isMiddle ? 0.13 : 0.1, first = -Hall.deep / 2 + 1.1, span = Hall.deep - 2.2, y = r.bottom - radius * 0.8
            for k in 0..<count {
                let at = first + span * Double(k) / Double(count - 1) + 0.08 * swell(Triple(Double(k) * 1.7, r.x, 0), 1)
                trunk(Triple(from, y, at), Triple(to, y, at), radius, wood, sides: sides, taper: 0.92, sky: (under * 1.1, under * 1.1))
            }
        }
    }

    /// The door between dressed jambs with its two leaves open, the steps, and the hewn stones at the corners and the windows.
    private mutating func front(_ h: Hall, _ trim: Finish, _ wood: Finish) {
        let hz = Hall.deep / 2, half = Hall.door.width / 2, top = Hall.door.top
        for (k, s) in h.steps.enumerated() {
            let shift = 0.05 * Double(k % 2), cuts = isFine ? [-0.5, -0.17 + shift, 0.16 - shift, 0.5] : [-0.5, 0.5]
            for (a, c) in zip(cuts, cuts.dropFirst()) {
                let part = Block(x: (a + c) / 2 * s.w, z: s.z, w: (c - a) * s.w - 0.012, d: s.d + 0.05, bottom: max(s.bottom, s.top - 0.5), top: s.top)
                let tone = 0.95 + 0.1 * swell(Triple(a * 9, Double(k), 0), 1)
                stone(part, Finish(.dressed, over: .earth, Self.hewn * tone), sky: (0.6, 1), askew: 0.006, round: 0.025, cover: 0.2)
            }
        }
        for s in [-1.0, 1] {
            var y = -0.05
            for k in 0..<5 {
                let to = k == 4 ? top : y + top / 5, wide = k % 2 == 0 ? 0.42 : 0.3
                stone(Block(x: s * (half + wide / 2 - 0.02), z: hz - 0.02, w: wide, d: 0.26, bottom: y, top: to - 0.008), trim, sky: (0.6, 0.85), askew: 0.004, round: 0.02)
                y = to
            }
            // Leaves of planks that stand open inside, against the wall.
            let leaf = hz - Hall.wall - 0.62
            beam([Triple(s * (half + 0.06), 0.05, leaf), Triple(s * (half + 0.06), top - 0.06, leaf)], side: Triple(0, 0, 1), wide: 1.14, thick: 0.08, wood, sky: (0.5, 0.6))
            for y in [0.5, 1.5, 2.5] { stone(Block(x: s * (half + 0.01), z: leaf, w: 0.05, d: 1.12, bottom: y, top: y + 0.14), wood, sky: (0.6, 0.6)) }
        }
        stone(Block(x: 0, z: hz - 0.02, w: 2 * half + 1.0, d: 0.34, bottom: top, top: top + 0.42), trim, sky: (0.75, 0.95), askew: 0.003, round: 0.03)
        stone(Block(x: 0, z: hz + 0.06, w: 2 * half + 1.3, d: 0.36, bottom: top + 0.42, top: top + 0.58), trim, sky: (0.85, 1), round: 0.03)
        guard isFine else { return }
        quoins(h.plan.foundation)
        frames(trim)
    }

    /// Long stones laid across each other at the corners.
    private mutating func quoins(_ deep: Double) {
        let hx = Hall.wide / 2, hz = Hall.deep / 2
        for sx in [-1.0, 1] {
            for sz in [-1.0, 1] {
                var y = -deep - 0.05, k = 0
                while y < Hall.low - 0.2 {
                    let turn = Triple(Double(k) * 1.3, sx * 5, sz * 3), tall = min(Hall.low - y, 0.42 + 0.1 * swell(turn, 1)), isLong = k % 2 == 0
                    let w = isLong ? 0.95 : 0.55, d = isLong ? 0.55 : 0.95, tone = 0.95 + 0.2 * swell(turn * 2.3, 1)
                    let low = 0.55 + 0.45 * clamp((y + deep) / 1.8), high = 0.55 + 0.45 * clamp((y + tall + deep) / 1.8)
                    stone(Block(x: sx * (hx + 0.02 - w / 2), z: sz * (hz + 0.02 - d / 2), w: w, d: d, bottom: y + 0.005, top: y + tall - 0.012), Finish(.dressed, Self.hewn * tone),
                          sky: (low, high), askew: 0.008, round: 0.035)
                    y += tall
                    k += 1
                }
            }
        }
    }

    /// A sill and a lintel for every window, outside.
    private mutating func frames(_ trim: Finish) {
        let hx = Hall.wide / 2, hz = Hall.deep / 2
        func frame(_ x: Double, _ z: Double, alongX: Bool, _ wide: Double, _ bottom: Double, _ high: Double, _ thick: Double) {
            for (y, tall) in [(bottom - 0.12, 0.13), (high - 0.01, 0.2)] {
                let b = alongX ? Block(x: x, z: z, w: wide + 0.4, d: thick, bottom: y, top: y + tall) : Block(x: x, z: z, w: thick, d: wide + 0.4, bottom: y, top: y + tall)
                stone(b, trim, sky: (0.7, 0.95), askew: 0.004, round: 0.02)
            }
        }
        for s in [-1.0, 1] {
            for z in [-3.4, 0, 3.4] {
                frame(s * (hx - 0.03), z, alongX: false, 0.72, 2.75, 3.45, 0.2)
                frame(s * (Hall.nave + 0.24), z, alongX: false, 1.24, 4.95, 5.75, 0.14)
            }
            frame(s * 5, -hz + 0.03, alongX: true, 0.7, 2.75, 3.45, 0.2)
            frame(0, s * (hz - 0.03), alongX: true, 1.7, 4.75, 5.7, 0.2)
        }
    }
}

extension TeachingPlace {
    /// Mark 1:21-22 in the app: since the synagogue stands, he teaches there and not in the open court of the web version, which the
    /// tests of the port keep. The way comes up from the beach, through the lanes, to the steps.
    public func inside(_ hall: Hall) -> TeachingPlace {
        let at = hall.at(0, -2.1), foot = hall.at(0.6, 10.2), door = hall.at(0, 7.4)
        let way = [Vec2(-12, 335), Vec2(-32.4, 314.6), Vec2(-32.4, 305.42), Vec2(-33.42, 301.34), Vec2(-35.46, 300.32), Vec2(-51.78, 282.98), Vec2(-50.7, 279), Vec2(-50.6, 271),
                   Vec2(-50.1, 262.58), Vec2(-52.8, 248.3), Vec2(-51.78, 239.12), Vec2(-49.74, 237.08), Vec2(-51.78, 216.68), Vec2(-53.82, 208.52), Vec2(-52.8, 202.4), Vec2(-50.76, 194.24),
                   foot, door, at]
        return TeachingPlace(court: [at.x, at.z], street: way.map { [$0.x, $0.z] }, onward: onward)
    }
}
