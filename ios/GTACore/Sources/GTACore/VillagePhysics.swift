// Port of src/village-physics.ts: oriented boxes in an 8 m grid. The order of each cell list is
// the insertion order, because the sliding result depends on it.
import Foundation

public let bodyRadius = 0.30
public let bodyHeight = 1.78
public let bodyStep = 0.26
/// He steps over a coil of rope that lies there. A basket is no stair: his shins push it, or he goes round.
let looseStep = 0.12
public let doorSeconds = 0.69
private let bodySlice = 0.06
private let eps = 1e-5
private let cell = 8.0

private struct Grid<T> {
    var cells: [Int: [T]] = [:]
    static func key(_ x: Double, _ z: Double) -> Int { Int(floor(x / cell)) + Int(floor(z / cell)) * 65536 }
    mutating func put(_ o: T, _ x: Double, _ z: Double, _ r: Double) {
        let x0 = Int(floor((x - r) / cell)), x1 = Int(floor((x + r) / cell))
        let z0 = Int(floor((z - r) / cell)), z1 = Int(floor((z + r) / cell))
        for j in z0...z1 { for i in x0...x1 { cells[i + j * 65536, default: []].append(o) } }
    }
    /// True when the object was in the cells it covers.
    mutating func remove(_ o: T, _ x: Double, _ z: Double, _ r: Double) -> Bool where T: AnyObject {
        let x0 = Int(floor((x - r) / cell)), x1 = Int(floor((x + r) / cell))
        let z0 = Int(floor((z - r) / cell)), z1 = Int(floor((z + r) / cell))
        var found = false
        for j in z0...z1 {
            for i in x0...x1 {
                guard let k = cells[i + j * 65536]?.firstIndex(where: { $0 === o }) else { continue }
                cells[i + j * 65536]?.remove(at: k)
                found = true
            }
        }
        return found
    }
    func at(_ x: Double, _ z: Double) -> [T] { cells[Self.key(x, z)] ?? [] }
}

/// Circle against an oriented rectangle: the minimum translation, or nil.
public func contact(_ x: Double, _ z: Double, _ b: Obstacle, _ r: Double) -> Vec2? {
    if b.hx == 0 && b.hz == 0 { return nil }
    let c = cos(b.rot), s = sin(b.rot)
    let dx = x - b.x, dz = z - b.z
    let lx = c * dx - s * dz, lz = s * dx + c * dz
    if abs(lx) >= b.hx + r || abs(lz) >= b.hz + r { return nil }
    var vx = lx - clamp(lx, -b.hx, b.hx)
    var vz = lz - clamp(lz, -b.hz, b.hz)
    let d2 = vx * vx + vz * vz
    if d2 >= r * r { return nil }
    if d2 < 1e-18 {
        if b.hx - abs(lx) < b.hz - abs(lz) {
            vx = (lx < 0 ? -1 : 1) * (b.hx + r + 0.00001) - lx
            vz = 0
        } else {
            vx = 0
            vz = (lz < 0 ? -1 : 1) * (b.hz + r + 0.00001) - lz
        }
    } else {
        let k = (r + 0.00001) / d2.squareRoot() - 1
        vx *= k
        vz *= k
    }
    return Vec2(x: c * vx + s * vz, z: c * vz - s * vx)
}

/// First impact of a padded box on the segment, as a fraction; infinity when it misses.
public func impact(_ a: Point3, _ b: Point3, _ box: Obstacle, _ pad: Double = 0) -> Double {
    let p = localPoint(box, a.x, a.z), q = localPoint(box, b.x, b.z)
    var lo = 0.0, hi = 1.0
    func cuts(_ x: Double, _ d: Double, _ low: Double, _ high: Double) -> Bool {
        if abs(d) < 1e-9 { return x >= low - pad && x <= high + pad }
        let i = (low - pad - x) / d, j = (high + pad - x) / d
        lo = max(lo, min(i, j))
        hi = min(hi, max(i, j))
        return hi >= lo
    }
    if cuts(p.x, q.x - p.x, -box.hx, box.hx) && cuts(p.z, q.z - p.z, -box.hz, box.hz) &&
        cuts(a.y, b.y - a.y, box.bottom, box.top) { return lo }
    return .infinity
}

