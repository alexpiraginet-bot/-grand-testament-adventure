// Port of src/handwork-physics.ts: jars, bowls, baskets and balls of yarn on the workshop tables. He takes them, puts them
// back, sets them on the ground or throws them; clay can break. Nothing here gives coins or joins the bag.
import Foundation

public struct Worktop {
    static let width = 1.78, depth = 0.79, height = 0.753
    public let id: Int
    public let x, z, rot, y: Double
    public let approach: Vec2
    public let box: Obstacle

    init(id: Int, box: Obstacle, approach: Vec2) {
        (self.id, self.box, self.approach) = (id, box, approach)
        (x, z, rot, y) = (box.x, box.z, box.rot, box.bottom + 0.25)
    }

    func shelf(_ slot: Int) -> Point3 {
        Point3(buildingPoint(box, Double(slot - 1) * 0.556, slot == 1 ? -0.069 : 0.051), y: y + Self.height)
    }
}

public enum WorkKind: String, CaseIterable, Sendable {
    case jar, basket, bowl, yarn
    struct Shape { let name: String, radius, foot, height, grip, mass, bounce, drag: Double }
    var shape: Shape {
        switch self {
        case .jar: return Shape(name: "jarro", radius: 0.198, foot: 0.096, height: 0.394, grip: 0.166, mass: 2.7, bounce: 0.115, drag: 0.57)
        case .basket: return Shape(name: "cesto", radius: 0.226, foot: 0.159, height: 0.234, grip: 0.126, mass: 0.69, bounce: 0.17, drag: 0.64)
        case .bowl: return Shape(name: "tigela", radius: 0.171, foot: 0.081, height: 0.134, grip: 0.071, mass: 1.0, bounce: 0.14, drag: 0.46)
        case .yarn: return Shape(name: "novelo", radius: 0.112, foot: 0.112, height: 0.224, grip: 0.112, mass: 0.39, bounce: 0.31, drag: 0.105)
        }
    }
    var clay: ClayKind? { ClayKind(rawValue: rawValue) }
}

/// The place is the bottom of the piece. Yaw and roll in radians.
public final class WorkPiece {
    public enum Mode: Sendable { case rest, held, moving, broken }
    public let id: Int
    public let kind: WorkKind
    public internal(set) var mode = Mode.rest
    public internal(set) var x, y, z: Double
    var table: Int, slot: Int
    var yaw: Double
    var vx = 0.0, vy = 0.0, vz = 0.0, roll = 0.0, rollAxis = 0.0
    var leanX = 0.0, leanZ = 0.0, spinX = 0.0, spinZ = 0.0, normalX = 0.0, normalZ = 0.0

    init(id: Int, kind: WorkKind, at p: Point3, table: Int, slot: Int, yaw: Double) {
        (self.id, self.kind, self.table, self.slot, self.yaw) = (id, kind, table, slot, yaw)
        (x, y, z) = (p.x, p.y, p.z)
    }

    public var place: Vec2 { Vec2(x, z) }
    public var point: Point3 { Point3(x: x, y: y, z: z) }
    func still() {
        mode = .rest
        (vx, vy, vz, leanX, leanZ, spinX, spinZ) = (0, 0, 0, 0, 0, 0, 0)
    }
    func put(_ p: Point3) { (x, y, z) = (p.x, p.y, p.z) }
    var loose: Bool { table < 0 && mode != .held && mode != .broken }
}

public final class Workshop {
    static let hertz = 100.0
    private static let gravity = 9.81, step = 1 / hertz, refill = 24 * Int(hertz)
    public enum Action: Equatable, Sendable {
        case take(Int), sweep(Int), table(Int), down, loose, toss, wait, space
        /// Its name in the web version, which the sounds and the crafts know.
        var id: String {
            switch self {
            case .take(let n): return "work:take-\(n)"
            case .sweep(let n): return "work:sweep-\(n)"
            case .table(let n): return "work:table-\(n)"
            default: return "work:\(self)"
            }
        }
    }
    struct Result { var ok: Bool; var note = ""; var piece: WorkPiece? }
    public struct Impact: Equatable, Sendable { public let kind: WorkKind; public let broken: Bool }

