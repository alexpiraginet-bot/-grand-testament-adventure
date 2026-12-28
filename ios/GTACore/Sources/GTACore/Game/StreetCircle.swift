// Those of the street who have come to him: they stand or sit in a half circle while he teaches, take a piece of his bread, or go with
// him for a while. Each of them leaves his errand, comes on his own feet and walks back to it afterwards. As in WayHome.swift the walk
// takes the place of the ordinary one, and nobody is anywhere at once as long as somebody could see it.
import Foundation

extension StreetActivity {
    /// So many people at most gather round him.
    var listeners: Int { switch self { case .light: 6; case .high: 9; case .ultra: 12; case .max: 16 } }
}

final class StreetCircle {
    enum Why { case lesson, bread, road }
    enum Phase { case asked, coming, staying, following, leaving }

    final class Guest {
        let r: Resident
        /// Where he was called away from, and what he did there.
        let post: Vec2, y: Double, heading: Double, isLow: Bool, wasGoing: Bool
        fileprivate(set) var why: Why, phase = Phase.asked
        /// Where he stands or sits in the circle.
        fileprivate(set) var place: Vec2
        fileprivate(set) var sits = false
        /// Seconds in this phase, and until he sets out.
        fileprivate(set) var age = 0.0, wait: Double
        /// Seconds that he has gone with him.
        fileprivate(set) var walked = 0.0
        /// He was on the way with him before he took the bread.
        fileprivate var goesOn = false
        fileprivate var search: FootpathSearch?, points: [Vec2] = [], stuck = 0.0, tries = 0, crumb = 0, look = 0.0, rest: Vec2?, isLost = false, isShut = false, isOver = false
        /// On his right 1, on his left -1, behind him 0.
        fileprivate(set) var side = 0.0
        /// The side on which he last went around somebody.
        fileprivate var turn = 1.0
        /// Whoever was called comes up to him first, before he ever waits.
        fileprivate var hasCome = false
        /// What his hands do while he stands there, and the bread that he has got: 1 is the whole piece.
        var does = Gesture.idle, bread = 0.0

        fileprivate init(_ r: Resident, _ why: Why, _ place: Vec2, wait: Double) {
            (self.r, self.why, self.place, self.wait) = (r, why, place, wait)
            (post, y, heading, isLow, wasGoing) = (r.pos, r.y, r.heading, r.isLow, r.speed > 0.2)
        }
        fileprivate func become(_ p: Phase) { (phase, age, stuck, tries, points, search, rest) = (p, 0, 0, 0, [], nil, nil) }
    }

    /// He as the circle sees him. `isAround`: on his feet or on the ground in the street, where they can be with him.
    struct Hero { var pos: Vec2, y, heading, pace: Double, isAround: Bool }

    /// Never more than these go with him, for so many seconds and so far from where they were.
    static let companions = 3, longest = 95.0, farthest = 75.0
    /// So far from him goes whoever walks beside him.
    static let apart = 1.15
    /// Nobody leaves his errand for him from farther away.
    static let hearing = 26.0

    private let physics: VillagePhysics, mesh: WalkMesh
    /// The same street with those in it who stand around him: whoever comes late goes round them.
    private func among(_ from: Vec2) -> WalkMesh { WalkMesh(blocked: { [unowned self] in mesh.blocked($0, $1) || isHeld(Vec2($0, $1), from) }, height: mesh.height) }
    private unowned let crowd: StreetCrowd
    private(set) var guests: [Guest] = []
    private var nearby: [Resident] = [], standing: [Resident] = [], others: [Companion] = [], trail = HeroTrail(), stood = 0.0
    private var hero = Hero(pos: Vec2(0, 0), y: 0, heading: 0, pace: 0, isAround: false)

    init(_ physics: VillagePhysics, _ crowd: StreetCrowd) {
        (self.physics, self.crowd) = (physics, crowd)
        mesh = WalkMesh(blocked: { [physics] in physics.blocked($0, $1) || physics.home(at: Vec2($0, $1)) != nil }, height: { [physics] in physics.heightAt($0, $1) })
    }

    subscript(_ id: Int) -> Guest? { guests.first { $0.r.id == id } }
    func of(_ why: Why) -> [Guest] { guests.filter { $0.why == why && $0.phase != .leaving } }
    var followers: [Guest] { guests.filter { $0.phase == .following } }

