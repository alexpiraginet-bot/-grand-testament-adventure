// Whoever the player can see does not vanish at his stall when the hour comes: he walks home to the nearest door, and in the morning
// he comes out of it and walks to his place. It takes the place of his ordinary errand until he is there.
import Foundation

final class WayHome {
    private final class Walk {
        let r: Resident, isGoing: Bool, door: Dwelling
        /// Where he stands by day, and what he does there.
        let post: Vec2, y: Double, heading: Double, isLow: Bool
        var search: FootpathSearch?, points: [Vec2] = [], fade = 1.0, stuck = 0.0, hasSetOut = false
        init(_ r: Resident, isGoing: Bool, _ door: Dwelling, _ search: FootpathSearch) {
            (self.r, self.isGoing, self.door, self.search) = (r, isGoing, door, search)
            (post, y, heading, isLow) = (r.pos, r.y, r.heading, r.isLow)
        }
    }

    static let pace = 1.24, most = 9, farthest = 34.0
    private let physics: VillagePhysics, mesh: WalkMesh
    private var walks: [Walk] = [], nearby: [Resident] = [], refused: [Int: Double] = [:], time = 0.0

    init(_ physics: VillagePhysics) {
        self.physics = physics
        mesh = WalkMesh(blocked: { [physics] in physics.blocked($0, $1) || physics.home(at: Vec2($0, $1)) != nil }, height: { [physics] in physics.heightAt($0, $1) })
    }

    func isWalking(_ id: Int) -> Bool { walks.contains { $0.r.id == id } }
    /// 1 in the street, less while he steps through his door.
    func fade(_ id: Int) -> Double? { walks.first { $0.r.id == id }?.fade }

    /// False when there is no door that he can reach, or enough others are on their way.
    func begin(_ r: Resident, goesHome: Bool) -> Bool {
        guard walks.count < Self.most, time > refused[r.id] ?? 0, !r.deck, !isWalking(r.id), let from = freed(r.pos) else { return false }
        guard let door = Self.door(near: r.pos, physics) else { return false }
        walks.append(Walk(r, isGoing: goesHome, door, FootpathSearch(mesh, from: from, to: door.doorstep, budget: 5200)))
        return true
    }
    /// The nearest door that is not his.
    static func door(near p: Vec2, _ physics: VillagePhysics) -> Dwelling? {
        physics.homes.filter { !$0.isHis && distance($0.doorstep, p) < farthest }.min { squared($0.doorstep, p) < squared($1.doorstep, p) }
    }

    /// Behind a counter he first takes a step into the open.
    private func freed(_ p: Vec2) -> Vec2? {
        if !mesh.blocked(p.x, p.z) { return p }
        for r in [0.3, 0.5, 0.7, 0.9, 1.15] {
            for i in 0..<12 {
                let a = Double(i) * .pi / 6, q = Vec2(p.x + r * sin(a), p.z + r * cos(a))
                if !mesh.blocked(q.x, q.z) && physics.clearLine(p, q) { return q }
            }
        }
        return nil
    }

    /// Everybody is at once where the hour wants him.
    func settle(_ crowd: StreetCrowd) { for w in walks where w.hasSetOut { finish(w, crowd) }; walks = [] }

    private func finish(_ w: Walk, _ crowd: StreetCrowd) {
        let r = w.r
        if !crowd.isHome(r.id) { crowd.place(r, at: w.post) }
        (r.y, r.heading, r.isLow, r.speed) = (w.y, w.heading, w.isLow, 0)
        crowd.send(r, home: w.isGoing)
        crowd.onTheWay.remove(r.id)
    }

    func update(_ dt: Double, _ crowd: StreetCrowd, player: Vec2, isSeen: (Resident) -> Bool) {
        time += dt
        guard dt > 0, !walks.isEmpty else { return }
        // One looks for his way at a time.
        if let w = walks.first(where: { $0.search != nil }), let search = w.search {
            for _ in 0..<70 where search.result == nil { search.advance() }
            if let found = search.result { set(out: w, found.points, crowd) }
        }
        walks.removeAll { w in
            guard w.search == nil else { return false }
            // Without a way he stays where he is until nobody looks.
            guard w.hasSetOut else { return true }
            // Behind a corner he may be at home at once. Who comes out walks all the way, as his place may be in sight.
            if step(w, min(dt, 0.1), crowd, player), !w.isGoing || w.fade < 1 || isSeen(w.r) { return false }
            finish(w, crowd)
            return true
        }
    }

