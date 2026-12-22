// The measured shape of the two animals as the hero's feet meet it: the first half of src/animal-space.ts.
import Foundation

/// A few upright capsules that lean with the slope. A plain disc would close both flanks of the donkey.
struct AnimalBody {
    let kind: AnimalKind
    let scale: Double
    var pos: Vec2
    var heading: Double
    var incline: Incline
    /// The bowl stands under the muzzle.
    var drinks: Bool

    init(_ a: Animal) {
        (kind, scale, pos, heading, incline) = (a.kind, a.scale, a.pos, a.heading, a.incline)
        drinks = a.kind == .donkey && a.cue?.response == .water
    }

    /// A donkey that waits for its rider.
    init(donkey scale: Double, at pos: Vec2, heading: Double, _ incline: Incline) {
        (kind, self.scale, self.pos, self.heading, self.incline, drinks) = (.donkey, scale, pos, heading, incline, false)
    }

    private struct Capsule { let x, z, dx, dz, radius, low, high: Double }
    /// Right and back in the metres of the mesh, over the idle and walking clips, the blanket and the turning head.
    private static let donkey = [
        Capsule(x: 0.089, z: 0.54, dx: 0, dz: -0.586, radius: 0.265, low: 0, high: 1.21),
        Capsule(x: 0.074, z: -0.05, dx: 0, dz: -0.371, radius: 0.224, low: 0, high: 1.13),
        Capsule(x: -0.055, z: -0.474, dx: -0.062, dz: -0.201, radius: 0.242, low: 0.38, high: 1.36),
        Capsule(x: -0.085, z: -0.70, dx: -0.211, dz: 0.047, radius: 0.15, low: 0.47, high: 0.98),
    ]
    private static let hen = [Capsule(x: 0, z: 0.107, dx: 0, dz: -0.261, radius: 0.137, low: 0, high: 0.456)]

    /// Highest point above the ground under it.
    var top: Double {
        let tall = kind == .donkey, h = tall ? 1.36 : 0.456
        if incline.pitch == 0 && incline.roll == 0 { return h * scale }
        let side = h * cos(incline.roll) + (tall ? 0.43 : 0.13) * abs(sin(incline.roll))
        return scale * (cos(incline.pitch) * side + (tall ? 0.90 : 0.28) * abs(sin(incline.pitch)))
    }

    /// Clear metres between the body and somebody who walks from `p` to `q`. Negative when they touch.
    func sweep(_ p: Vec2, _ q: Vec2, radius: Double = bodyRadius, heading turned: Double? = nil) -> Double {
        let heading = turned ?? self.heading, c = cos(heading), n = sin(heading), s = scale
        let x = (p.x - pos.x) * c + (p.z - pos.z) * n, z = (p.z - pos.z) * c - (p.x - pos.x) * n
        let move = Vec2((q.x - p.x) * c + (q.z - p.z) * n, (q.z - p.z) * c - (q.x - p.x) * n)
        let cr = cos(incline.roll) * s, sr = sin(incline.roll) * s, cp = cos(incline.pitch) * s, sp = sin(incline.pitch)
        let rx = -sr, rz = sp * cr, lean = sp * sr
        var gap = Double.infinity
        for k in kind == .donkey ? Self.donkey : Self.hen {
            let rise = k.high - k.low
            let from = Vec2(x - cr * k.x - rx * k.low, z - cp * k.z - lean * k.x - rz * k.low)
            let d = Self.axisGap(from, move, Vec2(cr * k.dx, cp * k.dz + lean * k.dx), Vec2(rx * rise, rz * rise))
            gap = min(gap, d - k.radius * s)
        }
        if drinks {
            let d = Self.edge2(Vec2(x + 0.213 * cr, z + 0.594 * cp + 0.213 * lean), move, Vec2(-0.45 * sr, 0.45 * sp * cr))
            gap = min(gap, d.squareRoot() - 0.213 * s)
        }
        return gap - radius
    }
    func gap(_ p: Vec2, radius: Double = bodyRadius, heading: Double? = nil) -> Double { sweep(p, p, radius: radius, heading: heading) }

    /// Whoever already touches it may step away, but never through it.
    func isClear(_ p: Vec2, _ q: Vec2, radius: Double = bodyRadius) -> Bool {
        let g = sweep(p, q, radius: radius)
        if g >= -1e-9 { return true }
        let before = gap(p, radius: radius)
        return before < 0 && g >= before - 1e-9 && gap(q, radius: radius) > before + 1e-10
    }

    private static func point2(_ x: Double, _ z: Double, _ d: Vec2) -> Double {
        let l = d.x * d.x + d.z * d.z, t = l != 0 ? clamp((x * d.x + z * d.z) / l) : 0
        return (x - t * d.x) * (x - t * d.x) + (z - t * d.z) * (z - t * d.z)
    }

    /// Squared distance from the way p + t·m to the axis from the origin to d.
    private static func edge2(_ p: Vec2, _ m: Vec2, _ d: Vec2) -> Double {
        let start = point2(p.x, p.z, d)
        if m.x == 0 && m.z == 0 { return start }
        let cross = m.x * d.z - m.z * d.x
        if cross != 0 {
            let t = (p.z * d.x - p.x * d.z) / cross, s = (p.z * m.x - p.x * m.z) / cross
            if t >= 0 && t <= 1 && s >= 0 && s <= 1 { return 0 }
        }
        return min(min(start, point2(p.x + m.x, p.z + m.z, d)), min(point2(-p.x, -p.z, m), point2(d.x - p.x, d.z - p.z, m)))
    }

    /// On a slope an upright line covers a short stretch `r` of ground, so the axis covers a parallelogram.
    private static func axisGap(_ p: Vec2, _ m: Vec2, _ d: Vec2, _ r: Vec2) -> Double {
        let base = edge2(p, m, d)
        if r.x == 0 && r.z == 0 { return base.squareRoot() }
        let far = min(edge2(Vec2(p.x - r.x, p.z - r.z), m, d), edge2(p, m, r))
        let least = min(base, far, edge2(Vec2(p.x - d.x, p.z - d.z), m, r))
        let area = d.x * r.z - d.z * r.x
        if area != 0 && least != 0 {
            let a = (p.x * r.z - p.z * r.x) / area, b = (p.z * d.x - p.x * d.z) / area
            if a > 0 && a < 1 && b > 0 && b < 1 { return -least.squareRoot() }
        }
        return least.squareRoot()
    }
}