    /// Whoever stands close to somebody already may at least go away from him.
    private func isHeld(_ q: Vec2, _ from: Vec2) -> Bool {
        func near(_ p: Vec2, _ d: Double) -> Bool { let far = distance(p, q); return far < d && far < distance(p, from) - 0.06 }
        if near(hero.pos, 0.88) || others.contains(where: { near($0.pos, $0.radius + 0.28) }) { return true }
        crowd.around(q, 0.62, except: nil, into: &standing)
        return standing.contains { $0.speed < 0.05 && near($0.pos, 0.62) }
    }

    // MARK: Who comes, and where to

    /// He has no errand that somebody waits for, and may be spoken to.
    func isFree(_ r: Resident, hour: Double?) -> Bool {
        r.station == nil && !r.deck && !r.loop && r.partner == nil && r.tool == nil && r.purpose != .labour && r.purpose != .vendor && r !== crowd.guide.actor
            && r.reaction == nil && r.passing == nil && !crowd.onTheWay.contains(r.id) && !crowd.guests.contains(r.id) && !crowd.isHome(r.id)
            && (hour.map { StreetHours.isOut(r, $0) } ?? true) && !mesh.blocked(r.pos.x, r.pos.z)
    }

    /// Somebody can stand there without being in the way of a door, a stall or those who walk by.
    func isRoom(_ p: Vec2) -> Bool { !mesh.blocked(p.x, p.z) && crowd.isRoom(p) }

    /// Free places in a loose half circle before him, the nearest row first. The street through it stays open.
    func places(_ at: Vec2, y: Double, heading: Double, _ companions: [Companion], most: Int) -> [Vec2] {
        var list: [Vec2] = []
        for (row, far) in [2.35, 3.35, 4.35, 5.3].enumerated() {
            let wide = 1.28, n = Int((2 * wide * far / 1.08).rounded(.down))
            // From the middle to both ends, so that few of them are not at one end.
            for k in (0...n).sorted(by: { abs($0 * 2 - n) < abs($1 * 2 - n) }) where list.count < most {
                let shift = 0.13 * sin(Double(k * 7 + row * 3)), a = heading - wide + 2 * wide * (Double(k) + (row % 2 == 0 ? 0 : 0.5)) / Double(max(1, n)), d = far + shift
                let p = Vec2(at.x + sin(a) * d, at.z - cos(a) * d)
                guard isRoom(p), isRoom(Vec2(p.x + 0.17, p.z)), isRoom(Vec2(p.x - 0.17, p.z)), isRoom(Vec2(p.x, p.z + 0.17)), isRoom(Vec2(p.x, p.z - 0.17)), abs(crowd.ground(p) - y) < 0.5, physics.clearLine(p, at), !list.contains(where: { distance($0, p) < 0.92 }),
                      !companions.contains(where: { distance($0.pos, p) < $0.radius + 0.5 }) else { continue }
                crowd.around(p, 0.85, except: nil, into: &nearby)
                if nearby.contains(where: { !isFree($0, hour: nil) && $0.speed < 0.1 }) { continue }
                list.append(p)
            }
        }
        return list
    }

    @discardableResult
    func ask(_ r: Resident, _ why: Why, to place: Vec2, wait: Double = 0) -> Guest {
        if let g = self[r.id] {
            // Who walks with him takes the bread and goes on with him.
            g.goesOn = g.phase == .following
            (g.why, g.place, g.wait) = (why, place, wait)
            g.become(.asked)
            return g
        }
        let g = Guest(r, why, place, wait: wait)
        guests.append(g)
        crowd.guests.insert(r.id)
        r.detour = nil
        return g
    }

    /// From now on he goes with him.
    func join(_ g: Guest) {
        (g.why, g.walked, g.does, g.crumb) = (.road, 0, .idle, max(trail.first, trail.last - 6))
        trail.note(hero.pos)
        g.become(.following)
    }

    /// He goes back to where he was. Whoever only stopped for the bread on the way with him goes on with him, unless it is `forGood`.
    func release(_ g: Guest, after wait: Double = 0, forGood: Bool = false) {
        guard g.phase != .leaving else { return }
        if g.goesOn, g.why == .bread, !forGood { g.goesOn = false; g.why = .road; g.does = .idle; g.become(.following); return }
        (g.wait, g.does) = (wait, .idle)
        g.become(.leaving)
    }

