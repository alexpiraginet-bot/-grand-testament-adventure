// The morning after: what fell stands again, what broke was replaced, the lamp has oil, and the sky has made up its mind anew.
import Foundation

extension GameSimulation {
    /// What every new day brings. Who slept finds everything done. Who stayed awake sees nothing move: only what is far from him changes,
    /// and nothing as long as a mission has things of its own there.
    func greetMorning() {
        guard home.clock.day != home.greeted else { return }
        home.greeted = home.clock.day
        let slept = bed?.isActive == true
        home.oil = 1
        market?.day = home.clock.day
        if slept { objects?.reset(); episodes?.sleptOver() } else {
            if episodes?.isRunning != true { objects?.tidy(awayFrom: hero.pos) }
            climate.redraw(home.clock.day, slept: false)
        }
        home.persist()
        life.persist()
    }

    /// He has fallen asleep: tonight's sky brings the weather of tomorrow, and the streets are empty behind his back.
    func fallAsleep() {
        climate.redraw(home.clock.day + 1, slept: true)
        people?.isSettled = false
        home.goods?.isFresh = true
    }
}

extension Climate {
    /// A new day has a weather of its own, the same for this day in every session. What the player chose stays.
    mutating func redraw(_ day: Int, slept: Bool) {
        guard held == nil else { return }
        guard slept else { hasten(20); return }
        var random = SeededRandom(UInt32(truncatingIfNeeded: day &* 7919 + 13)), share = random.next()
        let list: [(Weather, Double)] = [(.fair, 0.56), (.windy, 0.18), (.overcast, 0.16), (.rain, 0.1)]
        jump(to: list.first { share -= $0.1; return share < 0 }?.0 ?? .fair)
    }
}

extension ObjectPhysics {
    /// Puts back what lies about far from him, and lets the potter bring at once what broke.
    func tidy(awayFrom hero: Vec2, _ far: Double = 34) {
        for o in items where o.body == nil && !o.carried && !o.isBroken {
            let home = o.placement.center, goal = Rotation3(yaw: o.placement.angle)
            guard o.position != home || o.rotation != goal, squaredDistance(hero, o.ground) > far * far,
                  squaredDistance(hero, Vec2(home.x, home.z)) > far * far else { continue }
            forget(o)
            bringBack(o)
        }
        breaks?.hurry()
    }
}
