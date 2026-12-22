// The lost basket on the water: port of the movement of src/fisher-basket.ts. A submerged net holds it by a slack line, and
// the boats that pass push it away.
import Foundation

struct BasketDrift {
    struct Hull { let id: Int; let scale: Double }
    static let mooring = Vec2(-16, 385), handle = Point3(x: 0, y: 0.525, z: -0.113)
    private static let reach = 11.0, pad = 0.455

    /// Half of an outline as directions and how far the hull reaches along each one.
    private static let axes: [(x: Double, z: Double, r: Double)] = (0..<17).map { i in
        let a = Double(i) * 2 * .pi / 64, x = cos(a), z = sin(a)
        return (x, z, hypot((Fleet.length * 0.5 + 0.082) * x, (Fleet.beam * 0.5 + 0.075) * z))
    }
    private static func east(_ t: Double) -> Double { mooring.x + 1.28 * sin(0.233 * t) + 0.24 * sin(0.495 * t) }
    private static func south(_ t: Double) -> Double { mooring.z + 0.68 * cos(0.279 * t) + 0.27 * sin(0.172 * t) }

    private struct Vessel {
        let id: Int, scale: Double
        var seen = false, x = 0.0, z = 0.0, yaw = 0.0, dx = 0.0, dz = 0.0, da = 0.0, c = 1.0, s = 0.0, ax = 0.0, az = 0.0
        var vx = 0.0, vz = 0.0, turn = 0.0, side = 0.0, tip = 0.0, nx = 0.0, nz = 0.0, gap = 0.0, bearing = 0.0
    }
    private var vessels: [Vessel], nearby: [Int] = []
    private(set) var point = mooring
    private(set) var torque = 0.0
    private var vx = 0.0, vz = 0.0, ready = false

    /// The boats that can leave their place, in the order of the original.
    init(_ hulls: [Hull]) { vessels = hulls.map { Vessel(id: $0.id, scale: $0.scale) } }

    mutating func reset() {
        guard ready else { return }
        (ready, vx, vz, torque) = (false, 0, 0, 0)
        for i in vessels.indices { vessels[i].seen = false; vessels[i].tip = 0; vessels[i].side = 0 }
    }

    /// Open water between the basket and a hull, and the way out of it.
    private static func gap(_ b: Vessel, _ x: Double, _ z: Double) -> (d: Double, nx: Double, nz: Double) {
        let dx = x - b.ax, dz = z - b.az
        if abs(dx) > 7 || abs(dz) > 7 { return (.infinity, 0, 0) }
        let u = dx * b.c - dz * b.s, v = dx * b.s + dz * b.c, a = abs(u), w = abs(v)
        var d = -Double.infinity, nx = 0.0, nz = 0.0
        for n in axes {
            let k = a * n.x + w * n.z - b.scale * n.r - pad
            if k > 1.75 { return (k, 0, 0) }
            if k > d { (d, nx, nz) = (k, n.x, n.z) }
        }
        if u < 0 { nx *= -1 }
        if v < 0 { nz *= -1 }
        return (d, nx * b.c + nz * b.s, nz * b.c - nx * b.s)
    }