    private func set(out w: Walk, _ points: [Vec2], _ crowd: StreetCrowd) {
        w.search = nil
        guard points.count > 1 else { refused[w.r.id] = time + 45; return }
        if w.isGoing {
            w.points = points
        } else {
            guard !crowd.isTaken(w.door.doorstep) else { refused[w.r.id] = time + 6; return }
            w.points = points.dropLast().reversed() + [w.post]
            w.fade = 0
            crowd.place(w.r, at: w.door.doorstep)
            crowd.send(w.r, home: false)
            w.r.heading = heading(from: w.r.pos, to: w.points[0])
        }
        (w.r.isLow, w.hasSetOut) = (false, true)
        crowd.onTheWay.insert(w.r.id)
    }

    /// False when he has arrived.
    private func step(_ w: Walk, _ dt: Double, _ crowd: StreetCrowd, _ player: Vec2) -> Bool {
        let r = w.r
        r.time += dt
        (r.gesture, r.passing) = (.idle, nil)
        r.look *= exp(-7 * dt)
        if let reaction = r.reaction { reaction.elapsed += dt; if reaction.elapsed > 1.4 { r.reaction = nil } }
        func turn(_ yaw: Double) { let d = yaw - r.heading; r.heading += clamp(atan2(sin(d), cos(d)), -3.9 * dt, 3.9 * dt) }
        if r.attention > 0 || r.reaction != nil {
            // He answers first.
            r.attention = max(0, r.attention - dt)
            r.speed = 0
            turn(heading(from: r.pos, to: player))
            return true
        }
        while let q = w.points.first, distance(r.pos, q) < 0.03 { w.points.removeFirst() }
        guard let q = w.points.first else {
            guard w.isGoing else { return false }
            r.speed = 0
            turn(heading(from: r.pos, to: buildingPoint(w.door.plan, w.door.gate.x, w.door.gate.z)))
            w.fade = max(0, w.fade - dt / 0.6)
            return w.fade > 0
        }
        w.fade = min(1, w.fade + dt / 0.6)
        let far = distance(r.pos, q), ahead = Vec2(r.pos.x + (q.x - r.pos.x) / far * 0.5, r.pos.z + (q.z - r.pos.z) / far * 0.5)
        crowd.around(ahead, 0.62, except: r, into: &nearby)
        let isHero = distance(ahead, player) < 0.72 && distance(ahead, player) < distance(r.pos, player)
        // Others move on; after a moment he squeezes by.
        let isStopped = isHero || w.stuck < 2.2 && nearby.contains { distance($0.pos, ahead) < distance($0.pos, r.pos) }
        w.stuck = isStopped ? w.stuck + dt : max(0, w.stuck - dt * 0.8)
        let yaw = heading(from: r.pos, to: q)
        turn(yaw)
        let wanted = isStopped ? 0 : Self.pace * max(0, cos(yaw - r.heading))
        r.speed += clamp(wanted - r.speed, -5 * dt, 3 * dt)
        let v = min(far, r.speed * dt)
        guard v > 1e-6 else { return true }
        crowd.place(r, at: Vec2(r.pos.x + (q.x - r.pos.x) / far * v, r.pos.z + (q.z - r.pos.z) / far * v))
        r.y = physics.heightAt(r.pos.x, r.pos.z)
        r.stride += v * 2 * .pi / (1.03 * r.height / 1.73)
        return true
    }
}

/// People of the stage who live on in the streets, after a mission or after a healing, keep the hours of the residents.
extension GameSimulation {
    /// Nobody whose eyes are there sees somebody come or go at `p`.
    func isUnseen(_ p: Vec2) -> Bool {
        guard let stage else { return false }
        let eye = shown?.eye ?? Point3(hero.pos, y: motion.y + 1.7), y = world.floor(p.x, p.z), d = distance(Vec2(eye.x, eye.z), p)
        if d > Stage.sight - 4 { return true }
        return d > 14 && ![1.75, 0.9].contains { stage.ground.sees(eye, Point3(p, y: y + $0)) }
    }

    /// His day is over. Behind the back of the player he is at home at once, and whoever is seen walks to the nearest door. Without a way
    /// he stays until nobody looks.
    func sendHome(_ who: StagedPerson) {
        guard let stage, !who.isCarried else { return }
        if isUnseen(who.pos) { stage.leave(who, isSudden: true); return }
        guard !who.goesHome, !who.isAloft, !who.isStuck, let door = WayHome.door(near: who.pos, world.physics) else { return }
        (who.isBusy, who.watches, who.faces) = (false, .nobody, .nobody)
        who.hold(who.hasStaff ? .staff : .rest)
        who.go(to: door.doorstep, pace: WayHome.pace, within: 0.6)
        who.goesHome = true
    }
}
