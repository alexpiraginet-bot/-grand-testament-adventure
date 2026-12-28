// Port of src/cartography-route.ts: footpaths on the live collision grid, through the doors of the houses. A mark may be
// anywhere on the map, but the search is of the size of a village. It runs in small steps, so that no frame waits for it.
import Foundation

public enum WalkLimits {
    public static let radius = 720.0, nodes = 7600, sample = 0.092, step = 0.255
    /// How close he must be to the pull at the back of an open leaf.
    public static let rearApproach = 0.62
}

/// What the search asks the world.
public struct WalkMesh {
    public var blocked: (Double, Double) -> Bool
    public var clearLine: ((Vec2, Vec2) -> Bool)?
    public var height: ((Double, Double) -> Double)?
    public var homes: [Dwelling] = []
    public var gateOpen: ((Int) -> Bool)?

    public init(blocked: @escaping (Double, Double) -> Bool, height: ((Double, Double) -> Double)? = nil, homes: [Dwelling] = [],
                clearLine: ((Vec2, Vec2) -> Bool)? = nil, gateOpen: ((Int) -> Bool)? = nil) {
        self.blocked = blocked
        self.height = height
        self.homes = homes
        self.clearLine = clearLine
        self.gateOpen = gateOpen
    }

    /// The body goes straight from one place to the other, with no step too high.
    public func canWalk(_ a: Vec2, _ b: Vec2) -> Bool {
        guard a.isFinite, b.isFinite else { return false }
        let pieces = max(1, (GTACore.distance(a, b) / WalkLimits.sample).rounded(.up))
        guard pieces <= (WalkLimits.radius / WalkLimits.sample).rounded(.up) else { return false }
        var last: Double?
        for i in 0...Int(pieces) {
            let u = Double(i) / pieces, x = a.x + (b.x - a.x) * u, z = a.z + (b.z - a.z) * u
            if blocked(x, z) { return false }
            if let height {
                let h = height(x, z)
                if !h.isFinite { return false }
                if let last, abs(h - last) > WalkLimits.step { return false }
                last = h
            }
        }
        return true
    }

    func home(at p: Vec2) -> Dwelling? {
        homes.first { h in
            let b = h.plan
            if abs(p.x - b.x) + abs(p.z - b.z) > b.w + b.d { return false }
            let q = localPoint(b, p.x, p.z)
            return abs(q.x) <= b.w / 2 && abs(q.z) <= b.d / 2
        }
    }
}

extension Vec2 { var isFinite: Bool { x.isFinite && z.isFinite } }

extension Dwelling {
    /// In front of the entrance, on the street.
    public var doorstep: Vec2 { buildingPoint(plan, gate.x, plan.d / 2 + 0.62) }
    /// Within reach of the handle from inside, clear of the swing of the leaf.
    var insideHandle: Vec2 { buildingPoint(plan, gate.x + 0.84, gate.z - 1.28) }
}

public struct Footpath: Equatable, Sendable {
    public var points: [Vec2] = []
    /// The house whose door must be opened, or closed, at the end of these points.
    public var gate: Int?
    public var visits = 0
    /// The door has to be closed instead, and he stands behind its leaf.
    public var close = false, rear = false
}

/// Weighted A* for one stretch. Inside a house the grid follows its walls and does not leave them.
private final class WalkLeg {
    private struct Cell { let at: Vec2; let i, j: Int; let g, f: Double; let parent: Int }
    private static let directions = [(1, 0), (0, 1), (-1, 0), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]

    let mesh: WalkMesh
    let start, end: Vec2
    private let scope, fixture: Dwelling?
    private let length, step, limit: Double
    private let across, along: Double
    private let local: Vec2?
    private(set) var visits = 0
    /// Set when the search is over; empty when there is no way.
    private(set) var points: [Vec2]?

    private var cells: [Cell] = [], heap: [Int] = []
    private var best: [Int: Double] = [0: 0], closed: Set<Int> = []
    // Straightening of the staircase that the grid leaves.
    private var raw: [Vec2] = [], smooth: [Vec2] = [], corner = 0, reach = 0, far = 0, test = 0

    init(_ mesh: WalkMesh, _ start: Vec2, _ end: Vec2, budget: Int, scope: Dwelling? = nil, fixture: Dwelling? = nil) {
        self.mesh = mesh
        (self.start, self.end, self.scope, self.fixture) = (start, end, scope, fixture)
        length = distance(start, end)
        step = scope != nil ? 0.205 : length <= 12 ? 0.412 : length <= 80 ? 0.636 : 1.02
        limit = Double(max(0, min(WalkLimits.nodes, budget)))
        let angle = scope?.plan.rot ?? 0
        (across, along) = (cos(angle) * step, sin(angle) * step)
        local = scope.map { localPoint($0.plan, start.x, start.z) }
        if length < 0.03 { points = [end] } else if length < 20 && mesh.canWalk(start, end) { points = [start, end] }
        cells = [Cell(at: start, i: 0, j: 0, g: 0, f: 0, parent: -1)]
        heap = [0]
    }

