// One step of the animals near the hero: port of `stepFauna` in src/fauna-simulation.ts.
import Foundation

struct AnimalMotion {
    let ground: AnimalGround
    /// Places from which every animal keeps away.
    var frights: [Vec2] = []
    /// Metres that they keep, and from where on they are uneasy.
    static let dread = 6.5
    private var manners: AnimalManners { AnimalManners(ground: ground) }

    init(_ ground: AnimalGround) { self.ground = ground }

    /// `hero` is nil while he swims, sails or stands on a roof. `ridden` is moved by its rider.
    func step(_ animals: [Animal], around player: Vec2, hero: Passerby?, ridden: Animal? = nil, _ delta: Double, range: Double = 45,
              occupied: @escaping AnimalGround.Occupied) {
        guard delta > 0, delta.isFinite, player.x.isFinite, player.z.isFinite else { return }
        let dt = min(delta, 0.1), active = animals.filter { squared($0.pos, player) <= range * range }
        // Those beyond the edge stand still, but they are still in the way.
        let far = range + (animals.map(\.radius).max() ?? 0) * 2 + 0.2, herd = animals.filter { squared($0.pos, player) <= far * far }
        for a in active where a !== ridden {
            if (a.cue?.hold ?? 0) != 0 || a === hero?.reserved { a.stop(); continue }
            a.time += dt
            live(a, player, hero, herd, dt, occupied)
        }
    }

    private func live(_ a: Animal, _ player: Vec2, _ hero: Passerby?, _ herd: [Animal], _ dt: Double, _ occupied: @escaping AnimalGround.Occupied) {
        let clock = a.clock, turn = clock * 0.28, wander = a.kind.wander
        var dx = a.home.x + sin(turn) * wander - a.pos.x, dz = a.home.z + cos(turn * 0.83) * wander * 0.7 - a.pos.z
        var length = hypot(dx, dz), speed = a.kind.pace, wants = sin(clock * 0.41) > 0.12
        let away = Vec2(a.pos.x - player.x, a.pos.z - player.z), near = hypot(away.x, away.z), cue = a.cue
        let walker = hero.flatMap { AnimalManners.notices(a, $0) ? $0 : nil }
        // Grain on a roof does not draw the hens to the wall below it.
        let attentive = cue?.isAttentive == true && (hero == nil || walker != nil || cue!.isLeading || cue!.response != .quiet)
        if hero != nil && walker == nil { a.sideStep = nil }
        func isFree(_ x: Double, _ z: Double) -> Bool {
            guard cue?.isLeading == true || hypot(x - a.home.x, z - a.home.z) < wander * 2 + 4 else { return false }
            for b in herd where b !== a && hypot(x - b.pos.x, z - b.pos.z) < a.radius + b.radius + 0.03 { return false }
            return !occupied(x, z, a.radius) && ground.isClear(x, z, a.radius)
        }
        let intent = walker.flatMap { manners.intent(a, $0, dt, isFree) }
        var following = false
        if let intent {
            (dx, dz, length, speed) = (intent.dx, intent.dz, hypot(intent.dx, intent.dz), intent.speed)
            wants = speed > 0
        } else if attentive, let cue, walker != nil || cue.offeredFrom != nil || near >= a.radius + 0.17 {
            wants = false
            (dx, dz, length) = (-away.x, -away.z, near)
            // A donkey that he called stops where he can mount it, however large it is.
            let spacing = cue.isLeading ? (hero?.called === a ? min(1.58, a.radius + 0.68) : a.radius + 0.68) : a.radius + 0.62
            if (cue.approaches || cue.isLeading) && near > spacing + 0.08 {
                let p = cue.isLeading ? ground.leadPoint(a, to: player, dt, spacing: spacing, herd: herd, occupied: occupied) : player
                following = cue.isLeading
                if let p {
                    (dx, dz) = (p.x - a.pos.x, p.z - a.pos.z)
                    length = cue.isLeading ? hypot(dx, dz) : near - spacing
                    speed *= cue.isLeading ? 2.95 * a.scale : 1.4
                    wants = length > 0.08
                }
            } else if cue.isLeading { (a.cue!.path, a.cue!.planIn) = ([], 0) }
            // It finishes turning before the food reaches the ground, even when he walks around it meanwhile.
            let toOffer = cue.offeredFrom != nil && (hero == nil || cue.elapsed < dt)
            if !wants && (toOffer || cue.offeredFrom == nil && walker == nil && near > 0.001) {
                let focus = cue.offeredFrom ?? player
                let delta = turnBetween(a.heading, atan2(focus.x - a.pos.x, a.pos.z - focus.z))
                let heading = turnBetween(0, a.heading + clamp(delta, -dt * 2.65, dt * 2.65))
                a.heading = walker.map { manners.offerHeading(a, $0, heading, dt) } ?? heading
            }
        } else if let f = frights.min(by: { squared($0, a.pos) < squared($1, a.pos) }), squared(f, a.pos) < Self.dread * Self.dread {
            // Away from what frightens it, as far as its yard allows, and there it stays with its head up.
            let d = max(0.01, distance(f, a.pos))
            (dx, dz, length) = ((a.pos.x - f.x) / d, (a.pos.z - f.z) / d, Self.dread - d)
            speed *= d < 3.5 ? 1.9 : 1.25
            wants = length > 0.3
        } else if hero == nil && near < 1.5 {
            (dx, dz) = near > 0.001 ? (away.x / near, away.z / near) : (sin(Double(a.seed)), cos(Double(a.seed)))
            (length, wants) = (1, true)
            speed *= 1.65
        }
        a.stop()
        if wants && length > (intent != nil ? 0.035 : attentive ? 0.08 : 0.12) {
            walk(a, Vec2(dx, dz), length, speed, intent, walker, dt, isFree)
        }
        if a.cue?.isLeading == true { a.cue!.halted = following && !a.isMoving ? a.cue!.halted + dt : 0 }
        if near < 24 { a.incline = ground.incline(a.pos, heading: a.heading, radius: a.radius) }
        a.y = ground.height(a.pos.x, a.pos.z)
    }