public final class Door {
    public let home: Dwelling
    public let leaf: Obstacle
    public fileprivate(set) var fraction: Double
    public fileprivate(set) var open: Bool
    public fileprivate(set) var moving = false
    init(home: Dwelling, open: Bool) {
        self.home = home
        self.open = open
        fraction = open ? 1 : 0
        leaf = doorPose(home, fraction)
    }
}

public enum DoorResult: String, Sendable { case swing, standClear = "stand-clear", moving }

private func swingingInto(_ home: Dwelling, _ from: Double, _ to: Double, _ p: Vec2) -> Bool {
    let steps = max(1, Int(ceil(abs(to - from) * 50)))
    for i in 1...steps {
        let pose = doorPose(home, from + (to - from) * Double(i) / Double(steps))
        if contact(p.x, p.z, pose, bodyRadius + 0.001) != nil { return true }
    }
    return false
}

public final class VillagePhysics {
    public let terrain: Terrain
    public let segments: Int
    public let homes: [Dwelling]
    /// Rooms for many people, with a floor and steps of their own.
    public let halls: [Hall]
    public private(set) var doors: [Int: Door] = [:]
    /// Bodies that block walkers, sight lines and the full 3D volume of the player.
    private var bodies = Grid<Obstacle>()
    private var sight = Grid<Obstacle>()
    /// The rails and boards of the piers. A hand reaches over them, so they stop the camera and nothing else.
    private var rails = Grid<Obstacle>()
    private var volumes = Grid<Obstacle>()
    private var crowns = Grid<Foliage>()
    private var nearby = Grid<Dwelling>()
    private var moving: [Door] = []
    private let initialOpen: Set<Int>
    public private(set) var bodyCount = 0
    /// He has leaned on something light for a moment: his legs go on through it, and it goes out of his way.
    var shoves = false

    /// `isHollow`: the houses stand on nothing, as in the web version, for whoever compares with it.
    public init(_ t: Terrain, homes: [Dwelling], extras: [Obstacle] = [], halls: [Hall] = [], segments: Int? = nil, isHollow: Bool = false) {
        terrain = t
        self.homes = homes
        self.halls = halls
        self.segments = segments ?? t.n - 1
        initialOpen = Set(homes.filter { $0.id % 13 == 7 }.map(\.id))
        for o in extras { add(o) }
        for h in homes {
            let b = h.plan
            let radius = hypot(b.w, b.d) * 0.5
            nearby.put(h, b.x, b.z, radius + 3)
            for part in h.walls {
                let wall = solid(b, part)
                // On a slope the floor lies higher than a man over the street below. The stone goes down to the ground there, and nobody walks into it.
                if part.bottom <= 0, !isHollow { wall.bottom -= b.foundation }
                add(wall, walk: part.bottom < 1.9)
            }
            for part in h.roofs + h.posts { add(solid(b, part), walk: part.bottom < 1.9) }
            for f in h.fixtures where f.radius != 0 {
                let c = buildingPoint(b, f.x, f.z)
                add(Obstacle(x: c.x, z: c.z, hx: f.radius, hz: f.radius, rot: b.rot, bottom: b.y, top: b.y + f.h))
            }
            // The boom sees the plinth and every riser. Feet use the profile in heightAt.
            sight.put(Obstacle(x: b.x, z: b.z, hx: b.w / 2, hz: b.d / 2, rot: b.rot, bottom: b.y - b.foundation, top: b.y),
                      b.x, b.z, radius + 2.5)
            for step in h.steps {
                let box = solid(b, step)
                sight.put(box, box.x, box.z, hypot(box.hx, box.hz) + 2.5)
            }
            let door = Door(home: h, open: initialOpen.contains(h.id))
            add(door.leaf, extra: 1.64)
            doors[h.id] = door
        }
        for h in halls {
            for o in h.solids { add(o, walk: o.bottom < h.plan.y + 1.9) }
            // The camera meets the floor and the steps, as in a house.
            for o in h.ground { sight.put(o, o.x, o.z, hypot(o.hx, o.hz) + 2.5) }
        }
    }

