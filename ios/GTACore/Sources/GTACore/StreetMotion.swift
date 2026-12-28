// How the people of the street walk, wait, step aside and turn: port of src/street-motion.ts.
import Foundation

/// Another body in the street: an animal, a companion, Simão.
public struct Companion: Sendable {
    public var pos: Vec2
    public var radius: Double
    public init(pos: Vec2, radius: Double = 0.35) { self.pos = pos; self.radius = radius }
}

private func angle(_ x: Double) -> Double { atan2(sin(x), cos(x)) }
private func range(_ a: Vec2, _ b: Vec2) -> Double { squared(a, b).squareRoot() }
// The swept tests of a detour match the contact test of each step. Even a centimetre of difference could choose a
// path that the person cannot walk.
private let heroGap = 0.79 * 0.79, personGap = 0.745 * 0.745, viewGap = 0.62 * 0.62
private func otherGap(_ c: Companion) -> Double { residentRadius + c.radius + 0.055 }
private func remainder(_ a: Double, _ b: Double) -> Double { a.truncatingRemainder(dividingBy: b) }

/// On a short yield, step back if going forwards would turn the chest more than about 55°.
private func backstep(_ r: Resident, _ q: Vec2, _ yaw: Double) -> Bool { squared(r.pos, q) < 1.44 * 1.44 && cos(yaw - r.heading) < 0.58 }

private func pause(_ r: Resident, _ index: Int) -> Double {
    if r.purpose == .labour { return 5.5 + remainder(r.phase * 3 + Double(index) * 2.7 + r.time * 0.21, 7) }
    if index == 0 {
        if r.partner != nil { return 7.2 + remainder(r.phase + r.time * 0.33, 6.8) }
        if r.purpose == .shopper { return 3.3 + remainder(r.phase + r.time * 0.25, 4.1) }
        if r.purpose == .shore { return 2.3 + remainder(r.phase + r.time * 0.16, 3.7) }
    }
    if index > 0 && index < r.route.count - 1 { return remainder(r.phase + Double(index), 3) < 0.45 ? 0.84 : 0 }
    return 0.7 + remainder(r.phase + r.time * 0.17, 2.9)
}

/// The next stop of a closed loop.
private func following(_ r: Resident) -> Int { (r.next + r.direction + r.route.count) % r.route.count }

private func arrive(_ r: Resident) {
    if r.detour != nil {
        r.detour = nil
        r.retry = 0.28
        if r.speed == 0 || r.wait > 0 || r.route.count == 1 { r.wait = max(r.wait, 1.35) }
        return
    }
    if r.loop { r.next = following(r); return }
    r.wait = pause(r, r.next)
    if r.route.count == 1 { r.wait = 0; return }
    if r.next == 0 { r.direction = 1 }
    if r.next == r.route.count - 1 { r.direction = -1 }
    r.next += r.direction
}

/// The camera is only a line people prefer to keep clear. The hero and other bodies are physical on every path.
final class StreetMotion {
    private let space: StreetSpace
    private let bodies: StreetNeighbours
    private let people: [Resident]
    private let harbor: StreetPlan.Harbor?
    private var player = Vec2(0, 0)
    private var inLane = true
    private var last, ahead, eye: Vec2?
    private var friends: [Companion] = []
    private var near: [Resident] = [], touching: [Resident] = []
    private var others: [Companion] = []
    private var pace = 0.0
    /// From an easy walk, 0, to the haste of who is caught by the rain, 1.
    var hurry = 0.0
    /// Their bodies have a mass: nobody stands within one frame. Not in the web version.
    var hasMass = false
    /// Half of the strip before him that people leave free, and where they go. A rider needs more than a walker.
    private var strip = 0.93, aside = 1.13, isRidden = false

    init(_ space: StreetSpace, _ bodies: StreetNeighbours, _ people: [Resident], _ harbor: StreetPlan.Harbor?) {
        self.space = space; self.bodies = bodies; self.people = people; self.harbor = harbor
    }

