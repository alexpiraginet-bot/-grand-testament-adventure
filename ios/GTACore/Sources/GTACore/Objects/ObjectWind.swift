// The wind pushes what is loose: half the density of the air, times the area against it, times the square of its speed. An empty
// basket rolls away in a squall, a full jar stays.
import Foundation

extension ObjectKind {
    /// Drag of its outline.
    var drag: Double {
        switch self {
        case .basket: return 1.1
        case .bench, .stall: return 1.2
        case .jar, .pitcher, .amphora: return 0.42
        case .stone, .fish: return 0.5
        default: return 0.8
        }
    }
}

final class ObjectWind {
    /// Velocity of the air at a place and a height over the ground. Without it the air stands still.
    var air: ((Vec2, Double) -> Vec2)?
    private var pushes: [(thing: LooseObject, force: Point3)] = []
    private var lee: [Int: (share: Double, until: Int)] = [:]

    /// Once a frame. What stands still wakes only when the wind is stronger than what holds it.
    func gather(_ all: ObjectPhysics) {
        pushes.removeAll(keepingCapacity: true)
        guard let air else { return }
        for o in all.current where !o.anchored && !o.carried && o.water?.wet != true {
            let g = o.kind.goods, h = o.half, hold = g.friction * g.mass * 9.81
            let x = o.position.x, z = o.position.z, floor = max(all.land.ground(x, z), all.hands.deck(x, z) ?? -.infinity)
            var v = air(o.ground, max(0, o.position.y - floor))
            let front = 0.6 * o.kind.drag * 4 * max(h.x, h.z) * h.y
            if o.settled && front * (v.x * v.x + v.z * v.z) <= hold { continue }
            let share = shelter(o, v, all)
            v = Vec2(v.x * share, v.z * share)
            var moving = Point3(x: 0, y: 0, z: 0)
            if !o.settled { moving = all.world.state(o.body!).velocity }
            let dx = v.x - moving.x, dz = v.z - moving.z, size = hypot(dx, dz)
            let force = front * size
            if force * size <= hold && (o.settled || hypot(moving.x, moving.z) < 0.2) { continue }
            if o.settled { all.activate(o) }
            pushes.append((o, Point3(x: force * dx, y: 0, z: force * dz)))
        }
    }

    func step(_ all: ObjectPhysics, _ dt: Double) {
        for p in pushes {
            guard let body = p.thing.body, !p.thing.carried else { continue }
            let at = p.thing.position
            all.world.impulse(body, Point3(x: p.force.x * dt, y: 0, z: p.force.z * dt), at: Point3(x: at.x, y: at.y + p.thing.half.y * 0.3, z: at.z))
        }
    }

    /// Behind a wall there is little wind.
    private func shelter(_ o: LooseObject, _ v: Vec2, _ all: ObjectPhysics) -> Double {
        if let known = lee[o.index], known.until > all.ticks { return known.share }
        let size = max(hypot(v.x, v.z), 0.01), reach = 3.2, p = o.position
        let from = Point3(x: p.x - v.x / size * reach, y: p.y, z: p.z - v.z / size * reach)
        let middle = Vec2((p.x + from.x) / 2, (p.z + from.z) / 2)
        let isBehind = all.land.surfaces(near: middle, within: reach).contains { b in
            b !== o.box && b.hx > 0 && b.top > p.y + 0.6 * o.half.y && impact(p, from, b) < 1
        }
        lee[o.index] = (isBehind ? 0.3 : 1, all.ticks + 60)
        return isBehind ? 0.3 : 1
    }
}
