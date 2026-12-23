// Who lives in the streets and what they do all day: port of src/street-routines.ts. The people of
// the regional towns are in Galilee/Townsfolk.swift.
// The order of the random draws is part of the cast.
import Foundation

/// Swept body against a rectangle (`npcCrossesBox` in src/npc-navigation.ts).
private func crosses(_ a: Vec2, _ b: Vec2, _ box: Obstacle, _ radius: Double) -> Bool {
    let c = cos(box.rot), s = sin(box.rot)
    func local(_ p: Vec2) -> Vec2 { Vec2((p.x - box.x) * c - (p.z - box.z) * s, (p.x - box.x) * s + (p.z - box.z) * c) }
    let p = local(a), q = local(b)
    var near = 0.0, far = 1.0
    for (start, delta, limit) in [(p.x, q.x - p.x, box.hx + radius), (p.z, q.z - p.z, box.hz + radius)] {
        if abs(delta) < 1e-12 {
            if abs(start) > limit { return false }
            continue
        }
        let t1 = (-limit - start) / delta, t2 = (limit - start) / delta
        near = max(near, min(t1, t2)); far = min(far, max(t1, t2))
        if near > far { return false }
    }
    return true
}
func step(_ a: Vec2, _ d: Double, _ bearing: Double) -> Vec2 { Vec2(a.x + d * sin(bearing), a.z - d * cos(bearing)) }

struct Job {
    var purpose: Purpose
    var vendor: Station?
    var watch: Vec2?
    var occupation: Int?
    var wait: Double?
    var route: [Vec2]?
    var deck = false
    var preferred: Int?
    /// A craft of men, such as the mason's.
    var men = false
}

private let vendors: [Service: Int] = [.bakery: 1, .fish: 0, .potter: 2, .fruit: 3, .grains: 4]
private let tau = 2 * Double.pi

/// Movement is a set of checked links between real stops, never a random walk.
final class RoutinePlanner {
    let plan: StreetPlan
    private let models: [Wardrobe]
    let space: StreetSpace
    private let bodies: StreetNeighbours
    private var people: [Resident] = []
    private var random = SeededRandom(14325), styles = SeededRandom(93487)
    private var nearby: [Resident] = []

    init(_ plan: StreetPlan, _ models: [Wardrobe], _ space: StreetSpace, _ bodies: StreetNeighbours) {
        self.plan = plan; self.models = models; self.space = space; self.bodies = bodies
    }

    func r() -> Double { random.next() }
    func free(_ p: Vec2, _ d: Double = 1.19, vendor: Bool = false) -> Bool { !bodies.blocked(p.x, p.z, d - residentRadius) && space.clear(p, p, vendor: vendor) }

    /// Distinct people and dyes for those who trade or meet close to each other.
    private func wardrobe(_ p: Vec2, _ job: Job) -> (model: Wardrobe, palette: Int) {
        let fixed = job.vendor.flatMap { v in models.first { $0.id == vendors[v.kind] } }
        var model = fixed ?? models[0]
        var best = -Double.infinity
        // Single precision, as the original's Float32Array.
        var dyes = [Float](repeating: 0, count: 8)
        for other in nearby where squared(other.pos, p) < 144 {
            dyes[other.palette] = Float(Double(dyes[other.palette]) + 24 / (1 + squared(other.pos, p)))
        }
        if fixed == nil {
            for m in models where !(job.men && m.female) {
                var score = styles.next() + (job.preferred == m.id ? 2 : 0)
                for r in nearby where r.model == m.id && squared(r.pos, p) < 144 { score -= 44 / (0.3 + squared(r.pos, p)) }
                if score > best { best = score; model = m }
            }
        }
        // Neighbours at opposite ends of a street can meet after the first steps. Include their stops.
        for r in nearby where r.model == model.id {
            var closest = squared(r.pos, p)
            for a in job.route ?? [p] { for b in r.route { closest = min(closest, squared(a, b)) } }
            if closest < 144 { dyes[r.palette] = Float(Double(dyes[r.palette]) + 500 / (1 + closest)) }
        }
        var palette = 0
        best = -.infinity
        for i in dyes.indices {
            let score = styles.next() - Double(dyes[i])
            if score > best { best = score; palette = i }
        }
        return (model, job.vendor?.id == 0 ? 0 : palette)
    }

