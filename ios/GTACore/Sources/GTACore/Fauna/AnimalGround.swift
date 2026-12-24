// Where an animal can stand and how it finds a way: port of src/fauna-steering.ts.
import Foundation

/// Dry ground that is level enough, clear of houses, stalls, doorsteps, piers and trees.
public final class AnimalGround {
    /// A tree has `round`; everything else is a turned box.
    private struct Bound { let x, z, c, s, hx, hz, ex, ez: Double; let round: Bool }
    private static let cell = 8.0, padding = 0.15, reach = 1.1

    let physics: VillagePhysics
    let obstacles: [Obstacle]
    private var bounds: [Bound] = []
    private var grid: [Int: [Int32]] = [:]
    private let trees: [[Double]]

    /// `obstacles` are the footprints of all that stands in the streets, `trees` are x, z and radius.
    public init(_ physics: VillagePhysics, obstacles: [Obstacle], trees: [[Double]] = []) {
        (self.physics, self.obstacles, self.trees) = (physics, obstacles, trees)
        for b in obstacles {
            let c = cos(b.rot), s = sin(b.rot), hx = b.hx + Self.padding, hz = b.hz + Self.padding
            add(Bound(x: b.x, z: b.z, c: c, s: s, hx: hx, hz: hz, ex: abs(c) * hx + abs(s) * hz, ez: abs(s) * hx + abs(c) * hz, round: false))
        }
        for t in trees {
            let r = t[2] + Self.padding
            add(Bound(x: t[0], z: t[1], c: 1, s: 0, hx: r, hz: r, ex: r, ez: r, round: true))
        }
    }

    /// The baked village as it stands when nothing has been moved.
    public convenience init(_ physics: VillagePhysics, solids: SceneryFile.Solids) {
        let boxes = [solids.homes, solids.village, solids.harbor, solids.loose, solids.later, solids.doors].joined()
        self.init(physics, obstacles: boxes.map { Obstacle(x: $0[0], z: $0[1], hx: $0[2], hz: $0[3], rot: $0[4], bottom: $0[5], top: $0[6]) }, trees: solids.roots)
    }

    private static func axis(_ v: Double) -> Int { Int((v / cell).rounded(.down)) }
    private func add(_ b: Bound) {
        let id = Int32(bounds.count)
        bounds.append(b)
        for i in Self.axis(b.x - b.ex - Self.reach)...Self.axis(b.x + b.ex + Self.reach) {
            for j in Self.axis(b.z - b.ez - Self.reach)...Self.axis(b.z + b.ez + Self.reach) { grid[i * 65536 + j, default: []].append(id) }
        }
    }

    func height(_ x: Double, _ z: Double) -> Double { physics.ground(x, z) }
    func isInside(_ x: Double, _ z: Double) -> Bool { physics.terrain.inside(x, z, margin: GameSimulation.margin) }

    /// Something solid within `r` metres, at most 1.1.
    func isBlocked(_ x: Double, _ z: Double, _ r: Double = 0) -> Bool {
        for id in grid[Self.axis(x) * 65536 + Self.axis(z)] ?? [] {
            let b = bounds[Int(id)], dx = x - b.x, dz = z - b.z
            if abs(dx) >= b.ex + r || abs(dz) >= b.ez + r { continue }
            if b.round {
                if dx * dx + dz * dz < (b.hx + r) * (b.hx + r) { return true }
                continue
            }
            let u = abs(dx * b.c - dz * b.s) - b.hx, v = abs(dx * b.s + dz * b.c) - b.hz
            if u < 0 && v < 0 { return true }
            let a = max(0, u), e = max(0, v)
            if a * a + e * e < r * r { return true }
        }
        // `obstacles` are those of the village; of the towns around the lake and beyond the walls themselves are asked.
        return physics.terrain.region != nil && max(abs(x), abs(z)) > physics.terrain.size / 2 && physics.blocked(x, z, radius: min(1, r + Self.padding))
    }

    /// A trunk within `r` metres, however many they are.
    func isTree(_ x: Double, _ z: Double, _ r: Double) -> Bool {
        trees.contains { let dx = x - $0[0], dz = z - $0[1], reach = $0[2] + r; return dx * dx + dz * dz < reach * reach }
    }

    private static let ring: [Vec2] = {
        let d = 0.5.squareRoot()
        return [Vec2(0, 0), Vec2(1, 0), Vec2(-1, 0), Vec2(0, 1), Vec2(0, -1), Vec2(d, d), Vec2(-d, d), Vec2(d, -d), Vec2(-d, -d)]
    }()

    /// Never up a cliff or on a tilted patch that would leave a hoof in the air.
    func isClear(_ x: Double, _ z: Double, _ r: Double) -> Bool {
        if isBlocked(x, z, r) { return false }
        var low = Double.infinity, high = -Double.infinity
        for d in Self.ring {
            let px = x + d.x * r, pz = z + d.z * r
            guard isInside(px, pz) else { return false }
            let y = height(px, pz)
            guard y.isFinite, y >= 0.25 else { return false }
            low = min(low, y); high = max(high, y)
        }
        return high - low <= max(0.18, r * 0.9)
    }

