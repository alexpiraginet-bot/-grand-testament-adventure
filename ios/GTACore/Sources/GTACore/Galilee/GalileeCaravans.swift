// Travellers on the roads between the towns: port of src/galilee-caravans.ts. A distant trip is only a distance that grows
// with the time of the simulation; whoever comes near the hero becomes an ordinary walker of the street.
import Foundation

public final class GalileeCaravans: Travellers {
    /// Out on one side of the road and back on the other, never turning on the spot.
    private struct Loop {
        let points: [Vec2]
        /// Metres walked at each point, and the whole way round at the end.
        let at: [Double]
        var length: Double { at[points.count] }

        init(_ points: [Vec2]) {
            var at = [0.0]
            for i in points.indices { at.append(at[i] + GTACore.distance(points[i], points[(i + 1) % points.count])) }
            (self.points, self.at) = (points, at)
        }
        /// Both shoulders use the same distances, so that nobody catches up with the partner in a bend.
        init(_ points: [Vec2], pacedLike other: Loop) { (self.points, at) = (points, other.at) }

        func position(_ d: Double) -> (at: Vec2, next: Int) {
            let d = (d.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length)
            var left = 0, right = points.count
            while right - left > 1 {
                let mid = (left + right) / 2
                if at[mid] > d { right = mid } else { left = mid }
            }
            let next = right % points.count, span = at[right] - at[left]
            let t = (d - at[left]) / (span == 0 ? 1 : span), a = points[left], b = points[next]
            return (Vec2(a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t), next)
        }
        /// How far a walker has come, also after stepping aside for the hero.
        func measure(_ r: Resident) -> Double {
            let n = points.count, i = r.direction == 1 ? (r.next + n - 1) % n : r.next
            let a = points[i], b = points[(i + 1) % n], dx = b.x - a.x, dz = b.z - a.z, square = dx * dx + dz * dz
            let u = max(0, min(1, ((r.pos.x - a.x) * dx + (r.pos.z - a.z) * dz) / (square == 0 ? 1 : square)))
            return at[i] + u * (at[i + 1] - at[i])
        }
    }
    private final class Party {
        let pace, spacing: Double
        var distance: Double, epoch = 0.0, active = false
        var walkers: [Resident] = [], loops: [Loop] = []
        init(pace: Double, spacing: Double, distance: Double) { (self.pace, self.spacing, self.distance) = (pace, spacing, distance) }
    }
    private struct Section {
        var left = Double.infinity, top = Double.infinity, right = -Double.infinity, bottom = -Double.infinity
        var parties: [Party] = []
    }
    private typealias Pose = (at: Vec2, next: Int, y: Double, heading: Double)

    /// The ones who walk near the hero now.
    public private(set) var active: [Resident] = []
    /// Everybody on the roads, near or not.
    public private(set) var travelling = 0
    private var sections: [Section] = [], moving: [Party] = []
    private let space: StreetSpace, bodies: StreetNeighbours
    private var now = 0.0, refresh = 0.0, range = 0.0
    private var focus = Vec2(.infinity, .infinity)

    init(_ roads: [GalileeRoad], _ space: StreetSpace, _ bodies: StreetNeighbours, _ models: [Wardrobe], _ people: inout [Resident]) {
        (self.space, self.bodies) = (space, bodies)
        let first = people.count
        var random = SeededRandom(78279)
        if !models.isEmpty {
            for road in roads { for (inward, outward) in loops(road) { populate(road, inward, outward, models, &random, &people) } }
        }
        travelling = people.count - first
    }