    private func add(_ o: Obstacle, walk: Bool = true, extra: Double = 0) {
        let reach = hypot(o.hx, o.hz) + extra
        if walk { bodies.put(o, o.x, o.z, reach + 1); bodyCount += 1 }
        volumes.put(o, o.x, o.z, reach + bodyRadius)
        sight.put(o, o.x, o.z, reach + 2.5)
    }

    /// Collider for manual movement only.
    public func addBody(_ o: Obstacle) { volumes.put(o, o.x, o.z, hypot(o.hx, o.hz) + bodyRadius) }

    /// Only sight lines and the camera meet it.
    public func addScreen(_ o: Obstacle) { sight.put(o, o.x, o.z, hypot(o.hx, o.hz) + 2.5) }

    /// Only the camera meets it.
    public func addRail(_ o: Obstacle) { rails.put(o, o.x, o.z, hypot(o.hx, o.hz) + 2.5) }

    /// The camera goes round leaves, and nothing else meets them.
    func addFoliage(_ f: Foliage) { crowns.put(f, f.x, f.z, f.radius + Self.armReach) }
    /// The farthest that the arm of the camera reaches on land.
    static let armReach = 3.6
    func foliage(at p: Vec2) -> [Foliage] { crowns.at(p.x, p.z).filter { hypot($0.x - p.x, $0.z - p.z) < $0.radius + Self.armReach } }

    /// A thing outside the houses: it blocks feet, sight lines and the camera.
    public func addObstacle(_ o: Obstacle) { add(o) }

    /// Moves a thing given to `addObstacle` or `extras`, in every grid that holds it.
    public func replaceObstacle(_ o: Obstacle, with next: Obstacle) {
        let before = hypot(o.hx, o.hz)
        let full = bodies.remove(o, o.x, o.z, before + 1)
        let solid = volumes.remove(o, o.x, o.z, before + bodyRadius)
        let visible = sight.remove(o, o.x, o.z, before + 2.5)
        o.assign(next)
        let after = hypot(o.hx, o.hz)
        if full { bodies.put(o, o.x, o.z, after + 1) }
        if solid { volumes.put(o, o.x, o.z, after + bodyRadius) }
        if visible { sight.put(o, o.x, o.z, after + 2.5) }
    }

    /// Every solid near a point, foundations, steps, rails and doors included. The order never changes between runs.
    public func surfaces(near p: Vec2, within r: Double) -> [Obstacle] {
        var found: [Obstacle] = [], seen = Set<ObjectIdentifier>()
        for j in Int(floor((p.z - r) / cell))...Int(floor((p.z + r) / cell)) {
            for i in Int(floor((p.x - r) / cell))...Int(floor((p.x + r) / cell)) {
                for source in [sight, volumes] {
                    for o in source.cells[i + j * 65536] ?? [] {
                        let d = r + o.hx + o.hz
                        if abs(o.x - p.x) < d && abs(o.z - p.z) < d && seen.insert(ObjectIdentifier(o)).inserted { found.append(o) }
                    }
                }
            }
        }
        return found
    }

    /// What stops the body in the cell of a point.
    func solids(at x: Double, _ z: Double) -> [Obstacle] { volumes.at(x, z) }

    /// The solids and houses of every cell between two corners.
    func cells(from a: Vec2, to b: Vec2) -> [(solids: [Obstacle], homes: [Dwelling])] {
        let left = Int(floor(a.x / cell)), right = Int(floor(b.x / cell)), top = Int(floor(a.z / cell)), bottom = Int(floor(b.z / cell))
        var list: [(solids: [Obstacle], homes: [Dwelling])] = []
        for i in left...right {
            for j in top...bottom {
                let key = i + j * 65536
                list.append((solids: volumes.cells[key] ?? [], homes: nearby.cells[key] ?? []))
            }
        }
        return list
    }

    public func homesNear(_ p: Vec2) -> [Dwelling] { nearby.at(p.x, p.z) }
    /// What stands upright and thin within some metres.
    func poles(near p: Vec2) -> [Obstacle] { sight.at(p.x, p.z).filter { $0.isPole && $0.top - $0.bottom > 1 } }

