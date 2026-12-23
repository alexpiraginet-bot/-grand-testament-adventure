// Where somebody can wait for him: at the edge of a street, beside a road between the towns, or in the court of a house. Never in
// the way of anybody, never before a door, a counter or a well, and never where a mission has its places.
import Foundation

/// A place that was found, as it is kept in the save.
struct MercySpot: Codable, Equatable {
    let at: Vec2
    /// Where he looks from there: to the middle of the way. Somebody who lies has his feet there.
    let heading: Double
    /// The middle of the way beside him, or the step before the door of his house.
    let lane: Vec2
    /// The court of this house.
    var house: Int?
    /// Where somebody kneels beside the one who lies there.
    var beside: Vec2?
}

final class MercyPlaces {
    private struct Lane { let a, b: Vec2, half: Double, isRoad: Bool }
    /// A point in the middle of a way, and the side of it that is asked for.
    struct Site { let lane: Vec2, side: Vec2, half: Double, score: Double, isRoad: Bool }
    private static let cell = 64.0
    unowned let game: GameSimulation
    private var lanes: [Lane] = [], grid: [Int: [Int]] = [:]
    /// Places of missions and of the first passage, and how far everybody stays from them.
    private let kept: [(at: Vec2, room: Double)]
    /// Counters, wells and benches, and where one stands before them.
    private let stalls: [Vec2]
    private var number: UInt32 = 7
    /// Houses in which nobody of these lies: those of the missions.
    private let taken: Set<Int>

    init(_ game: GameSimulation) {
        self.game = game
        let world = game.world, points = world.terrain.meta.points
        var kept: [(at: Vec2, room: Double)] = world.goals.map { ($0.at, 7) }
        for p in [points.start, points.simao, points.beach, points.barco] { kept.append((WorldMeta.point(p), 5)) }
        for e in game.episodes?.book ?? [] {
            kept.append((e.script.inicio.at, 6))
            for name in e.script.lugares.keys { if let p = e.at(name) { kept.append((p, 3)) } }
        }
        if let t = game.story?.place { kept.append((t.at, 7)) }
        self.kept = kept
        stalls = (world.stalls + (world.galilee?.stations ?? [])).flatMap { [$0.at, $0.approach] }
        taken = Set(kept.compactMap { world.physics.home(at: $0.at)?.id })
        func add(_ a: Vec2, _ b: Vec2, _ half: Double, isRoad: Bool) {
            let n = lanes.count, r = 8.0
            lanes.append(Lane(a: a, b: b, half: half, isRoad: isRoad))
            for i in Int(floor((min(a.x, b.x) - r) / Self.cell))...Int(floor((max(a.x, b.x) + r) / Self.cell)) {
                for j in Int(floor((min(a.z, b.z) - r) / Self.cell))...Int(floor((max(a.z, b.z) + r) / Self.cell)) { grid[i + j * 65536, default: []].append(n) }
            }
        }
        for s in world.routes + districtStreets { add(Vec2(s.ax, s.az), Vec2(s.bx, s.bz), s.r, isRoad: false) }
        for t in world.galilee?.towns ?? [] { for s in t.streets { for (a, b) in zip(s.points, s.points.dropFirst()) { add(a, b, s.width / 2, isRoad: false) } } }
        for r in world.galilee?.network.roads ?? [] { for (a, b) in zip(r.points, r.points.dropFirst()) { add(a, b, r.width / 2, isRoad: true) } }
    }

    private func near(_ p: Vec2, _ r: Double) -> [Lane] {
        var found = Set<Int>()
        for i in Int(floor((p.x - r) / Self.cell))...Int(floor((p.x + r) / Self.cell)) {
            for j in Int(floor((p.z - r) / Self.cell))...Int(floor((p.z + r) / Self.cell)) { found.formUnion(grid[i + j * 65536] ?? []) }
        }
        return found.sorted().map { lanes[$0] }
    }