    /// Everybody is at once where he was before, because a night has gone by.
    func settle() {
        for g in guests { finish(g) }
        guests.removeAll()
        trail.clear()
    }

    /// `here`: he goes on from where he is, without a halt.
    private func finish(_ g: Guest, here: Bool = false) {
        let r = g.r
        if !here {
            if !crowd.isHome(r.id) { crowd.place(r, at: g.post) }
            (r.y, r.heading, r.isLow, r.speed, r.look) = (g.y, g.heading, g.isLow, 0, 0)
        }
        (r.seat, r.bow, r.gesture) = (0, 0, .idle)
        (r.detour, r.stuck, r.retry, r.swing) = (nil, 0, 0.3, 0)
        crowd.guests.remove(r.id)
    }

    // MARK: Every frame

    func update(_ dt: Double, _ hero: Hero, _ companions: [Companion], isUnseen: (Vec2) -> Bool) {
        guard dt > 0 else { return }
        self.hero = hero
        stood = hero.pace < 0.12 ? stood + dt : 0
        if let old = trail.points.last, distance(old, hero.pos) > 3 { trail.clear() }
        if hero.isAround { trail.note(hero.pos) }
        guard !guests.isEmpty else { return }
        others = companions
        // One looks for his way at a time.
        if let g = guests.first(where: { $0.search != nil }), let search = g.search {
            for _ in 0..<36 where search.result == nil { search.advance() }
            if let found = search.result {
                g.search = nil
                // Where the people leave no way, he looks for one as if they were not there.
                if found.points.count > 1 {
                    (g.points, g.isShut) = (Array(found.points.dropFirst()), false)
                    // Nobody goes round half the village to hear him.
                    if g.phase == .coming, zip(found.points, g.points).reduce(0, { $0 + distance($1.0, $1.1) }) > 36 { g.isLost = true }
                } else if g.isShut { g.isLost = true } else { g.isShut = true }
            }
        }
        let step = min(dt, 0.1)
        var row = 0, isOver = false
        for g in guests {
            let r = g.r
            g.age += dt
            tick(g, step)
            switch g.phase {
            case .asked:
                stand(g, facing: hero.pos, step)
                if g.age > g.wait, r.seat == 0, r.attention == 0 { g.become(.coming); lead(g, to: g.place) }
            case .coming: come(g, step)
            case .staying:
                stand(g, facing: hero.pos, step)
                if g.sits, g.age > 0.7 + 0.4 * r.phase.truncatingRemainder(dividingBy: 2), abs(turnBetween(r.heading, GTACore.heading(from: r.pos, to: hero.pos))) < 0.3 { r.seat = min(1, r.seat + step / 1.5) }
            case .following:
                g.walked += dt
                follow(g, row, step)
                row += 1
            case .leaving:
                g.isOver = leave(g, step)
                if g.isOver { finish(g, here: true) } else if g.age > g.wait, isUnseen(r.pos), isUnseen(g.post) { finish(g); g.isOver = true }
                isOver = isOver || g.isOver
            }
        }
        if isOver { guests.removeAll(where: \.isOver) }
        if guests.isEmpty { trail.clear() }
    }

    /// What goes on in him whatever his feet do.
    private func tick(_ g: Guest, _ dt: Double) {
        let r = g.r
        r.time += dt
        r.wait = max(0, r.wait - dt)
        r.heed = max(0, r.heed - dt)
        (r.passing, r.detour) = (nil, nil)
        if let reaction = r.reaction { reaction.elapsed += dt; if reaction.elapsed > 1.4 { r.reaction = nil } }
        if r.attention > 0 { r.attention = max(0, r.attention - dt) }
        if g.phase != .staying || !g.sits { r.seat = max(0, r.seat - dt / 1.6) }
        let bearing = turnBetween(r.heading, heading(from: r.pos, to: hero.pos)), isNear = distance(r.pos, hero.pos) < (g.phase == .leaving ? 2.5 : 9)
        let look = isNear && abs(bearing) < 1.9 ? clamp(bearing, -0.76, 0.76) : 0
        r.look += (look - r.look) * (1 - exp(-6 * dt))
        // He nods to what he hears, each at his own moment.
        let nod = g.phase == .staying && g.why == .lesson && sin(r.time * 0.83 + r.phase * 5) > 0.93
        r.bow = r.speed > 0.1 || r.seat > 0 ? 0 : r.heed > 0.8 ? r.reverence : nod ? 0.22 : 0
        r.gesture = r.attention > 1.2 && r.seat == 0 ? .greet : g.does
        if r.isLow { r.isLow = false }
    }