    private mutating func wake(_ i: Int, _ dt: Double) {
        let (x, z) = (point.x, point.z), g = Self.gap(vessels[i], x, z)
        vessels[i].gap = g.d
        if g.d >= 1.75 { vessels[i].tip = 0; vessels[i].side = 0; return }
        let b = vessels[i], dx = x - b.ax, dz = z - b.az, ux = b.vx + dz * b.turn, uz = b.vz - dx * b.turn
        let closing = max(0, ux * g.nx + uz * g.nz)
        (vessels[i].nx, vessels[i].nz, vessels[i].bearing) = (g.nx, g.nz, closing)
        if closing < 0.005 { return }
        // The bow divides the water before it touches, and the basket keeps the side it took.
        let across = dx * b.s + dz * b.c, along = dx * b.c - dz * b.s
        if b.side == 0 || abs(across) > 0.18 { vessels[i].side = across < 0 ? -1 : 1 }
        let side = vessels[i].side, force = min(11, closing) * pow(1 - max(0, g.d) / 1.75, 2) * dt
        let shed = side * min(1, max(0, abs(along) - 1.4) * 0.65) * 2.92
        vx += force * (g.nx * 1.4 + shed * b.s)
        vz += force * (g.nz * 1.4 + shed * b.c)
        torque = clamp(torque + force * side * 0.8, -0.58, 0.58)
        let r = hypot(x - Self.mooring.x, z - Self.mooring.z)
        if r > 1.65 && g.d < 0.85 && abs(ux * b.s + uz * b.c) > 0.45 * abs(ux * b.c - uz * b.s) {
            // Broadside, the line tightens and draws it along the planks to the nearest end.
            if b.tip == 0 || abs(along) > 0.29 { vessels[i].tip = along < 0 ? -1 : 1 }
            let tx = -g.nz, tz = g.nx, sign = vessels[i].tip * (tx * b.c - tz * b.s < 0 ? -1 : 1)
            let k = min(1, (r - 1.65) / 1.4) * min(1, dt * 12) * (1 - max(0, g.d) / 0.85)
            let slip = (ux - vx) * tx + (uz - vz) * tz + sign * (1.5 + min(9, closing * 1.45))
            vx += tx * slip * k
            vz += tz * slip * k
        }
    }

    /// Two hulls that close press the water, and the basket with it, out of the wedge.
    private mutating func squeeze(_ dt: Double) {
        for i in nearby.indices where vessels[nearby[i]].gap < 1.6 {
            let a = vessels[nearby[i]]
            for j in 0..<i {
                let b = vessels[nearby[j]], d = a.gap + b.gap
                if d >= 2.7 || b.gap >= 1.6 || a.nx * b.nx + a.nz * b.nz > 0.7 { continue }
                let ax = a.nx + b.nx, az = a.nz + b.nz, r = hypot(ax, az)
                if r < 0.02 { continue }
                let flow = min(6, 1.95 + 1.52 * (a.bearing + b.bearing)), gain = min(1, dt * 12) * (1 - max(0, d) / 2.7)
                vx += (ax / r * flow - vx) * gain
                vz += (az / r * flow - vz) * gain
            }
        }
        let close = nearby.map { vessels[$0] }.filter { $0.gap < 1.55 }, speed = close.map(\.bearing).max() ?? 0
        if close.count < 3 || speed < 0.08 { return }
        // Three hulls can close both ends of a gap: look for the opening before it is gone.
        let rate = min(6.2, 2.25 + speed)
        var best = -Double.infinity, ax = 0.0, az = 0.0
        for i in 0..<16 {
            let ux = rate * cos(2 * .pi * Double(i) / 16), uz = rate * sin(2 * .pi * Double(i) / 16)
            var near = 1.0, far = 1.0
            for k in nearby {
                let b = vessels[k], dx = ux - b.vx - (point.z - b.az) * b.turn, dz = uz - b.vz + (point.x - b.ax) * b.turn
                near = min(near, Self.gap(b, point.x + dx * 0.14, point.z + dz * 0.14).d)
                far = min(far, Self.gap(b, point.x + dx * 0.36, point.z + dz * 0.36).d)
            }
            let score = near + far + 0.005 * (ux * vx + uz * vz)
            if score > best { (best, ax, az) = (score, ux, uz) }
        }
        let gain = min(1, dt * 18)
        vx += (ax - vx) * gain
        vz += (az - vz) * gain
    }

