// Along the roads between the towns: dry stone walls of the fields, boulders, sheaves, carts at rest and the tents of travellers;
// on the long roads of the wider land also wells, wheat with its reapers, farms with a tower among the vines and halts of caravans.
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
            guard h > dry ?? 0.2, plot.isFree(f, 0.05) else { continue }
            plot.take(f)
            let turn = plot.slope(q, 0.6) * Rotation3(yaw: a) * .aroundX((random.next() - 0.5) * 0.4), tone: UInt32 = [0xf2e6d4, 0xffffff, 0xe4d8c6][i % 3]
            let own = Float(scale), size = Float3(own * Float(0.9 + 0.3 * random.next()), own, own)
            dressing.layBoth("Feira / rocha \(1 + Int(random.next() * 3.99))", at: Point3(q, y: h), turn, size: size, tone: tone, change: 40, far: scale > 0.5 ? 380 : 90)
            dressing.stop(Obstacle(x: q.x, z: q.z, hx: 0.55 * scale, hz: 0.55 * scale, rot: a, bottom: h - 1, top: h + max(bodyStep + 0.04, 0.8 * scale)))
        }
    }

    /// A tent of goat hair with what they carry. `rot` turns its open side to the road.
    mutating func camp(_ p: Vec2, _ rot: Double) -> Bool {
        guard let g = claim(Footprint(x: p.x, z: p.z, hx: 2.9, hz: 2.4, rot: rot), top: 0, fall: 0.6) else { return false }
        let frame = Frame(x: p.x, z: p.z, rot: rot), y = (g.min + g.max) / 2
        dressing.layBoth("Feira / tenda", at: Point3(p, y: y), Rotation3(yaw: rot), size: Float3(1, 1, 1), change: 70, far: 420)
        dressing.stop(Obstacle(x: p.x, z: p.z, hx: 1.9, hz: 1.3, rot: rot, bottom: y - 0.4, top: y + 1.5))
        for (shape, u, v, scale, hx, hz, top) in [("Feira / saco", -1.7, 1.95, 0.9, 0.3, 0.26, 0.56), ("Feira / cesto", 1.5, 1.9, 1.1, 0.26, 0.26, 0.32), ("Talhas no terraço", 0.7, 1.9, 0.86, 0.6, 0.3, 0.68),
                                                  ("Feira / lenha", -0.5, 2.05, 0.7, 0.5, 0.22, 0.48)] {
            let q = buildingPoint(frame, u, v), turn = rot + (random.next() - 0.5), h = terrain.heightAt(q)
            rest(shape, q, turn, scale: scale, far: 50)
            dressing.stop(Obstacle(x: q.x, z: q.z, hx: hx, hz: hz, rot: turn, bottom: h - 0.3, top: h + top))
        }
        return true
    }

    // MARK: The wider land

    /// A well where he can draw water. `rot` turns its front, where he stands.
    mutating func well(_ p: Vec2, _ rot: Double, district: String) -> Bool {
        let frame = Frame(x: p.x, z: p.z, rot: rot), front = buildingPoint(frame, 0, 1.54), before = Footprint(x: front.x, z: front.z, hx: 0.55, hz: 0.55, rot: rot)
        guard plot.isFree(before, 0), let g = claim(Footprint(x: p.x, z: p.z, hx: 1.05, hz: 1.0, rot: rot), top: 0, fall: 0.34) else { return false }
        plot.take(before)
        let y = g.max + 0.01, station = Galilee.station(stations.count, .well, frame, y: y, bottom: g.min - 0.09, canopy: false, district: district)
        stations.append(station)
        for c in station.colliders { dressing.stop(c) }
        for (shape, h) in [("well", 0.0), ("waiting", 0), ("water", 0.62)] { dressing.lay("Mercado / " + shape, at: Point3(p, y: y + h), Rotation3(yaw: rot), far: 130) }
        shade(p, rot, 2.6, 2.6)
        return true
    }

    /// The well of a square, beside the streets that meet in its middle and turned to them.
    mutating func fountain(_ c: Vec2, district: String) {
        for r in stride(from: 2.0, through: 16, by: 0.5) {
            for k in 0..<16 {
                let a = Double(k) * .pi / 8 + r, q = Vec2(c.x + cos(a) * r, c.z + sin(a) * r)
                if well(q, atan2(c.x - q.x, c.z - q.z), district: district) { return }
            }
        }
    }

    /// The first free place beside a road, from `near` to `far` metres off its middle, on the side that is asked first.
    private func beside(_ p: Vec2, _ along: Vec2, _ first: Double, from near: Double, to far: Double, _ isFit: (Vec2, Double) -> Bool) -> (at: Vec2, rot: Double)? {
        for off in stride(from: near, through: far, by: 1.5) {
            for side in [first, -first] {
                let q = Vec2(p.x + side * off * along.z, p.z - side * off * along.x), rot = atan2(-side * along.z, side * along.x)
                if isFit(q, rot) { return (q, rot) }
            }
        }
        return nil
    }

    /// What people do beside a long road: they draw water and rest, reap, and tend the vines of a farm.
    mutating func wayside(_ points: [Vec2], width: Double, isTown: (Vec2) -> Bool) {
        var gone = 0.0, spring = 700 + random.next() * 1300, field = 300 + random.next() * 700, farm = 1100 + random.next() * 900
        for (a, b) in zip(points, points.dropFirst()) {
            let length = distance(a, b)
            guard length > 0.2 else { continue }
            let along = Vec2((b.x - a.x) / length, (b.z - a.z) / length)
            var d = 0.0
            while d < length {
                let at = gone + d, p = Vec2(a.x + along.x * d, a.z + along.z * d)
                defer { d += 7 }
                guard at > min(spring, field, farm), !isTown(p) else { continue }
                let side = random.next() < 0.5 ? -1.0 : 1
                if at > spring, rest(at: p, along, side, width) { spring = at + 2400 + random.next() * 1500 }
                if at > field, reap(p, along, side, width) { field = at + 900 + random.next() * 1100 }
                if at > farm, homestead(p, along, -side) { farm = at + 2300 + random.next() * 1700 }
            }
            gone += length
        }
        // Too steep to stop and too narrow to walk in pairs: a mere path is lonely up to its end, the top of a mountain.
        if width < 2.9, let end = points.last, let before = points.dropLast().last {
            let l = max(0.01, distance(before, end))
            for i in 0..<12 {
                let a = Double(i) * 2.39996, q = Vec2(end.x + cos(a) * Double(i) * 3, end.z + sin(a) * Double(i) * 3)
                if rest(at: q, Vec2((end.x - before.x) / l, (end.z - before.z) / l), i % 2 == 0 ? 1 : -1, width) { break }
            }
        }
    }

    /// A well under an olive tree, with whoever stopped there.
    private mutating func rest(at p: Vec2, _ along: Vec2, _ side: Double, _ width: Double) -> Bool {
        guard let place = beside(p, along, side, from: width / 2 + 3.4, to: width / 2 + 11, { q, rot in
            let f = Footprint(x: q.x, z: q.z, hx: 2.4, hz: 2.4, rot: rot), g = plot.ground(f)
            return g.min > 0.5 && g.max - g.min < 0.6 && plot.isFree(f)
        }), well(place.at, place.rot, district: "Estrada") else { return false }
        let frame = Frame(x: place.at.x, z: place.at.z, rot: place.rot)
        // Room for a donkey and for whoever mounts it (AnimalHerd.yards).
        let tether = AnimalHerd.tether(place)
        plot.take(Footprint(x: tether.x, z: tether.z, hx: 2.6, hz: 2.6, rot: place.rot))
        _ = tree(buildingPoint(frame, -3.6, -1.9))
        for (shape, u, v, scale) in [("Talhas no terraço", -1.7, 0.5, 0.86), ("Feira / saco", 1.75, 0.2, 0.9), ("Feira / cesto", 1.6, 0.95, 1.05)] {
            rest(shape, buildingPoint(frame, u, v), place.rot + random.next() - 0.5, scale: scale, far: 50)
        }
        let talk = buildingPoint(frame, -2.6, 2.1)
        dressing.labour(Labour(kind: .talk, route: [talk, Vec2(talk.x + 1.05, talk.z + 0.85)], trade: 5))
        dressing.labour(Labour(kind: .upright, route: [buildingPoint(frame, 1.75, 1.75)], watch: place.at, trade: 4))
        return true
    }

    /// Ripe wheat close to the road, half of it reaped.
    private mutating func reap(_ p: Vec2, _ along: Vec2, _ side: Double, _ width: Double) -> Bool {
        let radius = 6.5 + random.next() * 2.5
        guard let place = beside(p, along, side, from: width / 2 + radius + 1.5, to: width / 2 + radius + 12, { q, _ in
            let f = Footprint(x: q.x, z: q.z, hx: radius * 0.8, hz: radius * 0.8, rot: 0), g = plot.ground(f)
            return g.min > 1 && g.max - g.min < radius * 0.28 && plot.isFree(f)
        }) else { return false }
        wheat(place.at, radius)
        reapers(place.at, radius)
        for _ in 0..<3 {
            let a = random.next() * 2 * .pi, q = Vec2(place.at.x + cos(a) * radius * 1.15, place.at.z + sin(a) * radius * 1.15)
            guard claim(Footprint(x: q.x, z: q.z, hx: 0.34, hz: 0.34, rot: 0), top: 0.7) != nil else { continue }
            rest("Feira / feixe", q, a, scale: 0.95 + 0.25 * random.next(), far: 90)
        }
        return true
    }

    /// The tower from which a family watches its vines, with a plot, a threshing floor and wheat. Whoever works there turns up by day.
    private mutating func homestead(_ p: Vec2, _ along: Vec2, _ side: Double) -> Bool {
        let away = 24 + random.next() * 16, c = Vec2(p.x + side * away * along.z, p.z - side * away * along.x), face = atan2(p.x - c.x, c.z - p.z)
        guard terrain.heightAt(c) > 1.5, raise(.watchtower, around: c, from: 0, to: 12, first: face) != nil else { return false }
        for i in 0..<3 + Int(random.next() * 3) {
            guard let m = raise(i % 2 == 0 ? .vineyard : .garden, around: c, from: 8, to: 30, first: face + Double(i) * 1.3) else { continue }
            sow(m)
            hands(m)
        }
        if random.next() < 0.5, let floor = raise(.threshing, around: c, from: 11, to: 32, first: face + 2.4) {
            sheaves(floor)
            let q = buildingPoint(floor.frame, 13, -4)
            wheat(q, 6.5)
            reapers(q, 6.5)
        }
        for i in 0..<4 { _ = tree(Vec2(c.x + cos(Double(i) * 1.9 + away) * (9 + Double(i) * 3), c.z + sin(Double(i) * 1.9 + away) * (9 + Double(i) * 3))) }
        return true
    }

    /// Where a road leads on into land that nobody has drawn, caravans rest: tents around a well, their carts and their goods.
    mutating func halts(_ points: [Vec2], width: Double, isTown: (Vec2) -> Bool) {
        guard let first = points.first, let last = points.last, points.count > 1 else { return }
        for (end, before) in [(first, points[1]), (last, points[points.count - 2])] where max(abs(end.x), abs(end.z)) > 29_000 && !isTown(end) {
            let l = distance(before, end)
            guard l > 0.5 else { continue }
            let along = Vec2((end.x - before.x) / l, (end.z - before.z) / l), c = Vec2(end.x + along.x * 7, end.z + along.z * 7), turn = atan2(-along.x, -along.z)
            // The nearest level place for the well, then the tents around it.
            search: for r in stride(from: 0.0, through: 24, by: 3) {
                for k in 0..<max(1, Int(r * 2)) {
                    let a = Double(k) * 2 * .pi / max(1, (r * 2).rounded(.down)), q = Vec2(c.x + sin(a) * r, c.z - cos(a) * r), g = plot.ground(Footprint(x: q.x, z: q.z, hx: 2, hz: 2, rot: 0))
                    if g.max - g.min < 0.7, g.min > 0.5, well(q, turn, district: "Estrada") { break search }
                }
            }
            var tents = 0
            for i in 0..<40 where tents < 5 {
                let a = Double(i) * 2.39996 + 0.6, r = 9 + Double(i) * 0.7, q = Vec2(c.x + cos(a) * r, c.z + sin(a) * r)
                if distance(q, before) > 5, camp(q, atan2(c.x - q.x, c.z - q.z)) {
                    tents += 1
                    let door = buildingPoint(Frame(x: q.x, z: q.z, rot: atan2(c.x - q.x, c.z - q.z)), 0.4, 3.1)
                    if tents % 2 == 0 { dressing.labour(Labour(kind: .low, route: [door], watch: q, trade: 5)) }
                    else { dressing.labour(Labour(kind: .talk, route: [door, Vec2(door.x + 1.2, door.z + 0.5)], trade: 5)) }
                }
            }
            for i in 0..<3 { _ = pause(c.x - along.x * Double(14 + i * 9), c.z - along.z * Double(14 + i * 9), along.x, along.z) }
            for i in 0..<4 { _ = tree(Vec2(c.x + cos(Double(i) * 1.7) * 15, c.z + sin(Double(i) * 1.7) * 15)) }
        }
    }

    /// What each town of the wider land is known by. Nain had a gate (Luke 7:12) and Nazareth a synagogue (Luke 4:16); terraces, vines,
    /// towers and threshing floors are what digs and later travellers describe on such slopes; Gadara was a city of the Decapolis.
    mutating func country(_ town: String, _ c: Vec2, roads: [[Vec2]]) {
        func plots(_ n: Int, from r: Double, to far: Double, vines: Int) {
            for i in 0..<n { if let m = raise(i % vines == 0 ? .garden : .vineyard, around: c, from: r + Double(i) * 4, to: far, first: Double(i) * 2.4) { sow(m); hands(m) } }
        }
        func threshing(_ n: Int, first: Double) {
            for i in 0..<n {
                guard let t = raise(.threshing, around: c, from: 30 + Double(i) * 16, to: 170, first: first + Double(i) * 2.2) else { continue }
                sheaves(t)
                for k in 0..<2 { let p = buildingPoint(t.frame, [-15.0, 15][k], [-3.0, -6][k]); wheat(p, 7.5); reapers(p, 7.5) }
            }
        }
        switch town {
        case "nazareth":
            _ = raise(.hall, around: c, from: 24, to: 120)
            for i in 0..<2 { _ = raise(.watchtower, around: c, from: 70 + Double(i) * 20, to: 190, first: Double(i) * 2.6 + 0.8) }
            plots(8, from: 50, to: 200, vines: 3)
            threshing(1, first: 2.2)
            terraces(c, from: 60, to: 230, count: 16)
        case "cana":
            for i in 0..<2 { _ = raise(.watchtower, around: c, from: 60 + Double(i) * 20, to: 190, first: Double(i) * 2.6) }
            plots(12, from: 40, to: 210, vines: 4)
            threshing(1, first: 0.9)
            terraces(c, from: 60, to: 210, count: 9)
        case "nain":
            _ = gate(roads, from: c)
            threshing(3, first: 0.4)
            plots(5, from: 44, to: 180, vines: 2)
            terraces(c, from: 50, to: 200, count: 10)
        case "daberath":
            threshing(2, first: 1.4)
            plots(8, from: 38, to: 190, vines: 2)
            _ = raise(.watchtower, around: c, from: 60, to: 190, first: 3.4)
        case "gadara":
            _ = gate(roads, from: c)
            _ = raise(.hall, around: c, from: 24, to: 160)
            _ = raise(.tower, around: c, from: 60, to: 200, first: 2.6)
            for i in 0..<2 { if let w = raise(.works, around: c, from: 20 + Double(i) * 16, to: 170, first: 0.6 + Double(i) * 2.4) { hands(w) } }
            plots(8, from: 70, to: 240, vines: 4)
            terraces(c, from: 90, to: 260, count: 8)
        case "gergesa":
            for i in 0..<3 { if let r = raise(.racks, around: c, from: 12 + Double(i) * 4, to: 90, first: Double(i) * 1.7) { nets(over: r); hands(r) } }
            plots(4, from: 40, to: 150, vines: 2)
        default: break
        }
    }
}