    private func turn(_ r: Resident, to yaw: Double, _ dt: Double) {
        let left = turnBetween(r.heading, yaw), most = min(3.1, (10 * abs(left)).squareRoot())
        r.swing += clamp(clamp(4.5 * left, -most, most) - r.swing, -13 * dt, 13 * dt)
        r.heading += clamp(r.swing * dt, min(0, left), max(0, left))
    }

    private func stand(_ g: Guest, facing p: Vec2?, _ dt: Double) {
        let r = g.r
        if r.speed > 0.1 {
            // The last step of somebody who stops.
            let way = Vec2(sin(r.heading), -cos(r.heading)), far = r.speed * 0.2
            if g.phase == .staying, !isRoom(Vec2(r.pos.x + way.x * far, r.pos.z + way.z * far)) { r.speed = 0 } else { go(g, along: way, max(0, r.speed - 2.6 * dt), dt) }
            return
        }
        r.speed = 0
        // Whoever stands before him when he walks on makes way.
        if r.seat == 0, hero.pace > 0.35, let way = aside(r) { move(g, way, dt); return }
        if let p { let yaw = heading(from: r.pos, to: p); if abs(turnBetween(r.heading, yaw)) > (g.phase == .following ? 0.5 : 0.04) || abs(r.swing) > 0.1 { turn(r, to: yaw, dt) } }
    }

    /// Out of the strip that he walks into.
    private func aside(_ r: Resident) -> Vec2? {
        let f = Vec2(sin(hero.heading), -cos(hero.heading)), x = r.pos.x - hero.pos.x, z = r.pos.z - hero.pos.z
        let along = x * f.x + z * f.z, across = x * -f.z + z * f.x
        guard along > -0.2, along < 1.9, abs(across) < 0.85 else { return nil }
        for side in across < 0 ? [-1.0, 1] : [1.0, -1] {
            let q = Vec2(r.pos.x - f.z * side * 0.6, r.pos.z + f.x * side * 0.6)
            if mesh.canWalk(r.pos, q) { return Vec2(-f.z * side * 1.15 + f.x * 0.3, f.x * side * 1.15 + f.z * 0.3) }
        }
        return nil
    }

    /// The way to a place: straight on, or around the houses.
    private func lead(_ g: Guest, to q: Vec2) {
        g.stuck = 0
        let from = g.r.pos, street = g.isShut ? mesh : among(from)
        if distance(from, q) < 16, street.canWalk(from, q) { (g.points, g.search) = ([q], nil) } else { (g.points, g.search) = ([], FootpathSearch(street, from: from, to: q)) }
    }

    private func pace(_ r: Resident, _ wanted: Double) -> Double { min(wanted, crowd.hasMass ? Manner.fitting(r).fastest * 0.92 : wanted) }

    private func come(_ g: Guest, _ dt: Double) {
        let r = g.r
        if r.attention > 1.2 || g.search != nil { stand(g, facing: hero.pos, dt); return }
        if g.isLost { release(g); return }
        let far = distance(r.pos, g.place)
        if far < 0.05 || far < 0.13 && isRoom(r.pos) || far < 0.6 && g.stuck > 0.8 && isRoom(r.pos) { g.become(.staying); return }
        if g.points.isEmpty { lead(g, to: g.place); return }
        walk(g, pace(r, max(1.18, r.pace)), dt)
        if g.stuck > 2.4 {
            g.tries += 1
            // Somebody else stands in the way: his place is here, or nowhere.
            if far < 2.2, isRoom(r.pos), distance(r.pos, hero.pos) > (g.why == .bread ? 0.8 : 1.9) { g.place = r.pos; g.become(.staying) } else if g.tries > 3 { release(g) } else { lead(g, to: g.place) }
        }
    }

