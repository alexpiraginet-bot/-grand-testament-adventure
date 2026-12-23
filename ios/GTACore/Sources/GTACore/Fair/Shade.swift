// Shade over the streets: cloths stretched across the way on tall poles, and old olive trees beside the walls.
import Foundation

extension Furnisher {
    /// Whatever is placed later leaves the doors of the houses open to the way.
    mutating func thresholds(_ doors: [Obstacle], to way: [Segment]) {
        for d in doors {
            let p = Vec2(d.x, d.z)
            var best = 11.0, foot: Vec2?
            for s in way {
                let dx = s.bx - s.ax, dz = s.bz - s.az, l = dx * dx + dz * dz
                guard l > 0 else { continue }
                let k = max(0, min(1, ((p.x - s.ax) * dx + (p.z - s.az) * dz) / l)), q = Vec2(s.ax + dx * k, s.az + dz * k), away = distance(p, q)
                if away < best { (best, foot) = (away, q) }
            }
            if let foot { plot.keep(Segment(ax: p.x, az: p.z, bx: foot.x, bz: foot.z, r: 0.42)) }
        }
    }

    /// Cloths over the way from `first` to `last` metres.
    mutating func canopies(along way: [Segment], from first: Double, to last: Double, every: Double) {
        var gone = 0.0, next = first, k = Int(random.next() * 7)
        for s in way {
            let length = hypot(s.bx - s.ax, s.bz - s.az)
            guard length > 0.5 else { continue }
            let dx = (s.bx - s.ax) / length, dz = (s.bz - s.az) / length, rot = atan2(dx, dz)
            var d = 0.0
            while d < length {
                if gone + d > next, gone + d < last, canopy(Vec2(s.ax + dx * d, s.az + dz * d), rot, k) {
                    k += 1
                    next = gone + d + every * (0.75 + 0.6 * random.next())
                }
                d += 0.7
            }
            gone += length
        }
    }

    /// How far a wall is from `p` in a direction, and its top.
    private func wall(_ p: Vec2, _ dx: Double, _ dz: Double, _ homes: [Building]) -> (away: Double, top: Double)? {
        var best: (away: Double, top: Double)?
        for b in homes where abs(b.x - p.x) < 12 && abs(b.z - p.z) < 12 {
            let c = cos(b.rot), s = sin(b.rot), x = (p.x - b.x) * c - (p.z - b.z) * s, z = (p.x - b.x) * s + (p.z - b.z) * c, ex = dx * c - dz * s, ez = dx * s + dz * c
            var near = 0.0, far = 5.4
            for (o, e, h) in [(x, ex, b.w / 2), (z, ez, b.d / 2)] {
                if abs(e) < 1e-6 { if abs(o) > h { near = 9 }; continue }
                let i = (-h - o) / e, j = (h - o) / e
                near = max(near, min(i, j))
                far = min(far, max(i, j))
            }
            if near > 0.5 && near < far && near < best?.away ?? 5 { best = (near, b.y + b.h) }
        }
        return best
    }

