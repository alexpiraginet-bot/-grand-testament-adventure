// Port of src/physics/contact.ts: feet push what they walk into.
import Foundation

public struct ObjectHit: Equatable, Sendable {
    public let index: Int
    public let kind: ObjectKind
    /// Closing speed in m/s.
    public let speed: Double
    public let mass: Double
    public let direction: Vec2
}

final class ObjectPush {
    /// Lean of a heavy thing, as a damped spring.
    struct Sway { var x = 0.0, z = 0.0, vx = 0.0, vz = 0.0 }
    var hits = 0
    var onHit: ((ObjectHit) -> Void)?
    /// Things with a cooldown or a lean.
    private var busy: [LooseObject] = []

    func forget() { busy = [] }

    /// Only closing contact counts. Walking along a stall or out of an overlap gives nothing.
    func touch(_ all: ObjectPhysics, _ at: Vec2, _ y: Double, _ vx: Double, _ vz: Double) {
        let speed = hypot(vx, vz)
        if speed < 0.22 { return }
        for o in all.current {
            if o.cooldown > 0 || o.carried || (o.kind == .stone && speed < 2.8) { continue }
            let h = o.half, q = o.position
            let dx = q.x - at.x, dz = q.z - at.z, r = bodyRadius + 0.068
            if abs(dx) > h.x + h.z + r || abs(dz) > h.x + h.z + r ||
                (o.box?.bottom ?? q.y - h.y) > y + 0.68 || (o.box?.top ?? q.y + h.y) < y + 0.012 { continue }
            var nx = dx, nz = dz
            if let box = o.box {
                guard let n = contact(at.x, at.z, box, r) else { continue }
                nx = -n.x
                nz = -n.z
            } else if dx * dx + dz * dz > (r + h.x) * (r + h.x) { continue }
            let d = hypot(nx, nz)
            if d < 1e-5 { continue }
            nx /= d
            nz /= d
            let approach = nx * vx + nz * vz
            if approach < 0.18 || approach / speed < 0.2 { continue }
            let amount = min(5.6, approach)
            let u = nx * 0.72 + 0.28 * vx / speed, v = nz * 0.72 + 0.28 * vz / speed
            let g = o.kind.goods
            hits += 1
            o.cooldown = o.anchored ? 0.44 : 0.18
            if !busy.contains(where: { $0 === o }) { busy.append(o) }
            if o.anchored {
                var s = o.sway ?? Sway()
                s.vx += u * amount * g.push
                s.vz += v * amount * g.push
                o.sway = s
            } else {
                let velocity = all.world.state(o.body!).velocity
                // Nobody walks a full amphora off its place.
                let firm = o.kind == .amphora && approach < 2.2 ? 0.3 : 1
                let delta = amount * g.push * firm - max(0, velocity.x * nx + velocity.z * nz)
                if delta <= 0 { continue }
                all.activate(o)
                let impulse = delta * g.mass
                let offset = o.kind == .bench ? 0.57 : 0.35
                let lift = o.kind == .bench ? 0.04 + 0.156 * amount : 0.3 + 0.108 * amount
                let point = Point3(x: q.x + clamp(-dx * 0.63, -h.x * offset, h.x * offset), y: q.y + h.y * lift,
                                   z: q.z + clamp(-dz * 0.63, -h.z * offset, h.z * offset))
                all.world.impulse(o.body!, Point3(x: u * impulse, y: impulse * 0.052, z: v * impulse), at: point)
            }
            onHit?(ObjectHit(index: o.index, kind: o.kind, speed: amount, mass: g.mass, direction: Vec2(x: u, z: v)))
        }
    }

    func step(_ all: ObjectPhysics, _ dt: Double) {
        if busy.isEmpty { return }
        for o in busy {
            o.cooldown = o.cooldown <= dt ? 0 : o.cooldown - dt
            if let s = o.sway { o.sway = rock(o, s, dt); all.mark(o) }
        }
        busy.removeAll { $0.cooldown == 0 && $0.sway == nil }
    }

    /// Leans about the edge of the foot. Nil once it stands still.
    private func rock(_ o: LooseObject, _ start: Sway, _ dt: Double) -> Sway? {
        var s = start
        let k = o.kind == .stall ? 330.0 : 238.0
        s.vx -= (k * s.x + 11 * s.vx) * dt
        s.vz -= (k * s.z + 11 * s.vz) * dt
        s.x = clamp(s.x + s.vx * dt, -0.085, 0.085)
        s.z = clamp(s.z + s.vz * dt, -0.085, 0.085)
        let angle = hypot(s.x, s.z)
        let end = angle < 0.00018 && hypot(s.vx, s.vz) < 0.003
        let a = end ? 0 : angle, r = a != 0 ? sin(a / 2) / a : 0, w = cos(a / 2)
        let turn = Rotation3(yaw: o.placement.angle), x = r * s.z, z = -r * s.x
        o.rotation = Rotation3(x: x * turn.w - z * turn.y, y: w * turn.y, z: z * turn.w + x * turn.y, w: w * turn.w)
        let h = o.half.y, c = o.placement.center
        o.position = Point3(x: c.x - 2 * h * z * w, y: c.y + h * (cos(a) - 1), z: c.z + 2 * h * x * w)
        return end ? nil : s
    }
}