    /// True when he is there.
    private func leave(_ g: Guest, _ dt: Double) -> Bool {
        let r = g.r
        if g.age < g.wait || r.seat > 0 || r.attention > 1.2 || g.search != nil { stand(g, facing: g.age < g.wait ? hero.pos : nil, dt); return false }
        // Without a way he stays there until nobody looks.
        if g.isLost { stand(g, facing: nil, dt); return false }
        // Whoever was on his way takes it up again where he meets it.
        if g.wasGoing, r.speed > 0.3, distance(r.pos, g.post) < 4, crowd.goesOn(r, from: r.pos) { return true }
        if distance(r.pos, g.post) < 0.1 {
            r.speed = 0
            turn(r, to: g.heading, dt)
            return abs(turnBetween(r.heading, g.heading)) < 0.12
        }
        if g.points.isEmpty { lead(g, to: g.post); return false }
        walk(g, pace(r, max(1.1, r.pace)), dt)
        if g.stuck > 2.6 { g.tries += 1; if g.tries > 1, distance(r.pos, g.post) < 1.6, crowd.goesOn(r, from: r.pos) { return true }; lead(g, to: g.post) }
        return false
    }

    private func follow(_ g: Guest, _ row: Int, _ dt: Double) {
        let r = g.r, gap = distance(r.pos, hero.pos)
        if r.attention > 1.2 || r.seat > 0 { stand(g, facing: hero.pos, dt); return }
        if g.isLost { (g.isLost, g.isShut, g.hasCome) = (false, false, true) }
        // While he stands there, whoever was called comes up to him, also around a corner.
        if !g.hasCome, stood > 0.45, gap > 2.4, hero.isAround {
            if g.search == nil, g.points.isEmpty || g.stuck > 2.4 { if let q = place(near: r.pos) { lead(g, to: q) } else { g.hasCome = true } }
            if g.points.isEmpty || g.search != nil { stand(g, facing: hero.pos, dt) } else { walk(g, pace(r, max(1.18, r.pace)), dt) }
            return
        }
        g.search = nil
        // He waits when he stops or goes where nobody can follow, out of the way of doors and of those who walk by.
        if stood > 0.45 || !hero.isAround, gap < (g.hasCome ? 3.4 + 1.1 * Double(row) : 2.4) || g.rest != nil || !hero.isAround {
            if g.rest == nil { (g.rest, g.hasCome) = (rest(near: r.pos), g.hasCome || gap < 3.4) }
            if let p = g.rest, distance(p, r.pos) > 0.25, g.stuck < 2 { g.points = [p]; walk(g, pace(r, 1), dt) } else { stand(g, facing: hero.pos, dt) }
            return
        }
        if g.rest != nil { (g.rest, g.stuck, g.look) = (nil, 0, 0) }
        g.look -= dt
        if g.look <= 0 || g.points.isEmpty { g.look = 0.2; aim(g, row) }
        // His own pace, a little faster when he has fallen behind.
        let left = g.points.first.map { distance($0, r.pos) } ?? 0
        if g.points.isEmpty || left < 0.3 && hero.pace < 0.3 { stand(g, facing: hero.pos, dt); return }
        walk(g, pace(r, clamp(hero.pace * 0.9 + (left - (g.side == 0 ? 0.5 : 0.2)) * 0.7, 0.55, 2.35)), dt)
        if g.stuck > 2.5 { g.stuck = 0; g.look = 0; if g.crumb < trail.last { g.crumb += 1 } }
    }