    let physics: VillagePhysics
    public let tables: [Worktop]
    public private(set) var items: [WorkPiece]
    public private(set) var held: WorkPiece?
    let debris: DebrisField
    var onImpact: ((Impact) -> Void)?
    /// People and animals in the way of a throw, and what else fills the ground.
    var bystander: ((_ x: Double, _ z: Double, _ r: Double) -> Bool)?
    var otherwiseBlocked: (_ x: Double, _ z: Double, _ r: Double) -> Bool = { _, _, _ in false }
    private(set) var dirty = false
    private var live: [Int] = []
    private var flights: Set<Int> = []
    private var returns: [(id: Int, ticks: Int)] = []
    private var touched: [Int] = []
    private var time = 0.0
    private var last: Vec2?

    init(_ physics: VillagePhysics, _ tables: [Worktop]) {
        self.physics = physics
        self.tables = tables
        items = Self.initial(tables)
        weak var me: Workshop?
        debris = DebrisField(floor: { x, z, _ in me?.floor(x, z) ?? 0 }, pass: { me?.pass($0, $1, $2, $3) ?? false })
        me = self
    }

    private static func initial(_ tables: [Worktop]) -> [WorkPiece] {
        let pairs: [[WorkKind]] = [[.jar, .basket], [.bowl, .yarn], [.jar, .bowl], [.yarn, .basket]]
        var items: [WorkPiece] = []
        for t in tables {
            for (i, kind) in pairs[t.id % pairs.count].enumerated() {
                items.append(WorkPiece(id: items.count, kind: kind, at: t.shelf(i * 2), table: t.id, slot: i * 2, yaw: t.rot + 0.23 * sin(Double(items.count) * 4)))
            }
        }
        return items
    }

    var active: Int { live.count }
    var pending: Bool { !returns.isEmpty }
    var broken: [(id: Int, seconds: Double)] { returns.map { ($0.id, Double($0.ticks) * Self.step) } }

    // MARK: Room