    /// Slope along the body, at most 15° so that the legs still reach the ground.
    func incline(_ p: Vec2, heading: Double, radius: Double) -> Incline {
        let r = radius * 0.62, sx = sin(heading) * r, cz = cos(heading) * r
        func grade(_ x: Double, _ z: Double) -> Double {
            let a = atan2(height(p.x + x, p.z + z) - height(p.x - x, p.z - z), 2 * r)
            return a.isFinite ? clamp(a, -0.26, 0.26) : 0
        }
        return Incline(pitch: grade(sx, -cz), roll: grade(cz, sx))
    }

    // MARK: The way of an animal that follows him

    typealias Occupied = (_ x: Double, _ z: Double, _ radius: Double) -> Bool

    /// The next point of its way, nil when it has to wait. The way is looked for again a few times a second.
    func leadPoint(_ a: Animal, to him: Vec2, _ dt: Double, spacing: Double, herd: [Animal], occupied: Occupied?) -> Vec2? {
        guard var c = a.cue else { return nil }
        c.planIn = max(0, c.planIn - dt)
        while let next = c.path.first, distance(a.pos, next) < 0.11 { c.path.removeFirst() }
        if c.planIn == 0 {
            c.path = detour(a, to: him, spacing: spacing, herd: herd, occupied: occupied)
            c.planIn = c.path.isEmpty ? 0.75 : 0.28
        }
        a.cue = c
        return c.path.first
    }

    /// A small search towards the free places around him, never to the point where he stands.
    private func detour(_ a: Animal, to him: Vec2, spacing: Double, herd: [Animal], occupied: Occupied?) -> [Vec2] {
        struct Node { let p: Vec2; let i, j: Int; let cost, score: Double; let previous: Int }
        let direct = distance(a.pos, him), stop = min(1, spacing / direct)
        let target = Vec2(him.x + (a.pos.x - him.x) * stop, him.z + (a.pos.z - him.z) * stop)
        let others = herd.filter { $0 !== a && distance(a.pos, $0.pos) < direct + 5 + a.radius + $0.radius }
        func isFree(_ x: Double, _ z: Double) -> Bool {
            for b in others {
                let r = a.radius + b.radius + 0.03
                if (x - b.pos.x) * (x - b.pos.x) + (z - b.pos.z) * (z - b.pos.z) < r * r { return false }
            }
            return occupied?(x, z, a.radius) != true && isClear(x, z, a.radius)
        }
        func link(_ p: Vec2, _ q: Vec2, _ sample: Double = 0.05) -> Bool {
            let n = max(1, Int((distance(p, q) / sample).rounded(.up)))
            for i in 1...n {
                let u = Double(i), k = Double(n)
                if !isFree(p.x + (q.x - p.x) * u / k, p.z + (q.z - p.z) * u / k) { return false }
            }
            return true
        }
        if link(a.pos, target) { return [target] }
        let stride = a.kind == .donkey ? 0.57 : 0.4
        var nodes = [Node(p: a.pos, i: 0, j: 0, cost: 0, score: direct, previous: -1)], open = [0], costs = [0: 0.0], best = 0, budget = 128
        while budget > 0, !open.isEmpty {
            budget -= 1
            var pick = 0
            for k in open.indices.dropFirst() where nodes[open[k]].score < nodes[open[pick]].score { pick = k }
            let at = open.remove(at: pick), node = nodes[at]
            if (costs[node.i * 256 + node.j] ?? .infinity) < node.cost { continue }
            let length = distance(node.p, him)
            if length < distance(nodes[best].p, him) { best = at }
            if length <= spacing + 0.14 { best = at; break }
            for i in node.i - 1...node.i + 1 {
                for j in node.j - 1...node.j + 1 {
                    let id = i * 256 + j, cost = node.cost + hypot(Double(i - node.i), Double(j - node.j)) * stride
                    if cost > direct + 4.5 || cost >= costs[id] ?? .infinity { continue }
                    let p = Vec2(a.pos.x + Double(i) * stride, a.pos.z + Double(j) * stride)
                    if !link(node.p, p, 0.17) { continue }
                    costs[id] = cost
                    open.append(nodes.count)
                    nodes.append(Node(p: p, i: i, j: j, cost: cost, score: cost + distance(p, him) * 1.08, previous: at))
                }
            }
        }
        var way: [Vec2] = []
        while nodes[best].previous >= 0 { way.append(nodes[best].p); best = nodes[best].previous }
        way.reverse()
        // Cut the corners that are in plain sight.
        for i in Swift.stride(from: min(8, way.count - 1), to: 0, by: -1) where link(a.pos, way[i]) { return Array(way[i...]) }
        return way
    }
}
