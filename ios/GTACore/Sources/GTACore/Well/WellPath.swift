// The way of a neighbour to a well that he can walk back over: port of src/street-guide-path.ts.
import Foundation

private func range(_ a: Vec2, _ b: Vec2) -> Double { squared(a, b).squareRoot() }
private func cosine(_ a: Vec2, _ b: Vec2, _ c: Vec2) -> Double {
    let along = (b.x - a.x) * (c.x - b.x) + (b.z - a.z) * (c.z - b.z)
    return along / (range(a, b) * range(b, c))
}
extension Vec2 { var isKnown: Bool { (x + z).isFinite } }

/// The neighbour walks past the place of the bucket and then steps aside, so that the hero behind him comes right to the kerb.
struct WellPath {
    typealias Edge = (Vec2, Vec2) -> Bool
    let well: Station
    let points: [Vec2]

    private static let farthest = 65.0, limit = 105.0, leg = 5.5

    /// `avoid` is true where somebody else stands on a segment.
    init?(from start: Vec2, _ market: [Station], _ space: StreetSpace, avoid: @escaping Edge) {
        guard start.isKnown, space.clear(start, start, vendor: true), !avoid(start, start) else { return nil }
        func apart(_ s: Station) -> Double { squared(start, Vec2(s.x, s.z)) }
        let near = market.filter { $0.kind == .well && apart($0) >= 16 && apart($0) <= Self.farthest * Self.farthest }
        let wells = near.sorted { (a: Station, b: Station) -> Bool in apart(a) == apart(b) ? a.id < b.id : apart(a) < apart(b) }
        let merchants = market.compactMap(\.merchant).filter { squared(start, $0) < (Self.limit + 1) * (Self.limit + 1) }
        // It may cross what is reserved for the story, never a wall, and it must hold for the way back.
        let free: Edge = { a, b in
            space.clear(a, b, vendor: true) && space.clear(b, a, vendor: true) && !merchants.contains { segmentDistance2($0, a, b) < 0.74 * 0.74 } && !avoid(a, b)
        }
        func level(_ p: Vec2, _ s: Station) -> Bool { abs(space.height(p) - s.y) <= ActionTarget.rise }
        var budget = 720
        for well in wells {
            let point = well.approach
            guard point.isKnown, squared(point, Vec2(well.x, well.z)) <= 9, free(point, point), level(point, well) else { continue }
            func place(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(Frame(x: point.x, z: point.z, rot: well.rot), x, z) }
            // A stall may close one side and a customer the other: then a little farther into the square.
            for offset in [0, 0.32, 0.53] {
                let goal = offset == 0 ? point : place(0, offset)
                if offset != 0 && (!free(point, goal) || !level(goal, well)) { continue }
                var ends: [Vec2] = []
                for sign in [1.0, -1.0] {
                    for (x, z) in [(1.65, -0.18), (1.43, -0.08), (1.8, -0.24), (1.55, 0.12), (1.38, -0.30), (1.4, 0.2), (1.77, -0.48), (1.65, 0.24), (1.5, 0.2), (1.7, 0.2)] {
                        let p = place(sign * x, z + offset)
                        if squared(start, p) > Self.farthest * Self.farthest || !space.clear(p, p) || avoid(p, p) || !free(goal, p) || offset != 0 && !free(point, p) { continue }
                        ends.append(p)
                        break
                    }
                }
                if ends.isEmpty { continue }
                guard let approach = Self.route(start, goal, free, &budget, last: well.id == wells.last!.id) else { break }
                guard let path = Self.finish(approach, ends, well.rot, free) else { continue }
                var length = 0.0
                for i in 1..<path.count { length += range(path[i - 1], path[i]) }
                if length >= 4 && length <= Self.limit { self.well = well; points = path; return }
            }
        }
        return nil
    }

    private final class Cell {
        let p: Vec2, i, j: Int, g, score: Double, parent: Cell?
        init(_ p: Vec2, _ i: Int, _ j: Int, _ g: Double, _ score: Double, _ parent: Cell?) { self.p = p; self.i = i; self.j = j; self.g = g; self.score = score; self.parent = parent }
    }