    /// Stretches of the ways within this ring around him, the best first: ahead of him, and not always the same ones.
    func sites(around hero: Vec2, from low: Double, to high: Double, ahead: Vec2) -> [Site] {
        number &+= 1
        var random = SeededRandom(number &* 2_654_435_761), all: [Site] = []
        for l in near(hero, high) {
            let length = distance(l.a, l.b)
            if length < 2 { continue }
            let d = Vec2((l.b.x - l.a.x) / length, (l.b.z - l.a.z) / length), step = l.isRoad ? 11.0 : 6
            var s = random.next() * step
            while s < length {
                let p = Vec2(l.a.x + d.x * s, l.a.z + d.z * s), away = distance(p, hero)
                s += step * (0.7 + 0.6 * random.next())
                if away < low || away > high { continue }
                let k = ((p.x - hero.x) * ahead.x + (p.z - hero.z) * ahead.z) / away, side = random.next() < 0.5 ? 1.0 : -1.0
                all.append(Site(lane: p, side: Vec2(-d.z * side, d.x * side), half: l.half, score: k * 0.9 + random.next() - abs(away - 62) / 90 - (l.isRoad ? 0.35 : 0), isRoad: l.isRoad))
            }
        }
        return Array(all.sorted { $0.score > $1.score }.prefix(48))
    }

    /// Beside the way at this stretch, as near to its edge as the trouble allows.
    func spot(_ site: Site, apart: ClosedRange<Double>, room: Double = 0) -> MercySpot? {
        let edge = max(1.25, site.half - 0.4), steps = 4
        for i in 0...steps {
            // Who keeps apart is as far away as there is room.
            let u = Double(i) / Double(steps), more = apart.lowerBound >= 2 ? mix(apart.upperBound, apart.lowerBound, u) : mix(apart.lowerBound, apart.upperBound, u)
            let p = Vec2(site.lane.x + site.side.x * (edge + more), site.lane.z + site.side.z * (edge + more))
            if isGood(p, lane: site.lane), room == 0 || paces(around: p, lane: site.lane, room).count > 2 { return MercySpot(at: p, heading: heading(from: p, to: site.lane), lane: site.lane) }
        }
        return nil
    }

    /// Somebody can stand there, he can come to him, and nobody is hindered.
    func isGood(_ p: Vec2, lane: Vec2) -> Bool {
        let world = game.world, y = world.floor(p.x, p.z)
        guard y > 0.45, stands(p, y), world.deck(p.x, p.z) == nil, world.deck(lane.x, lane.z) == nil, world.physics.home(at: p) == nil, isClear(p) else { return false }
        guard abs(world.floor(lane.x, lane.z) - y) < 0.9, stands(lane, y, 0.9), world.physics.clearLine(lane, p) else { return false }
        // Before him and at his sides there is room for another one, on ground that is almost flat.
        let h = heading(from: p, to: lane)
        for a in [0.0, 0.8, -0.8, 1.45, -1.45] where !stands(Vec2(p.x + sin(h + a) * 0.75, p.z - cos(h + a) * 0.75), y, 0.24) { return false }
        for a in [0.0, 0.5, -0.5] where !stands(Vec2(p.x + sin(h + a) * 1.5, p.z - cos(h + a) * 1.5), y, 0.4) { return false }
        // Not on a jar that somebody rolled there.
        if game.objects?.items.contains(where: { !$0.carried && squaredDistance($0.ground, p) < 0.36 && abs($0.position.y - y) < 1 }) == true { return false }
        // Every way near him stays open.
        for l in near(p, 6) where distance(l.a, l.b) > 1 && away(p, l) < min(max(l.half, 1.1), 1.2) { return false }
        return true
    }
    private func away(_ p: Vec2, _ l: Lane) -> Double {
        let dx = l.b.x - l.a.x, dz = l.b.z - l.a.z, u = clamp(((p.x - l.a.x) * dx + (p.z - l.a.z) * dz) / max(1e-9, dx * dx + dz * dz))
        return distance(p, Vec2(l.a.x + dx * u, l.a.z + dz * u))
    }
    private func stands(_ p: Vec2, _ y: Double, _ rise: Double = 0.3) -> Bool {
        abs(game.world.floor(p.x, p.z) - y) < rise && game.stage?.ground.isFree(p) != false && game.canStand(p)
    }
    /// No door, counter, well, bench or place of a mission is hindered.
    private func isClear(_ p: Vec2) -> Bool {
        if kept.contains(where: { squared($0.at, p) < $0.room * $0.room }) { return false }
        if stalls.contains(where: { squared($0, p) < 2.3 * 2.3 }) { return false }
        for h in game.world.physics.homesNear(p) where distance(h.doorstep, p) < 1.9 { return false }
        let start = WorldMeta.point(game.world.terrain.meta.points.start)
        return !(abs(p.x - start.x + 4) < 5 && p.z > start.z && p.z < start.z + 14)
    }

