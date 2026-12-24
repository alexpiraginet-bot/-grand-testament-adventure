// Sends him out from many places in many directions with the stick held forward, as a player does who wants to see how far the
// world goes, and writes down each place where something held him and what it was. Whatever stops him has to be there to see.
import Foundation
@testable import GTACore

struct WalkedRay: Encodable {
    struct Stop: Encodable { let x, z, seconds: Double; let cause: String }
    let from: [Double], heading: Double
    var way: [[Double]] = [], stops: [Stop] = []
    /// Metres in a straight line from where he began.
    var length = 0.0
    /// He could not get on at all, in no direction that he tried.
    var isTrapped = false
}

final class WalkedRays {
    let game: GameSimulation
    init(_ game: GameSimulation) { self.game = game }

    func put(_ p: Vec2, _ heading: Double) {
        game.hero.pos = p
        game.hero.heading = heading
        game.yaw = heading
        game.settle()
    }

    /// Runs `seconds` of the game towards `heading`. When something holds him he goes around it, to one hand and then to the other.
    func walk(from p: Vec2, _ heading: Double, seconds: Double, dt: Double = 1.0 / 30) -> WalkedRay {
        let g = game
        put(p, heading)
        var ray = WalkedRay(from: [p.x, p.z], heading: heading), clock = 0.0, mark = g.hero.pos, marked = 0.0
        var turn = 0.0, until = 0.0, tries = 0, side = 1.0, best = 0.0, doubt = false
        ray.way = [[p.x, p.z]]
        while clock < seconds {
            clock += dt
            if clock > until { turn = 0 }
            g.yaw = heading + turn
            var input = GameInput()
            (input.moveY, input.run) = (1, true)
            g.update(dt, input, now: 1)
            let along = (g.hero.pos.x - p.x) * sin(heading) - (g.hero.pos.z - p.z) * cos(heading)
            if along > best + 1.5 { (best, tries) = (along, 0) }
            guard clock - marked >= 0.6 else { continue }
            if distance(mark, g.hero.pos) < 0.18 {
                let cause = turn == 0 || tries > 6 ? cause(at: g.hero.pos, heading + turn) : ""
                // While he turns round he also stands for a moment. Only when nothing is there and he still does not get on is it a wall.
                if cause == "nada", !doubt { (doubt, marked) = (true, clock); continue }
                if !cause.isEmpty { ray.stops.append(.init(x: g.hero.pos.x, z: g.hero.pos.z, seconds: clock, cause: cause)) }
                if tries >= 14 { ray.isTrapped = true; break }
                // Wider each time, first to one hand and then to the other.
                side = tries % 2 == 0 ? side : -side
                turn = side * min(2.6, 0.8 + 0.28 * Double(tries))
                until = clock + 1.4 + 0.35 * Double(tries)
                tries += 1
            }
            (mark, marked, doubt) = (g.hero.pos, clock, false)
            ray.way.append([g.hero.pos.x, g.hero.pos.z])
        }
        ray.length = distance(p, g.hero.pos)
        return ray
    }

    /// Squares, piers, points of the roads and of the open country, up to the edge. In a town a minute is enough to leave it.
    func origins() -> [(Vec2, Double)] {
        guard let galilee = game.world.galilee else { return [] }
        let half = game.world.terrain.extent / 2, free: (Vec2) -> Bool = { [game] in game.canStand($0) && game.world.floor($0.x, $0.z) > 0.1 }
        /// The nearest place around a point where he can stand.
        func near(_ p: Vec2) -> Vec2? {
            for r in stride(from: 0.0, to: 40, by: 2) { for k in 0..<8 { let q = step(p, r, Double(k) * .pi / 4); if free(q) { return q } } }
            return nil
        }
        var list: [(Vec2, Double)] = [Vec2(0, 60)].compactMap(near).map { ($0, 70) }
        list += galilee.towns.compactMap { near($0.site.square) }.map { ($0, 70) }
        list += PortSite.all.compactMap { near($0.at) }.map { ($0, 50) }
        for r in galilee.roads {
            var gone = 0.0, next = 1300.0
            for (a, b) in zip(r.points, r.points.dropFirst()) {
                gone += distance(a, b)
                if gone > next, let q = near(b) { list.append((q, 60)); next += 4200 }
            }
        }
        // The region around the lake every 4.3 km, the land beyond it every 6 km, and along each edge that is or was one.
        let old = 15_360.0
        for (h, step) in half > old ? [(old, 4300.0), (half, 6000)] : [(old, 4300)] {
            for x in stride(from: -h + 700, through: h - 700, by: step) {
                for z in stride(from: -h + 700, through: h - 700, by: step) {
                    let out = max(abs(x), abs(z))
                    if out > (h > old ? old : 1600), let q = near(Vec2(x, z)) { list.append((q, 60)) }
                }
            }
            for k in stride(from: -0.9, through: 0.9, by: 0.3) {
                for p in [Vec2(k * h, h - 140), Vec2(k * h, 140 - h), Vec2(h - 140, k * h), Vec2(140 - h, k * h)] { if let q = near(p) { list.append((q, 60)) } }
            }
        }
        return list
    }