    /// One or two bends, space permitting. The optional legs have the same clearance as the first one.
    private func walk(_ p: Vec2, _ direction: Double, aim: Vec2? = nil, short: Bool = false) -> [Vec2] {
        var path = [p]
        if let aim, squared(p, aim) > 1.7 * 1.7, space.clear(p, aim) { path.append(aim) }
        var j = 0
        while j < 12 && path.count == 1 {
            let a = direction + .pi * Double(j % 2) + (r() - 0.5) * (j < 5 ? 0.46 : 2.88)
            let q = step(p, 2.3 + r() * (j < 8 && !short ? 12 : 4.4), a)
            if space.clear(p, q) { path.append(q) }
            j += 1
        }
        if path.count > 1 && r() < (short ? 0.22 : 0.78) {
            var bearing = heading(from: p, to: path[1])
            let bends = r() < 0.67 ? 1 : 2
            for _ in 0..<bends {
                let last = path[path.count - 1], side = r() < 0.5 ? 1.0 : -1.0
                for j in 0..<5 {
                    let a = bearing + side * (j % 2 != 0 ? -1 : 1) * (0.28 + r() * (j < 2 ? 1.17 : 1.49))
                    let q = step(last, 1.65 + r() * (short ? 2 : 4.4), a)
                    if squared(q, p) > 4 && space.clear(last, q) { path.append(q); bearing = a; break }
                }
            }
        }
        return path
    }

    @discardableResult
    func add(_ p: Vec2, _ bearing: Double, _ job: Job) -> Resident {
        bodies.collect(p, 25, into: &nearby)
        let (model, palette) = wardrobe(p, job)
        let route = job.route ?? [p], walks = route.count > 1
        let wait = job.wait ?? (walks && r() < 0.31 ? r() * 3.5 : 0)
        let y = job.deck ? plan.harbor!.deckHeight(p.x, p.z)! : space.height(p)
        let occupation = job.occupation ?? Int(styles.next() * 8)
        let height = (model.female ? 1.54 : 1.635) + styles.next() * 0.196
        let build = 0.87 + styles.next() * 0.23
        let stride = styles.next() * tau, phase = styles.next() * tau
        let pace = (model.senior ? 0.67 : 0.87) + styles.next() * 0.35
        let who = Resident(id: people.count, model: model.id, palette: palette, occupation: occupation, purpose: job.purpose,
                           station: job.vendor, watch: job.watch, deck: job.deck, route: route, pos: p, y: y,
                           heading: walks && wait == 0 ? heading(from: p, to: route[1]) : bearing, height: height, build: build,
                           stride: stride, phase: phase, pace: pace, wait: wait)
        bodies.add(who)
        people.append(who)
        return who
    }

    /// Two people turned to each other with nothing between them. One visits the next lane before returning.
    @discardableResult
    func pair(_ p: Vec2, _ q: Vec2, _ bearing: Double, _ occupation: Int? = nil, stay: Bool = false, preferred: Int? = nil) -> Bool {
        if squared(p, q) < 1.22 * 1.22 || !free(p, 1.45) || !free(q, 1.45) || !space.clear(p, q) { return false }
        let host = add(p, heading(from: p, to: q), Job(purpose: .conversation, watch: q, occupation: occupation, preferred: preferred))
        let route = stay ? nil : walk(q, bearing, short: true)
        let visitor = add(q, heading(from: q, to: p), Job(purpose: .conversation, watch: p, wait: 5.5 + r() * 8, route: route))
        host.partner = visitor.id
        visitor.partner = host.id
        return true
    }

    private func errand(_ route: [Vec2], _ job: Job) {
        let p = route[0]
        if !free(p, 1.15) { return }
        for i in 1..<max(1, route.count) where !space.clear(route[i - 1], route[i]) { return }
        guard let gaze = job.watch ?? (route.count > 1 ? route[1] : nil) else { return }
        var job = job
        job.route = route
        add(p, heading(from: p, to: gaze), job)
    }