    private mutating func solve() {
        let pin = Self.mooring
        for _ in 0..<7 {
            var changed = false
            let dx = point.x - pin.x, dz = point.z - pin.z, r = hypot(dx, dz)
            if r > Self.reach { point = Vec2(pin.x + dx * Self.reach / r, pin.z + dz * Self.reach / r); changed = true }
            for k in nearby {
                let b = vessels[k], g = Self.gap(b, point.x, point.z)
                if g.d >= 0 { continue }
                point.x -= g.nx * (g.d - 0.0001)
                point.z -= g.nz * (g.d - 0.0001)
                let impulse = max(0, (b.vx - vx) * g.nx + (b.vz - vz) * g.nz)
                vx += g.nx * impulse
                vz += g.nz * impulse
                changed = true
            }
            if !changed { return }
        }
        // Two boats may already lie over the net: outwards, never past the line.
        for i in 1...60 {
            for j in 0..<32 {
                let a = 2 * .pi * Double(j) / 32, q = Vec2(point.x + 0.18 * Double(i) * cos(a), point.z + 0.18 * Double(i) * sin(a))
                if squared(q, pin) > Self.reach * Self.reach || nearby.contains(where: { Self.gap(vessels[$0], q.x, q.z).d < 0 }) { continue }
                (point, vx, vz) = (q, 0, 0)
                return
            }
        }
    }

    /// `read` gives the boats that left their place, or nil.
    mutating func step(_ t: Double, _ delta: Double, _ read: (Int) -> (x: Double, z: Double, yaw: Double)?) {
        guard (t + delta).isFinite, delta >= 0, !ready || delta != 0 else { return }
        let dt = min(0.5, delta)
        if !ready { point = Vec2(Self.east(t - dt), Self.south(t - dt)) }
        var steps = max(1, Int(ceil(dt * 60)))
        nearby.removeAll(keepingCapacity: true)
        for i in vessels.indices {
            guard let q = read(vessels[i].id), (q.x + q.z + q.yaw).isFinite, hypot(q.x - Self.mooring.x, q.z - Self.mooring.z) <= 22 else {
                (vessels[i].seen, vessels[i].tip, vessels[i].side) = (false, 0, 0)
                continue
            }
            var b = vessels[i]
            if !b.seen || hypot(b.x - q.x, b.z - q.z) > dt * 32 + 0.2 || dt == 0 { (b.x, b.z, b.yaw, b.tip, b.side) = (q.x, q.z, q.yaw, 0, 0) }
            b.seen = true
            (b.dx, b.dz, b.da) = (q.x - b.x, q.z - b.z, atan2(sin(q.yaw - b.yaw), cos(q.yaw - b.yaw)))
            let rate = 1 / max(dt, 0.0001)
            (b.vx, b.vz, b.turn) = (clamp(b.dx * rate, -24, 24), clamp(b.dz * rate, -24, 24), clamp(b.da * rate, -3, 3))
            steps = max(steps, Int(ceil((hypot(b.dx, b.dz) + 4.6 * abs(b.da)) / 0.12)))
            vessels[i] = b
            nearby.append(i)
        }
        ready = true
        let step = dt / Double(steps)
        var x = Self.east(t - dt), z = Self.south(t - dt)
        if nearby.isEmpty && abs(point.x - x) + abs(point.z - z) + abs(vx) + abs(vz) + abs(torque) < 1e-5 {
            (point, vx, vz, torque) = (Vec2(Self.east(t), Self.south(t)), 0, 0, 0)
            return
        }
        for i in 1...steps {
            for k in nearby {
                let u = Double(i) / Double(steps), a = vessels[k].yaw + vessels[k].da * u
                vessels[k].ax = vessels[k].x + vessels[k].dx * u
                vessels[k].az = vessels[k].z + vessels[k].dz * u
                (vessels[k].c, vessels[k].s) = (cos(a), sin(a))
                wake(k, step)
            }
            if nearby.count > 1 { squeeze(step) }
            // The net takes up its slack little by little.
            let dx = point.x - x, dz = point.z - z, spring = (1.1 + max(0, hypot(dx, dz) - 2.6) * 0.42) * step, damp = exp(-1.95 * step)
            vx = (vx - dx * spring) * damp
            vz = (vz - dz * spring) * damp
            torque *= exp(-1.52 * step)
            let time = t - dt + Double(i) * step
            (x, z) = (Self.east(time), Self.south(time))
            point = Vec2(x + dx + vx * step, z + dz + vz * step)
            solve()
        }
        for k in nearby { vessels[k].x += vessels[k].dx; vessels[k].z += vessels[k].dz; vessels[k].yaw += vessels[k].da }
    }
}
