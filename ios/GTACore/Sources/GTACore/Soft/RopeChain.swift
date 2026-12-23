// A rope as a chain of points with fixed distances. The same input gives the same rope on every device: fixed steps, no chance.
import Foundation

public struct RopeChain: Sendable {
    public static let points = 16
    static let step = 1.0 / 120, rounds = 40, mostSteps = 12

    public let length: Double, radius: Double
    public private(set) var places: [Point3]
    private var before: [Point3]
    private var left = 0.0
    /// The held ends at the last step.
    private var first: Point3, last: Point3?
    private var link: Double { length / Double(Self.points - 1) }

    /// Between two places. A rope that is longer than the way hangs through.
    public init(from a: Point3, to b: Point3, length: Double = 3, radius: Double = 0.013) {
        self.length = max(0.1, length); self.radius = radius
        let way = a.distance(to: b), n = Double(Self.points - 1)
        // A parabola of about this length: the solver finds the rest.
        let sag = way < self.length ? (3 * (self.length * self.length - way * way) / 16).squareRoot() : 0
        places = (0..<Self.points).map { i in
            let k = Double(i) / n
            return Point3(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k) - 4 * sag * k * (1 - k), z: mix(a.z, b.z, k))
        }
        before = places
        (first, last) = (a, b)
    }

    /// The end that is held is where `a` says. `b` holds the other one, or nil lets it go. An end that is pulled farther than the rope
    /// is long slips through the hand. `ground` is the height at x and z.
    public mutating func advance(_ dt: Double, from a: Point3, to b: Point3? = nil, ground: (Double, Double) -> Double) {
        guard dt.isFinite, dt > 0, a.isWhole, b?.isWhole ?? true else { return }
        left += dt
        var n = Int(left / Self.step + 1e-9)
        left -= Double(n) * Self.step
        // After a long pause it does not run after the time that is gone.
        n = min(n, Self.mostSteps)
        guard n > 0 else {
            // Less than a step has passed, but the hands are already somewhere else.
            places[0] = a
            if let b { places[Self.points - 1] = within(b, of: a) }
            return
        }
        let startA = first, startB = last
        for i in 1...n {
            let k = Double(i) / Double(n), p = i == n ? a : startA.toward(a, k)
            let q = b.map { end in within(i == n ? end : startB?.toward(end, k) ?? end, of: p) }
            solve(p, q, ground)
        }
        (first, last) = (a, b)
    }

    private func within(_ q: Point3, of p: Point3) -> Point3 {
        let d = p.distance(to: q), most = length * 0.999
        return d > most ? p.toward(q, most / d) : q
    }

    private mutating func solve(_ a: Point3, _ b: Point3?, _ ground: (Double, Double) -> Double) {
        let n = Self.points, fall = 9.81 * Self.step * Self.step
        for i in 0..<n {
            let p = places[i], q = before[i], low = ground(p.x, p.z) + radius
            // Air slows it a little, the ground much more.
            let keep = p.y < low + 0.004 ? 0.8 : 0.992
            var dx = (p.x - q.x) * keep, dy = (p.y - q.y) * 0.992 - fall, dz = (p.z - q.z) * keep
            let far = (dx * dx + dy * dy + dz * dz).squareRoot(), most = 0.15
            if far > most { let k = most / far; (dx, dy, dz) = (dx * k, dy * k, dz * k) }
            before[i] = p
            places[i] = Point3(x: p.x + dx, y: p.y + dy, z: p.z + dz)
        }
        for round in 0..<Self.rounds {
            places[0] = a
            if let b { places[n - 1] = b }
            // From one end to the other and back, so that neither pulls harder.
            for s in 0..<n - 1 {
                let i = round % 2 == 0 ? s : n - 2 - s
                tie(i, i + 1, link, fixedFirst: i == 0, fixedLast: b != nil && i == n - 2)
            }
            // Stiffness: a rope this thick does not turn by more than about 70 degrees in 20 cm. The drawn curve then swings out of the chain by 0.1 m x sin 35 at most.
            for i in 0..<n - 2 where places[i].distance(to: places[i + 2]) < link * 1.64 { tie(i, i + 2, link * 1.64, fixedFirst: i == 0, fixedLast: b != nil && i == n - 3, 0.25) }
            // No point is farther from a hand than the rope between them.
            for i in 1..<n - (b == nil ? 0 : 1) { places[i] = near(places[i], a, link * Double(i)); if let b { places[i] = near(places[i], b, link * Double(n - 1 - i)) } }
            for i in 1..<n - (b == nil ? 0 : 1) { places[i].y = max(places[i].y, ground(places[i].x, places[i].z) + radius) }
        }
        places[0] = a
        if let b { places[n - 1] = b }
    }

    private func near(_ p: Point3, _ q: Point3, _ most: Double) -> Point3 { let d = p.distance(to: q); return d > most ? q.toward(p, most / d) : p }

    private mutating func tie(_ i: Int, _ j: Int, _ long: Double, fixedFirst: Bool, fixedLast: Bool, _ strength: Double = 1) {
        let p = places[i], q = places[j], d = p.distance(to: q)
        guard d > 1e-9, !(fixedFirst && fixedLast) else { return }
        let k = (d - long) / d * strength, a = fixedFirst ? 0 : fixedLast ? k : k / 2, b = fixedLast ? 0 : fixedFirst ? k : k / 2
        places[i] = p.toward(q, a)
        places[j] = q.toward(p, b)
    }

    /// How long it is now, from point to point.
    public var stretched: Double { (1..<Self.points).reduce(0) { $0 + places[$1 - 1].distance(to: places[$1]) } }

    /// The joints of the piece `corda`, which lies along +x from 0 to 3 m at rest. Its frame is carried along, so it does not twist.
    /// `origin` is taken away: draw the instance there, so that small numbers go to the GPU.
    public func joints(_ rest: [Float3], origin: Point3, into out: inout [Mat4]) {
        guard rest.count == Self.points, out.count == Self.points, let end = rest.last, end.x > 0 else { return }
        let scale = Float3(Float(length) / end.x, 1, 1)
        var axis = Float3(1, 0, 0), turn = Float4(0, 0, 0, 1)
        for i in 0..<Self.points {
            let a = places[max(0, i - 1)], b = places[min(Self.points - 1, i + 1)], d = Float3(Float(b.x - a.x), Float(b.y - a.y), Float(b.z - a.z))
            if dot(d, d) > 1e-12 { let t = normalized(d); turn = product(between(axis, t), turn); axis = t }
            let p = places[i]
            out[i] = skinning(turn: turn, place: Float3(Float(p.x - origin.x), Float(p.y - origin.y), Float(p.z - origin.z)), rest: rest[i], scale: scale)
        }
    }

    /// The shortest turn from one direction to another.
    private func between(_ a: Float3, _ b: Float3) -> Float4 {
        let c = dot(a, b)
        if c < -0.9999 { let s = normalized(cross(a, abs(a.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0))); return Float4(s.x, s.y, s.z, 0) }
        let v = cross(a, b), q = Float4(v.x, v.y, v.z, 1 + c)
        return q / (q * q).sum().squareRoot()
    }
    private func product(_ a: Float4, _ b: Float4) -> Float4 {
        let u = Float3(a.x, a.y, a.z), v = Float3(b.x, b.y, b.z), w = u * b.w + v * a.w + cross(u, v), q = Float4(w.x, w.y, w.z, a.w * b.w - dot(u, v))
        return q / (q * q).sum().squareRoot()
    }
}

private extension Point3 {
    var isWhole: Bool { x.isFinite && y.isFinite && z.isFinite }
    func distance(to o: Point3) -> Double { let a = o.x - x, b = o.y - y, c = o.z - z; return (a * a + b * b + c * c).squareRoot() }
}
