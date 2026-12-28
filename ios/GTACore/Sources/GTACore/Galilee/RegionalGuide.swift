// The way on foot to a distant mark, by road: port of src/galilee-roads-guide.ts.
import Foundation

/// The centre lines of the roads were walked in both directions when they were surveyed. Only the approaches to both ends are searched.
private final class JoinSearch {
    private let mesh: WalkMesh
    private let start, dest: Vec2
    private let road: [Vec2]
    private var search: FootpathSearch
    private var first: Footpath?
    private(set) var result: Footpath?

    init(_ mesh: WalkMesh, _ start: Vec2, _ road: [Vec2], _ dest: Vec2) {
        (self.mesh, self.start, self.road, self.dest) = (mesh, start, road, dest)
        search = FootpathSearch(mesh, from: start, to: road[0])
    }

    func advance() {
        guard result == nil else { return }
        search.advance()
        guard let found = search.result else { return }
        guard let first else {
            // A closed door ends this journey at its handle.
            guard found.gate == nil, let end = found.points.last else { result = found; return }
            // Never jump over a gap to an entrance of the road that he cannot reach.
            if distance(end, road[0]) > 0.03 { result = Footpath(); return }
            first = found
            search = FootpathSearch(mesh, from: road[road.count - 1], to: dest)
            return
        }
        guard !found.points.isEmpty else { result = Footpath(); return }
        var points = [start]
        for line in [first.points, road, found.points] {
            for q in line where distance(points[points.count - 1], q) > 1e-6 { points.append(q) }
        }
        var whole = found
        whole.points = points
        whole.visits = first.visits + found.visits
        result = whole
    }
}

/// Used like `WalkingGuide`. A mark without a way on foot at both ends stays a bearing on the compass.
public final class RegionalGuide {
    let mesh: WalkMesh
    private let network: RoadNetwork
    private let local: WalkingGuide
    private var isNear = false
    private var job: JoinSearch?
    private var way = Footpath()
    private var origin, mark, last: Vec2?
    private var gates: [(id: Int, open: Bool)] = []
    private var nextCheck = 0.0

    /// `roads` includes `GalileeRoad.access`.
    public init(_ mesh: WalkMesh, roads: RoadNetwork) {
        self.mesh = mesh
        network = roads
        local = WalkingGuide(mesh)
    }

    public var points: [Vec2] { isNear ? local.points : way.points }
    public var isPending: Bool { isNear ? local.isPending : job != nil }
    public var gate: Int? { isNear ? local.gate : way.gate }
    public var hint: String? {
        if isNear { return local.hint }
        guard way.gate != nil, let end = way.points.last, let last, distance(end, last) < (way.rear ? WalkLimits.rearApproach : 1.25) else { return nil }
        return way.close ? "Feche a porta" : "Abra a porta"
    }
    /// The walk by itself may begin.
    public var isUsable: Bool { !isPending && points.count >= 2 && hint == nil }

    private func begin(_ p: Vec2, _ dest: Vec2?, _ now: Double) {
        local.sync(p, nil, now: now)
        (job, way, gates, origin, last, mark, nextCheck, isNear) = (nil, Footpath(), [], p, p, dest, 0, false)
        guard let dest else { return }
        let span = distance(p, dest)
        // From door to door stays local. Beside a surveyed lane its known bends are better than a search through hundreds of metres.
        let road = span <= 96 ? [] : network.section(p, dest)
        if span <= WalkLimits.radius {
            let approach = road.isEmpty ? .infinity : distance(p, road[0]) + distance(road[road.count - 1], dest)
            if approach > 20 || zip(road, road.dropFirst()).reduce(approach, { $0 + distance($1.0, $1.1) }) > span * 1.4 {
                isNear = true
                local.sync(p, dest, now: now)
                return
            }
        }
        guard !road.isEmpty else { return }
        if let open = mesh.gateOpen { gates = [p, dest].compactMap(mesh.home).map { ($0.id, open($0.id)) } }
        job = JoinSearch(mesh, p, road, dest)
    }

    /// `now` in seconds.
    public func sync(_ p: Vec2, _ dest: Vec2?, now: Double) {
        guard let dest, p.isFinite, dest.isFinite, distance(p, dest) >= 0.18 else {
            if mark != nil { begin(p, nil, now) }
            return
        }
        guard let mark, let origin, distance(dest, mark) <= 0.01, last.map({ distance(p, $0) <= 7 }) ?? true,
              !gates.contains(where: { mesh.gateOpen?($0.id) != $0.open }) else { begin(p, dest, now); return }
        last = p
        if isNear {
            if distance(p, dest) > WalkLimits.radius { begin(p, dest, now) } else { local.sync(p, dest, now: now) }
            return
        }
        if now < nextCheck { return }
        nextCheck = now + 0.175
        if way.points.isEmpty {
            if distance(p, origin) > (isPending ? 7 : 4) { begin(p, dest, now) }
            return
        }
        if way.rear && way.points.count == 1 && hint == nil { begin(p, dest, now); return }
        let (at, point, gap) = Self.closest(p, way.points)
        if gap > 2.25 || gap > 0.1 && !mesh.canWalk(p, point) { begin(p, dest, now); return }
        if distance(point, way.points[0]) > 0.6 {
            let cut = at + 1 + (distance(point, way.points[at + 1]) < 1e-6 ? 1 : 0)
            way.points = [point] + way.points[cut...]
        }
    }

    /// Works for at most `seconds` and tells whether a new way is ready.
    @discardableResult
    public func advance(seconds: Double = 0.003) -> Bool {
        if isNear { return local.advance(seconds: seconds) }
        guard let job else { return false }
        // Not by the clock on the wall: when the phone sets that one back, the search would not stop.
        let until = ContinuousClock.now.advanced(by: .seconds(seconds))
        repeat {
            job.advance()
            if let result = job.result {
                (way, self.job) = (result, nil)
                return true
            }
        } while ContinuousClock.now < until
        return false
    }

    /// Only the next metres count: the bend above, or a later visit to the same square, must not swallow the way between.
    private static func closest(_ p: Vec2, _ line: [Vec2]) -> (at: Int, point: Vec2, gap: Double) {
        var best = (at: 0, point: line[0], gap: distance(p, line[0])), ahead = 0.0
        for i in 1..<max(1, line.count) where ahead < 14 {
            let a = line[i - 1], b = line[i], dx = b.x - a.x, dz = b.z - a.z, square = dx * dx + dz * dz
            let u = max(0, min(1, ((p.x - a.x) * dx + (p.z - a.z) * dz) / (square == 0 ? 1 : square)))
            let q = Vec2(a.x + dx * u, a.z + dz * u), d = distance(p, q)
            if d < best.gap { best = (i - 1, q, d) }
            ahead += hypot(dx, dz)
        }
        return best
    }
}