    /// From wall to wall over a narrow street, without poles.
    mutating func sails(_ homes: [Building], along way: [Segment], to last: Double, every: Double) {
        var gone = 0.0, next = 7.0, k = 1
        for s in way {
            let length = hypot(s.bx - s.ax, s.bz - s.az)
            guard length > 0.5 else { continue }
            let dx = (s.bx - s.ax) / length, dz = (s.bz - s.az) / length, rot = atan2(dx, dz)
            var d = 0.0
            while d < length {
                defer { d += 0.5 }
                guard gone + d > next, gone + d < last else { continue }
                let p = Vec2(s.ax + dx * d, s.az + dz * d), deep = 1.0 + 0.5 * random.next()
                // Both ends of the cloth need the wall.
                let ends = [-1.2, 1.2].map { v -> [(away: Double, top: Double)?] in
                    let q = Vec2(p.x + dx * v * deep, p.z + dz * v * deep)
                    return [wall(q, dz, -dx, homes), wall(q, -dz, dx, homes)]
                }
                guard let a = ends[0][0], let b = ends[1][0], let c = ends[0][1], let e = ends[1][1] else { continue }
                let right = max(a.away, b.away), left = max(c.away, e.away), half = (right + left) / 2, ground = terrain.heightAt(p)
                let top = min(a.top, b.top, c.top, e.top) - 0.12 - ground
                guard half < 3.9, top > 2.75 else { continue }
                let tall = min(top, 3.75) / 2.72, middle = Vec2(p.x + dz * (right - left) / 2, p.z - dx * (right - left) / 2), size = Float3(Float(half / 1.75), Float(tall), Float(deep))
                dressing.hang(k, at: Point3(middle, y: ground), Rotation3(yaw: rot + (k % 2 == 0 ? .pi : 0)), size: size,
                                 tone: Market.dyes[(k * 2) % Market.dyes.count], change: 40, far: 240)
                dressing.screen(Obstacle(x: middle.x, z: middle.z, hx: half, hz: 1.375 * deep, rot: rot, bottom: ground + 1.9 * tall, top: ground + 2.74 * tall))
                k += 1
                next = gone + d + every * (0.75 + 0.6 * random.next())
            }
            gone += length
        }
    }

    /// A small cloth over a door, from the wall down to two poles.
    mutating func porches(_ homes: [Building], doors: [Obstacle], along way: [Segment], share: Double) {
        for b in homes {
            let c = cos(b.rot), s = sin(b.rot)
            for d in doors where abs(d.x - b.x) < 8 && abs(d.z - b.z) < 8 {
                let x = (d.x - b.x) * c - (d.z - b.z) * s, z = (d.x - b.x) * s + (d.z - b.z) * c
                let sides = [(b.d / 2 - z, x, b.d / 2, 0.0), (b.w / 2 - x, -z, b.w / 2, .pi / 2), (b.d / 2 + z, -x, b.d / 2, .pi), (b.w / 2 + x, z, b.w / 2, -.pi / 2)]
                guard let own = sides.first(where: { abs($0.0) < 0.5 }) else { continue }
                let rot = b.rot + own.3, to = Frame(x: b.x, z: b.z, rot: rot), at = buildingPoint(to, own.1, own.2)
                let away = way.map { pathDistance($0, at) }.min() ?? 99
                guard away < 9, random.next() < share else { continue }
                let deep = max(0.9, min(1.7, away - Market.lane - 0.1)), y = terrain.heightAt(at), top = min(2.62, b.y + b.h - y - 0.1)
                guard top > 2.2, away > Market.lane + 0.9 else { continue }
                let poles = [-1.12, 1.12].map { buildingPoint(to, own.1 + $0, own.2 + deep - 0.04) }
                guard poles.allSatisfy({ plot.isFree(Footprint(x: $0.x, z: $0.z, hx: 0.06, hz: 0.06, rot: rot), 0) }) else { continue }
                let middle = buildingPoint(to, own.1, own.2 + deep / 2), size = Float3(0.62, Float(top / 2.72), Float(deep / 2.75)), k = Int(random.next() * 6.99)
                dressing.hang(k, at: Point3(middle, y: y), Rotation3(yaw: rot), size: size, tone: Market.dyes[k], change: 30, far: 150)
                dressing.lay("Feira / estacas", at: Point3(middle, y: y), Rotation3(yaw: rot), size: size, far: 60)
                for q in poles {
                    plot.take(Footprint(x: q.x, z: q.z, hx: 0.1, hz: 0.1, rot: rot))
                    dressing.stop(Obstacle(x: q.x, z: q.z, hx: 0.05, hz: 0.05, rot: rot, bottom: y - 0.3, top: y + 2))
                }
                dressing.screen(Obstacle(x: middle.x, z: middle.z, hx: 1.05, hz: deep / 2, rot: rot, bottom: y + 0.7 * top, top: y + top))
            }
        }
    }

