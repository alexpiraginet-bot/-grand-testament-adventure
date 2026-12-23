// The way of the first mission from the beach of the village to the boat of Zebedee. The web version crosses a bare plain there. In the
// spring of Galilee it is a green headland that lives from the lake: nets on their racks, a boat under repair, the tents of those who
// fish at night, a field of barley, olive trees, mustard and burnet up to the edge of the path.
import Foundation

extension Furnisher {
    /// `calls` are the places of the two scenes, which stay as they are.
    mutating func walk(_ way: [Segment], calls: [CallingStage]) {
        guard !way.isEmpty else { return }
        // Its own numbers, so that the market and the houses stay where they were.
        let kept = random
        random = SeededRandom(7331)
        // The headland lies a hand's breadth over the lake.
        dry = 0.1
        defer { (random, dry) = (kept, nil) }
        let long = way.reduce(0) { $0 + hypot($1.bx - $1.ax, $1.bz - $1.az) }

        // The large things first.
        for (at, side) in [(0.42, 1.0), (0.55, -1), (0.70, 1), (0.86, -1)] {
            guard let m = along(way, at * long, side, 7.5, 17, calls, { f, p, face in f.stand(.racks, p, face, Monument.room(.racks)) }) else { continue }
            nets(over: m)
            hands(m)
        }
        for (at, side) in [(0.50, -1.0), (0.78, -1)] { _ = along(way, at * long, side, 8.5, 18, calls) { f, p, face in f.yard(p, face) } }
        for (at, side) in [(0.36, 1.0), (0.64, -1), (0.92, 1)] { _ = along(way, at * long, side, 8, 19, calls) { f, p, face in f.tent(p, face) } }
        for (at, side) in [(0.60, 1.0), (0.80, 1)] {
            _ = along(way, at * long, side, 17, 34, calls) { f, p, _ -> Bool? in
                guard f.plot.isFree(Footprint(x: p.x, z: p.z, hx: 6.5, hz: 6.5, rot: 0), 0.3), f.terrain.heightAt(p) > 0.14 else { return nil }
                f.wheat(p, 8.5)
                f.reapers(p, 8.5)
                return true
            }
        }
        // Then what grows and lies between them.
        var d = 150.0, k = 0
        while d < long - 6 {
            let side = k % 2 == 0 ? 1.0 : -1
            if k % 3 == 0 { _ = along(way, d, side, 5.6, 13, calls) { f, p, _ -> Bool? in f.tree(p) ? true : nil } }
            if k % 3 == 1 { _ = along(way, d, side, 4.4, 9, calls) { f, p, face in f.gear(p, face) } }
            if k % 4 == 2 { _ = along(way, d, side, 5, 15, calls) { f, p, _ -> Bool? in f.boulders(p, 3 + Int(f.random.next() * 3)); return true } }
            for s in [side, -side] { _ = along(way, d + 3 * s, s, 3.6, 12, calls) { f, p, _ in f.wild(p) } }
            d += 6.5
            k += 1
        }
    }

    /// The first ground beside the way, from `near` to `far` metres off, where `build` succeeds. It hears where, and which way faces the path.
    private mutating func along<T>(_ way: [Segment], _ d: Double, _ side: Double, _ near: Double, _ far: Double, _ calls: [CallingStage],
                                   _ build: (inout Furnisher, Vec2, Double) -> T?) -> T? {
        for shift in [0.0, 5, -5, 10, -10] {
            var left = d + shift
            for s in way {
                let l = hypot(s.bx - s.ax, s.bz - s.az)
                if left > l { left -= l; continue }
                guard l > 0, left >= 0 else { break }
                let dx = (s.bx - s.ax) / l, dz = (s.bz - s.az) / l
                for off in stride(from: near, through: far, by: 1.25) {
                    let p = Vec2(s.ax + dx * left + side * off * dz, s.az + dz * left - side * off * dx)
                    // The scenes keep their beach, and nothing stands in the wash of the waves.
                    guard terrain.heightAt(p) > 0.1, !calls.contains(where: { distance($0.at, p) < 21 }) else { continue }
                    if let made = build(&self, p, atan2(-side * dz, side * dx)) { return made }
                }
                break
            }
        }
        return nil
    }