    /// Alternate sides of a street, continuing into the lanes of the quarter.
    private func lane(_ s: Segment, travel: Bool, errands: Bool = false) {
        let dx = s.bx - s.ax, dz = s.bz - s.az, length = hypot(dx, dz)
        if length < 3 { return }
        func way(_ at: Double, _ off: Double) -> Vec2 { Vec2(s.ax + (dx * at + dz * off) / length, s.az + (dz * at - dx * off) / length) }
        let busy = errands && travel
        var n = 0
        var d = errands ? 2.3 : 4.2
        while d < length - 1 {
            let first = n % 2 != 0 ? -1.0 : 1.0
            n += 1
            for attempt in 0..<(busy ? 5 : errands ? 3 : 1) {
                let sign = attempt % 2 != 0 ? -first : first, offset = sign * (1.06 + r() * (errands ? 1.42 : 0.59))
                let p = way(d, offset), end = d + sign * (busy ? 3.8 + r() * 4.6 : 5 + r() * 8)
                if !free(p, busy ? 1.7 : errands ? 2.05 : 1.85) { continue }
                let angle = atan2(dx, -dz) + (sign < 0 ? .pi : 0)
                let aim = way(max(0.8, min(length - 0.8, end)), offset)
                if errands {
                    // Some callers break their walk for a stall they can actually see.
                    if squared(p, aim) < 3.5 * 3.5 || !space.clear(p, aim) { continue }
                    let stall = plan.market.first {
                        $0.merchant != nil && squared($0.approach, p) < 4.2 * 4.2 && !space.blocked(p, $0.approach, vendor: true)
                    }
                    if let stall {
                        add(p, heading(from: p, to: stall.at), Job(purpose: .shopper, watch: stall.at, wait: 1.5 + r() * 4.3, route: [p, aim]))
                    } else {
                        add(p, angle, Job(purpose: .traveller, wait: 0, route: [p, aim]))
                    }
                } else {
                    let route = walk(p, angle, aim: aim)
                    if route.count > 1 { add(p, angle, Job(purpose: .traveller, occupation: travel ? 5 : nil, route: route)) }
                }
                break
            }
            d += busy ? 2.6 + r() * 3.1 : 3.6 + r() * 4.3
        }
    }

    func cast() -> [Resident] {
        if models.isEmpty { return [] }
        for s in plan.market {
            guard let merchant = s.merchant, !bodies.blocked(merchant.x, merchant.z, 0.86), space.clear(merchant, merchant, vendor: true) else { continue }
            add(merchant, .pi - s.rot, Job(purpose: .vendor, vendor: s, watch: s.approach))
        }
        let bakery = plan.market.first.flatMap { $0.kind == .bakery ? $0 : nil }
        if let bakery { firstStall(bakery) }
        shoppers()
        for y in yards { gather(y) }
        if let harbor = plan.harbor { shore(harbor) }
        for s in plan.routes { lane(s, travel: true) }
        for s in districtStreets { lane(s, travel: false) }
        neighbours()
        // Fill only the remaining gaps. The lakeside beyond the beach keeps its quieter character.
        for s in districtStreets { lane(s, travel: false, errands: true) }
        let beach = plan.terrain.meta.points.beach
        for s in plan.routes {
            lane(s, travel: true, errands: true)
            if s.bx == beach[0] && s.bz == beach[1] { break }
        }
        // Local errands come last, so the established cast stays stable.
        if let bakery { errands(bakery) }
        if let harbor = plan.harbor { carriers(harbor) }
        if let region = plan.region { townsfolk(region) }
        throng()
        return people
    }

    private func firstStall(_ bakery: Station) {
        func on(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(bakery, x, z) }
        // The central aisle is kept for the player and the arrival camera.
        pair(on(-3.24, -3.43), on(-1.81, -3.13), 0.65, 0, stay: true, preferred: 2)
        pair(on(5.88, 5.85), on(6.72, 7.15), .pi, 2, stay: true)
        for side in [-1.0, 1] {
            let p = on(side * 2.07, side < 0 ? 1.94 : 1.69)
            if !free(p) { continue }
            let aim = on(side * 3.81, 1.92)
            var route = walk(p, heading(from: p, to: aim), aim: aim, short: true)
            let bench = on(-3.18, 0.02)
            if side < 0 && route.count == 1 && space.clear(p, bench) { route.append(bench) }
            add(p, heading(from: p, to: bakery.at),
                Job(purpose: .shopper, watch: bakery.at, wait: side < 0 ? 7.6 : 3.1, route: route, preferred: side < 0 ? 0 : 3))
        }
        let a = on(5.3, -7.72), b = on(-4.77, -7.72)
        if free(a) { add(a, heading(from: a, to: b), Job(purpose: .traveller, wait: 0, route: walk(a, heading(from: a, to: b), aim: b))) }
    }