    /// The house whose floor contains the point.
    public func home(at p: Vec2) -> Dwelling? {
        nearby.at(p.x, p.z).first {
            let q = localPoint($0.plan, p.x, p.z)
            return abs(q.x) <= $0.plan.w / 2 && abs(q.z) <= $0.plan.d / 2
        }
    }

    public func hall(at p: Vec2) -> Hall? { halls.first { $0.contains(p) } }
    /// In a house or in a hall.
    public func isInside(_ p: Vec2) -> Bool { home(at: p) != nil || hall(at: p) != nil }
    /// What keeps the rain off there, as the picture knows it.
    public func shelter(at p: Vec2) -> Dwelling? { home(at: p) ?? hall(at: p)?.shelter }

    /// Under the slab of the rear rooms. The front of a house is an open court.
    public func isRoofed(_ p: Vec2, feet y: Double) -> Bool {
        if let h = hall(at: p) { return y < h.plan.y + Hall.low }
        guard let h = home(at: p), let slab = h.roofs.first else { return false }
        let q = localPoint(h.plan, p.x, p.z)
        return y < h.plan.y + slab.bottom && abs(q.x - slab.x) < slab.w / 2 && abs(q.z - slab.z) < slab.d / 2
    }

    public func ground(_ x: Double, _ z: Double) -> Double { renderedGroundHeight(terrain, x, z, segments: segments) }

    public func heightAt(_ x: Double, _ z: Double) -> Double {
        let ground = ground(x, z)
        var y = ground
        for h in halls { if let floor = h.floor(x, z, ground: ground) { return floor } }
        for h in nearby.at(x, z) {
            let b = h.plan
            let p = localPoint(b, x, z)
            let out = p.z - b.d / 2
            if abs(p.x) <= b.w / 2 && abs(p.z) <= b.d / 2 { return b.y }
            if out < 0 || out > stepRun * Double(h.steps.count) || abs(p.x - h.gate.x) > stepWidth / 2 { continue }
            let u = out / stepRun
            let i = min(h.steps.count - 1, Int(u))
            let top = b.y + h.steps[i].top
            let next = i + 1 < h.steps.count ? b.y + h.steps[i + 1].top : ground
            y = max(y, top + (next - top) * clamp((u - Double(i) - 0.33) / 0.67))
        }
        return y
    }

    /// Height of the physical tread edge under a leading foot.
    public func riserAt(_ x: Double, _ z: Double, feetY: Double) -> Double {
        for h in nearby.at(x, z) {
            let b = h.plan
            let p = localPoint(b, x, z)
            let u = (p.z - b.d / 2) / stepRun
            if u < 0 || u >= Double(h.steps.count) || abs(p.x - h.gate.x) > stepWidth / 2 { continue }
            let i = Int(u)
            if u - Double(i) < 0.33 { continue }
            let top = b.y + h.steps[i].top
            let bottom = i + 1 < h.steps.count ? b.y + h.steps[i + 1].top : ground(x, z)
            if feetY <= top + 0.002 && feetY >= bottom - 0.002 { return top - bottom }
        }
        for h in halls { if let rise = h.riser(x, z, feetY: feetY, ground: ground(x, z)) { return rise } }
        return 0
    }

    public func blocked(_ x: Double, _ z: Double, radius: Double = bodyRadius) -> Bool {
        bodies.at(x, z).contains { contact(x, z, $0, radius) != nil }
    }
    func walkSolids(_ x: Double, _ z: Double) -> [Obstacle] { bodies.at(x, z) }

    public func cameraSolid(_ x: Double, _ y: Double, _ z: Double, radius r: Double = 0.14) -> Bool {
        sight.at(x, z).contains { y >= $0.bottom - r && y <= $0.top + r && contact(x, z, $0, max(0.00001, r)) != nil }
    }

    /// Something that stops the camera is that near this point already, so that no way out of it is free.
    func cameraIsShut(_ p: Point3, radius r: Double) -> Bool {
        let shuts: (Obstacle) -> Bool = { p.y >= $0.bottom - r && p.y <= $0.top + r && !$0.isPole && contact(p.x, p.z, $0, r) != nil }
        return sight.at(p.x, p.z).contains(where: shuts) || rails.at(p.x, p.z).contains(where: shuts)
    }