    /// Up to four places of the grid, or one try to cut a corner.
    func advance() {
        guard points == nil else { return }
        if !raw.isEmpty { straighten(); return }
        while let now = pop() {
            if Double(visits) >= limit { points = []; return }
            let c = cells[now], key = Self.key(c.i, c.j)
            if closed.contains(key) || c.g > best[key]! { continue }
            visits += 1
            closed.insert(key)
            if let fixture, distance(c.at, end) < 1.29, isInside(c.at, fixture), mesh.clearLine?(c.at, end) != false { trace(now, to: c.at); return }
            if distance(c.at, end) < step * 1.75 && mesh.canWalk(c.at, end) { trace(now, to: end); return }
            for d in Self.directions { open(c, now, d) }
            if visits % 4 == 0 { if heap.isEmpty { break }; return }
        }
        points = []
    }

    private func isInside(_ p: Vec2, _ h: Dwelling) -> Bool {
        let q = localPoint(h.plan, p.x, p.z)
        return abs(q.x) <= h.plan.w / 2 && abs(q.z) <= h.plan.d / 2
    }

    private func open(_ c: Cell, _ parent: Int, _ d: (Int, Int)) {
        let i = c.i + d.0, j = c.j + d.1, key = Self.key(i, j)
        if closed.contains(key) { return }
        let g = c.g + (d.0 != 0 && d.1 != 0 ? 2.0.squareRoot() : 1) * step
        if g > length * 1.8 + 38 || g >= (best[key] ?? .infinity) - 1e-7 { return }
        let u = Double(i), v = Double(j)
        if let local, let b = scope?.plan {
            let x = local.x + u * step, z = local.z + v * step
            if abs(x) > b.w / 2 || z < -b.d / 2 || z > b.d / 2 + 0.7 { return }
        }
        let p = Vec2(start.x + u * across + v * along, start.z - u * along + v * across)
        if mesh.blocked(p.x, p.z) { closed.insert(key); return }
        guard mesh.canWalk(c.at, p) else { return }
        best[key] = g
        let dx = end.x - p.x, dz = end.z - p.z
        let x = abs(dx * across - dz * along) / step, z = abs(dx * along + dz * across) / step
        let left = max(x, z) + (2.0.squareRoot() - 1) * min(x, z)
        cells.append(Cell(at: p, i: i, j: j, g: g, f: g + left * 1.34, parent: parent))
        push(cells.count - 1)
    }

    /// No search reaches 8192 cells to a side.
    private static func key(_ i: Int, _ j: Int) -> Int { i + j * 16384 }

    private func push(_ next: Int) {
        heap.append(next)
        var i = heap.count - 1
        while i > 0, cells[heap[(i - 1) / 2]].f > cells[next].f { heap[i] = heap[(i - 1) / 2]; i = (i - 1) / 2 }
        heap[i] = next
    }

    private func pop() -> Int? {
        guard let top = heap.first, let last = heap.popLast() else { return nil }
        if heap.isEmpty { return top }
        var i = 0
        while i * 2 + 1 < heap.count {
            var child = i * 2 + 1
            if child + 1 < heap.count && cells[heap[child + 1]].f < cells[heap[child]].f { child += 1 }
            if cells[heap[child]].f >= cells[last].f { break }
            heap[i] = heap[child]
            i = child
        }
        heap[i] = last
        return top
    }

    private func trace(_ last: Int, to end: Vec2) {
        raw = [end]
        var c = last
        while c >= 0 { raw.append(cells[c].at); c = cells[c].parent }
        raw.reverse()
        smooth = [raw[0]]
        (cells, heap, best, closed) = ([], [], [:], [])
        aim(from: 0)
    }

    private func aim(from i: Int) {
        guard i < raw.count - 1 else { points = smooth; return }
        (corner, reach) = (i, i + 1)
        far = min(i + 20, raw.count - 1)
        test = far
        if reach >= far { settle() }
    }

    /// One long shortcut first; on a bend, halves until the last place that he can walk to in a straight line.
    private func straighten() {
        if mesh.canWalk(raw[corner], raw[test]) { reach = test } else { far = test - 1 }
        test = (reach + far + 1) / 2
        if reach >= far { settle() }
    }