    /// A boat on props with a man at its planks, timber and what he works with.
    private mutating func yard(_ p: Vec2, _ face: Double) -> Bool? {
        guard plot.isFree(Footprint(x: p.x, z: p.z, hx: 4.6, hz: 2.6, rot: face), 0.1) else { return nil }
        let f = Frame(x: p.x, z: p.z, rot: face)
        guard boat(.spare, p, yaw: face + (random.next() - 0.5) * 0.3, lean: 0.05, scale: 0.86, tone: 0xe3cdae) else { return nil }
        for (u, v, turn) in [(-2.6, 2.1, 0.2), (2.9, 2.2, -0.3)] { _ = small("Feira / estacas", buildingPoint(f, u, v), face + turn, radius: 0.34, top: 0.5) }
        _ = small("Feira / lenha", buildingPoint(f, 1.2, 2.7), face + 1.5, scale: 1.05, radius: 0.4)
        _ = small("Rolos de corda", buildingPoint(f, -1.1, 2.5), face, scale: 1.7, lift: 0.03)
        _ = small("Feira / remos", buildingPoint(f, 0.1, -2.7), face, radius: 0.3)
        let beside = buildingPoint(f, 0.5, 1.75), other = buildingPoint(f, -1.6, 1.8)
        dressing.labour(Labour(kind: .upright, route: [beside, buildingPoint(f, 1.9, 1.75)], watch: buildingPoint(f, 0.5, 0), trade: 3, tool: .mallet, men: true))
        dressing.labour(Labour(kind: .low, route: [other], watch: buildingPoint(f, -1.6, 0), trade: 3, tool: .mallet, men: true))
        return true
    }

    /// The tent of those who fish at night, with their nets before it and two of them talking.
    private mutating func tent(_ p: Vec2, _ face: Double) -> Bool? {
        guard camp(p, face) else { return nil }
        let f = Frame(x: p.x, z: p.z, rot: face)
        nets(buildingPoint(f, 3.9, 0.6), face + 0.4, 0.95, barked: true)
        nets(buildingPoint(f, -3.8, 1.2), face + 1.9, 0.9)
        dressing.labour(Labour(kind: .talk, route: [buildingPoint(f, -0.6, 3.5), buildingPoint(f, 0.8, 3.6)], trade: 6))
        dressing.labour(Labour(kind: .low, route: [buildingPoint(f, 3.9, 1.7)], watch: buildingPoint(f, 3.9, 0.6), trade: 6, men: true))
        return true
    }

    /// What somebody left by the path.
    private mutating func gear(_ p: Vec2, _ face: Double) -> Bool? {
        switch Int(random.next() * 4) {
        case 0: nets(p, face, 1.05, barked: random.next() < 0.5)
        case 1: sacks(p, face)
        case 2:
            guard small("Feira / cesto", p, face, scale: 1.2, radius: 0.32) else { return nil }
            _ = small("Rolos de corda", Vec2(p.x + 0.8, p.z + 0.3), face + 1, scale: 1.6, lift: 0.03)
        default: guard small("Feira / feixe", p, face, radius: 0.36) else { return nil }
        }
        return true
    }

    /// Mustard in a clump, or cushions of burnet.
    private mutating func wild(_ p: Vec2) -> Bool? {
        let isRich = random.next() < 0.45, count = isRich ? 6 + Int(random.next() * 9) : 2 + Int(random.next() * 4), wide = isRich ? 1.7 : 2.4
        var made = false
        for _ in 0..<count {
            let a = random.next() * 2 * .pi, r = wide * random.next().squareRoot(), q = Vec2(p.x + cos(a) * r, p.z + sin(a) * r)
            guard plot.isFree(Footprint(x: q.x, z: q.z, hx: 0.3, hz: 0.3, rot: 0), 0.15) else { continue }
            plant(isRich ? .mustard : .thorn, q, isRich ? 0.6 + 0.6 * random.next() : 0.7 + 0.7 * random.next())
            made = true
        }
        return made ? true : nil
    }
}