    /// From the pier of the village over the lake, under sail where the water is deep, until something holds the boat.
    func sail(_ heading: Double, seconds: Double) -> WalkedRay? {
        let g = game
        guard let ride = g.ride else { return nil }
        ride.secure()
        put(Vec2(ride.spot.x, ride.spot.z), 0)
        guard ride.takeHelm() else { return nil }
        let pilot = ride.pilot, dt = 1.0 / 30
        var clock = 0.0, ray = WalkedRay(from: [pilot.x, pilot.z], heading: heading), mark = pilot.pos, marked = 0.0
        while clock < seconds, ride.isActive {
            clock += dt
            var input = GameInput()
            if pilot.phase == .free {
                let turn = turnBetween(pilot.heading, heading)
                input.moveX = clamp(turn * 1.6, -1, 1)
                input.moveY = 1
                input.run = true
                if abs(turn) < 0.2, !pilot.canvas, pilot.canHoist { _ = pilot.toggleSail() }
                if abs(input.moveX) < 0.08 { input.moveX = 0 }
            }
            g.update(dt, input, now: 1)
            if clock - marked < 6 { continue }
            ray.way.append([pilot.x, pilot.z])
            if pilot.phase == .free, distance(mark, pilot.pos) < 1 {
                var hits: [LakeChart.Contact] = []
                _ = pilot.chart.margin(pilot.x, pilot.z, &hits)
                hits.removeAll { $0.margin > 2 }
                let cause = pilot.chart.atLimit(pilot.x, pilot.z) ? "borda do lago" : hits.contains(where: \.traffic) ? "barcos" : hits.isEmpty ? "nada" : "águas rasas"
                ray.stops.append(.init(x: pilot.x, z: pilot.z, seconds: clock, cause: cause))
                break
            }
            (mark, marked) = (pilot.pos, clock)
        }
        ray.length = distance(Vec2(ray.from[0], ray.from[1]), pilot.pos)
        ride.secure()
        return ray
    }

    /// Everything that stands in his way within a hand's breadth.
    func cause(at p: Vec2, _ heading: Double) -> String {
        let g = game, world = g.world, y = g.motion.y
        for d in [0.03, 0.08, 0.16, 0.3] {
            for side in [0.0, 0.35, -0.35] {
                let q = Vec2(p.x + sin(heading + side) * d, p.z - cos(heading + side) * d)
                if !world.terrain.inside(q.x, q.z, margin: GameSimulation.margin) { return "borda" }
                if g.ride?.blocked(q.x, q.z) == true { return "cordas do porto" }
                if g.region?.yards?.blocked(q.x, q.z) == true { return "cais" }
                if g.region?.grove.field.blocked(q.x, q.z, 0.26) == true { return "tronco ou rocha" }
                if g.people?.crowd.blocks(q.x, q.z, from: p) == true || g.people?.crowd.occupied(q.x, q.z, radius: 0.3) == true { return "gente" }
                if let quay = world.quay, quay.hull(q.x, q.z, from: p) || quay.height(q.x, q.z) > y + bodyStep || quay.steep(q.x, q.z, from: p, limit: y + bodyStep) { return "pedras do cais" }
                for o in world.physics.solids(at: q.x, q.z) where o.top > y + bodyStep && o.bottom < y + bodyHeight && contact(q.x, q.z, o, bodyRadius + 0.01) != nil { return kind(of: o) }
                if world.physics.supportAt(q.x, q.z, feetY: y, grounded: true) > y + bodyStep { return "soleira ou degrau" }
            }
        }
        if g.animals?.space.herdNear(p) == true { return "animal" }
        return "nada"
    }

    private lazy var named: [ObjectIdentifier: String] = {
        var names: [ObjectIdentifier: String] = [:]
        for s in game.market?.stations ?? [] { for c in s.colliders { names[ObjectIdentifier(c)] = "banca" } }
        for o in game.world.dressing.solids { names[ObjectIdentifier(o)] = "feira" }
        for d in game.world.physics.doors.values { names[ObjectIdentifier(d.leaf)] = "porta" }
        return names
    }()
    private func kind(of o: Obstacle) -> String {
        if let known = named[ObjectIdentifier(o)] { return known }
        if game.world.physics.homesNear(Vec2(o.x, o.z)).contains(where: { h in
            let q = localPoint(h.plan, o.x, o.z)
            return abs(q.x) <= h.plan.w / 2 + 0.6 && abs(q.z) <= h.plan.d / 2 + 0.6
        }) { return "casa" }
        return String(format: "caixa %.1f × %.1f até %.1f", o.hx * 2, o.hz * 2, o.top - game.world.physics.ground(o.x, o.z))
    }
}

extension AnimalSpace {
    func herdNear(_ p: Vec2) -> Bool { blocks(p.x, p.z, from: Vec2(p.x + 3, p.z), Feet(y: 0, isStanding: true, vy: 0, speed: 0, gravity: 9.8)) }
}