    private func settle() {
        if distance(smooth[smooth.count - 1], raw[reach]) > 0.001 { smooth.append(raw[reach]) }
        aim(from: reach)
    }
}

/// The whole way: out of one house by its door, along the street and into another. All stretches share the number of visits.
public final class FootpathSearch {
    private enum Stage { case way, back, handle }
    private let mesh: WalkMesh
    private let start: Vec2
    private let limit: Int
    private let from, into: Dwelling?
    private var fixture: Dwelling?
    private var gate: Int?
    private var via: [Vec2] = [], next = 0
    private var points: [Vec2] = [], visits = 0
    private var leg: WalkLeg?
    private var stage = Stage.way
    public private(set) var result: Footpath?

    public init(_ mesh: WalkMesh, from start: Vec2, to target: Vec2, budget: Int = WalkLimits.nodes) {
        self.mesh = mesh
        self.start = start
        limit = max(0, min(WalkLimits.nodes, budget))
        let a = mesh.home(at: start)
        guard start.isFinite, target.isFinite, distance(start, target) <= WalkLimits.radius, !mesh.blocked(start.x, start.z) else {
            (from, into) = (nil, nil)
            result = Footpath()
            return
        }
        var end: Vec2? = target
        let b = mesh.home(at: target)
        if let open = mesh.gateOpen, a?.id != b?.id, let shut = [a, b].compactMap({ $0 }).first(where: { !open($0.id) }) {
            // He stops where he can open it: the leaf swings inwards.
            gate = shut.id
            end = shut.id == a?.id ? shut.insideHandle : shut.doorstep
        } else if let b, b.fixtures.contains(where: { distance(buildingPoint(b.plan, $0.x, $0.z), target) < 0.03 }) {
            // A hearth or a millstone is a destination, not a place for the feet: any side within reach will do.
            fixture = b
        } else {
            end = Self.standing(mesh, target, b)
        }
        from = a
        into = end.flatMap(mesh.home)
        guard let end else { result = Footpath(); return }
        if from?.id != into?.id { via = [from, into].compactMap { $0?.doorstep } }
        via.append(end)
        begin()
    }

    private static func standing(_ mesh: WalkMesh, _ p: Vec2, _ home: Dwelling?) -> Vec2? {
        if !mesh.blocked(p.x, p.z) { return p }
        for r in [0.42, 0.71, 0.85, 1.05, 1.25] {
            for i in 0..<16 {
                let a = Double(i) * .pi / 8, q = Vec2(p.x + cos(a) * r, p.z + sin(a) * r)
                if !mesh.blocked(q.x, q.z) && mesh.home(at: q)?.id == home?.id { return q }
            }
        }
        return nil
    }

    private var isLast: Bool { next == via.count - 1 }
    private var origin: Vec2 { next == 0 ? start : via[next - 1] }

    private func begin() {
        leg = WalkLeg(mesh, origin, via[next], budget: limit - visits, scope: isLast ? into : next == 0 ? from : nil, fixture: isLast ? fixture : nil)
    }

    /// A small piece of work. The result is there when it is over.
    public func advance() {
        guard result == nil, let leg else { return }
        leg.advance()
        guard let found = leg.points else { return }
        visits += leg.visits
        self.leg = nil
        switch stage {
        case .way:
            if found.isEmpty { blocked(); return }
            points += found.dropFirst(points.isEmpty ? 0 : 1)
            if isLast { result = Footpath(points: points, gate: gate, visits: visits); return }
            next += 1
            begin()
        case .back:
            if found.isEmpty { fallBack() } else { result = Footpath(points: found, gate: from?.id, visits: visits, close: true, rear: true) }
        case .handle:
            if found.isEmpty { result = Footpath(visits: visits); return }
            points += found.dropFirst(points.isEmpty ? 0 : 1)
            result = Footpath(points: points, gate: fixture?.id, visits: visits, close: true)
        }
    }

    /// Runs to the end.
    public func finish() -> Footpath {
        while result == nil { advance() }
        return result!
    }

    /// An open leaf can shut him in a recess: he closes it from behind, pulling it by its back.
    private func blocked() {
        if visits >= limit { result = Footpath(visits: visits); return }
        if let a = from, next == 0, !isLast || into?.id == a.id, mesh.gateOpen?(a.id) == true {
            let leaf = doorPose(a, 1)
            if localPoint(leaf, start.x, start.z).z < 0 {
                let stand = buildingPoint(leaf, 0, -0.47), pull = buildingPoint(leaf, leaf.hx * 0.66, -0.15)
                if !mesh.blocked(stand.x, stand.z) && mesh.clearLine?(stand, pull) != false {
                    if distance(start, stand) < 0.03 && mesh.clearLine?(start, pull) != false {
                        result = Footpath(points: [start], gate: a.id, visits: visits, close: true, rear: true)
                        return
                    }
                    stage = .back
                    leg = WalkLeg(mesh, start, stand, budget: limit - visits, scope: a)
                    return
                }
            }
        }
        fallBack()
    }