    /// The parts of a road where two can walk abreast on both sides.
    private func loops(_ road: GalileeRoad) -> [(Loop, Loop)] {
        let points = road.points, outer = min(1.72, road.width / 2 - 0.39), inner = min(0.97, outer - 0.24)
        if points.count < 2 || inner < 0.81 { return [] }
        var found: [(Loop, Loop)] = []
        var one: [(Vec2, Vec2)] = [], two: [(Vec2, Vec2)] = []
        func finish() {
            if one.count >= 2 {
                let path = Loop(one.map(\.0) + two.map(\.0).reversed())
                if path.length > 105 { found.append((path, Loop(one.map(\.1) + two.map(\.1).reversed(), pacedLike: path))) }
            }
            one.removeAll()
            two.removeAll()
        }
        for (i, p) in points.enumerated() {
            let a = i > 0 ? points[i - 1] : p, b = i + 1 < points.count ? points[i + 1] : p
            let da = GTACore.distance(a, p), db = GTACore.distance(p, b), d = da == 0 ? 1 : da, e = db == 0 ? 1 : db
            let nx = (a.z - p.z) / d + (p.z - b.z) / e, nz = (p.x - a.x) / d + (b.x - p.x) / e, norm = hypot(nx, nz)
            if norm < 0.01 { finish(); continue }
            func offset(_ v: Double) -> Vec2 { Vec2(p.x + nx * v / norm, p.z + nz * v / norm) }
            let r = (offset(inner), offset(outer)), l = (offset(-inner), offset(-outer))
            if !space.roadClear(r.1, l.1) { finish(); continue }
            if let u = one.last, let v = two.last,
               !space.roadClear(u.0, r.0) || !space.roadClear(v.0, l.0) || !space.roadClear(u.1, r.1) || !space.roadClear(v.1, l.1) { finish() }
            one.append(r)
            two.append(l)
        }
        finish()
        return found
    }

    private func pose(_ track: Loop, _ d: Double) -> Pose {
        let p = track.position(d)
        return (p.at, p.next, space.height(p.at), heading(from: p.at, to: track.points[p.next]))
    }

    /// The order of the random draws is part of who they are.
    private func populate(_ road: GalileeRoad, _ inward: Loop, _ outward: Loop, _ models: [Wardrobe], _ random: inout SeededRandom, _ people: inout [Resident]) {
        var section = Section()
        for p in outward.points {
            (section.left, section.top) = (min(section.left, p.x), min(section.top, p.z))
            (section.right, section.bottom) = (max(section.right, p.x), max(section.bottom, p.z))
        }
        // The roads of the shore have the most travellers.
        let gap = road.width >= 4.4 ? 70.0 : road.width >= 3.7 ? 105 : 147, tau = 2 * Double.pi
        let n = max(1, Int((inward.length / (2 * gap) + 0.5).rounded(.down))), offset = random.next()
        for i in 0..<n {
            let distance = (Double(i) + offset + random.next() * 0.37) * inward.length / Double(n)
            let size = random.next() < 0.63 ? 2 : 1
            let pace = 0.95 + random.next() * 0.32, spacing = 1.12 + random.next() * 0.41
            let party = Party(pace: pace, spacing: spacing, distance: distance)
            var choice = Int(random.next() * Double(models.count)), palette = Int(random.next() * 8)
            for k in 0..<size {
                let track = k > 0 ? outward : inward, p = pose(track, distance - Double(k) * spacing)
                if bodies.blocked(p.at.x, p.at.z, 0.54) || k > 0 && squared(party.walkers[0].pos, p.at) < 1 { break }
                let model = models[choice]
                let occupation = random.next() < 0.58 ? 5 : Int(random.next() * 7)
                let height = (model.female ? 1.54 : 1.635) + random.next() * 0.196
                let build = 0.87 + random.next() * 0.23, stride = random.next() * tau, phase = random.next() * tau
                let walker = Resident(id: people.count, model: model.id, palette: palette, occupation: occupation, purpose: .traveller, station: nil,
                                      watch: nil, deck: false, route: track.points, pos: p.at, y: p.y, heading: p.heading, height: height, build: build,
                                      stride: stride, phase: phase, pace: pace, wait: 0, loop: true)
                walker.next = p.next
                walker.speed = pace
                people.append(walker)
                party.walkers.append(walker)
                party.loops.append(track)
                choice = (choice + 1 + Int(random.next() * Double(models.count - 1))) % models.count
                palette = (palette + 1 + Int(random.next() * 7)) % 8
            }
            if party.walkers.count == 2 {
                party.walkers[0].travellingWith = party.walkers[1].id
                party.walkers[1].travellingWith = party.walkers[0].id
            }
            if !party.walkers.isEmpty { section.parties.append(party) }
        }
        if !section.parties.isEmpty { sections.append(section) }
    }

