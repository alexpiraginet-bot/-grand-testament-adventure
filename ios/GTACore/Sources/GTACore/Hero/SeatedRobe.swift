// How the skirt lies over the legs of a man who sits on the ground, or is on his way there. A robe has less cloth around the hem than two knees
// far apart ask for: left to threads and gravity it turns inside out over the shins and stands open. So here it is laid, as one lays a cloth over
// a table: every column runs from the belt outwards, over whatever is under it, down to a hem that goes around both feet. It has one height at
// every place, so nothing can fold over and no leg comes through it.
import Foundation

final class SeatedRobe {
    typealias Reals = UnsafeMutablePointer<Double>
    private let columns: Int, rows: Int, scale: Double
    /// Where each column meets the hem, as a share of the way around from behind him; how far down the cloth each row is; and the folds that were cut into the robe.
    private let share: [Double], along: [Double], fold: [Double]
    private static let turns = 72, steps = 16
    /// Metres of cloth between a leg and its outside, how steep it falls beside a leg, and how much of the way it is drawn straight from one high place to the next.
    private static let thick = 0.026, steep = 2.2, taut = 0.45
    private var reach = [Double](repeating: 0, count: turns), rim = [Double](repeating: 0, count: turns), length = [Double](repeating: 0, count: turns + 1)
    /// The parts of his legs, those of the feet as far as his toes.
    private let legs: Reals, count: Int
    private var xs: [Double], zs: [Double], height: [Double], under: [Double], next: [Double], hull = [Int](repeating: 0, count: steps + 1)

    /// `still`: the skirt as it was made, the held row first. `ahead` is where he looked then.
    init(_ still: Reals, columns: Int, rows: Int, parts: Int, ahead: Triple, scale: Double) {
        (self.columns, self.rows, self.scale, count) = (columns, rows, scale, parts)
        legs = .allocate(capacity: 17 * parts)
        legs.initialize(repeating: 0, count: 17 * parts)
        func at(_ r: Int, _ c: Int) -> Triple { let i = 3 * (r * columns + (c + columns) % columns); return Triple(still[i], still[i + 1], still[i + 2]) }
        let side = ahead.cross(.up).unit
        func middle(_ r: Int) -> Triple { (0..<columns).reduce(Triple()) { $0 + at(r, $1) } * (1 / Double(columns)) }
        let hem = middle(rows)
        let angle = (0..<columns).map { c -> Double in let p = at(rows, c) - hem; return atan2(p.dot(side), p.dot(ahead)) / (2 * .pi) + 0.5 }
        // Around the hem as the cloth goes, not as the angle does: the folds take their share.
        let first = angle.indices.min { angle[$0] < angle[$1] }!, isForward = angle[(first + 1) % columns] < 0.5
        var gone = 0.0, all = [Double](repeating: 0, count: columns)
        for k in 0..<columns {
            let c = isForward ? first + k : first - k + columns, d = isForward ? c + 1 : c - 1 + columns
            all[c % columns] = gone
            gone += at(rows, c % columns).distance(to: at(rows, d % columns))
        }
        share = all.map { $0 / gone + angle[first] }
        var down = [0.0]
        for r in 1...rows { down.append(down[r - 1] + (0..<columns).reduce(0) { $0 + at(r, $1).distance(to: at(r - 1, $1)) } / Double(columns)) }
        along = down
        var cut = [Double](repeating: 0, count: columns * (rows + 1))
        for r in 1...rows {
            let m = middle(r), far = (0..<columns).map { c -> Double in let p = at(r, c) - m; return hypot(p.x, p.z) }
            for c in 0..<columns {
                let mean = (-4...4).reduce(0) { $0 + far[(c + $1 + columns) % columns] } / 9
                cut[r * columns + c] = max(-0.018, min(0.026, far[c] - mean)) * smoothstep(Double(r), 0.5, 4)
            }
        }
        fold = cut
        height = Array(repeating: 0, count: columns * (Self.steps + 1))
        (xs, zs, under, next) = (height, height, height, height)
    }