    /// Where he goes next. Two walk beside him, where the player sees them, as long as the street has room there; the others go in his steps.
    private func aim(_ g: Guest, _ row: Int) {
        // A way through somebody who stands there is none.
        let r = g.r, way = Vec2(sin(hero.heading), -cos(hero.heading)), street = among(r.pos)
        for side in row > 1 || distance(r.pos, hero.pos) > 5 ? [] : g.side == 0 ? [1.0, -1] : [g.side, -g.side] where !guests.contains(where: { $0 !== g && $0.phase == .following && $0.side == side }) {
            // Past somebody who stands there he goes a little farther out, and comes back to his side afterwards.
            for wide in [Self.apart, Self.apart + 0.6] {
                // A little ahead of that place, for he goes on meanwhile.
                let q = Vec2(hero.pos.x - way.z * wide * side, hero.pos.z + way.x * wide * side), ahead = hero.pace * 0.45 - 0.1, to = Vec2(q.x + way.x * ahead, q.z + way.z * ahead)
                guard mesh.canWalk(hero.pos, q), mesh.canWalk(q, to), street.canWalk(r.pos, to) else { continue }
                (g.side, g.points, g.crumb) = (side, [to], max(g.crumb, trail.last - 2))
                return
            }
        }
        g.side = 0
        let back = 1.75 + 1.15 * Double(row / 2) + 0.35 * Double(row % 2), side = row % 2 == 0 ? 0.6 : -0.6
        g.crumb = max(g.crumb, trail.first)
        while g.crumb < trail.last, distance(r.pos, trail[g.crumb]) < 0.55 || distance(trail[g.crumb], r.pos) > distance(trail[g.crumb + 1], r.pos) { g.crumb += 1 }
        guard let spot = trail.behind(back) else { g.points = []; return }
        // Whoever was beside him never turns round to get behind him: he comes into his steps and lets him go ahead.
        if (spot.at.x - r.pos.x) * way.x + (spot.at.z - r.pos.z) * way.z < 0.1, distance(r.pos, hero.pos) < 3 {
            let next = trail[min(g.crumb + 1, trail.last)]
            g.points = distance(next, r.pos) > 0.3 && street.canWalk(r.pos, next) ? [next] : []
            return
        }
        let beside = Vec2(spot.at.x - spot.way.z * side, spot.at.z + spot.way.x * side)
        if let q = [beside, spot.at].first(where: { street.canWalk(r.pos, $0) }) { (g.points, g.crumb) = ([q], max(g.crumb, trail.last - Int(back / HeroTrail.step) - 2)) } else { g.points = [trail[min(g.crumb + 1, trail.last)]] }
    }

    /// Where somebody who comes from there stands before him.
    private func place(near p: Vec2) -> Vec2? {
        let list = (0..<12).map { k in let a = Double(k) * .pi / 6; return Vec2(hero.pos.x + sin(a) * 1.7, hero.pos.z - cos(a) * 1.7) }.filter { !crowd.isTaken($0) && mesh.canWalk(hero.pos, $0) }
        return list.min { distance($0, p) + (isRoom($0) ? 0 : 2) < distance($1, p) + (isRoom($1) ? 0 : 2) }
    }

    /// The nearest place where he may wait.
    private func rest(near p: Vec2) -> Vec2 {
        if isRoom(p) { return p }
        for d in [0.7, 1.1, 1.6, 2.2, 2.9] {
            for k in 0..<10 {
                let a = Double(k) * .pi / 5, q = Vec2(p.x + sin(a) * d, p.z - cos(a) * d)
                if isRoom(q), distance(q, hero.pos) > 1.1, !crowd.isTaken(q), mesh.canWalk(p, q) { return q }
            }
        }
        return p
    }

    // MARK: The steps

    /// Towards the next point of his way, around whoever stands there.
    private func walk(_ g: Guest, _ pace: Double, _ dt: Double) {
        let r = g.r
        while g.points.count > 1, distance(r.pos, g.points[0]) < 0.1 || distance(r.pos, g.points[0]) < 0.5 && mesh.canWalk(r.pos, g.points[1]) { g.points.removeFirst() }
        guard let q = g.points.first else { return }
        let d = max(1e-6, distance(r.pos, q)), isLast = g.points.count == 1, speed = isLast ? min(pace, 0.3 + d * 1.7) : pace
        move(g, Vec2((q.x - r.pos.x) / d * speed, (q.z - r.pos.z) / d * speed), dt)
        // Whoever does not come nearer is stuck, also when his feet move.
        g.stuck = d - distance(r.pos, q) < 0.12 * dt ? g.stuck + dt : max(0, g.stuck - dt * 0.7)
    }