    /// The whole party comes together, and only into free places.
    private func wake(_ g: Party, _ player: Vec2, _ near: Double, _ others: [Companion]) {
        let d = g.distance + (now - g.epoch) * g.pace
        if squared(g.loops[0].position(d).at, player) > near * near { return }
        // Without time in between they stand exactly where they were, with their sidestep and their greeting.
        let restore = g.epoch == now
        let poses = restore ? [] : g.loops.enumerated().map { pose($1, d - Double($0) * g.spacing) }
        let places = restore ? g.walkers.map(\.pos) : poses.map(\.at)
        for (i, p) in places.enumerated() {
            if squared(p, player) < 1.3 * 1.3 || bodies.blocked(p.x, p.z, 0.49) || i > 0 && squared(places[0], p) < 0.9 * 0.9 { return }
            if others.contains(where: { squared($0.pos, p) < ($0.radius + 0.47) * ($0.radius + 0.47) }) { return }
        }
        g.active = true
        moving.append(g)
        for (i, r) in g.walkers.enumerated() {
            if !restore {
                let p = poses[i]
                (r.pos, r.next, r.y, r.heading) = (p.at, p.next, p.y, p.heading)
                (r.direction, r.detour, r.look, r.gesture) = (1, nil, 0, .idle)
                (r.speed, r.pace) = (g.pace, g.pace)
                (r.retry, r.attention, r.stuck, r.wait) = (0, 0, 0, 0)
            }
            bodies.add(r)
        }
    }

    /// They leave a little beyond the distance at which they come, and also reach a hero who stands still.
    func update(_ player: Vec2, range: Double, dt: Double, companions: [Companion]) {
        now += dt
        if refresh <= now || self.range != range || squared(player, focus) > 2.8 * 2.8 || !focus.x.isFinite {
            (focus, self.range, refresh) = (player, range, now + 0.57)
            for i in moving.indices.reversed() {
                let g = moving[i]
                if g.walkers.contains(where: { squared($0.pos, player) < (range + 13) * (range + 13) }) { continue }
                (g.epoch, g.distance, g.active) = (now, g.loops[0].measure(g.walkers[0]), false)
                for r in g.walkers { bodies.remove(r) }
                moving.remove(at: i)
            }
            let reach = range + 8
            for s in sections {
                if player.x < s.left - reach || player.x > s.right + reach || player.z < s.top - reach || player.z > s.bottom + reach { continue }
                for g in s.parties where !g.active { wake(g, player, reach, companions) }
            }
            active = moving.flatMap(\.walkers)
        }
        // A pair closes up little by little after a stop. Nobody jumps to the other one.
        if dt <= 0 { return }
        for g in moving where g.walkers.count == 2 {
            let a = g.walkers[0], b = g.walkers[1], u = g.loops[0], v = g.loops[1]
            let lag = u.measure(a) - v.measure(b) - g.spacing
            let error = lag - u.length * (lag / u.length + 0.5).rounded(.down)
            let delta = max(-0.17, min(0.17, error * 0.24))
            (a.pace, b.pace) = (g.pace - delta, g.pace + delta)
            if error > 1.65 { a.wait = max(0.34, a.wait) }
            if error < -1.65 { b.wait = max(0.34, b.wait) }
        }
    }
}