    /// The highest that a part of the body carries the cloth at a place: over it round, beside it down a slope, which is the steeper the higher that part is over the ground `low`.
    private static func rise(_ x: Double, _ z: Double, _ p: Reals, _ low: Double, _ thick: Double) -> Double {
        let wx = p[3] - p[0], wz = p[5] - p[2], flat = wx * wx + wz * wz, t = flat > 1e-9 ? clamp(((x - p[0]) * wx + (z - p[2]) * wz) / flat) : 0
        func over(_ t: Double) -> Double {
            let r = p[15] + (p[16] - p[15]) * t + thick, dx = x - p[0] - wx * t, dz = z - p[2] - wz * t, d = (dx * dx + dz * dz).squareRoot()
            let y = p[1] + (p[4] - p[1]) * t, steep = max(Self.steep, (y - low) / (thick * 1.3)), k = (1 + steep * steep).squareRoot()
            return y + (d < r * steep / k ? (r * r - d * d).squareRoot() : r * k - steep * d)
        }
        return max(over(0), over(1), over(t))
    }

    deinit { legs.deallocate() }

    /// `belt`: the held row. `parts`: 17 numbers for each part of his legs, `soles` which of them end at the ball of a foot. `ground`: the height under a place, `ahead` where his hips look.
    /// Writes the rows under the belt to `to`.
    func lay(belt: Reals, parts from: Reals, soles: [Int], ground: (Double, Double) -> Double, ahead: Triple, to: Reals) {
        let C = columns, N = Self.steps, T = Self.turns, side = ahead.cross(.up).unit, thick = Self.thick * scale
        let body = legs, parts = count
        body.update(from: from, count: 17 * parts)
        for q in soles {
            let p = body + 17 * q, way = Triple(p[3] - p[0], p[4] - p[1], p[5] - p[2]), more = 0.06 * scale / max(1e-6, way.length)
            (p[3], p[4], p[5]) = (p[3] + way.x * more, p[4] + way.y * more, p[5] + way.z * more)
            p[15] += 0.018 * scale; p[16] += 0.018 * scale
        }
        var o = Triple()
        for c in 0..<C { o += Triple(belt[3 * c], 0, belt[3 * c + 2]) }
        o = o * (1 / Double(C))
        // What has to be under the hem, seen from above: how far it reaches to each side, and from that the line around it.
        for k in 0..<T {
            let a = (Double(k) / Double(T) - 0.5) * 2 * .pi, d = ahead * cos(a) + side * sin(a)
            var far = 0.0
            for c in 0..<parts {
                let p = body + 17 * c
                far = max(far, (p[0] - o.x) * d.x + (p[2] - o.z) * d.z + p[15], (p[3] - o.x) * d.x + (p[5] - o.z) * d.z + p[16])
            }
            for c in 0..<C { far = max(far, (belt[3 * c] - o.x) * d.x + (belt[3 * c + 2] - o.z) * d.z) }
            // Behind him it trails a little: there the least is under it and the most is left.
            reach[k] = far + mix(0.075, 0.17, smoothstep(-cos(a), 0.2, 0.9)) * scale
        }
        for k in 0..<T {
            var far = Double.infinity
            for j in (-T / 4 + 2)...(T / 4 - 2) { far = min(far, reach[(k + j + T) % T] / cos(Double(j) / Double(T) * 2 * .pi)) }
            rim[k] = far
        }
        for _ in 0..<2 { for k in 0..<T { reach[k] = (rim[(k + T - 1) % T] + 2 * rim[k] + rim[(k + 1) % T]) / 4 }; swap(&reach, &rim) }
        func edge(_ k: Int) -> Triple { let a = (Double(k) / Double(T) - 0.5) * 2 * .pi; return o + (ahead * cos(a) + side * sin(a)) * rim[k % T] }
        for k in 0..<T { length[k + 1] = length[k] + edge(k).distance(to: edge(k + 1)) }

        var k = 0
        func hem(_ c: Int) -> Triple {
            var want = share[c]
            want = (want - want.rounded(.down)) * length[T]
            if length[k] > want { k = 0 }
            while k < T - 1, length[k + 1] < want { k += 1 }
            return edge(k).mixed(with: edge(k + 1), (want - length[k]) / max(1e-9, length[k + 1] - length[k]))
        }
        for c in 0..<C {
            let a = Triple(belt[3 * c], belt[3 * c + 1], belt[3 * c + 2]), b = hem(c)
            for j in 0...N {
                let t = Double(j) / Double(N), i = j * C + c, x = mix(a.x, b.x, t), z = mix(a.z, b.z, t)
                (xs[i], zs[i]) = (x, z)
                let low = ground(x, z)
                var h = low + 0.014 * scale
                for q in 0..<parts { h = max(h, Self.rise(x, z, body + 17 * q, low, thick)) }
                under[i] = j == 0 ? a.y : h
            }
        }
        for c in 0..<C {
            let a = Vec2(xs[c], zs[c]), long = hypot(xs[N * C + c] - a.x, zs[N * C + c] - a.z)
            var n = 0
            for j in 0...N {
                while n > 1 {
                    let p = hull[n - 2], q = hull[n - 1], y = under[p * C + c], one = (under[q * C + c] - y) * Double(j - p), two = (under[j * C + c] - y) * Double(q - p)
                    if one <= two { n -= 1 } else { break }
                }
                hull[n] = j; n += 1
            }
            var e = 0
            for j in 0...N {
                while e < n - 2, hull[e + 1] < j { e += 1 }
                let p = hull[e], q = hull[e + 1], line = mix(under[p * C + c], under[q * C + c], Double(j - p) / Double(max(1, q - p)))
                height[j * C + c] = mix(under[j * C + c], max(line, under[j * C + c]), Self.taut * min(1, long * 4))
            }
        }
        // Around him the cloth is drawn from one knee to the other as well.
        for _ in 0..<3 {
            for j in 1..<N { for c in 0..<C {
                let i = j * C, h = height[i + c], beside = (height[i + (c + 1) % C] + height[i + (c + C - 1) % C]) / 2, up = (height[i - C + c] + height[i + C + c]) / 2
                next[i + c] = max(under[i + c], (2 * h + beside + up) / 4)
            } }
            for i in C..<(N * C) { height[i] = next[i] }
        }
        for c in 0..<C {
            func at(_ j: Int) -> Triple { Triple(xs[j * C + c], height[j * C + c], zs[j * C + c]) }
            var long = 0.0
            for j in 0..<N { long += at(j).distance(to: at(j + 1)) }
            // Where the way is longer than the cloth, the hem does not reach the ground.
            let much = min(1, along[rows] / long)
            var j = 0, gone = 0.0
            for r in 1...rows {
                let want = along[r] / along[rows] * much * long
                while j < N - 1, gone + at(j).distance(to: at(j + 1)) < want { gone += at(j).distance(to: at(j + 1)); j += 1 }
                let a = at(j), b = at(j + 1), way = b - a, i = 3 * (r * C + c)
                var p = a.mixed(with: b, min(1, (want - gone) / max(1e-9, way.length)))
                // Its folds stand off the body, whichever way the cloth goes there.
                let run = max(1e-9, hypot(way.x, way.z)), size = max(1e-9, way.length), rise = way.y / size
                p += Triple(-way.x / run * rise, run / size, -way.z / run * rise) * (fold[r * C + c] * scale)
                (to[i], to[i + 1], to[i + 2]) = (p.x, max(p.y, ground(p.x, p.z) + 0.012 * scale), p.z)
            }
        }
    }
}