    /// `want` in metres a second. Nobody is pushed: each makes room for the others on his own feet.
    private func move(_ g: Guest, _ want: Vec2, _ dt: Double) {
        let r = g.r, wanted = hypot(want.x, want.z)
        var v = want
        func avoid(_ p: Vec2, _ range: Double, _ force: Double) {
            let x = r.pos.x - p.x, z = r.pos.z - p.z, l = max(0.05, hypot(x, z))
            guard l < range else { return }
            // Behind him it does not matter.
            let ahead = -(x * want.x + z * want.z) / (l * max(0.1, wanted))
            guard ahead > -0.35 else { return }
            let k = force * (1 - l / range) / l, cross = want.x * z - want.z * x, side = abs(cross) > 0.03 * l * wanted ? (cross < 0 ? -1.0 : 1.0) : 1
            v = Vec2(v.x + x * k - want.z * side * k * 0.9 * l, v.z + z * k + want.x * side * k * 0.9 * l)
        }
        crowd.around(r.pos, 1.2, except: r, into: &nearby)
        for o in nearby { avoid(o.pos, 1.0, 1.5) }
        for c in others where abs(c.pos.x - r.pos.x) < 1.6 && abs(c.pos.z - r.pos.z) < 1.6 { avoid(c.pos, c.radius + 0.6, 1.5) }
        avoid(hero.pos, g.why == .bread && g.phase == .coming ? 0.85 : 1.05, 2.1)
        let l = hypot(v.x, v.z)
        var way = l > 1e-6 ? Vec2(v.x / l, v.z / l) : Vec2(sin(r.heading), -cos(r.heading))
        // Between a wall and somebody who stands there he looks for the side that is open, and stays with it: straight on he would only wait at a shoulder.
        func isOpen(_ w: Vec2) -> Bool {
            let p = Vec2(r.pos.x + w.x * 0.3, r.pos.z + w.z * 0.3)
            func isNearer(_ q: Vec2, _ range: Double) -> Bool { let d = distance(p, q); return d < range && d < distance(r.pos, q) }
            return !mesh.blocked(p.x, p.z) && !isNearer(hero.pos, 0.64) && !nearby.contains { isNearer($0.pos, 0.64) }
                && !others.contains { isNearer($0.pos, $0.radius + 0.31) }
        }
        if wanted > 0.1, !isOpen(way) {
            search: for k in 1...6 {
                for side in [g.turn, -g.turn] {
                    let a = Double(k) * 0.35 * side, w = Vec2(way.x * cos(a) - way.z * sin(a), way.x * sin(a) + way.z * cos(a))
                    if isOpen(w) { (way, g.turn) = (w, side); break search }
                }
            }
        }
        go(g, along: way, min(l, max(wanted, 0.6)), dt)
    }

    /// He turns that way and walks as fast as he is turned to it: nobody slides sideways.
    private func go(_ g: Guest, along way: Vec2, _ speed: Double, _ dt: Double) {
        let r = g.r, yaw = atan2(way.x, -way.z)
        turn(r, to: yaw, dt)
        let goal = speed * max(0, cos(turnBetween(r.heading, yaw)))
        r.speed += clamp(goal - r.speed, -5 * dt, 2.6 * dt)
        let far = r.speed * dt
        guard far > 1e-6 else { return }
        var p = physics.moveBody(r.pos, dx: sin(r.heading) * far, dz: -cos(r.heading) * far, feetY: r.y, grounded: true)
        // The body gets over a sill and a kerb, but the way of the people does not lead there.
        func isWall(_ q: Vec2) -> Bool { mesh.blocked(q.x, q.z) }
        if isWall(p), !isWall(r.pos) { p = [Vec2(p.x, r.pos.z), Vec2(r.pos.x, p.z)].first { !isWall($0) } ?? r.pos }
        // Beside somebody there is room for one shoulder, and after a while of waiting for a turned one.
        let gap = g.stuck > 2 ? 0.44 : 0.6
        func isShut(_ q: Vec2, _ range: Double) -> Bool { let d = distance(p, q); return d < range && d < distance(r.pos, q) }
        let h = crowd.ground(p)
        if nearby.contains(where: { isShut($0.pos, gap) }) || isShut(hero.pos, 0.6) || others.contains(where: { isShut($0.pos, $0.radius + gap - 0.33) })
            || abs(h - r.y) > 0.3 || h < 0.05 { p = r.pos }
        let done = distance(p, r.pos)
        // Against a wall he does not walk in place.
        if done < far * 0.6 { r.speed = done / dt }
        crowd.place(r, at: p)
        r.y = crowd.ground(p)
        r.stride += done * 2 * .pi / (1.03 * r.height / 1.73)
    }

    /// He sits down as soon as he is there.
    func seat(_ g: Guest) { g.sits = true }
}

extension StagePose {
    /// Somebody on the way from his feet to the ground, 0…1: first on his heels, then he sits. He looks up to the one who speaks.
    static func seat(_ t: Double, height: Double) -> StagePose {
        let low = Posture.crouching.pose(height: height)
        var p = t < 0.45 ? Posture.standing.pose(height: height).mixed(with: low, ease(t / 0.45)) : low.mixed(with: Posture.sitting.pose(height: height), ease((t - 0.45) / 0.55))
        p.neck -= 0.24 * ease(t)
        return p
    }
}