    func frame(_ p: Vec2, _ dt: Double, _ companions: [Companion], eye camera: Vec2?, inLane: Bool, way: Vec2? = nil) {
        self.inLane = inLane; player = p; friends = companions
        eye = nil
        if inLane, let camera, squared(camera, p) < 81, squared(camera, p) > 0.65 * 0.65 { eye = camera }
        ahead = nil; pace = 0
        if inLane, let last, dt > 0 {
            let d = range(last, p)
            if d > 0.0005 && d < dt * 12 {
                pace = d / dt
                let k = min(1.75, 0.46 * pace) / d
                ahead = Vec2(p.x + (p.x - last.x) * k, p.z + (p.z - last.z) * k)
            }
        }
        (strip, aside, isRidden) = (0.93, 1.13, false)
        // Who rides is seen from afar, also when the street has stopped them.
        if inLane, let way { (ahead, strip, aside, isRidden) = (way, 1.24, 1.48, true) }
        last = inLane ? p : nil
        // A restored traveller or animal may already occupy an otherwise valid stop.
        if dt > 0 {
            if inLane { separate(p, heroRadius) }
            for other in companions { separate(other.pos, other.radius) }
        }
    }

    private func separate(_ body: Vec2, _ radius: Double) {
        let gap = radius + residentRadius
        bodies.collect(body, gap, into: &touching)
        for r in touching {
            if r.station != nil || r.deck || r.detour != nil || r.retry != 0 || r.attention != 0 { continue }
            proximity(r, planning: true)
            let d = range(body, r.pos), away = d != 0 ? heading(from: body, to: r.pos) : r.heading
            for delta in [0, 0.73, -0.73, 1.37, -1.37] {
                let offset = gap - d + 0.42
                let q = Vec2(r.pos.x + sin(away + delta) * offset, r.pos.z - cos(away + delta) * offset)
                if squared(q, body) < (gap + 0.07) * (gap + 0.07) || !safeSide(r, q) { continue }
                r.detour = .init(at: q)
                break
            }
            r.retry = 0.23
        }
    }

    /// A normal step covers at most 0.165 m. Only a new decision needs the wider search.
    private func proximity(_ r: Resident, planning: Bool) {
        bodies.collect(r.pos, planning ? 3.45 : 1.04, except: r, into: &near)
        others.removeAll(keepingCapacity: true)
        for other in friends {
            let span = (planning ? 3.08 : 0.62) + other.radius
            if abs(other.pos.x - r.pos.x) < span && squared(r.pos, other.pos) < span * span { others.append(other) }
        }
    }

    /// A restored save may start in contact. Separating motion is always allowed.
    private func collision(_ r: Resident, _ q: Vec2, hero: Vec2? = nil) -> Bool {
        let h = hero ?? player
        if inLane || h != player {
            let d = squared(q, h)
            if d < heroGap && d < squared(r.pos, h) { return true }
        }
        for a in near {
            let d = squared(q, a.pos)
            if d < personGap && d < squared(r.pos, a.pos) { return true }
        }
        for a in others {
            let radius = otherGap(a), d = squared(q, a.pos)
            if d < radius * radius && d < squared(r.pos, a.pos) { return true }
        }
        return false
    }

    private func nearest(_ r: Resident, _ target: Vec2) -> (at: Vec2, room: Double)? {
        let d = range(r.pos, target), look = min(1.47, d)
        if d < 0.05 { return nil }
        let me = r.pos
        let f = Vec2(me.x + (target.x - me.x) * look / d, me.z + (target.z - me.z) * look / d)
        var blocker: (at: Vec2, room: Double)?
        var closest = Double.infinity
        func check(_ p: Vec2, _ radius: Double) {
            let dist = squared(me, p)
            if dist > closest || dist > (look + radius) * (look + radius) { return }
            if (f.x - me.x) * (p.x - me.x) + (f.z - me.z) * (p.z - me.z) <= 0 { return }
            if segmentDistance2(p, me, f) >= radius * radius { return }
            closest = dist
            blocker = (p, radius)
        }
        // The inner lane of a road lies 97 cm from its centreline.
        if inLane { check(player, r.loop ? 0.86 : 0.98) }
        for p in near { check(p.pos, 0.85) }
        for p in others { check(p.pos, p.radius + 0.48) }
        return blocker
    }