    /// Where he goes up and down: free places around him that are not nearer to the way than he is.
    func paces(around p: Vec2, lane: Vec2, _ r: Double) -> [Vec2] {
        let own = distance(p, lane), y = game.world.floor(p.x, p.z), h = heading(from: p, to: lane)
        return [1.4, -1.4, 2.2, -2.2, .pi].compactMap { a in
            for k in [1, 0.75, 0.55] {
                let q = Vec2(p.x + sin(h + a) * r * k, p.z - cos(h + a) * r * k)
                if distance(q, lane) >= own - 0.35, stands(q, y, 0.45), isClear(q), game.stage?.ground.mesh.canWalk(p, q) != false, near(q, 4).allSatisfy({ distance($0.a, $0.b) < 1 || away(q, $0) > 1.15 }) { return q }
            }
            return nil
        }
    }

    /// Room for one more before a door where many come together. Only the ground is asked, and not the ways or the missions.
    func isRoomy(_ p: Vec2, from door: Vec2) -> Bool {
        let y = game.world.floor(door.x, door.z)
        return stands(p, y, 0.7) && game.world.physics.clearLine(door, p) && near(p, 4).allSatisfy { distance($0.a, $0.b) < 1 || away(p, $0) > 0.9 } && [0.0, .pi / 2, .pi, -.pi / 2].allSatisfy { stands(Vec2(p.x + sin($0) * 0.6, p.z - cos($0) * 0.6), y, 0.8) }
    }
    /// Where people stand who came to see: at the sides of the ways, who sees the door, and not on each other's feet.
    func around(_ door: Vec2, from: Double, to: Double, _ others: [Vec2], _ count: Int) -> [Vec2] {
        let y = game.world.floor(door.x, door.z)
        var out: [Vec2] = []
        for r in stride(from: from, through: to, by: 0.55) {
            for i in 0..<18 where out.count < count {
                let a = Double(i) / 18 * 2 * .pi + r, q = Vec2(door.x + sin(a) * r, door.z - cos(a) * r)
                if (out + others).contains(where: { distance($0, q) < 1.15 }) || near(q, 4).contains(where: { distance($0.a, $0.b) >= 1 && away(q, $0) < 1 }) { continue }
                if stands(q, y, 0.8), game.world.physics.clearLine(door, q) { out.append(q) }
            }
        }
        return out
    }
    /// Where somebody stands who belongs to the one at `p`: at one of his sides, on the side of `to`.
    func beside(_ p: Vec2, toward to: Vec2, _ far: ClosedRange<Double>) -> Vec2? {
        let h = heading(from: p, to: to), y = game.world.floor(p.x, p.z)
        for a in [0.85, -0.85, 1.25, -1.25, 0.45, -0.45, 1.7, -1.7] {
            for r in [far.lowerBound, (far.lowerBound + far.upperBound) / 2, far.upperBound] {
                let q = Vec2(p.x + sin(h + a) * r, p.z - cos(h + a) * r)
                if stands(q, y, 0.5), isClear(q), game.world.physics.clearLine(p, q), near(q, 4).allSatisfy({ distance($0.a, $0.b) < 1 || away(q, $0) > min(1, $0.half * 0.7) }) { return q }
            }
        }
        return nil
    }
    /// The point in the middle of a way that is nearest.
    func lane(near p: Vec2) -> Vec2? {
        near(p, 24).map { l -> Vec2 in
            let dx = l.b.x - l.a.x, dz = l.b.z - l.a.z, u = clamp(((p.x - l.a.x) * dx + (p.z - l.a.z) * dz) / max(1e-9, dx * dx + dz * dz))
            return Vec2(l.a.x + dx * u, l.a.z + dz * u)
        }.min { squared($0, p) < squared($1, p) }
    }
    /// Streets, and not only a road between the towns.
    func isTown(_ p: Vec2) -> Bool { near(p, 60).contains { !$0.isRoad && away(p, $0) < 60 } }

    /// Nobody whose eyes are there sees somebody come or go at `p`.
    func isUnseen(_ p: Vec2) -> Bool {
        guard let stage = game.stage else { return false }
        let eye = game.shown?.eye ?? Point3(game.hero.pos, y: game.motion.y + 1.7), y = game.world.floor(p.x, p.z), d = distance(Vec2(eye.x, eye.z), p)
        if d > Stage.sight - 4 { return true }
        return d > 14 && ![1.75, 0.9].contains { stage.ground.sees(eye, Point3(p, y: y + $0)) }
    }