    private mutating func canopy(_ p: Vec2, _ rot: Double, _ k: Int) -> Bool {
        let deep = 1.0 + 0.5 * random.next(), frame = Frame(x: p.x, z: p.z, rot: rot + (random.next() - 0.5) * 0.12)
        for half in [2.75, 3.05, 2.5, 3.4, 3.8] {
            let corners = [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { buildingPoint(frame, $0.0 * (half + 0.06), $0.1 * 1.375 * deep) }
            guard corners.allSatisfy({ plot.isFree(Footprint(x: $0.x, z: $0.z, hx: 0.09, hz: 0.09, rot: rot), 0.02) }) else { continue }
            let heights = corners.map { terrain.heightAt($0) }, low = heights.min()!, high = heights.max()!
            guard low > 0.5, high - low < 0.42 else { continue }
            let y = (low + high) / 2, tall = 1.46 + 0.1 * random.next(), across = Float(half / 1.75), size = Float3(across, Float(tall), Float(deep)), turn = Rotation3(yaw: frame.rot)
            // The higher side is now at one end, now at the other.
            let way = k % 2 == 0 ? turn : Rotation3(yaw: frame.rot + .pi)
            dressing.hang(k, at: Point3(p, y: y), way, size: size, tone: Market.dyes[(k * 2 + 1) % Market.dyes.count], change: 40, far: 240)
            dressing.lay("Feira / estacas", at: Point3(p, y: y), way, size: size, far: 90)
            for c in corners {
                plot.take(Footprint(x: c.x, z: c.z, hx: 0.12, hz: 0.12, rot: rot))
                dressing.stop(Obstacle(x: c.x, z: c.z, hx: 0.06, hz: 0.06, rot: rot, bottom: y - 0.4, top: y + 2.2 * tall))
            }
            dressing.screen(Obstacle(x: p.x, z: p.z, hx: half, hz: 1.375 * deep, rot: frame.rot, bottom: y + 1.9 * tall, top: y + 2.74 * tall))
            return true
        }
        return false
    }

    /// Olive trees whose crowns reach over the way.
    mutating func trees(along way: [Segment], to last: Double, every: Double) {
        var gone = 0.0, next = [3.0, 3 + every * 0.5]
        for s in way {
            let length = hypot(s.bx - s.ax, s.bz - s.az)
            guard length > 0.5 else { continue }
            let dx = (s.bx - s.ax) / length, dz = (s.bz - s.az) / length
            var d = 0.0
            while d < length {
                for (k, side) in [-1.0, 1].enumerated() where gone + d > next[k] && gone + d < last {
                    for off in stride(from: 4.1, through: 7.4, by: 0.55) {
                        guard tree(Vec2(s.ax + dx * d + side * off * dz, s.az + dz * d - side * off * dx)) else { continue }
                        next[k] = gone + d + every * (0.7 + 0.7 * random.next())
                        break
                    }
                }
                d += 1.1
            }
            gone += length
        }
    }

    mutating func tree(_ p: Vec2) -> Bool {
        let f = Footprint(x: p.x, z: p.z, hx: 0.42, hz: 0.42, rot: 0)
        guard plot.isFree(f, 0.12), let g = Optional(plot.ground(f)), g.min > dry ?? 0.6, g.max - g.min < 0.4 else { return false }
        plot.take(f)
        let size = Float(1.08 + 0.3 * random.next()), at = Point3(p, y: terrain.heightAt(p)), turn = Rotation3(yaw: random.next() * 6.28)
        for (level, near, far) in [("detail", 0.0, 32.0), ("lane", 32, 105), ("ridge", 105, 620)] {
            for part in ["olive-wood-", "olive-buds-"] { dressing.lay(part + level, at: at, turn, size: Float3(size, size, size), near: near, far: far) }
        }
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 0.3, hz: 0.3, rot: 0, bottom: at.y - 0.4, top: at.y + 2.4))
        return true
    }
}