    private func safeSide(_ r: Resident, _ q: Vec2, narrow: Bool = false, hero: Vec2? = nil) -> Bool {
        let h = hero ?? player, me = r.pos
        if collision(r, q, hero: hero) { return false }
        if r.loop ? !space.roadClear(me, q) || !space.roadClear(q, r.route[r.next]) : !space.clear(me, q) || !space.clear(q, r.route[r.next]) { return false }
        if (inLane || h != player) && segmentDistance2(h, me, q) < min(heroGap, squared(h, me)) { return false }
        if !narrow, let ahead, segmentDistance2(q, player, ahead) < (strip - 0.02) * (strip - 0.02) { return false }
        if let eye, segmentDistance2(q, player, eye) < 0.59 * 0.59 { return false }
        for p in near where segmentDistance2(p.pos, me, q) < personGap { return false }
        for p in others where segmentDistance2(p.pos, me, q) < min(squared(p.pos, me), otherGap(p) * otherGap(p)) { return false }
        return true
    }

    /// Only when a sidestep can free a continuous strip past this walker.
    func passage(_ r: Resident, _ p: Vec2, _ dx: Double, _ dz: Double) -> (q: Vec2, side: Double)? {
        let lateral = (r.pos.z - p.z) * dx - (r.pos.x - p.x) * dz
        // Room for one more stride and braking past the two shoulders.
        let end = Vec2(r.pos.x + dz * lateral + 1.4 * dx, r.pos.z - dx * lateral + 1.4 * dz)
        if !space.clear(p, end, vendor: true) { return nil }
        proximity(r, planning: true)
        for a in near where segmentDistance2(a.pos, p, end) < 0.69 * 0.69 { return nil }
        for a in others where segmentDistance2(a.pos, p, end) < otherGap(a) * otherGap(a) { return nil }
        let side = lateral < 0 ? -1.0 : 1.0
        for rest in [0.98, 0.83] { for sign in [side, -side] {
            let shift = sign * rest - lateral
            if abs(shift) > 1.24 { continue }
            for advance in [0.17, 0.47, 0.02] {
                let q = Vec2(r.pos.x + dx * advance - dz * shift, r.pos.z + dz * advance + dx * shift)
                if safeSide(r, q, narrow: true, hero: p) { return (q, sign > 0 ? -1 : 1) }
            }
        } }
        return nil
    }

    /// Out of the way of somebody who keeps walking against him from any side, also into the space beside a wall.
    func aside(_ r: Resident, _ p: Vec2, _ dx: Double, _ dz: Double) -> (q: Vec2, side: Double)? {
        proximity(r, planning: true)
        let lateral = (r.pos.z - p.z) * dx - (r.pos.x - p.x) * dz, near: Double = lateral < 0 ? -1 : 1
        let end = Vec2(p.x + 1.5 * dx, p.z + 1.5 * dz)
        for gap in [1.0, 0.76] { for side in [near, -near] { for far in [0.35, 0.6, 0.9] { for turn in [1.57, 1.05, 2.1, 0.6] {
            let ahead = far * cos(turn), out = far * sin(turn) * side
            let q = Vec2(r.pos.x + dx * ahead - dz * out, r.pos.z + dz * ahead + dx * out)
            if segmentDistance2(q, p, end) >= gap * gap, safeSide(r, q, narrow: true, hero: p) { return (q, -side) }
        } } } }
        // Walls on both sides: he goes ahead of him until there is room.
        for far in [1.4, 1.0, 0.7] { for turn in [0, 0.35 * near, -0.35 * near, 0.7 * near] {
            let ahead = far * cos(turn), out = far * sin(turn), q = Vec2(r.pos.x + dx * ahead - dz * out, r.pos.z + dz * ahead + dx * out)
            if safeSide(r, q, narrow: true, hero: p) { return (q, -near) }
        } }
        return nil
    }

