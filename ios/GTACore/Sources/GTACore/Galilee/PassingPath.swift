// Around people and animals that stand on the road: port of src/galilee-passing.ts.
import Foundation

/// The live body of the walker: where a step from here really ends.
public typealias CruiseMove = (_ from: Vec2, _ dx: Double, _ dz: Double) -> Vec2
/// Whether an animal of a yard stands within `margin` of the line between two places.
public typealias YardBlock = (_ from: Vec2, _ to: Vec2, _ margin: Double) -> Bool

/// Asked only when he is held up. Left and right are tried before a wider turn, and he joins the same road again a few metres
/// ahead. Every candidate goes through `move`; the search moves nobody and opens no door.
struct PassingPath {
    let points: [Vec2]
    /// Index of the first point of the old way that still counts.
    let join: Int

    private struct Node { let point: Vec2; let column, row: Int; let score: Double; let from: Int }
    private static let separation = residentRadius + 0.26

    static func find(_ start: Vec2, _ path: [Vec2], next: Int, near: [Vec2], move: CruiseMove, wide: Bool = false, yard: YardBlock? = nil) -> PassingPath? {
        let people = near.filter { squared($0, start) < 49 }
        guard people.contains(where: { squared($0, start) < 1.08 * 1.08 }) || yard?(start, start, 0.58) == true else { return nil }
        let room = (separation + 0.045) * (separation + 0.045)
        func occupied(_ p: Vec2) -> Bool { people.contains { squared(p, $0) < room } || yard?(p, p, 0.055) == true }
        func ahead(_ limit: Double) -> (end: Vec2, join: Int, along: Double) {
            var end = start, join = next, along = 0.0, i = next
            while i < path.count && along < limit && i < next + 20 {
                let target = path[i], gap = distance(target, end)
                if gap <= 1e-6 { i += 1; join = i; continue }
                let length = min(gap, limit - along)
                end = Vec2(end.x + (target.x - end.x) * length / gap, end.z + (target.z - end.z) * length / gap)
                along += length
                join = length == gap ? i + 1 : i
                i += 1
            }
            return (end, join, along)
        }
        // Someone who stands exactly 4.6 m ahead must not close every place to pass. An occupied goal is never made a nearer one.
        var (end, join, along) = ahead(4.6)
        for i in 1...9 where occupied(end) {
            if join >= path.count { return nil }
            (end, join, along) = ahead(4.6 - 0.32 * Double(i))
        }
        let length = distance(start, end)
        if length < 0.22 || length < along * 0.55 || occupied(end) { return nil }
        let dx = (end.x - start.x) / length, dz = (end.z - start.z) / length

        var samples = 0
        /// Never through a body between two samples. Where they already touch, only steps that part them.
        func clear(_ a: Vec2, _ b: Vec2) -> Bool {
            let vx = b.x - a.x, vz = b.z - a.z, dd = vx * vx + vz * vz
            if dd < 1e-10 { return true }
            for person in people {
                let x = person.x - a.x, z = person.z - a.z
                let k = max(0, min(1, (x * vx + z * vz) / dd)), ox = x - vx * k, oz = z - vz * k
                if ox * ox + oz * oz + 1e-7 < min(x * x + z * z, room) { return false }
            }
            samples += 1
            if samples > 180 || yard?(a, b, 0.055) == true { return false }
            guard squared(move(a, vx, vz), b) < 1e-9 else { return false }
            if wide && dd > 0.75 * 0.75 {
                // The walk itself rounds a corner with other steps: a few centimetres must be free beside a long shortcut.
                let margin = 0.032 / dd.squareRoot()
                for side in [-margin, margin] {
                    samples += 1
                    if samples > 180 { return false }
                    let ox = vx + side * vz, oz = vz - side * vx
                    guard squared(move(a, ox, oz), Vec2(a.x + ox, a.z + oz)) < 1e-9 else { return false }
                }
            }
            return true
        }

        // A second try spreads the same places far enough to see around a corner.
        let stride = wide ? 0.5 : 0.32, cols = max(2, Int((length / stride).rounded(.up)))
        func key(_ x: Int, _ y: Int) -> Int { x * 32 + y }
        var nodes = [Node(point: start, column: 0, row: 0, score: 0, from: -1)], frontier = [0], seen = [key(0, 0): 0.0]
        var attempts = 0
        while !frontier.isEmpty && attempts < 90 && samples < 168 {
            attempts += 1
            var best = 0, minimum = Double.infinity
            for (i, n) in frontier.enumerated() {
                let value = nodes[n].score + 1.22 * distance(nodes[n].point, end)
                if value < minimum { (minimum, best) = (value, i) }
            }
            let at = frontier[best], n = nodes[at]
            frontier.swapAt(best, frontier.count - 1)
            frontier.removeLast()
            if n.score > seen[key(n.column, n.row)]! { continue }
            if n.from >= 0 && clear(n.point, end) {
                var points = [end], i = at
                while nodes[i].from >= 0 {
                    let via = nodes[i].from
                    if !clear(nodes[via].point, points[0]) { points.insert(nodes[i].point, at: 0) }
                    i = via
                }
                return points.count == 1 ? nil : PassingPath(points: points, join: join)
            }
            for step in [1, 0, -1] {
                for side in [0, 1, -1] {
                    let column = n.column + step, row = n.row + side
                    if step == 0 && side == 0 || column < -4 || column > cols || abs(row) > 7 { continue }
                    let u = Double(column) * length / Double(cols), v = Double(row) * stride
                    let point = Vec2(start.x + dx * u - dz * v, start.z + dz * u + dx * v)
                    let score = n.score + distance(n.point, point), id = key(column, row)
                    if seen[id] ?? .infinity <= score + 1e-6 || !clear(n.point, point) { continue }
                    seen[id] = score
                    nodes.append(Node(point: point, column: column, row: row, score: score, from: at))
                    frontier.append(nodes.count - 1)
                }
            }
        }
        return nil
    }
}