    /// Fraction of the segment that is free, 1 when nothing is hit.
    public func ray(_ a: Point3, _ b: Point3, radius r: Double = 0.12) -> Double { ray(a, b, r, sight) }

    /// What stops the camera on its way from the hero: the village and the piers.
    public func cameraRay(_ a: Point3, _ b: Point3, radius r: Double) -> Double { min(ray(a, b, r, sight), ray(a, b, r, rails)) }

    /// The arm of the camera behind him. A thin pole hides nothing and does not stop it. With `firm` it also goes past what it is behind only for
    /// a moment: a trunk, or the cloth of an awning that he walks under.
    func armRay(_ a: Point3, _ b: Point3, radius r: Double, firm: Bool = false) -> Double {
        let skip: (Obstacle) -> Bool = firm ? { $0.isSlight || $0.isPole } : { $0.isPole }
        return min(ray(a, b, r, sight, skip), ray(a, b, r, rails, skip))
    }

    private func ray(_ a: Point3, _ b: Point3, _ r: Double, _ sight: Grid<Obstacle>, _ skip: ((Obstacle) -> Bool)? = nil) -> Double {
        var u = 1.0
        let dx = b.x - a.x, dz = b.z - a.z
        let n = max(1, Int(ceil(hypot(dx, dz) / 3.5)))
        let pad = abs(r) + eps, d2 = dx * dx + dz * dz
        let low = min(a.y, b.y) - pad, high = max(a.y, b.y) + pad
        var previous: Int?
        for i in 0...n {
            let t = Double(i) / Double(n)
            if t >= u + 1 / Double(n) { break }
            let key = Grid<Obstacle>.key(a.x + dx * Double(i) / Double(n), a.z + dz * Double(i) / Double(n))
            if key == previous { continue }
            previous = key
            for box in sight.cells[key] ?? [] {
                if box.top < low || box.bottom > high { continue }
                let x = box.x - a.x, z = box.z - a.z
                let side = dx * z - dz * x, along = dx * x + dz * z
                let beyond = max(0, -along, along - u * d2)
                let hx = box.hx + pad, hz = box.hz + pad
                if side * side + beyond * beyond > d2 * (hx * hx + hz * hz) || skip?(box) == true { continue }
                u = min(u, impact(a, b, box, r))
            }
        }
        return u
    }

    public func clearLine(_ a: Vec2, _ b: Vec2) -> Bool {
        ray(Point3(a, y: heightAt(a.x, a.z) + 1.08), Point3(b, y: heightAt(b.x, b.z) + 1.08), radius: 0.012) == 1
    }

    /// Only a grounded walker can step up.
    public func supportAt(_ x: Double, _ z: Double, feetY: Double, grounded: Bool) -> Double {
        var floor = heightAt(x, z)
        let limit = feetY + (grounded ? bodyStep : 0) + eps
        for o in volumes.at(x, z) where o.top > floor && o.top <= limit && o.top.isFinite && !(o.isLoose && grounded && o.top > feetY + looseStep) {
            if contact(x, z, o, bodyRadius) != nil { floor = o.top }
        }
        return floor
    }

    public func ceilingAt(_ x: Double, _ z: Double, feetY: Double) -> Double {
        var ceiling = Double.infinity
        for o in volumes.at(x, z) {
            if o.bottom <= feetY + eps || o.bottom >= ceiling || !o.top.isFinite || o.top <= o.bottom { continue }
            if contact(x, z, o, bodyRadius) != nil { ceiling = o.bottom }
        }
        return ceiling
    }

    /// From here to there in one straight line, without a wall or somebody in between.
    func walks(_ a: Vec2, _ b: Vec2, _ busy: @escaping (Double, Double) -> Bool) -> Bool {
        distance(moveBody(a, dx: b.x - a.x, dz: b.z - a.z, feetY: heightAt(a.x, a.z), grounded: true, other: busy), b) < 0.002
    }