    /// An occupied destination needs a pause, not a passing manoeuvre.
    private func stopBusy(_ target: Vec2) -> Bool {
        if inLane && squared(target, player) < 0.96 * 0.96 { return true }
        if let eye, segmentDistance2(target, player, eye) < viewGap { return true }
        for a in near where squared(target, a.pos) < 0.8 * 0.8 { return true }
        for a in others where squared(target, a.pos) < (0.44 + a.radius) * (0.44 + a.radius) { return true }
        return false
    }

    private func giveWay(_ r: Resident) {
        let hero = player
        var axis: Vec2?
        var fromFront = false
        if let front = ahead, segmentDistance2(r.pos, hero, front) < strip * strip,
           squared(r.pos, front) < squared(r.pos, hero) + squared(hero, front) {
            axis = front
            fromFront = true
        } else if let eye, !r.loop || r.wait > 0, segmentDistance2(r.pos, hero, eye) < viewGap {
            axis = eye
        }
        guard let axis else { return }
        let d = range(hero, axis)
        if d == 0 { return }
        let dx = (axis.x - hero.x) / d, dz = (axis.z - hero.z) / d
        let side = (r.pos.z - hero.z) * dx - (r.pos.x - hero.x) * dz
        // Someone crossing a stationary shot would otherwise keep stepping away and heading back.
        if !fromFront && r.route.count > 1 && r.wait == 0 {
            let target = r.route[r.next], to = (target.z - hero.z) * dx - (target.x - hero.x) * dz
            if side * to < 0 {
                turnBack(r)
                if r.detour != nil { return }
            }
        }
        if offer(r, dx, dz, side, fromFront) { return }
        if isRidden, fromFront {
            // In a crowd nobody finds that much room. The donkey and its rider are 95 cm wide from the middle to a shoulder that they brush.
            let wide = (strip, aside)
            (strip, aside) = (1.04, 1.10)
            defer { (strip, aside) = wide }
            if offer(r, dx, dz, side, fromFront) { return }
        }
        r.retry = 0.32
    }

    /// Looks for a place beside the strip along (dx, dz), and sends him there.
    private func offer(_ r: Resident, _ dx: Double, _ dz: Double, _ side: Double, _ fromFront: Bool) -> Bool {
        for more in isRidden ? [0, 0.4, 0.9] : [0] {
            for sign in side < 0 ? [-1.0, 1] : [1.0, -1] {
                let offset = sign * (aside + more) - side
                for forward in isRidden ? [0.12, 0.67, -0.46, 1.3, 2] : [0.12, 0.67, -0.46] {
                    let q = Vec2(r.pos.x - dz * offset + dx * forward, r.pos.z + dx * offset + dz * forward)
                    if !safeSide(r, q) { continue }
                    r.detour = .init(at: q)
                    // Someone just starting to yield can still choose which foot leads.
                    if fromFront && r.speed < 0.72 { r.detour!.backstep = backstep(r, q, heading(from: r.pos, to: q)) }
                    r.retry = 0.78
                    return true
                }
            }
        }
        return false
    }