    /// The thing he wants stands behind the open leaf: he goes to the handle to close it.
    private func fallBack() {
        guard isLast, let fixture, mesh.gateOpen?(fixture.id) == true, visits < limit else { result = Footpath(visits: visits); return }
        stage = .handle
        leg = WalkLeg(mesh, origin, fixture.insideHandle, budget: limit - visits, scope: fixture)
    }
}

/// Keeps the way to the mark of the map up to date while he walks.
public final class WalkingGuide {
    private let mesh: WalkMesh
    private var search: FootpathSearch?
    private var anchor, mark, last: Vec2?
    private var gates: [(id: Int, open: Bool)] = []
    private var way = Footpath()
    private var nextCheck = 0.0

    public init(_ mesh: WalkMesh) { self.mesh = mesh }

    public var isPending: Bool { search != nil }
    public var points: [Vec2] { way.points }
    public var gate: Int? { way.gate }
    /// What he has to do with the door before him.
    public var hint: String? {
        guard way.gate != nil, let last, let end = way.points.last, distance(end, last) < (way.rear ? WalkLimits.rearApproach : 1.25) else { return nil }
        return way.close ? "Feche a porta" : "Abra a porta"
    }

    private func begin(_ p: Vec2, _ goal: Vec2?) {
        way = Footpath()
        (mark, anchor, last, nextCheck, gates, search) = (goal, p, p, 0, [], nil)
        guard let goal, distance(p, goal) <= WalkLimits.radius else { return }
        if let open = mesh.gateOpen { gates = [p, goal].compactMap(mesh.home).map { ($0.id, open($0.id)) } }
        search = FootpathSearch(mesh, from: p, to: goal)
    }

    /// `now` in seconds.
    public func sync(_ p: Vec2, _ goal: Vec2?, now: Double) {
        guard let goal, p.isFinite, goal.isFinite, distance(p, goal) >= 0.18 else {
            if mark != nil { begin(p, nil) }
            return
        }
        guard let mark, let anchor, distance(mark, goal) <= 0.01, !gates.contains(where: { mesh.gateOpen?($0.id) != $0.open }) else { begin(p, goal); return }
        if let last, distance(last, p) > 7 { begin(p, goal); return }
        last = p
        if now < nextCheck { return }
        nextCheck = now + 0.175
        if way.points.isEmpty {
            if distance(p, anchor) > (isPending ? 7 : 4) { begin(p, goal) }
            return
        }
        // At the pull a single point was enough. If he backs away the way there is needed again.
        if way.rear && way.points.count == 1 && hint == nil { begin(p, goal); return }
        if let (off, first, nearest) = Self.nearest(p, way.points) {
            // Two alleys can be closer than the tolerance: never jump over the wall between them.
            if off > 2.25 || off > 0.1 && !mesh.canWalk(p, nearest) { begin(p, goal); return }
            if distance(nearest, way.points[0]) > 0.6 { way.points = [nearest] + way.points[(first + 1)...] }
        }
        if way.points.count > 1, !mesh.canWalk(way.points[0], way.points[1]) { begin(p, goal) }
    }

    /// Works for at most `seconds` and tells whether a new way is ready.
    @discardableResult
    public func advance(seconds: Double = 0.003) -> Bool {
        guard let search else { return false }
        // Not by the clock on the wall: when the phone sets that one back, the search would not stop.
        let until = ContinuousClock.now.advanced(by: .seconds(seconds))
        repeat {
            search.advance()
            if let result = search.result {
                way = result
                self.search = nil
                return true
            }
        } while ContinuousClock.now < until
        return false
    }

    private static func nearest(_ p: Vec2, _ line: [Vec2]) -> (Double, Int, Vec2)? {
        var best: (Double, Int, Vec2)?
        for (i, (a, b)) in zip(line, line.dropFirst()).enumerated() {
            let dx = b.x - a.x, dz = b.z - a.z, square = dx * dx + dz * dz
            let u = max(0, min(1, ((p.x - a.x) * dx + (p.z - a.z) * dz) / (square == 0 ? 1 : square)))
            let q = Vec2(a.x + dx * u, a.z + dz * u), d = distance(q, p)
            if d < best?.0 ?? .infinity { best = (d, i, q) }
        }
        return best
    }
}
