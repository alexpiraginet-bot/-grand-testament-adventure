// What the merchants do with their goods: at closing time the counters are cleared, and in the morning everything lies there again.
// It happens only where the player does not look, like the walk of those whom he never saw leave.
import Foundation

final class StallGoods {
    private struct Lot { let station: Station, things: [LooseObject] }
    private let lots: [Lot]
    /// What each merchant took in. A thing that broke before belongs to the potter.
    private var kept: [Int: [LooseObject]] = [:]
    private var turn = 0
    /// Who comes into the village at night, or wakes up in it, finds the counters as they are at that hour.
    var isFresh = true

    /// Baskets, loaves and jars that lie on a counter. What stands on the ground beside it stays there by night.
    init(_ stations: [Station], _ all: ObjectPhysics) {
        let raised = all.items.filter { $0.placement.box == nil && !$0.carried }
        var lots: [Lot] = []
        for s in stations where s.merchant != nil {
            let place = Vec2(s.x, s.z)
            let things = raised.filter { o in
                let c = o.placement.center
                return c.y - o.half.y > s.y + 0.45 && c.y < s.y + 1.8 && squaredDistance(place, Vec2(c.x, c.z)) < 1.45 * 1.45
            }
            if !things.isEmpty { lots.append(Lot(station: s, things: things)) }
        }
        self.lots = lots
    }

    /// Looks at some of the counters in every frame. After a night in his bed everything was put back, and the next look sees that too.
    func keep(_ all: ObjectPhysics, isClosed: (Station) -> Bool, isSeen: (Point3) -> Bool) {
        let atOnce = isFresh
        isFresh = false
        for _ in 0..<(atOnce ? lots.count : min(3, lots.count)) {
            turn = (turn + 1) % lots.count
            let lot = lots[turn], away = (kept[turn] ?? []).filter(\.isBroken), closed = isClosed(lot.station)
            guard closed == away.isEmpty, atOnce || !isSeen(Point3(x: lot.station.x, y: lot.station.y + 1.1, z: lot.station.z)) else { continue }
            if closed {
                let here = lot.things.filter { !$0.isBroken && !$0.carried && squaredDistance($0.ground, Vec2(lot.station.x, lot.station.z)) < 9 }
                for o in here { all.takeAway(o) }
                kept[turn] = here
            } else {
                for o in away { all.forget(o); all.bringBack(o) }
                kept[turn] = nil
            }
        }
    }
}

extension GameSimulation {
    /// Once a frame, after the people.
    func keepStalls() {
        // First everybody is where the hour wants him.
        guard let market, let objects, people?.isSettled == true else { return }
        let goods = home.goods ?? StallGoods(market.stations, objects)
        home.goods = goods
        let eye = shown?.eye ?? camera(portrait: true).eye, at = hero.pos
        goods.keep(objects, isClosed: market.isClosed) { [physics = world.physics] p in
            let d = squaredDistance(at, Vec2(p.x, p.z))
            return d < 7 * 7 || d < 95 * 95 && physics.ray(eye, p, radius: 0.015) == 1
        }
    }
}