    private func makeRoom(_ r: Resident, _ contact: StreetReaction) -> Bool {
        // Behind a counter or on a pier there is no room to sidestep. Never displace anyone by impulse.
        if r.station != nil || r.deck { return false }
        if let detour = r.detour, safeSide(r, detour.at) { return true }
        let dx = contact.dx, dz = contact.dz, side = contact.side
        let lateral = (r.pos.z - player.z) * dx - (r.pos.x - player.x) * dz
        func point(_ ahead: Double, _ shift: Double) -> Vec2 { Vec2(r.pos.x + dx * ahead - dz * shift, r.pos.z + dz * ahead + dx * shift) }
        for sign in [-side, side] {
            for ahead in [0.17, 0.52, 0.03] {
                let shift = sign * 0.99 - lateral
                if abs(shift) > 1.16 { continue }
                let target = point(ahead, shift)
                if !safeSide(r, target) { continue }
                r.detour = .init(at: target)
                r.retry = 0.58
                return true
            }
        }
        // In an aisle narrower than two arm spans, offer just their half of the passage.
        for offset in [0.63, 0.42, 0.30, shortStep, 0.16] {
            let shift = -side * offset
            let q = point(lateral * shift < 0 ? stepAhead : 0.045, shift)
            if (lateral + shift) * shift <= 0 || !safeSide(r, q, narrow: true) { continue }
            r.detour = .init(at: q)
            r.retry = 0.58
            return true
        }
        return false
    }

    /// Two people approaching head-on both keep to their right.
    private func pass(_ r: Resident, _ stop: Vec2, _ body: Vec2, _ room: Double) {
        let me = r.pos
        let d = range(me, stop), dx = (stop.x - me.x) / d, dz = (stop.z - me.z) / d
        let side = (body.z - me.z) * dx - (body.x - me.x) * dz
        let along = (body.x - me.x) * dx + (body.z - me.z) * dz
        let pick = side > 0.16 ? -1.0 : 1.0
        for dir in [pick, -pick] {
            let lateral = side + dir * (room + 0.28)
            for step in [0.34, 0.76, 0.04] {
                let advance = min(d, max(0.02, along * step))
                let q = Vec2(me.x + dx * advance - dz * lateral, me.z + dz * advance + dx * lateral)
                if safeSide(r, q) { r.detour = .init(at: q); return }
            }
        }
    }

    /// A side path can leave the old stop hidden behind a corner. Return by a short, inspected link.
    private func rejoin(_ r: Resident, _ previous: Vec2) -> Vec2? {
        let next = r.route[r.next], x = previous.x - next.x, z = previous.z - next.z
        let d = hypot(x, z)
        if d < 0.01 { return nil }
        let along = ((r.pos.x - next.x) * x + (r.pos.z - next.z) * z) / d
        proximity(r, planning: true)
        for offset in [0.76, 1.32, 0.24, -0.34] {
            let t = clamp((along + offset) / d)
            let q = Vec2(next.x + x * t, next.z + z * t), d2 = squared(r.pos, q)
            if d2 < 0.21 * 0.21 || d2 > 2.52 * 2.52 { continue }
            if safeSide(r, q) && space.clear(q, previous) { return q }
        }
        return nil
    }

    private func turnBack(_ r: Resident) {
        if r.loop {
            // Turning one of a pair back would split the party. Yield, check the shoulder and try again.
            if r.detour != nil && space.roadClear(r.pos, r.route[r.next]) { r.detour = nil }
            r.stuck = 0
            r.wait = 0.17 + r.phase * 0.062
            r.retry = 0.21
            return
        }
        let index = r.next - r.direction
        let previous = r.route.indices.contains(index) ? r.route[index] : nil
        let direct = previous.map { r.deck || space.clear(r.pos, $0) } ?? false
        let link = direct ? nil : previous.flatMap { rejoin(r, $0) }
        if direct || link != nil {
            r.next = index
            r.direction = -r.direction
            r.detour = link.map { .init(at: $0) }
        } else if r.detour != nil && space.clear(r.pos, r.route[r.next]) {
            // Resume only on a tested segment.
            r.detour = nil
        }
        // When two walkers have sidestepped into contact, make shoulder room first.
        if !r.deck && r.detour == nil {
            proximity(r, planning: true)
            let target = r.route[r.next]
            for p in near {
                if squared(p.pos, r.pos) > 0.88 * 0.88 || segmentDistance2(p.pos, r.pos, target) >= personGap { continue }
                let away = heading(from: p.pos, to: r.pos)
                for delta in [0, 0.76, -0.76, 1.26, -1.26] {
                    let q = Vec2(r.pos.x + sin(away + delta) * 0.58, r.pos.z - cos(away + delta) * 0.58)
                    if safeSide(r, q) { r.detour = .init(at: q); break }
                }
                if r.detour != nil { break }
            }
        }
        r.stuck = 0
        r.wait = 0.26 + r.phase * 0.086
        r.retry = 0.57
    }

