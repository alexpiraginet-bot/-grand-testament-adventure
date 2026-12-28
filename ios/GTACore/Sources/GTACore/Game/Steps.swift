// The feet around the eye: whose sole comes down now, and what it leaves in the ground.
import Foundation

extension GameSimulation {
    /// Metres around the eye within which steps leave something.
    static let stepRange = 13.0

    /// Roofs, piers and steps lie over the land, and the floors of the rooms on it. What feet stand on in a street is up to 6 cm off the map.
    private func isOnEarth(_ p: Vec2, _ y: Double) -> Bool { abs(y - world.terrain.heightAt(p)) < 0.07 && world.physics.home(at: p) == nil && world.physics.hall(at: p) == nil }

    /// After he and everybody around him has moved.
    func step(_ dt: Double) {
        treads.begin()
        let eye = shown?.eye ?? Point3(hero.pos, y: motion.y)
        func isNear(_ p: Vec2) -> Bool { hypot(p.x - eye.x, p.z - eye.z) < Self.stepRange }
        func falls(_ f: Footfall, isOwn: Bool) {
            guard isOnEarth(Vec2(f.at.x, f.at.z), f.at.y) else { return }
            prints.press(f, isOwn: isOwn, time: time)
            dust.step(f, time: time)
        }
        func walks(_ id: Int, _ soles: [Sole], _ speed: Double, length: Double, isOwn: Bool = false) {
            for i in treads.falls(id, soles) { falls(Footfall(at: soles[i].at, heading: soles[i].heading, sole: i == 0 ? .left : .right, length: length, speed: speed), isOwn: isOwn) }
        }
        let onFoot = motion.standing && !motion.onLake && ride?.isActive != true && animals?.trip.isActive != true
        if let body, onFoot { walks(0, body.soles, pace, length: 0.28, isOwn: true) }
        for (i, d) in (calling?.present ?? []).enumerated() where isNear(d.pos) { walks(1 + i, d.body.soles, d.speed, length: 0.28) }
        if let people {
            for r in people.crowd.near where isNear(r.pos) { walks(1000 + r.id, people.soles(of: r.id), r.speed, length: 0.28 * r.height / 1.78) }
        }
        for p in stage?.people ?? [] where p.isVisible && !p.isCarried && !p.posture.isLow && isNear(p.pos) { walks(-1 - p.id, p.actor.soles, p.speed, length: 0.28 * p.height / 1.78) }
        if let animals, animals.trip.isSeated, let stride = animals.figures.seat?.stride, stride.strikes != 0 {
            // The bits of the hooves: left fore, right fore, left hind, right hind.
            for (k, at) in stride.hooves.enumerated() where stride.strikes & 1 << k != 0 {
                falls(Footfall(at: Point3(x: at.x, y: at.y, z: at.z), heading: hero.heading, sole: .hoof, speed: stride.speed), isOwn: true)
            }
        }
        // The donkeys of the yards have no steps that the game knows: each half metre lifts a little.
        for a in animals?.visible ?? [] where a.kind == .donkey && isNear(a.pos) {
            if a.speed > 0.15, a.id != animals?.trip.animal?.id { dust.trample(a.id, at: Point3(a.pos, y: a.y), heading: a.heading, size: a.scale, time: time) }
        }
        dust.brake(at: Point3(hero.pos, y: motion.y), heading: hero.heading, speed: onFoot && isOnEarth(hero.pos, motion.y) ? pace : nil, wanted: motion.aim ?? 0, dt: dt, time: time)
        dust.update(time: time)
        prints.update(dt, time: time, rain: climate.air.rain) { [unowned self] p in
            // The film of a wave runs up the sand as `swash` in `lakeFragment` has it.
            waterHeight(p.x, p.z) + 0.014 * sin(p.x * 1.18 - p.z * 0.37 + time * 0.97)
        }
    }
}
