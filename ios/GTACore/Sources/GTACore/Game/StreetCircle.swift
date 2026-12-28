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
        fileprivate var search: FootpathSearch?, points: [Vec2] = [], stuck = 0.0, tries = 0, look = 0.0, round = 0.0, unseen = 0.0, rest: Vec2?, isLost = false, isShut = false, isOver = false
        /// On his right 1, on his left -1, behind him 0.
        fileprivate(set) var side = 0.0
        /// Since he stands there, he goes up to him, and then he has come and waits.
        fileprivate var comesUp = false, hasCome = false
        /// Something lies between him and the steps that he follows, and he goes round it.
        fileprivate var goesRound = false
        /// He stood before him when he set out, and goes slowly until he comes up beside him.
        fileprivate var isAhead = false
        /// What his hands do while he stands there, and the bread that he has got: 1 is half a loaf.
        var does = Gesture.idle
        fileprivate(set) var bread = 0.0
        /// Where his right hand goes for the bread in this frame, and how far it is there.
        var takesAt: Point3?
        fileprivate(set) var takes = 0.0
        fileprivate var whole = 1.0, eats = 0.0
        /// It is in his hand, and after a while he begins to eat it.
        func take(_ size: Double) { (bread, whole, eats, does, takesAt) = (size, size, -1.8 - 0.5 * r.phase.truncatingRemainder(dividingBy: 1), .idle, nil) }

        fileprivate init(_ r: Resident, _ why: Why, _ place: Vec2, wait: Double) {
            (self.r, self.why, self.place, self.wait) = (r, why, place, wait)
            (post, y, heading, isLow, wasGoing) = (r.pos, r.y, r.heading, r.isLow, r.speed > 0.2)
        }
        fileprivate func become(_ p: Phase) { (phase, age, stuck, tries, points, search, rest, isLost, isShut) = (p, 0, 0, 0, [], nil, nil, false, false) }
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
    /// Places of those who did not find to him.
    var free: [Vec2] = []
    private var nearby: [Resident] = [], standing: [Resident] = [], others: [Companion] = [], trail = HeroTrail(), stood = 0.0
    /// Whoever stands near the one who looks for his way.
    private var still: [Vec2] = []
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

    /// He sees his way to him, and no house or stall lies in between.
    func isNear(_ r: Resident, _ at: Vec2) -> Bool { distance(r.pos, at) < 1.6 || mesh.canWalk(r.pos, Vec2(at.x + (r.pos.x - at.x) / distance(r.pos, at), at.z + (r.pos.z - at.z) / distance(r.pos, at))) }

    /// Somebody can stand there without being in the way of a door, a stall or those who walk by.
    func isRoom(_ p: Vec2) -> Bool { !mesh.blocked(p.x, p.z) && crowd.isRoom(p) }

    /// On the few steps before a house door, where those who live there go in and out.
    func isBeforeDoor(_ p: Vec2) -> Bool {
        physics.homesNear(p).contains { h in
            let q = localPoint(h.plan, p.x, p.z), ahead = q.z - h.plan.d / 2
            return ahead > -0.3 && ahead < 2.2 && abs(q.x - h.gate.x) < 0.8
        }
    }

    /// Free places in a loose half circle before him, the nearest row first. The street through it stays open.
    func places(_ at: Vec2, y: Double, heading: Double, _ companions: [Companion], most: Int) -> [Vec2] {
        var list: [Vec2] = []
        for (row, far) in [2.35, 3.35, 4.35, 5.3].enumerated() {
            let wide = 1.28, n = Int((2 * wide * far / 1.08).rounded(.down))
            // From the middle to both ends, so that few of them are not at one end.
            for k in (0...n).sorted(by: { abs($0 * 2 - n) < abs($1 * 2 - n) }) where list.count < most {
                let shift = 0.13 * sin(Double(k * 7 + row * 3)), a = heading - wide + 2 * wide * (Double(k) + (row % 2 == 0 ? 0 : 0.5)) / Double(max(1, n)), d = far + shift
                let p = Vec2(at.x + sin(a) * d, at.z - cos(a) * d)
                guard isRoom(p), !isBeforeDoor(p), isRoom(Vec2(p.x + 0.17, p.z)), isRoom(Vec2(p.x - 0.17, p.z)), isRoom(Vec2(p.x, p.z + 0.17)), isRoom(Vec2(p.x, p.z - 0.17)), abs(crowd.ground(p) - y) < 0.5, physics.clearLine(p, at), !list.contains(where: { distance($0, p) < 0.92 }),
                      !companions.contains(where: { distance($0.pos, p) < $0.radius + 0.5 }) else { continue }
                crowd.around(p, 0.85, except: nil, into: &nearby)
                if nearby.contains(where: { !isFree($0, hour: nil) && $0.speed < 0.1 }) { continue }
                list.append(p)
            }
        }
        return list
    }

    /// The directions from him in which `most` people have room for bread, from his left to his right: beside each other in a bow, each
    /// with an arm's length to the next.
    func table(_ at: Vec2, y: Double, heading: Double, _ others: [Companion], _ most: Int) -> [Double] {
        func isOpen(_ a: Double) -> Bool {
            let p = Vec2(at.x + sin(heading + a) * 1.12, at.z - cos(heading + a) * 1.12)
            guard !mesh.blocked(p.x, p.z), abs(crowd.ground(p) - y) < 0.25, physics.clearLine(p, at), !others.contains(where: { distance($0.pos, p) < $0.radius + 0.4 }) else { return false }
            crowd.around(p, 0.62, except: nil, into: &nearby)
            return !nearby.contains { !isFree($0, hour: nil) && !crowd.guests.contains($0.id) && $0.speed < 0.1 }
        }
        var list: [Double] = []
        for wanted in most == 1 ? [0] : most == 2 ? [0.42, -0.42] : most == 3 ? [0, 0.84, -0.84] : [0.42, -0.42, 1.26, -1.26] {
            for off in [0, 0.14, -0.14, 0.28, -0.28, 0.42, -0.42] where !list.contains(where: { abs($0 - wanted - off) < 0.8 }) && isOpen(wanted + off) { list.append(wanted + off); break }
        }
        return list.sorted()
    }
    /// Where he stands in that direction. Whoever is bent has his head farther forward than his feet.
    func seat(at: Vec2, _ yaw: Double, _ r: Resident) -> Vec2 {
        let far = [.bent, .bowed].contains(Manner.fitting(r)) ? 1.2 : 1.08
        return Vec2(at.x + sin(yaw) * far, at.z - cos(yaw) * far)
    }
    /// A step from him is as near as anybody comes for the bread.
    private static let polite = 0.92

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
        (g.why, g.walked, g.does) = (.road, 0, .idle)
        trail.note(hero.pos)
        g.become(.following)
    }

    /// He goes back to where he was. Whoever only stopped for the bread on the way with him goes on with him, unless it is `forGood`.
    func release(_ g: Guest, after wait: Double = 0, forGood: Bool = false) {
        guard g.phase != .leaving else { return }
        if g.why == .lesson, g.phase == .coming { free.append(g.place) }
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
        (r.seat, r.bow, r.gesture, r.piece, r.takes, r.bites) = (0, 0, .idle, 0, 0, 0)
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
                    (g.points, g.isShut) = (found.points, false)
                    // He went on while he looked.
                    if g.phase == .following, !g.comesUp, !mesh.blocked(g.r.pos.x, g.r.pos.z) { g.points.removeFirst() }
                    // Nobody goes round half the village to hear him.
                    if g.phase == .coming, zip(g.points, g.points.dropFirst()).reduce(0, { $0 + distance($1.0, $1.1) }) > (g.why == .bread ? 14 : 36) { g.isLost = true }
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
                // Not in the moment in which he steps behind a corner, for the picture moves too.
                g.unseen = !g.isOver && g.age > g.wait && isUnseen(r.pos) && isUnseen(g.post) ? g.unseen + dt : 0
                if g.isOver { finish(g, here: true) } else if g.unseen > 0.5 { finish(g); g.isOver = true }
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
        eat(g, dt)
    }

    /// Three bites, one after the other. The bread grows less only while it is at his mouth.
    private static let bites = 3.0, bite = (rise: 0.6, stay: 0.5, rest: 1.3)
    private func eat(_ g: Guest, _ dt: Double) {
        let r = g.r
        if let at = g.takesAt { (r.takesAt, g.takes, g.takesAt) = (at, min(1, g.takes + dt / 0.6), nil) } else { g.takes = max(0, g.takes - dt / 0.7) }
        if g.bread > 0, g.takes == 0 {
            g.eats += dt
            let b = Self.bite, one = 2 * b.rise + b.stay + b.rest, t = g.eats < 0 ? one : g.eats.truncatingRemainder(dividingBy: one)
            r.bites = clamp(min(t / b.rise, (2 * b.rise + b.stay - t) / b.rise))
            if t > b.rise, t < b.rise + b.stay { g.bread = max(0, g.bread - g.whole * dt / (b.stay * Self.bites)) }
            if g.bread < 0.03 * g.whole { g.bread = 0 }
        } else { r.bites = max(0, r.bites - dt / Self.bite.rise) }
        (r.takes, r.piece) = (g.takes, g.bread)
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

    /// Whoever touches a wall or a crate takes a step away from it first.
    private func freed(_ p: Vec2) -> Vec2 {
        guard mesh.blocked(p.x, p.z) else { return p }
        for d in [0.08, 0.16, 0.3, 0.5] {
            for k in 0..<12 {
                let a = Double(k) * .pi / 6, q = Vec2(p.x + sin(a) * d, p.z - cos(a) * d)
                if !mesh.blocked(q.x, q.z), physics.clearLine(p, q) { return q }
            }
        }
        return p
    }

    /// The way to a place: straight on, or around the houses.
    private func lead(_ g: Guest, to q: Vec2) {
        g.stuck = 0
        let from = freed(g.r.pos), street = g.isShut ? mesh : among(from)
        if distance(from, q) < 16, street.canWalk(from, q) { (g.points, g.search) = ([from, q], nil) } else { (g.points, g.search) = ([], FootpathSearch(street, from: from, to: q, budget: WalkLimits.nodes)) }
    }

    private func pace(_ r: Resident, _ wanted: Double, _ share: Double = 0.92) -> Double { min(wanted, crowd.hasMass ? Manner.fitting(r).fastest * share : wanted) }

    private func come(_ g: Guest, _ dt: Double) {
        let r = g.r
        if r.attention > 1.2 || g.search != nil { stand(g, facing: hero.pos, dt); return }
        if g.isLost { release(g); return }
        let far = distance(r.pos, g.place), isBread = g.why == .bread
        // For the bread he stands within an arm's length before him, but not in the arm of another.
        func isFit() -> Bool {
            let d = distance(r.pos, hero.pos)
            guard isBread else { return isRoom(r.pos) && d > 1.9 }
            return d > 0.9 && d < 1.38 && abs(turnBetween(hero.heading, heading(from: hero.pos, to: r.pos))) < 1.5 && !guests.contains { $0 !== g && $0.phase != .asked && distance($0.r.pos, r.pos) < (g.stuck > 1 ? 0.58 : 0.72) }
        }
        if far < 0.05 || far < 0.13 && isRoom(r.pos) || (far < 0.6 || isBread) && g.stuck > 0.6 && isFit() { g.place = r.pos; g.become(.staying); return }
        // The others have eaten by then.
        if isBread, g.age > 13 { release(g); return }
        if g.points.isEmpty { lead(g, to: g.place); return }
        walk(g, pace(r, max(1.18, r.pace)), dt)
        if g.stuck > (isBread ? 1.4 : 2.4) {
            g.tries += 1
            // Somebody else stands in the way: his place is here, or beside them, or nowhere.
            if far < 2.2, isFit() { g.place = r.pos; g.become(.staying) } else if g.tries > 3 { release(g) } else {
                if isBread, let q = beside(r) { g.place = q }
                lead(g, to: g.place)
            }
        }
    }
    /// A place for the bread that nobody has and nobody goes to, the nearest to him.
    private func beside(_ r: Resident) -> Vec2? {
        let own = heading(from: hero.pos, to: r.pos)
        for a in [0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.3, -1.3] where abs(turnBetween(hero.heading, own + a)) < 1.5 {
            let q = seat(at: hero.pos, own + a, r)
            if !mesh.blocked(q.x, q.z), physics.clearLine(q, hero.pos), !guests.contains(where: { $0.r !== r && $0.why == .bread && min(distance($0.place, q), distance($0.r.pos, q)) < 0.8 }), !isHeld(q, r.pos) { return q }
        }
        return nil
    }

    /// True when he is there.
    private func leave(_ g: Guest, _ dt: Double) -> Bool {
        let r = g.r
        if g.age < g.wait || r.seat > 0 || r.attention > 1.2 || g.search != nil { stand(g, facing: g.age < g.wait ? hero.pos : nil, dt); return false }
        // Whoever was on his way takes it up again where he meets it, as soon as his hands are empty.
        if g.wasGoing, g.bread == 0, r.speed > 0.3, distance(r.pos, g.post) < 4, crowd.goesOn(r, from: r.pos) { return true }
        if distance(r.pos, g.post) < 0.1 {
            r.speed = 0
            turn(r, to: g.heading, dt)
            return g.bread == 0 && abs(turnBetween(r.heading, g.heading)) < 0.12
        }
        // Without a way he stays there until nobody looks.
        if g.isLost { stand(g, facing: nil, dt); return false }
        if g.points.isEmpty { lead(g, to: g.post); return false }
        walk(g, pace(r, max(1.1, r.pace)), dt)
        if g.stuck > 2.6 { g.tries += 1; if g.tries > 1, g.bread == 0, distance(r.pos, g.post) < 1.6, crowd.goesOn(r, from: r.pos) { return true }; lead(g, to: g.post) }
        return false
    }

    private func follow(_ g: Guest, _ row: Int, _ dt: Double) {
        let r = g.r, gap = distance(r.pos, hero.pos)
        if r.attention > 1.2 || r.seat > 0 { stand(g, facing: hero.pos, dt); return }
        if g.isLost { (g.isLost, g.isShut, g.hasCome, g.goesRound, g.round) = (false, false, g.comesUp, false, 1.8) }
        // While he stands there they come up to him, also around a corner.
        if !g.hasCome, stood > 0.45, gap > 2.4 + 0.7 * Double(row), hero.isAround {
            if !g.comesUp { (g.comesUp, g.goesRound, g.points, g.stuck, g.tries) = (true, false, [], 0, 0) }
            if g.search == nil, g.points.isEmpty || g.stuck > 2.4 {
                g.tries += 1
                if g.tries < 4, let q = place(near: r.pos) { lead(g, to: q) } else { g.hasCome = true }
            }
            if g.points.isEmpty || g.search != nil { stand(g, facing: hero.pos, dt) } else { walk(g, pace(r, max(1.18, r.pace, 0.55 * gap), 0.95), dt) }
            return
        }
        // He waits when he stops or goes where nobody can follow, out of the way of doors and of those who walk by.
        if stood > 0.45 || !hero.isAround {
            if g.rest == nil { (g.rest, g.hasCome, g.goesRound, g.search, g.stuck) = (rest(near: r.pos), true, false, nil, 0) }
            if let p = g.rest, distance(p, r.pos) > 0.25, g.stuck < 2 { g.points = [p]; walk(g, pace(r, 1), dt) } else { stand(g, facing: hero.pos, dt) }
            return
        }
        if g.rest != nil || g.comesUp || g.hasCome { (g.rest, g.stuck, g.look, g.round, g.comesUp, g.hasCome, g.points, g.search) = (nil, 0, 0, 0, false, false, [], nil) }
        (g.look, g.round) = (g.look - dt, g.round - dt)
        if g.goesRound, g.points.count == 1, distance(g.points[0], r.pos) < 0.4 { g.points = [] }
        if g.look <= 0 || g.points.isEmpty { g.look = 0.2; aim(g, row) }
        // His pace, and faster the farther he has fallen behind.
        let late = g.side == 0 ? gap - Self.behind(row) : (g.points.first.map { distance($0, r.pos) } ?? 0) - 0.2
        if g.points.isEmpty || late < 0.1 && hero.pace < 0.3 { stand(g, facing: hero.pos, dt); return }
        // Of two on the same way the one in front goes first, or both would be in each other's way.
        let way = g.points[0], isSecond = guests.contains { o in
            o !== g && o.phase == .following && distance(o.r.pos, r.pos) < 0.95 && distance(o.r.pos, way) < distance(r.pos, way) - 0.03 && distance(o.r.pos, hero.pos) < gap
        }
        walk(g, pace(r, g.isAhead ? max(0.9, 0.7 * hero.pace) : isSecond ? 0.6 * hero.pace : clamp(hero.pace * 0.95 + late * 0.7, 0.55, 2.35), 0.95), dt)
    }

    /// Where he goes next. Two walk beside him, where the player sees them, as long as the street has room there; the others go in his steps.
    private func aim(_ g: Guest, _ row: Int) {
        look(around: g)
        let r = g.r, at = freed(r.pos), way = Vec2(sin(hero.heading), -cos(hero.heading)), x = r.pos.x - hero.pos.x, z = r.pos.z - hero.pos.z, along = x * way.x + z * way.z
        let off = z * way.x - x * way.z
        g.isAhead = false
        if along > 0.35, along < 5, hero.pace > 0.3 {
            for side in off < 0 ? [-1.0, 1] : [1.0, -1] {
                let to = Vec2(hero.pos.x - way.z * Self.apart * side + way.x * (along + 0.7), hero.pos.z + way.x * Self.apart * side + way.z * (along + 0.7))
                if isOpen(at, to) { (g.side, g.points, g.isAhead, g.goesRound, g.search, g.isShut) = (0, [to], true, false, nil, false); return }
            }
        }
        // On the side where he is.
        let first = g.side != 0 && off * g.side > -0.4 ? g.side : off < 0 ? -1.0 : 1
        for side in row > 1 || distance(r.pos, hero.pos) > 5 || g.stuck > 0.7 ? [] : [first, -first] where !guests.contains(where: { $0 !== g && $0.phase == .following && $0.side == side }) {
            // A little ahead of that place, for he goes on meanwhile.
            let q = Vec2(hero.pos.x - way.z * Self.apart * side, hero.pos.z + way.x * Self.apart * side), ahead = hero.pace * 0.45 + 0.05, to = Vec2(q.x + way.x * ahead, q.z + way.z * ahead)
            guard mesh.canWalk(hero.pos, q), isOpen(q, Vec2(to.x + way.x * 1.2, to.z + way.z * 1.2)), isOpen(at, to) else { continue }
            (g.side, g.points, g.goesRound, g.search, g.isShut) = (side, [to], false, nil, false)
            return
        }
        g.side = 0
        // He goes on meanwhile, and so the place is a little nearer to him.
        let back = max(0.9, Self.behind(row) - 0.4 * hero.pace), side = row % 2 == 0 ? 0.6 : -0.6
        guard let spot = trail.behind(back) else { g.points = []; return }
        let beside = Vec2(spot.at.x - spot.way.z * side, spot.at.z + spot.way.x * side)
        if g.stuck < 0.6, let q = [beside, spot.at].first(where: { isOpen(at, $0) }) { (g.points, g.goesRound, g.search, g.isShut) = ([q], false, nil, false); return }
        // Something or somebody is in between: he looks for a way round, and goes on meanwhile.
        g.goesRound = true
        guard g.search == nil, g.round <= 0 || g.round < 0.8 && (g.stuck > 0.6 || g.points.isEmpty) else { return }
        let street = among(at), end = max(trail.first, trail.last - Int(back / HeroTrail.step))
        guard let k = stride(from: end, through: max(trail.first, end - 60), by: -1).first(where: { !street.blocked(trail[$0].x, trail[$0].z) }) else { return }
        (g.round, g.stuck) = (0.8, 0)
        g.search = FootpathSearch(g.isShut ? mesh : street, from: at, to: trail[k], budget: 1500)
    }

    /// Whoever stands within reach of him.
    private func look(around g: Guest) {
        crowd.around(g.r.pos, 4.5, except: g.r, into: &nearby)
        still.removeAll(keepingCapacity: true)
        for o in nearby where o.speed < 0.2 && !guests.contains(where: { $0.r === o && $0.phase == .following }) { still.append(o.pos) }
        for c in others where distance(c.pos, g.r.pos) < 4.5 { still.append(c.pos) }
    }

    /// Nothing and nobody is in the way.
    private func isOpen(_ a: Vec2, _ b: Vec2) -> Bool {
        guard mesh.canWalk(a, b) else { return false }
        let x = b.x - a.x, z = b.z - a.z, l = max(1e-6, x * x + z * z)
        return !still.contains { p in
            let t = min(1, ((p.x - a.x) * x + (p.z - a.z) * z) / l)
            return t > 0 && hypot(p.x - a.x - x * t, p.z - a.z - z * t) < 0.5
        }
    }

    /// Metres that those who find no room beside him go behind him.
    private static func behind(_ row: Int) -> Double { 1.75 + 1.15 * Double(row / 2) + 0.35 * Double(row % 2) }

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
        let d = max(1e-6, distance(r.pos, q)), isLast = g.points.count == 1, speed = isLast && !g.goesRound ? min(pace, 0.3 + d * 1.7) : pace
        move(g, Vec2((q.x - r.pos.x) / d * speed, (q.z - r.pos.z) / d * speed), dt)
        // Whoever does not come nearer is stuck, also when his feet move, but not while he turns round.
        if g.phase == .following, abs(turnBetween(r.heading, heading(from: r.pos, to: q))) > 1.2 { return }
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
        // The faster he walks, the sooner he makes way.
        let range = max(1, 0.65 + 0.42 * r.speed)
        crowd.around(r.pos, range + 0.2, except: r, into: &nearby)
        for o in nearby where !(g.phase == .following && g.goesRound && o.speed < 0.05) { avoid(o.pos, range, 1.5) }
        for c in others where abs(c.pos.x - r.pos.x) < 1.6 && abs(c.pos.z - r.pos.z) < 1.6 { avoid(c.pos, c.radius + 0.6, 1.5) }
        avoid(hero.pos, g.why == .bread && g.phase == .coming ? 1.15 : 1.05, 2.1)
        // Not into a wall, only because somebody comes along on the other side.
        func isShut(_ w: Vec2) -> Bool { let l = max(1e-6, hypot(w.x, w.z)); return mesh.blocked(r.pos.x + w.x / l * 0.32, r.pos.z + w.z / l * 0.32) }
        if v != want, isShut(v), !isShut(want) { v = want }
        let l = hypot(v.x, v.z)
        go(g, along: l > 1e-6 ? Vec2(v.x / l, v.z / l) : Vec2(sin(r.heading), -cos(r.heading)), min(l, max(wanted, 0.6)), dt)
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
        let gap = g.stuck > (g.phase == .following ? 0.35 : 2) ? 0.44 : g.phase == .following ? 0.52 : 0.6
        func isShut(_ p: Vec2, _ q: Vec2, _ range: Double) -> Bool { let d = distance(p, q); return d < range && d < distance(r.pos, q) }
        /// Somebody in whom he would stand there.
        func other(_ p: Vec2) -> Vec2? {
            if let o = nearby.first(where: { isShut(p, $0.pos, gap) }) { return o.pos }
            if isShut(p, hero.pos, g.why == .bread && g.phase == .coming ? Self.polite : 0.6) { return hero.pos }
            return others.first { isShut(p, $0.pos, $0.radius + gap - 0.33) }?.pos
        }
        if let q = other(p) {
            // Along beside him, as far as his feet were not leading straight into him.
            let l = max(0.05, distance(r.pos, q)), n = Vec2((r.pos.x - q.x) / l, (r.pos.z - q.z) / l), into = min(0, (p.x - r.pos.x) * n.x + (p.z - r.pos.z) * n.z)
            let past = Vec2(p.x - n.x * into, p.z - n.z * into)
            p = isWall(past) || other(past) != nil ? r.pos : past
        }
        let h = crowd.ground(p)
        if abs(h - r.y) > 0.3 || h < 0.05 { p = r.pos }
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
