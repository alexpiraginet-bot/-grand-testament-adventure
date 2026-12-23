// Along the roads between the towns: dry stone walls of the fields, boulders, sheaves, carts at rest and the tents of travellers.
import Foundation

extension Furnisher {
    /// `road` is followed by its points; `isTown` tells where the towns are, which have their own things.
    mutating func roadside(_ points: [Vec2], width: Double, isTown: (Vec2) -> Bool) {
        var gone = 0.0, wall = [8 + random.next() * 20, 14 + random.next() * 20], rocks = 5.0, load = 60 + random.next() * 90, camp = 150 + random.next() * 200
        for (a, b) in zip(points, points.dropFirst()) {
            let length = distance(a, b)
            guard length > 0.2 else { continue }
            let dx = (b.x - a.x) / length, dz = (b.z - a.z) / length
            var d = 0.0
            while d < length {
                let at = gone + d, p = Vec2(a.x + dx * d, a.z + dz * d)
                defer { d += 2 }
                if isTown(p) { continue }
                for (k, side) in [-1.0, 1].enumerated() where at > wall[k] {
                    let off = width / 2 + 1.7 + random.next() * 2.4, runs = 3 + Int(random.next() * 9)
                    let built = self.wall(Vec2(p.x + side * off * dz, p.z - side * off * dx), atan2(-dz, dx), runs)
                    // Now and then the wall turns away from the road, around a field.
                    if built > 3 && random.next() < 0.6 {
                        _ = self.wall(Vec2(p.x + side * (off + 1.4) * dz, p.z - side * (off + 1.4) * dx), atan2(-dz, dx) + side * .pi / 2, 3 + Int(random.next() * 7))
                    }
                    wall[k] = at + Double(max(2, built)) * 2 + (built > 0 ? 6 + random.next() * 34 : 3)
                }
                if at > rocks {
                    let side = random.next() < 0.5 ? -1.0 : 1, off = width / 2 + 1.6 + random.next() * 9
                    if random.next() < 0.22 {
                        outcrop(Vec2(p.x + side * (off + 3) * dz, p.z - side * (off + 3) * dx), random.next() * 6, 0.8 + 0.7 * random.next())
                    } else {
                        boulders(Vec2(p.x + side * off * dz, p.z - side * off * dx), 2 + Int(random.next() * 4))
                    }
                    rocks = at + 9 + random.next() * 22
                }
                if at > load, pause(p.x, p.z, dx, dz) { load = at + 170 + random.next() * 260 }
                if at > camp {
                    let side = random.next() < 0.5 ? -1.0 : 1, off = width / 2 + 5 + random.next() * 5
                    if self.camp(Vec2(p.x + side * off * dz, p.z - side * off * dx), atan2(-side * dz, side * dx)) { camp = at + 420 + random.next() * 500 }
                }
            }
            gone += length
        }
    }

    /// Two metres after two metres, following the ground. Tells how many of `count` were built.
    private mutating func wall(_ from: Vec2, _ yaw: Double, _ count: Int) -> Int {
        let dx = cos(yaw), dz = -sin(yaw)
        for i in 0..<count {
            let p = Vec2(from.x + dx * 2 * Double(i), from.z + dz * 2 * Double(i)), end = Vec2(p.x + dx, p.z + dz), begin = Vec2(p.x - dx, p.z - dz)
            let h = terrain.heightAt(p), rise = terrain.heightAt(end) - terrain.heightAt(begin), f = Footprint(x: p.x, z: p.z, hx: 0.96, hz: 0.3, rot: yaw)
            guard h > 0.8, abs(rise) < 0.9, plot.isFree(f, i == 0 ? 0.1 : -0.02) else { return i }
            plot.take(f)
            // Its ends have fallen; the broken side is the one of +x.
            let isEnd = i == 0 || i == count - 1, name = isEnd ? "Feira / muro ponta" : "Feira / muro \(1 + Int(random.next() * 2.99))"
            dressing.layBoth(name, at: Point3(p, y: h), Rotation3(yaw: yaw + (i == 0 || !isEnd && random.next() < 0.5 ? .pi : 0)), size: Float3(1.01, Float(0.86 + 0.18 * random.next()), 1),
                             tone: [0xffffff, 0xf0e4d4, 0xe2dccf][Int(random.next() * 2.99)], change: 46, far: 420)
            dressing.stop(Obstacle(x: p.x, z: p.z, hx: 1, hz: 0.27, rot: yaw, bottom: h - 0.8, top: h + (isEnd ? 0.5 : 0.86)))
        }
        return count
    }

    mutating func boulders(_ p: Vec2, _ count: Int) {
        for i in 0..<count {
            let a = random.next() * 6.28, r = i == 0 ? 0 : 0.8 + random.next() * 2.4, q = Vec2(p.x + cos(a) * r, p.z + sin(a) * r), scale = i == 0 ? 0.7 + random.next() * 0.9 : 0.25 + random.next() * 0.45
            let f = Footprint(x: q.x, z: q.z, hx: 0.62 * scale, hz: 0.62 * scale, rot: a), h = terrain.heightAt(q)
            guard h > 0.2, plot.isFree(f, 0.05) else { continue }
            plot.take(f)
            let turn = plot.slope(q, 0.6) * Rotation3(yaw: a) * .aroundX((random.next() - 0.5) * 0.4), tone: UInt32 = [0xf2e6d4, 0xffffff, 0xe4d8c6][i % 3]
            let own = Float(scale), size = Float3(own * Float(0.9 + 0.3 * random.next()), own, own)
            dressing.layBoth("Feira / rocha \(1 + Int(random.next() * 3.99))", at: Point3(q, y: h), turn, size: size, tone: tone, change: 40, far: scale > 0.5 ? 380 : 90)
            dressing.stop(Obstacle(x: q.x, z: q.z, hx: 0.55 * scale, hz: 0.55 * scale, rot: a, bottom: h - 1, top: h + 0.8 * scale))
        }
    }

    /// A tent of goat hair with what they carry. `rot` turns its open side to the road.
    private mutating func camp(_ p: Vec2, _ rot: Double) -> Bool {
        guard let g = claim(Footprint(x: p.x, z: p.z, hx: 2.9, hz: 2.4, rot: rot), top: 0, fall: 0.6) else { return false }
        let frame = Frame(x: p.x, z: p.z, rot: rot), y = (g.min + g.max) / 2
        dressing.layBoth("Feira / tenda", at: Point3(p, y: y), Rotation3(yaw: rot), size: Float3(1, 1, 1), change: 70, far: 420)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 1.9, hz: 1.3, rot: rot, bottom: y - 0.4, top: y + 1.5))
        for (shape, u, v, scale) in [("Feira / saco", -1.7, 1.95, 0.9), ("Feira / cesto", 1.5, 1.9, 1.1), ("Talhas no terraço", 0.7, 1.9, 0.86), ("Feira / lenha", -0.5, 2.05, 0.7)] {
            rest(shape, buildingPoint(frame, u, v), rot + (random.next() - 0.5), scale: scale, far: 50)
        }
        return true
    }
}