    private static func square(_ a: Vec2, _ b: Vec2) -> Double { pow(a.x - b.x, 2) + pow(a.z - b.z, 2) }
    private static func turn(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

    func blocked(_ x: Double, _ z: Double, _ r: Double = bodyRadius) -> Bool {
        tables.contains { abs(x - $0.x) < 1.36 && abs(z - $0.z) < 1.36 && contact(x, z, $0.box, r) != nil }
    }

    func ray(_ a: Point3, _ b: Point3, _ r: Double = 0.12) -> Double {
        let x0 = min(a.x, b.x) - 1.35, x1 = max(a.x, b.x) + 1.35, z0 = min(a.z, b.z) - 1.35, z1 = max(a.z, b.z) + 1.35
        return tables.reduce(1) { u, t in t.x < x0 || t.x > x1 || t.z < z0 || t.z > z1 ? u : min(u, impact(a, b, t.box, r)) }
    }

    private func floor(_ x: Double, _ z: Double) -> Double {
        // Trodden earth lies a little over the floor of the front room.
        let earth = physics.home(at: Vec2(x, z)).map { localPoint($0.plan, x, z).z < $0.partition - wallThickness / 2 } ?? false
        return physics.heightAt(x, z) + (earth ? 0.003 : 0)
    }

    private func dry(_ x: Double, _ z: Double, _ r: Double) -> Bool {
        physics.terrain.inside(x, z, margin: 61) && physics.terrain.heightAt(x, z) > 0.025 && !physics.blocked(x, z, radius: r)
            && !blocked(x, z, r) && !otherwiseBlocked(x, z, r)
    }

    private func clear(_ x: Double, _ z: Double, _ r: Double, _ y: Double) -> Bool {
        pass(x, z, r, y) && !items.contains { $0.loose && pow(x - $0.x, 2) + pow(z - $0.z, 2) < pow(r + $0.kind.shape.radius + 0.008, 2) }
    }

    /// Where a piece can be, away from beds, steps and everything a door sweeps.
    private func pass(_ x: Double, _ z: Double, _ r: Double, _ y: Double) -> Bool {
        if !dry(x, z, r) || floor(x, z) > y + 0.095 { return false }
        for h in physics.homesNear(Vec2(x, z)) {
            let q = localPoint(h.plan, x, z)
            if let bed = h.fixtures.first(where: { $0.kind == .mat }), abs(q.x - bed.x) < 0.655 + r, abs(q.z - bed.z) < 0.89 + r { return false }
            let out = q.z - h.plan.d / 2
            if abs(q.x - h.gate.x) < stepWidth / 2 + r && out >= -r && out <= Double(h.steps.count) * stepRun + r { return false }
            if abs(q.x - h.gate.x) > 2.5 || abs(q.z - h.gate.z) > 2.5 { continue }
            for k in 0...10 where contact(x, z, doorPose(h, Double(k) / 10), r + 0.12) != nil { return false }
        }
        return true
    }

    /// In front of him, with a free way from the hands to the ground.
    private func landing(_ p: Walker) -> Point3? {
        guard let held else { return nil }
        let r = held.kind.shape.radius, x = p.pos.x, z = p.pos.z, y = floor(x, z)
        for turn in [0, 0.32, -0.32, 0.6, -0.6] {
            let a = p.heading + turn, bx = x + 0.7 * sin(a), bz = z - 0.7 * cos(a), by = floor(bx, bz)
            if abs(by - y) > 0.25 || bystander?(bx, bz, r + 0.08) == true || !clear(bx, bz, r, by) { continue }
            let from = Point3(x: x, y: y + 0.48, z: z), to = Point3(x: bx, y: by + 0.48, z: bz)
            if physics.ray(from, to, radius: r) < 1 || ray(from, to, r) < 1 { continue }
            return Point3(x: bx, y: by, z: bz)
        }
        return nil
    }

    private func launchSpeed(_ v: WorkPiece, _ speed: Double) -> Double { clamp(2.55 - 0.23 * v.kind.shape.mass + speed * 0.32, 1.8, 3.8) }

    /// People keep walking during the flight, so the free way grows with the distance.
    private func clearArc(_ at: Point3, _ p: Walker, _ speed: Double) -> Bool {
        guard let bystander, let held else { return true }
        let length = launchSpeed(held, speed) * 1.08, steps = Int((length / 0.34).rounded(.up)), r = held.kind.shape.radius
        return !(0...steps).contains { i in
            let t = Double(i) / Double(steps), s = t * length
            return bystander(at.x + sin(p.heading) * s, at.z - cos(p.heading) * s, r + 0.23 + t * 0.36)
        }
    }

    private func slot(_ t: Worktop, _ p: Walker) -> Int? {
        var best: (slot: Int, distance: Double)?
        for i in 0..<3 where !items.contains(where: { $0.table == t.id && $0.slot == i }) {
            let s = t.shelf(i), d = Self.square(p.pos, Vec2(s.x, s.z))
            if d < best?.distance ?? .infinity && d <= 1.58 * 1.58 { best = (i, d) }
        }
        return best?.slot
    }

    // MARK: The button

    func targets(_ p: Walker, speed: Double = 0) -> [ActionTarget] {
        var list: [ActionTarget] = []
        func add(_ action: Action, _ label: String, _ anchor: Vec2, _ height: Double) {
            list.append(ActionTarget(action: .work(action), kind: .act, label: label, anchor: anchor, height: height))
        }
        guard let held else {
            for v in items where v.mode == .rest && Self.square(v.place, p.pos) <= 1.51 * 1.51 {
                let y = v.table < 0 ? v.y : tables[v.table].y
                if v.table < 0 && ray(Point3(p.pos, y: y + 0.48), Point3(v.place, y: y + 0.48), 0.015) < 1 { continue }
                add(.take(v.id), "Pegar " + v.kind.shape.name, v.place, y)
            }
            for b in debris.breaks where b.canSweep && Self.square(Vec2(b.x, b.z), p.pos) <= 1.51 * 1.51 {
                if ray(Point3(p.pos, y: b.y + 0.48), Point3(x: b.x, y: b.y + 0.48, z: b.z), 0.015) < 1 { continue }
                add(.sweep(b.id), "Recolher cacos", Vec2(b.x, b.z), b.y)
            }
            return list
        }
        for t in tables where Self.square(Vec2(t.x, t.z), p.pos) <= 2.55 * 2.55 && slot(t, p) != nil {
            let q = localPoint(t.box, p.pos.x, p.pos.z)
            add(.table(t.id), "Pôr na mesa", buildingPoint(t.box, clamp(q.x, -t.box.hx, t.box.hx), clamp(q.z, -t.box.hz, t.box.hz)), t.y)
        }
        if let at = landing(p) {
            let place = Vec2(at.x, at.z), name = held.kind.shape.name
            // The careful way comes first, so an ordinary press never drops or throws.
            add(.down, "Pôr no chão", place, at.y)
            add(.loose, "Soltar " + name, place, at.y)
            if clearArc(at, p, speed) { add(.toss, held.kind.clay == nil ? "Lançar " + name : "Lançar · frágil", place, at.y) }
            else { add(.wait, "Espere a passagem", place, at.y) }
        } else if list.isEmpty { add(.space, "Procure espaço", p.pos, floor(p.pos.x, p.pos.z)) }
        return list
    }

    func use(_ action: Action, _ p: Walker, speed: Double = 0) -> Result {
        func no(_ note: String) -> Result { Result(ok: false, note: note) }
        let feet = floor(p.pos.x, p.pos.z)
        guard let target = targets(p, speed: speed).first(where: { $0.action == .work(action) }),
              target.reachable(p, height: feet, clearLine: { physics.clearLine($0, $1) }), physics.terrain.heightAt(p.pos.x, p.pos.z) >= 0
        else { return no("Aproxime-se e vire-se para o objeto.") }
        switch action {
        case .wait: return no("Espere a passagem ou escolha um espaço livre.")
        case .space: return no("Deixe um espaço livre à sua frente para apoiar o objeto.")
        case .sweep(let n):
            debris.sweep(n)
            if let i = returns.firstIndex(where: { $0.id == n }) { returns[i].ticks = min(returns[i].ticks, 2 * Int(Self.hertz)) }
            change(items[n])
            return Result(ok: true, note: "Cacos recolhidos. A olaria vai repor a peça.")
        case .take(let id):
            let v = items[id]
            v.mode = .held
            (v.table, v.slot, v.normalX, v.normalZ) = (-1, -1, 0, 0)
            held = v
            change(v)
            return Result(ok: true, note: v.kind.clay == nil ? "Leve até uma mesa ou coloque no chão." : "Apoie com cuidado. Se lançar, a peça pode quebrar.", piece: v)
        case .table, .down, .loose, .toss: break
        }
        guard let v = held else { return no("Pegue um objeto primeiro.") }
        if case .table(let id) = action {
            let t = tables[id]
            guard let i = slot(t, p) else { return no("Chegue mais perto de um lugar livre na mesa.") }
            (v.table, v.slot, v.yaw, v.roll) = (id, i, t.rot, 0)
            v.put(t.shelf(i))
            v.still()
        } else {
            guard let at = landing(p) else { return no("Procure um espaço livre à sua frente.") }
            v.put(at)
            v.yaw = -p.heading
            if action == .down {
                v.still()
                align(v)
            } else {
                let toss = action == .toss, pace = toss ? launchSpeed(v, speed) : clamp(0.48 + speed * 0.26, 0.48, 1.7)
                if toss { flights.insert(v.id) }
                v.y = max(v.y + 0.09, feet + 1.06 - v.kind.shape.grip)
                v.vx = sin(p.heading) * pace
                v.vz = -cos(p.heading) * pace
                v.vy = toss ? 3.52 - 0.14 * v.kind.shape.mass : -0.12
                wake(v)
            }
        }
        held = nil
        change(v)
        return Result(ok: true, note: v.mode == .moving ? "" : v.table < 0 ? "Objeto apoiado no chão." : "Objeto sobre a mesa.", piece: v)
    }

    // MARK: Motion

    /// Leans it with the ground and says which way it would slide. A ball keeps its own turning.
    @discardableResult
    private func align(_ v: WorkPiece) -> Vec2 {
        let r = v.kind.shape.foot
        let tiltZ = atan2(floor(v.x + r, v.z) - floor(v.x - r, v.z), 2 * r), tiltX = -atan2(floor(v.x, v.z + r) - floor(v.x, v.z - r), 2 * r)
        v.normalZ = v.kind == .yarn ? 0 : tiltZ
        v.normalX = v.kind == .yarn ? 0 : tiltX
        return Vec2(-sin(tiltZ), sin(tiltX))
    }

    private func change(_ v: WorkPiece) {
        if !touched.contains(v.id) { touched.append(v.id) }
        dirty = true
    }
    private func wake(_ v: WorkPiece) {
        v.mode = .moving
        if !live.contains(v.id) { live.append(v.id) }
        change(v)
    }
    private func settle(_ v: WorkPiece) { live.removeAll { $0 == v.id } }

    /// Walking into a loose piece pushes it a little; it never closes a way.
    private func touch(_ p: Vec2, _ dt: Double) {
        let before = last
        last = p
        guard let before, dt >= 1e-5 else { return }
        let dx = p.x - before.x, dz = p.z - before.z, length = hypot(dx, dz)
        if length < 0.001 || length > 2.2 { return }
        for v in items where v.loose && !flights.contains(v.id) && Self.square(p, v.place) <= 2.82 * 2.82 {
            if v.y > floor(v.x, v.z) + 0.4 { continue }
            let props = v.kind.shape, d = clamp(((v.x - before.x) * dx + (v.z - before.z) * dz) / (length * length)), away = hypot(v.x - before.x, v.z - before.z)
            if hypot(v.x - before.x - dx * d, v.z - before.z - dz * d) >= props.radius + bodyRadius || d == 0 || away < 0.01 { continue }
            let x = (v.x - before.x) / away, z = (v.z - before.z) / away
            let force = clamp((dx * x + dz * z) / dt / (1 + 0.37 * props.mass), 0, 2.4)
            if v.vx * x + v.vz * z >= force || force < 0.06 { continue }
            v.vx = x * force
            v.vz = z * force
            wake(v)
        }
    }

    func advance(_ dt: Double, _ p: Vec2) {
        guard dt > 0, dt.isFinite else { return }
        let elapsed = min(dt, 0.32)
        touch(p, elapsed)
        if live.isEmpty && returns.isEmpty { return }
        time += elapsed
        while time + 1e-10 >= Self.step {
            time -= Self.step
            if !returns.isEmpty {
                debris.step(Self.step)
                for r in returns {
                    if r.ticks > 1 { returns[returns.firstIndex { $0.id == r.id }!].ticks = r.ticks - 1 } else { restock(items[r.id]) }
                }
            }
            var i = 0
            while i < live.count {
                let id = live[i]
                advance(items[id])
                if i < live.count && live[i] == id { i += 1 }
            }
        }
    }

    // MARK: The potter

    /// A free place on its first table or, when he filled that, on the nearest one. Two pieces for three places always leave one.
    private func spare(_ v: WorkPiece, _ occupied: inout Set<Int>) -> (table: Int, slot: Int) {
        let home = tables[v.id / 2], first = (v.id % 2) * 2, from = Vec2(home.x, home.z)
        func away(_ t: Worktop) -> Double { Self.square(from, Vec2(t.x, t.z)) }
        for t in tables.sorted(by: { (away($0), $0.id) < (away($1), $1.id) }) {
            for i in [first, 1, 2 - first] where occupied.insert(t.id * 3 + i).inserted { return (t.id, i) }
        }
        return (v.id / 2, first)
    }
    private var occupied: Set<Int> { Set(items.filter { $0.table >= 0 }.map { $0.table * 3 + $0.slot }) }

    private func restock(_ v: WorkPiece) {
        var taken = occupied
        let (t, i) = spare(v, &taken)
        (v.table, v.slot, v.yaw) = (t, i, tables[t].rot)
        v.put(tables[t].shelf(i))
        (v.roll, v.rollAxis, v.normalX, v.normalZ) = (0, 0, 0, 0)
        v.still()
        returns.removeAll { $0.id == v.id }
        debris.sweep(v.id)
        change(v)
    }

    /// Let go at the height of the hands on level ground it normally survives; thrown high it usually does not.
    private func strike(_ v: WorkPiece, _ speed: Double) -> Bool {
        let energy = 0.5 * v.kind.shape.mass * speed * speed, broken = v.kind == .jar ? energy > 32.2 : v.kind == .bowl ? energy > 12.6 : false
        if broken, let clay = v.kind.clay {
            debris.split(clay, v, speed: speed)
            v.still()
            v.mode = .broken
            settle(v)
            flights.remove(v.id)
            returns.removeAll { $0.id == v.id }
            returns.append((v.id, Self.refill))
            change(v)
        }
        onImpact?(Impact(kind: v.kind, broken: broken))
        return broken
    }

    // MARK: One step of a piece

    /// Meets walls and people. The normal comes from the free room around, so every kind of obstacle works alike.
    private func move(_ v: WorkPiece) {
        let r = v.kind.shape.radius, dt = Self.step
        if flights.contains(v.id), bystander?(v.x + 0.1 * v.vx, v.z + 0.1 * v.vz, r + 0.17) == true { (v.vx, v.vz) = (0, 0); return }
        let dx = dt * v.vx, dz = dt * v.vz
        if dx == 0 && dz == 0 { return }
        let x = v.x + dx, z = v.z + dz
        if pass(x, z, r, v.y) { (v.x, v.z) = (x, z); return }
        var nx = 0.0, nz = 0.0
        let probe = hypot(dx, dz) + 0.018
        for i in 0..<16 {
            let c = cos(Double(i) * .pi / 8), s = sin(Double(i) * .pi / 8)
            if pass(x + c * probe, z + s * probe, r, v.y) { nx += c; nz += s }
        }
        let approach = v.vx * nx + v.vz * nz, size = nx * nx + nz * nz
        if size > 0.01 && approach < 0 {
            let back = (1 + v.kind.shape.bounce) * approach / size
            v.vx -= back * nx
            v.vz -= back * nz
        }
        let u = v.x + dt * v.vx, w = v.z + dt * v.vz
        if pass(u, w, r, v.y) { (v.x, v.z) = (u, w); return }
        if pass(u, v.z, r, v.y) { v.x = u } else { v.vx = 0 }
        if pass(v.x, w, r, v.y) { v.z = w } else { v.vz = 0 }
    }

    private func exchange(_ v: WorkPiece, _ other: WorkPiece, lift: Double = 0) {
        let p = v.kind.shape, q = other.kind.shape, d = hypot(v.x - other.x, v.z - other.z)
        let nx = d > 0.00001 ? (v.x - other.x) / d : 1, nz = d > 0.00001 ? (v.z - other.z) / d : 0
        let approach = (v.vx - other.vx) * nx + (v.vz - other.vz) * nz
        let push = (lift - approach - min(0, approach) * min(p.bounce, q.bounce)) / (1 / p.mass + 1 / q.mass)
        if push <= 0 { return }
        v.vx += push * nx / p.mass
        v.vz += push * nz / p.mass
        other.vx -= push * nx / q.mass
        other.vz -= push * nz / q.mass
        wake(other)
    }

    private func advance(_ v: WorkPiece) {
        let p = v.kind.shape, r = p.radius, dt = Self.step, pull = Self.gravity * dt
        let ground = floor(v.x, v.z), on = v.y <= ground + 0.0005 && v.vy <= 0
        if on {
            let slope = align(v)
            v.vx += slope.x * pull
            v.vz += slope.z * pull
            let speed = hypot(v.vx, v.vz), f = speed > 0 ? max(0, 1 - p.drag * pull / speed) : 0
            v.vx *= f
            v.vz *= f
        }
        let old = v.place
        move(v)
        var below: WorkPiece?, top = -Double.infinity
        for other in items where other !== v && other.loose && Self.square(v.place, other.place) <= 0.55 * 0.55 {
            let props = other.kind.shape
            if Self.square(v.place, other.place).squareRoot() >= r + props.radius + 0.008 { continue }
            // A high throw crosses over a piece on the ground. When it comes down on it, it bounces and pushes.
            let lip = other.y + props.height
            if flights.contains(v.id) && v.y >= lip - 0.015 {
                if lip > top { (top, below) = (lip, other) }
                continue
            }
            if flights.contains(other.id) && other.y >= v.y + p.height - 0.015 { continue }
            (v.x, v.z) = (old.x, old.z)
            if other.y <= v.y + p.height && v.y <= lip { exchange(v, other) }
        }
        let floor = max(floor(v.x, v.z), top)
        if on && abs(floor - ground) < 0.025 { v.y = floor }
        v.vy -= pull
        v.y += v.vy * dt
        if v.y <= floor {
            let hit = max(0, -v.vy)
            v.y = floor
            if below == nil { flights.remove(v.id) }
            // No sound for the small taps of a fall under 20 cm.
            if hit > 2 && strike(v, hit) { return }
            if let below { exchange(v, below, lift: max(0.6, hit * 0.31)) }
            v.vy = hit > 0.45 ? hit * p.bounce : 0
            if hit > 0.45 {
                let slip = v.kind == .yarn ? 0.89 : 0.61
                v.vx *= slip
                v.vz *= slip
                v.spinX = clamp(v.vz * hit * 0.62, -1.65, 1.65)
                v.spinZ = clamp(-v.vx * hit * 0.62, -1.65, 1.65)
            }
            if v.kind == .yarn {
                let way = hypot(v.x - old.x, v.z - old.z)
                if way > 1e-5 { v.rollAxis = atan2(v.x - old.x, v.z - old.z); v.roll = Self.turn(v.roll + way / r) }
            }
        }
        if flights.contains(v.id) {
            if v.kind == .yarn {
                v.rollAxis = atan2(v.vx, v.vz)
                v.roll = Self.turn(v.roll + dt * hypot(v.vx, v.vz) / r)
            } else {
                let sweep = min(0.25, hypot(v.vx, v.vz) * 0.09), dir = atan2(v.vx, v.vz)
                v.leanX = sweep * cos(dir) * v.vy * 0.28
                v.leanZ = -sweep * sin(dir) * v.vy * 0.28
            }
        } else if v.kind != .yarn {
            // It rocks on its foot until it stands still.
            v.spinX -= dt * (102 * v.leanX + 10 * v.spinX)
            v.spinZ -= dt * (102 * v.leanZ + 10 * v.spinZ)
            v.leanX += dt * v.spinX
            v.leanZ += dt * v.spinZ
        }
        if below == nil && v.y == floor && v.vy == 0 && hypot(v.vx, v.vz) < 0.011 && hypot(v.leanX, v.leanZ) < 0.004 {
            align(v)
            v.still()
            settle(v)
            change(v)
        }
    }

    // MARK: Record, in the format of the web version

    func encode() -> String {
        var taken: Set<Int>?
        let changes: [[Any]] = touched.map { id in
            let v = items[id]
            if v.mode == .broken { return [id, "r", returns.first { $0.id == id }?.ticks ?? 1] }
            if v.mode == .held { return [id, "h"] }
            if v.table >= 0 { return [id, "t", v.table, v.slot] }
            if flights.contains(id), items.contains(where: { $0 !== v && $0.loose && Self.square($0.place, v.place) < pow($0.kind.shape.radius + v.kind.shape.radius, 2) }) {
                // Two pieces one over the other in a flight cannot be kept on the same ground.
                var now = taken ?? occupied
                let (t, i) = spare(v, &now)
                taken = now
                return [id, "t", t, i]
            }
            return [id, "g", v.x, v.z, Self.turn(v.yaw), v.roll, v.rollAxis]
        }
        let record: [String: Any] = ["version": 1, "count": items.count, "changes": changes]
        return (try? JSONSerialization.data(withJSONObject: record, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func saved() { dirty = false }

    /// Checks the whole record before anything changes. Heights, speeds and coins are never read from it.
    @discardableResult
    func restore(_ raw: String?, delivery: Bool = false) -> Bool {
        let fresh = Self.initial(tables)
        var seen: [Int] = [], back: [(id: Int, ticks: Int)] = [], carried: WorkPiece?
        func whole(_ v: Any) -> Int? { (v as? NSNumber).flatMap { let d = $0.doubleValue; return d == d.rounded() && abs(d) < 1e9 ? Int(d) : nil } }
        if let raw {
            guard raw.utf16.count <= 32000, let v = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
                  v["version"].flatMap(whole) == 1, v["count"].flatMap(whole) == fresh.count,
                  let changes = v["changes"] as? [[Any]], changes.count <= fresh.count else { return false }
            for row in changes {
                guard row.count >= 2, let id = whole(row[0]), fresh.indices.contains(id), !seen.contains(id), let mode = row[1] as? String else { return false }
                seen.append(id)
                let item = fresh[id]
                switch (mode, row.count) {
                case ("r", 3):
                    guard item.kind.clay != nil, let ticks = whole(row[2]), (1...Self.refill).contains(ticks) else { return false }
                    item.mode = .broken
                    (item.table, item.slot) = (-1, -1)
                    back.append((id, ticks))
                case ("h", 2):
                    if carried != nil || delivery { return false }
                    item.mode = .held
                    (item.table, item.slot) = (-1, -1)
                    carried = item
                case ("t", 4):
                    guard let t = whole(row[2]), tables.indices.contains(t), let i = whole(row[3]), (0...2).contains(i) else { return false }
                    (item.table, item.slot, item.yaw) = (t, i, tables[t].rot)
                    item.put(tables[t].shelf(i))
                case ("g", 7):
                    let n = row[2...].compactMap { ($0 as? NSNumber)?.doubleValue }
                    guard n.count == 5, n.allSatisfy(\.isFinite), physics.terrain.inside(n[0], n[1], margin: 61), n[2...].allSatisfy({ abs($0) <= .pi }) else { return false }
                    let y = floor(n[0], n[1])
                    if !pass(n[0], n[1], item.kind.shape.radius, y) { return false }
                    (item.table, item.slot, item.yaw, item.roll, item.rollAxis) = (-1, -1, n[2], n[3], n[4])
                    item.put(Point3(x: n[0], y: y, z: n[1]))
                    align(item)
                default: return false
                }
            }
        }
        var places = Set<Int>(), loose: [WorkPiece] = []
        for item in fresh where item !== carried && item.mode != .broken {
            if item.table >= 0 {
                if !places.insert(item.table * 3 + item.slot).inserted { return false }
            } else {
                if loose.contains(where: { Self.square(item.place, $0.place) < pow($0.kind.shape.radius + item.kind.shape.radius - 0.002, 2) }) { return false }
                loose.append(item)
            }
        }
        (items, held, returns, touched) = (fresh, carried, back, seen)
        debris.clear()
        flights = []
        live = []
        (dirty, time, last) = (false, 0, nil)
        return true
    }
}