    func update(_ r: Resident, _ dt: Double, distance2: Double) {
        // From above, keep the same range and detail, without the close interactions.
        let d2 = !inLane && distance2 < 100 ? 100 : distance2
        r.time += dt
        r.wait = max(0, r.wait - dt)
        r.attention = max(0, r.attention - dt)
        r.retry = max(0, r.retry - dt)
        r.heed = max(0, r.heed - dt)
        let focused = r.attention > 0 && d2 < 4.5 * 4.5, heeds = r.heed > 0 && d2 < 9 * 9
        let anchor = squared(r.pos, r.route[0]) < 0.22 * 0.22
        let guest = r.partner.map { people[$0] }
        var talking = false
        if let guest, anchor { talking = squared(guest.pos, guest.route[0]) < 0.25 * 0.25 && guest.attention <= 0 && guest.reaction == nil }
        let notice = focused ? nil : r.reaction
        let exchange = d2 < 3.6 * 3.6 ? notice : nil
        if let passing = r.passing {
            passing.elapsed += dt
            let asked = passing.requested, reach = asked ? 3.6 : 1.02
            if d2 > reach * reach || passing.elapsed > (asked ? brushEnd : brushYield) { r.passing = nil }
        }
        // They can finish a reply while walking back to their errand.
        var reaction = r.passing
        if let exchange, exchange.requested || exchange.elapsed < brushYield { reaction = exchange }
        let walker = r.route.count > 1 || squared(r.pos, r.route[0]) > 1e-8
        var yielding = false
        if let reaction {
            proximity(r, planning: reaction.motion == .pending)
            if reaction.motion == .pending { reaction.motion = makeRoom(r, reaction) ? .step : .wait }
            // At the end of a narrow sidestep the shoulders can still touch. If the next leg separates them, walk on.
            let mayLeave = !reaction.requested && (r.wait == 0 || !r.loop && r.partner == nil)
            if reaction.motion == .step && r.detour == nil && mayLeave && r.route.count > 1 && d2 < 0.87 * 0.87 {
                let x = player.x - r.pos.x, z = player.z - r.pos.z, target = r.route[r.next]
                if x * (target.x - r.pos.x) + z * (target.z - r.pos.z) < -0.02 {
                    r.wait = 0
                    reaction.motion = .resume
                }
            }
            yielding = reaction.motion == .wait || reaction.motion == .step && r.detour == nil
        } else if r.station == nil && !focused && !(heeds && r.detour == nil) && (r.detour != nil || walker && r.wait == 0 || d2 < 81) {
            // A stop of a through road is no destination. If the hero stands on it, aim at the next leg that can be seen.
            if r.loop && r.detour == nil && d2 < 9 && squared(player, r.route[r.next]) < 0.96 * 0.96 {
                let next = following(r)
                if space.roadClear(r.pos, r.route[next]) { r.next = next }
            }
            // Approach first and queue only in the final metre.
            let reach = r.route.count == 1 ? 2.55 : 1.09
            let arriving = squared(r.pos, r.route[r.next]) < reach * reach
            var viewRisk = false
            if let eye, !r.loop, r.speed > 0, d2 < 81 { viewRisk = segmentDistance2(r.pos, player, eye) < viewGap }
            let plan = r.retry == 0 || viewRisk
            proximity(r, planning: r.detour == nil && (plan || arriving))
            if !r.deck && r.detour == nil && plan && d2 < 81 { giveWay(r) }
            if r.detour == nil && walker && r.wait == 0 {
                let target = r.route[r.next]
                if arriving && !r.loop && stopBusy(target) {
                    yielding = true
                    if r.route.count > 1 {
                        r.stuck += dt
                        if r.stuck > 1.1 + r.phase * 0.16 { turnBack(r) }
                    }
                } else if (!arriving || r.loop) && !r.deck && r.retry == 0 {
                    if let other = nearest(r, target), r.loop || squared(other.at, target) >= 0.8 * 0.8 { pass(r, target, other.at, other.room) }
                    // Decisions are staggered by distance. Movement and collisions still run every step.
                    r.retry = (d2 < 18 * 18 ? 0.21 : d2 < 43 * 43 ? 0.33 : 0.49) + Double(r.id % 6) * 0.013
                }
            }
        }
        let walking = (!focused && !(heeds && r.detour == nil) || r.passing != nil) && !yielding && r.station == nil && (r.detour != nil || walker && r.wait == 0)
        let target = r.detour?.at ?? r.route[r.next]
        var face: Vec2?
        if (focused || exchange != nil || heeds && r.heedsHim) && !walking { face = player }
        else if walking || yielding { face = target }
        else if talking { face = guest!.pos }
        else if r.purpose == .labour { face = r.watch.map { Vec2(r.pos.x + $0.x - r.route[0].x, r.pos.z + $0.z - r.route[0].z) } }
        else if anchor { face = r.watch }
        if face == nil && r.wait > 0 && r.route.count > 2 && r.wait < 0.48 { face = target }
        var yaw = face.map { heading(from: r.pos, to: $0) } ?? r.heading
        if walking, let detour = r.detour, detour.backstep == nil, reaction?.motion == .step { r.detour!.backstep = backstep(r, target, yaw) }
        let retreat = walking && r.detour?.backstep == true
        if retreat { yaw += .pi }
        // At rest, the neck and shoulders take the first part of the turn.
        if !walking && exchange != nil { yaw -= clamp(angle(yaw - r.heading), -0.64, 0.64) }
        let before = r.heading
        if hasMass {
            // Nobody whirls round: the turn begins and ends softly, and takes about a second for a quarter of the circle.
            let left = angle(yaw - r.heading), most = notice != nil && !walking ? 1.72 : 2.5
            let goal = clamp(4 * left, -min(most, (9 * abs(left)).squareRoot()), min(most, (9 * abs(left)).squareRoot()))
            r.swing += clamp(goal - r.swing, -dt * 11, dt * 11)
            r.heading += clamp(r.swing * dt, min(0, left), max(0, left))
        } else {
            let turn = dt * (notice != nil && !walking ? 1.72 : 3.86)
            r.heading += clamp(angle(yaw - r.heading), -turn, turn)
        }
        let bearing = d2 < 3.6 * 3.6 ? angle(heading(from: r.pos, to: player) - r.heading) : .pi
        var look = 0.0
        if exchange != nil {
            look = abs(bearing) > 2.68 && abs(r.look) > 0.18 ? (r.look < 0 ? -1.06 : 1.06) : clamp(bearing, -1.06, 1.06)
        } else if notice?.spoken == true { look = 0 }
        else if focused || heeds && r.heedsHim || abs(bearing) < 1.26 && !talking { look = clamp(bearing, -0.76, 0.76) }
        else if r.wait > 0 || r.station != nil { look = 0.23 * sin(r.phase + r.time * 0.79) }
        // A glance trails the passer-by briefly. The combined turn is bounded in world space.
        var ease = 6.0
        if let notice, notice.spoken, exchange == nil, notice.elapsed < brushYield { ease = 1.35 }
        let track = (look - r.look) * (1 - exp(-dt * ease))
        let swivel = r.heading - before, limit = dt * 4.15
        r.look += clamp(track, -limit - swivel, limit - swivel)

        if walking {
            advance(r, dt, target: target, yaw: yaw, retreat: retreat, requested: reaction?.requested == true, d2: d2)
        } else if hasMass, r.speed > 0.12, r.route.count > 1, !r.deck {
            coast(r, dt)
        } else {
            r.speed = 0
        }
        // First he turns, then he inclines his head, and he looks up again before he goes on.
        let isTurned = !r.heedsHim || abs(angle(heading(from: r.pos, to: player) - r.heading)) < 0.5
        r.bow = heeds && !walking && isTurned && r.heed > 0.8 ? r.reverence : 0
        r.gesture = heeds && !focused && !walking && exchange == nil ? .idle
            : gesture(r, focused: focused, answering: exchange != nil || notice?.spoken == true, talking: talking, walking: walking, anchor: anchor, guest: guest)
    }