    private func shoppers() {
        for (index, s) in plan.market.enumerated() {
            if index == 0 || s.kind == .seat { continue }
            let yard = yards.contains { squared(Vec2($0.x, $0.z), s.at) < ($0.radius + 1) * ($0.radius + 1) }
            if !yard && r() < 0.39 { continue }
            let side = r() < 0.5 ? 1.0 : -1.0
            for i in 0..<7 {
                let sign = i % 2 != 0 ? -side : side
                let across = sign * (1.84 + r() * 0.7)
                let p = buildingPoint(s, across, 0.91 + r() * 1.3)
                if !free(p, 1.4) { continue }
                let a = .pi / 2 - s.rot + (sign < 0 ? .pi : 0)
                let route = walk(p, a, short: true)
                add(p, heading(from: p, to: s.at), Job(purpose: .shopper, watch: s.at, wait: 2.2 + r() * 8, route: route))
                break
            }
        }
    }

    private func gather(_ yard: Yard) {
        let y = Vec2(yard.x, yard.z), start = r() * tau
        // Groups stay at the open edge of the square and do not fill the centre.
        for i in 0..<9 {
            let a = start + tau * (Double(i) + r() * 0.45) / 9
            for j in 0..<4 {
                let p = step(y, 7.8 + r() * 5, a + 0.06 * Double(j))
                let far = 1.32 + r() * 0.39
                if pair(p, step(p, far, a + (r() < 0.5 ? 1 : -1) * 1.3), a) { break }
            }
        }
        for i in 0..<13 {
            let a = start + tau * (Double(i) + r() * 0.6) / 13
            for j in 0..<3 {
                let p = step(y, 6.94 + r() * 9, a + 0.18 * Double(j))
                if !free(p, 1.92) { continue }
                let d = a + (i % 2 == 1 ? 1 : -1) * (.pi * 0.65 + r() * 0.3)
                add(p, d, Job(purpose: .traveller, wait: 0, route: walk(p, d)))
                break
            }
        }
    }

    private func neighbours() {
        for h in plan.homes {
            let b = h.plan, count = r() < 0.48 ? 2 : 1
            var k = 0
            while k < count {
                for j in 0..<9 {
                    let x = (j % 2 != 0 ? -1 : 1) * (1.1 + r() * b.w * 0.31), z = b.d / 2 + 1.08 + r() * 3.11
                    let p = buildingPoint(b, x, z), a = -b.rot + .pi / 2
                    if !free(p, 1.41) { continue }
                    if count == 2 && k == 0 && r() < 0.24 && pair(p, step(p, 1.53, a), a, 7) { k += 1; break }
                    let route = walk(p, a)
                    // A failed route must never leave someone staring at the wall.
                    add(p, route.count > 1 ? heading(from: p, to: route[1]) : .pi - b.rot, Job(purpose: .neighbour, route: route))
                    break
                }
                k += 1
            }
        }
    }

    private func errands(_ bakery: Station) {
        func on(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(bakery, x, z) }
        errand([on(-3.65, 1.03)], Job(purpose: .shopper, watch: bakery.at, preferred: 8))
        errand([on(-1.76, 0.32)], Job(purpose: .shopper, watch: bakery.at, preferred: 6))
        errand([on(1.81, 0.42), on(1.74, -4.35), on(2.63, -5.96)],
               Job(purpose: .shopper, watch: bakery.at, occupation: 3, wait: 0.28, preferred: 7))
        errand([on(1.82, 5.47), on(3.93, 5.30)], Job(purpose: .shopper, watch: bakery.at, occupation: 0, wait: 2.37, preferred: 5))
        let start = plan.terrain.meta.points.start
        func at(_ x: Double, _ z: Double) -> Vec2 { Vec2(start[0] + x, start[1] + z) }
        pair(at(-2.14, 3.58), at(-3.57, 3.61), -.pi / 2, 7, stay: true)
        pair(at(-3.58, -6.65), at(-2.23, -6.28), 0, 3)
        errand([at(-0.6, -6.55), at(0.1, -8.91), at(2.5, -9.49), at(4.55, -9.9)], Job(purpose: .traveller, occupation: 5, wait: 0))
        errand([at(-1.11, -10.36), at(-0.25, -8.06), at(3.67, -8.45)], Job(purpose: .traveller, occupation: 1, wait: 1.94))
    }

