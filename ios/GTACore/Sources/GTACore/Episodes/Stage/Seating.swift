// Benches, stools and mats of a scene. Nobody can walk into a bench: whoever has a place walks up to it, turns round, goes back
// over the boards as he sits down, and comes forward again before he walks on.
import Foundation

/// Where somebody sits. `front` is where he stands before it, `hip` is where he sits.
public struct SeatPlace: Sendable {
    public let front, hip: Vec2
    /// Where he looks, and over the ground how high the seat is.
    public let heading, height: Double
    /// `heading` in degrees. The feet stand `reach` metres before the middle of the seat.
    public init(_ hip: Vec2, _ degrees: Double, height: Double = 0.5, reach: Double = 0.46) {
        let a = degrees * .pi / 180
        (self.hip, heading, self.height) = (hip, a, height)
        front = Vec2(hip.x + sin(a) * reach, hip.z - cos(a) * reach)
    }
}

final class Seating {
    private struct Guest {
        weak var who: StagedPerson?
        let at: SeatPlace, bearings: Bearings, floor, pace: Double
        var share = 0.0, isComing = true, wait = 0.0, lastTry = 0.0
    }
    private var guests: [Guest] = []
    private let floor: (Double, Double) -> Double
    init(_ stage: Stage) { floor = stage.ground.floor }

    /// He goes there and sits down. `isSudden`: he sits there already.
    func seat(_ who: StagedPerson?, _ at: SeatPlace, _ bearings: Bearings = .rest, pace: Double = 1.1, isSudden: Bool = false) {
        guard let who else { return }
        // He has this place already, or is on his way to it.
        if !isSudden, let g = guests.first(where: { $0.who === who }), g.at.hip == at.hip, g.isComing || who.posture.isLow { return }
        guests.removeAll { $0.who === who }
        var g = Guest(who: who, at: at, bearings: bearings, floor: floor(at.front.x, at.front.z), pace: pace)
        if isSudden {
            who.stop()
            who.take(.seated(at.height), bearings)
            who.settle()
            who.isCarried = true
            who.carry(to: at.hip, y: g.floor, heading: at.heading, 0)
            (g.share, g.isComing) = (1, false)
        } else {
            who.isCarried = false
            who.go(to: at.front, pace: pace, within: 0.12, facing: at.heading)
        }
        guests.append(g)
    }
    func isSeated(_ who: StagedPerson?) -> Bool { guests.contains { $0.who === who && !$0.isComing && $0.share >= 1 } }
    /// He gets up and stands before his place.
    func rise(_ who: StagedPerson?, _ bearings: Bearings = .rest) {
        guard let i = guests.firstIndex(where: { $0.who === who }), let who else { return }
        guests[i].isComing = false
        if who.posture.isLow { who.take(who.upright, bearings) }
    }

    func update(_ dt: Double) {
        for i in guests.indices {
            guard let who = guests[i].who else { continue }
            let g = guests[i]
            if g.isComing {
                guests[i].wait += dt
                let isNear = distance(who.pos, g.at.front) < (guests[i].wait > 14 ? 1.1 : 0.32)
                // Somebody or a door was in his way: he tries again.
                if !who.isGoing, !isNear, who.isUp, guests[i].wait - g.lastTry > 1.5 {
                    guests[i].lastTry = guests[i].wait
                    who.go(to: g.at.front, pace: g.pace, within: 0.12, facing: g.at.heading)
                }
                guard !who.isGoing || isNear && guests[i].wait > 14, isNear, who.isUp else { continue }
                who.turn(to: g.at.heading)
                guard abs(turnBetween(who.heading, g.at.heading)) < 0.3 || guests[i].wait > 18 else { continue }
                who.stop()
                who.isCarried = true
                who.take(.seated(g.at.height), g.bearings)
                guests[i].isComing = false
                continue
            }
            // Down over the seat, or up and forward from it as soon as he has another order.
            let isStaying = who.posture.isLow
            guests[i].share = clamp(g.share + (isStaying ? dt / 0.85 : -dt / 0.75))
            let k = guests[i].share, s = k * k * (3 - 2 * k)
            let from = isStaying && g.share < 1 ? who.pos : nil
            let p = Vec2(mix(g.at.front.x, g.at.hip.x, s), mix(g.at.front.z, g.at.hip.z, s))
            // From where he stood when he turned round, without a jump.
            let q = from.map { Vec2(mix($0.x, p.x, 1 - exp(-9 * dt)), mix($0.z, p.z, 1 - exp(-9 * dt))) } ?? p
            who.carry(to: k >= 1 ? g.at.hip : q, y: g.floor, heading: who.heading + turnBetween(who.heading, g.at.heading) * (1 - exp(-6 * dt)), 0)
            if !isStaying && k <= 0 { who.isCarried = false }
        }
        guests.removeAll { g in g.who == nil || !g.isComing && g.share <= 0 && g.who?.isCarried == false }
    }
    /// Nobody is held on a seat any more.
    func clear() { for g in guests { g.who?.isCarried = false }; guests = [] }
}

extension GameSimulation {
    /// He takes a seat that a scene has for him, as on a bench of the streets. The stick raises him again.
    @discardableResult
    func sit(_ s: SeatPlace) -> Bool {
        if freesHands() { return false }
        return rest.begin(feet: s.front, hip: s.hip, top: world.physics.heightAt(s.front.x, s.front.z) + s.height, heading: s.heading, hero, motion)
    }
}