    /// Houses of this ring in which nobody of a mission lives, those ahead of him first.
    func courts(around hero: Vec2, from low: Double, to high: Double, ahead: Vec2) -> [Dwelling] {
        game.world.physics.homes.compactMap { h -> (Dwelling, Double)? in
            let p = h.doorstep, d = distance(p, hero)
            guard d > low, d < high, h.style == .court, !taken.contains(h.id), isUnseen(p) else { return nil }
            return (h, ((p.x - hero.x) * ahead.x + (p.z - hero.z) * ahead.z) / d - abs(d - 60) / 60)
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// Room for a mat in the court behind the open door, for who kneels beside it and for him.
    func court(_ h: Dwelling) -> MercySpot? {
        let physics = game.world.physics, b = h.plan, wasOpen = physics.doors[h.id]?.open == true
        physics.set(h.id, open: true)
        func world(_ x: Double, _ z: Double) -> Vec2 { buildingPoint(b, x, z) }
        func isFree(_ x: Double, _ z: Double, _ r: Double) -> Bool { let p = world(x, z); return !physics.blocked(p.x, p.z, radius: r) }
        var best: (MercySpot, Double)?
        for i in 0..<Int(b.w / 0.2) {
            let x = -b.w / 2 + 0.2 * Double(i)
            for k in 0..<Int((b.d / 2 - h.partition) / 0.2) {
                let z = h.partition + 0.2 * Double(k)
                for along in [false, true] {
                    // The way from the door to the rooms stays open.
                    if abs(x - h.gate.x) - (along ? 0.95 : 0.4) < 0.55 { continue }
                    guard [-0.85, -0.4, 0, 0.4, 0.85].allSatisfy({ along ? isFree(x + $0, z, 0.3) : isFree(x, z + $0, 0.3) }) else { continue }
                    for flip in [1.0, -1] {
                        // `flip`: which end the feet have. `side`: where he stands beside the chest, towards the door.
                        let chest = along ? (x - 0.3 * flip, z) : (x, z - 0.3 * flip), side = along ? 1.0 : (h.gate.x > x ? 1.0 : -1)
                        func at(_ u: Double, _ v: Double) -> (Double, Double) { along ? (chest.0 + u, chest.1 + v) : (chest.0 + v, chest.1 + u) }
                        guard [-0.3, 0, 0.3].allSatisfy({ let q = at($0, 0.72 * side); return isFree(q.0, q.1, 0.27) }) else { continue }
                        // On the other side, or behind the head.
                        let seats = [at(0, -0.62 * side), at(-0.95 * flip, 0.1 * side), at(-0.75 * flip, 0.6 * side)]
                        guard let seat = seats.first(where: { isFree($0.0, $0.1, 0.26) }) else { continue }
                        let f = world(x + (along ? flip : 0), z + (along ? 0 : flip)), p = world(x, z)
                        let score = abs(x - h.gate.x) * -0.35 + (seat == seats[0] ? 0.8 : 0) + z * 0.12
                        if best == nil || score > best!.1 { best = (MercySpot(at: p, heading: heading(from: p, to: f), lane: h.doorstep, house: h.id, beside: world(seat.0, seat.1)), score) }
                    }
                }
            }
        }
        guard let s = best?.0, let mesh = game.stage?.ground.mesh, FootpathSearch(mesh, from: h.doorstep, to: s.beside!).finish().points.count > 1 else {
            physics.set(h.id, open: wasOpen)
            return nil
        }
        return s
    }
    /// Beside the door, out of the way of who comes in.
    func gatepost(_ h: Dwelling) -> Vec2? {
        for (x, z) in [(1.25, 0.5), (-1.25, 0.5), (1.5, 0.75), (-1.5, 0.75), (1.9, 0.6), (-1.9, 0.6)] {
            let p = buildingPoint(h.plan, h.gate.x + x, h.plan.d / 2 + z)
            if stands(p, game.world.floor(p.x, p.z), 0.5), !stalls.contains(where: { squared($0, p) < 1.4 }) { return p }
        }
        return nil
    }

    /// A place some way along the streets where somebody can go who takes his leave.
    func farewell(from p: Vec2, hero: Vec2) -> Vec2 {
        let l = near(p, 90).flatMap { [$0.a, $0.b] }.filter { distance($0, p) > 28 && distance($0, p) < 85 && game.stage?.ground.isFree($0) == true }
        return l.max { distance($0, hero) - abs(distance($0, p) - 45) * 0.6 < distance($1, hero) - abs(distance($1, p) - 45) * 0.6 } ?? p
    }
}