    /// The last step of somebody who stops, if the way is free.
    private func coast(_ r: Resident, _ dt: Double) {
        r.speed = max(0, r.speed - 2.3 * dt)
        let way = r.speed * dt, q = Vec2(r.pos.x + sin(r.heading) * way, r.pos.z - cos(r.heading) * way)
        guard way > 0, !collision(r, q), !space.blocked(q, q, vendor: true), space.clear(r.pos, q) else { r.speed = 0; return }
        bodies.move(r, to: q)
        r.y = space.height(r.pos)
        r.stride += way * (.pi * 2) / (1.03 * r.height / 1.73)
    }

    private func advance(_ r: Resident, _ dt: Double, target: Vec2, yaw: Double, retreat: Bool, requested: Bool, d2: Double) {
        let d = range(r.pos, target)
        var pace = min(max(r.pace, 1.7), r.pace * (1 + 0.55 * hurry))
        if requested { pace = 1.26 }
        else if retreat { pace = d < 0.27 ? 0.79 : 1.26 }
        else if r.detour != nil && self.pace > 1 && d2 < 1.9 * 1.9 { pace = 1.57 }
        let desired = (r.loop && r.detour == nil ? pace : min(pace, (5.6 * d).squareRoot())) * max(0, cos(yaw - r.heading))
        r.speed += hasMass ? clamp(desired - r.speed, -dt * 3.2, dt * 1.7) : clamp(desired - r.speed, -dt * 6, dt * 3.55)
        let distance = min(d, r.speed * dt)
        if d < 0.0001 {
            r.speed = 0
            arrive(r)
        } else if distance > 0.00001 {
            let q = distance == d ? target : Vec2(r.pos.x + (target.x - r.pos.x) * distance / d, r.pos.z + (target.z - r.pos.z) * distance / d)
            if collision(r, q) {
                r.speed = 0
                r.stuck += dt
                if r.stuck > 0.67 + remainder(r.phase, 1.12) { turnBack(r) }
            } else {
                bodies.move(r, to: q)
                r.stuck = 0
                r.stride += (retreat ? -distance : distance) * (.pi * 2) / (1.03 * r.height / 1.73)
                r.y = r.deck ? harbor!.deckHeight(r.pos.x, r.pos.z)! : space.height(r.pos)
                if distance == d { arrive(r) }
            }
        }
    }

    private func gesture(_ r: Resident, focused: Bool, answering: Bool, talking: Bool, walking: Bool, anchor: Bool, guest: Resident?) -> Gesture {
        if focused { return .greet }
        if answering { return .pardon }
        if r.station != nil { return remainder(r.time + r.phase, 6) < 3.8 ? .work : .serve }
        if let guest, talking, !walking {
            let phase = r.phase + guest.phase
            let turn = Int(((r.time + guest.time) * (0.23 + phase * 0.014) + phase).rounded(.down))
            let speaker = turn % 5 != 4 && turn % 2 == (r.id > guest.id ? 1 : 0)
            return speaker ? (r.model < 4 ? .greet : .serve) : .idle
        }
        if !walking && r.purpose == .labour { return r.isLow ? .tend : remainder(r.time + r.phase, 9) < 6.6 ? .work : .idle }
        if !walking && r.purpose == .shore && remainder(r.time + r.phase, 6) < 2.3 { return .work }
        if !walking && anchor && r.purpose == .shopper && remainder(r.time + r.phase, 5) < 1.5 { return .serve }
        return .idle
    }
}