    /// Work along the dry bank and on the decks. Their height is the deck's, not the ground's.
    private func shore(_ harbor: StreetPlan.Harbor) {
        for (i, pier) in harbor.piers.enumerated() {
            let foot = Vec2(pier.x, pier.z)
            func wait() -> Double { 2 + r() * 4.2 }
            for side in [-1.0, 1] {
                for _ in 0..<4 {
                    let x = pier.x + side * (3.6 + r() * 3)
                    let p = Vec2(x, pier.z - 1.35 - r() * 2.6)
                    if pair(p, step(p, 1.33 + r() * 0.33, side * 1.24), side * .pi * 0.5, 6) { break }
                }
            }
            for j in 0..<(i == 0 ? 10 : 6) {
                let sign = j % 2 != 0 ? 1.0 : -1.0
                let x = pier.x + sign * (1.6 + r() * 11)
                let p = Vec2(x, pier.z - 1.2 - r() * 8)
                if !free(p, 1.88) { continue }
                let route = walk(p, sign * .pi * 0.47)
                add(p, heading(from: p, to: foot),
                    Job(purpose: .shore, watch: foot, occupation: j % 2 == 0 ? 6 : 3, wait: j % 3 != 0 ? 0 : wait(), route: route))
            }
            // The narrow pier, the central 1.1 m and the last 5.5 m of each pier stay clear.
            if pier.half < 1.45 { continue }
            func at(_ side: Double, _ d: Double) -> Vec2 { Vec2(pier.x + side * (pier.half - 0.55), pier.z + d) }
            func clear(_ p: Vec2, _ q: Vec2) -> Bool {
                !harbor.barriers.contains { crosses(p, q, $0, residentRadius) } &&
                    !harbor.lamps.contains { abs($0.x - p.x) < 0.66 && $0.z > min(p.z, q.z) - 0.6 && $0.z < max(p.z, q.z) + 0.6 }
            }
            for j in 0..<3 {
                let side = (j + i) % 2 == 0 ? 1.0 : -1.0
                for drift in [0, -0.78, -1.68, -2.48] {
                    let d = pier.length - 5.9 - Double(j) * 7.1 + drift
                    if d < 4.6 { continue }
                    let p = at(side, d)
                    if !clear(p, p) || harbor.deckHeight(p.x, p.z) == nil || bodies.blocked(p.x, p.z, 1.4) { continue }
                    let end = at(side, d - 2.65), watch = Vec2(p.x + side * 2.5, p.z + 0.9)
                    let route = j > 0 && clear(p, end) ? [p, end] : [p]
                    add(p, heading(from: p, to: watch), Job(purpose: .shore, watch: watch, occupation: 6, wait: wait(), route: route,
                                                            deck: true, preferred: j == 0 ? 0 : nil))
                    break
                }
            }
        }
    }

    /// Basket carriers beside their work, outside the gangway.
    private func carriers(_ harbor: StreetPlan.Harbor) {
        for (i, pier) in harbor.piers.enumerated() {
            func land(_ x: Double, _ d: Double) -> Vec2 { Vec2(pier.x + x, pier.z - d) }
            pair(land(4.63, 1.17), land(6.01, 0.83), .pi / 2, 6)
            errand([land(-2.49, 0.91), land(-6.68, 1.35), land(-9.47, 2.52)],
                   Job(purpose: .shore, watch: Vec2(pier.x, pier.z), occupation: 6, wait: i != 0 ? 1.5 : 0))
            if pier.half < 1.45 { continue }
            func deck(_ side: Double, _ d: Double) -> Vec2 { Vec2(pier.x + side * (pier.half - 0.55), pier.z + d) }
            for (side, d, end) in i == 0 ? [(-1.0, 22.68, 19.27), (-1, 6.06, 10.67)] : [(1.0, 20.66, 17.52), (-1, 12.87, 16.84)] {
                let p = deck(side, d), q = deck(side, end)
                if max(d, end) > pier.length - 5.5 || harbor.deckHeight(p.x, p.z) == nil || harbor.deckHeight(q.x, q.z) == nil ||
                    harbor.barriers.contains(where: { crosses(p, q, $0, residentRadius) }) ||
                    harbor.lamps.contains(where: { segmentDistance2($0, p, q) < 0.66 * 0.66 }) || bodies.blocked(p.x, p.z, 1.37) { continue }
                let watch = Vec2(p.x + side * 2.2, p.z + 1.39)
                add(p, heading(from: p, to: watch), Job(purpose: .shore, watch: watch, occupation: 6, wait: 2.8 + Double(i) * 0.57,
                                                        route: [p, q], deck: true))
            }
        }
    }
}