    /// Horizontal motion of an upright body, in slices of at most 6 cm.
    public func moveBody(_ start: Vec2, dx: Double, dz: Double, feetY: Double, grounded: Bool,
                         other: (Double, Double) -> Bool = { _, _ in false }) -> Vec2 {
        var out = start
        let n = max(1, Int(ceil(hypot(dx, dz) / bodySlice)))
        var feet = feetY
        var standing = grounded

        func leaving(_ o: Obstacle, _ push: Vec2) -> Bool {
            guard let before = contact(out.x, out.z, o, bodyRadius) else { return false }
            let deep = before.x * before.x + before.z * before.z, then = push.x * push.x + push.z * push.z
            // A thing came to lie against him: past it is a way out as well, or the wall on his other side would hold him there.
            return before.x * push.x + before.z * push.z >= 0 && (deep > then + 1e-12 || o.isLoose && deep > 1e-6 && deep > then - 1e-12)
        }
        func tryStep(_ mx: Double, _ mz: Double) -> Bool {
            var x = out.x + mx, z = out.z + mz
            let low = feet + (standing ? bodyStep : 0) + eps
            let high = feet + bodyHeight - eps
            for _ in 0..<4 {
                var changed = false
                for box in volumes.at(x, z) {
                    if box.top <= (box.isLoose && standing ? feet + looseStep : low) || box.bottom >= high || shoves && box.isLight { continue }
                    guard let push = contact(x, z, box, bodyRadius), !leaving(box, push) else { continue }
                    x += push.x
                    z += push.z
                    changed = true
                }
                if !changed { break }
            }
            let travel = hypot(x - out.x, z - out.z)
            if travel > bodySlice + 4 * eps || other(x, z) { return false }
            let floor = supportAt(x, z, feetY: feet, grounded: standing)
            if floor > low {
                // In flight, admit only the rendered ground up to a 60% grade.
                if standing || floor - low > min(bodyStep * 0.1, 0.6 * travel) || abs(floor - ground(x, z)) > eps { return false }
            }
            let head = max(feet, floor) + bodyHeight - eps
            for box in volumes.at(x, z) {
                if box.top <= (box.isLoose && standing ? feet + looseStep : low) || box.bottom >= head || shoves && box.isLight { continue }
                guard let push = contact(x, z, box, bodyRadius) else { continue }
                if box.bottom >= high || !leaving(box, push) { return false }
            }
            if standing {
                if floor < feet - bodyStep - eps { standing = false } else { feet = floor }
            }
            out = Vec2(x: x, z: z)
            return true
        }
        let sx = dx / Double(n), sz = dz / Double(n)
        for _ in 0..<n {
            if !tryStep(sx, sz) && dx != 0 && dz != 0 && !tryStep(sx, 0) { _ = tryStep(0, sz) }
        }
        return out
    }

    public func toggle(_ id: Int, from p: Vec2) -> DoorResult {
        guard let door = doors[id], !door.moving else { return .moving }
        if swingingInto(door.home, door.fraction, door.open ? 0 : 1, p) { return .standClear }
        door.open.toggle()
        door.moving = true
        moving.append(door)
        return .swing
    }

    /// The leaf stops and reverses rather than sweep through a person.
    public func step(_ dt: Double, player: Vec2) {
        guard dt > 0 else { return }
        for door in moving {
            let next = clamp(door.fraction + (door.open ? 1 : -1) * dt / doorSeconds)
            if swingingInto(door.home, door.fraction, next, player) { door.open.toggle(); continue }
            door.fraction = next
            door.leaf.assign(doorPose(door.home, next))
            if next == (door.open ? 1 : 0) { door.moving = false }
        }
        moving.removeAll { !$0.moving }
    }

    public var isMoving: Bool { !moving.isEmpty }

    public var openDoors: [Int] { homes.map(\.id).filter { doors[$0]?.open == true } }

    /// The leaf stands open or shut at once, for a scene that begins there.
    func set(_ id: Int, open: Bool) {
        guard let door = doors[id] else { return }
        moving.removeAll { $0 === door }
        (door.open, door.moving, door.fraction) = (open, false, open ? 1 : 0)
        door.leaf.assign(doorPose(door.home, door.fraction))
    }

    public func restore(open: [Int]? = nil) {
        let state = open.map(Set.init) ?? initialOpen
        moving = []
        for h in homes {
            guard let door = doors[h.id] else { continue }
            door.open = state.contains(h.id)
            door.fraction = door.open ? 1 : 0
            door.moving = false
            door.leaf.assign(doorPose(h, door.fraction))
        }
    }
}