    /// Straight in short legs, or a small A* search. The other wells leave enough of the budget for the last one.
    private static func route(_ start: Vec2, _ goal: Vec2, _ free: Edge, _ budget: inout Int, last: Bool) -> [Vec2]? {
        if let direct = straight(start, goal, free) { return direct }
        func key(_ i: Int, _ j: Int) -> Int { i + 1024 * j }
        let first = Cell(start, 0, 0, 0, 0, nil), grid = 1.05, until = last ? 0 : max(0, budget - 320)
        var open = [first], known = [0: first]
        while !open.isEmpty && budget > until {
            let cur = open.removeLast()
            if known[key(cur.i, cur.j)] !== cur { continue }
            budget -= 1
            if squared(cur.p, goal) <= leg * leg && free(cur.p, goal) { return simplify(cur, goal, free) }
            for (di, dj) in [(1, 0), (0, 1), (-1, 0), (0, -1), (1, 1), (-1, 1), (-1, -1), (1, -1)] {
                let i = cur.i + di, j = cur.j + dj, k = key(i, j), g = cur.g + (di != 0 && dj != 0 ? 2.0.squareRoot() : 1) * grid
                if g + 1e-6 >= known[k]?.g ?? .infinity { continue }
                let p = Vec2(start.x + Double(i) * grid, start.z + Double(j) * grid), h = range(p, goal)
                if g + h > limit || !free(cur.p, p) { continue }
                let next = Cell(p, i, j, g, g + 1.22 * h, cur)
                known[k] = next
                var lo = 0, hi = open.count
                while lo < hi {
                    let m = (lo + hi) / 2
                    if open[m].score > next.score { lo = m + 1 } else { hi = m }
                }
                open.insert(next, at: lo)
            }
        }
        return nil
    }

    private static func straight(_ a: Vec2, _ b: Vec2, _ free: Edge) -> [Vec2]? {
        let count = max(1, Int((range(a, b) / leg).rounded(.up)))
        var path = [a]
        for i in 1...count {
            let p = i == count ? b : Vec2(a.x + (b.x - a.x) * Double(i) / Double(count), a.z + (b.z - a.z) * Double(i) / Double(count))
            if !free(path[i - 1], p) { return nil }
            path.append(p)
        }
        return path
    }

    /// Keeps the turns around walls and people and removes the steps of the grid.
    private static func simplify(_ last: Cell, _ goal: Vec2, _ free: Edge) -> [Vec2] {
        var chain = [goal], c: Cell? = last
        while let cell = c { chain.append(cell.p); c = cell.parent }
        chain.reverse()
        var path = [chain[0]], i = 0
        while i < chain.count - 1 {
            var j = min(i + 8, chain.count - 1)
            while j > i + 1 && (squared(chain[i], chain[j]) > leg * leg || !free(chain[i], chain[j])) { j -= 1 }
            path.append(chain[j])
            i = j
        }
        return path
    }

    /// Adds the step aside. If it would lead back into the hero, he comes to the bucket from farther out in the square.
    private static func finish(_ path: [Vec2], _ sides: [Vec2], _ rot: Double, _ free: Edge) -> [Vec2]? {
        let goal = path[path.count - 1], before = path[path.count - 2]
        let ends = sides.enumerated().sorted {
            let a = cosine(before, goal, $0.element), b = cosine(before, goal, $1.element)
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
        if cosine(before, goal, ends[0]) >= -0.5 { return path + [ends[0]] }
        for i in stride(from: path.count - 2, through: max(0, path.count - 4), by: -1) {
            let prev = path[i]
            for z in [1.35, 1.85, 0.85, 2.35] {
                for x in [0, 0.38, -0.38] {
                    let bend = buildingPoint(Frame(x: goal.x, z: goal.z, rot: rot), x, z), d = squared(prev, bend)
                    if d < 0.64 || d > leg * leg || cosine(prev, bend, goal) < -0.5 || i > 0 && cosine(path[i - 1], prev, bend) < -0.5 { continue }
                    if let end = ends.first(where: { cosine(bend, goal, $0) >= -0.5 }), free(prev, bend), free(bend, goal) {
                        return Array(path[...i]) + [bend, goal, end]
                    }
                }
            }
        }
        return nil
    }
}