    /// First it turns, then it moves along the way it looks; sliding sideways would show.
    private func walk(_ a: Animal, _ way: Vec2, _ length: Double, _ speed: Double, _ intent: AnimalManners.Intent?, _ walker: Passerby?, _ dt: Double,
                      _ isFree: (Double, Double) -> Bool) {
        let desired = atan2(way.x, -way.z), old = a.heading, limit = dt * (intent?.turn ?? 3.5)
        let turn = clamp(turnBetween(old, desired), -limit, limit), facing = turnBetween(0, old + turn)
        // A short straight step can free a turn that is blocked.
        for correction in [0, limit * 0.6, -limit * 0.6] + (intent != nil ? [-turn] : []) {
            let heading = turnBetween(0, old + clamp(turn + correction, -limit, limit)), alignment = max(0, cos(desired - heading))
            if alignment < 0.25 { continue }
            let step = min(speed * dt * alignment, length), sx = sin(heading) * step, sz = -cos(heading) * step
            if hypot(sx, sz) < 1e-8 { continue }
            if let walker, !manners.canTurn(a, walker, to: heading, sx, sz) { continue }
            guard isFree(a.pos.x + sx * 0.5, a.pos.z + sz * 0.5), isFree(a.pos.x + sx, a.pos.z + sz) else { continue }
            a.pos = Vec2(a.pos.x + sx, a.pos.z + sz)
            (a.heading, a.speed, a.isMoving) = (heading, hypot(sx, sz) / dt, true)
            return
        }
        if walker.map({ manners.canTurn(a, $0, to: facing) }) ?? true { a.heading = facing }
    }
}
