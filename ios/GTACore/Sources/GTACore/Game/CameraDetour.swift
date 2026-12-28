// With a wall at his back there is no room for the eye behind him, and it comes so near that he leaves the picture. Under an awning the cloth takes the room
// above his shoulders as well. Then the eye looks for another place round him: first lower, which nobody notices, then a little aside, both at once where
// it needs to be, and only when he stands there unseen, far aside. Nobody plays long without seeing him.
import Foundation

struct CameraDetour {
    /// So long the arm has to be for him to be seen from the shoulders down, and nearer than `tight` he begins to leave the picture.
    static let room = 1.35, tight = 1.0
    /// Enough to see him well without turning the picture far.
    private static let enough = 1.1
    /// Nearer than this ahead there is nothing to look at.
    static let blind = 3.0
    /// How far aside, in radians: at any time only so far that nobody notices, then to the side of him, and where that does not help all the way round.
    static let little = 0.5, most = 1.66
    private static let step = 0.15, drop = 0.1
    /// So long he may be out of the picture while the street is open.
    static let patience = 0.7

    struct Place: Equatable {
        var aside = 0.0, dip = 0.0
        /// How much of the picture that the player has chosen it costs. Going lower is next to nothing.
        var cost: Double { abs(aside) + 0.02 * dip }
    }

    private(set) var aside = Spring1(x: 0), dip = Spring1(x: 0)
    private var goal = Place(), missed = 0.0, nearer = 0.0, asked = 0.0, pace = 9.0

    mutating func reset() { self = CameraDetour() }

    /// The player walks on or turns the picture himself: what he sees now is his picture, and nothing pulls it back while he goes by it.
    mutating func yield() -> Double {
        guard max(abs(goal.aside), abs(aside.x)) > Self.little else { return 0 }
        let turn = aside.x
        (aside, goal.aside, nearer) = (Spring1(x: 0), 0, 0)
        return turn
    }

    /// `arm` is how far the eye can go behind him when it stands that much aside and lower, and `ahead` how far one sees from there. It goes lower at
    /// most by `low`.
    /// While he walks or the player turns the picture (`isTurning`) it does not begin to go far aside: the stick goes by the picture, and he would
    /// walk in circles.
    mutating func update(_ dt: Double, snaps: Bool, isTurning: Bool, isMoving: Bool, low: Double, arm: (Double, Double) -> Double, ahead: () -> Double) {
        missed = isTurning || arm(aside.x, dip.x) >= Self.tight ? 0 : missed + dt
        asked += dt
        let before = goal, isGood = arm(goal.aside, goal.dip) >= Self.tight
        if snaps || !(isGood && goal == Place()) && asked > (isGood ? 0.1 : 0.05) {
            let next = choose(isUnseen: snaps || missed > Self.patience, isFree: snaps || !isTurning && !isMoving, low: low, arm, ahead)
            // Not to and fro: from a good place it goes back only to where there has been room for a moment.
            if snaps || !isGood {
                // Where nothing shows him the player has at least his own picture back.
                if let next { goal = next } else if abs(goal.aside) > Self.little { goal = Place() }
            } else if let next, next.cost < goal.cost {
                nearer += asked
                if nearer > 0.35 { goal = next }
            } else { nearer = 0 }
            asked = 0
        }
        if goal != before { nearer = 0 }
        // Always the shorter way round him.
        if abs(goal.aside - aside.x) > .pi { aside.x += goal.aside > aside.x ? 2 * .pi : -2 * .pi }
        if goal.aside != before.aside {
            // Half round him takes longer than a step aside. With a wall right ahead there is nothing to look at meanwhile.
            let far = abs(goal.aside - aside.x)
            pace = goal.aside == 0 ? 6 : ahead() < Self.blind * 1.3 ? min(28, 46 / max(0.1, far)) : min(9, 15 / max(0.1, far))
        }
        if snaps { (aside, dip) = (Spring1(x: goal.aside), Spring1(x: goal.dip)); return }
        dip.step(to: goal.dip, omega: goal.dip == 0 ? 5 : 11, dt: dt)
        aside.step(to: goal.aside, omega: pace, dt: dt)
    }

    /// The place with room that is nearest to the one behind him. Where there is room nowhere it is the longest arm there is, if that shows him at
    /// all, and nil when nothing does.
    private func choose(isUnseen: Bool, isFree: Bool, low: Double, _ arm: (Double, Double) -> Double, _ ahead: () -> Double) -> Place? {
        let dips = Array(stride(from: 0, through: max(0, low), by: Self.drop)), first = goal.aside < 0 ? -1.0 : 1, now = arm(goal.aside, goal.dip)
        // Where it is now is better than somewhere else a hand longer.
        var best = (place: goal, long: now, least: now + 0.2)
        func look(_ a: Double) -> Place? {
            for d in dips {
                let long = arm(a, d)
                if long >= Self.room { return Place(aside: a, dip: d) }
                if long > best.least { best = (Place(aside: a, dip: d), long, long + 0.05) }
            }
            return nil
        }
        for a in stride(from: 0, through: Self.little, by: Self.step) {
            for side in a == 0 ? [1] : [first, -first] { if let near = look(side * a) { return near } }
        }
        // Once far aside it is no longer the picture of the player, and it may look all the way round for the nearest place.
        let isWide = abs(goal.aside) > Self.little
        if best.long < Self.enough, isFree, isUnseen || isWide || ahead() < Self.blind {
            let sides = stride(from: Self.step * 4, through: isUnseen || isWide ? .pi : Self.most, by: Self.step).flatMap { [first * $0, -first * $0] }
            func way(_ a: Double) -> Double { abs(a) + abs(remainder(a - aside.x, 2 * .pi)) }
            for a in sides.sorted(by: { way($0) < way($1) }) { if let far = look(a) { return far } }
        }
        return best.long > 0.7 ? best.place : nil
    }
}

/// The widest part of the circle round him in which the camera has room.
struct OpenArc {
    private let middle: Double, half: Double

    /// `arms`: how far the eye can go in directions evenly spread over the circle. Nil when it has room all the way round.
    init?(arms: [Double]) {
        let n = arms.count, step = 2 * Double.pi / Double(n)
        guard let shut = arms.firstIndex(where: { $0 < CameraDetour.room }) else { return nil }
        var best = (from: 0, length: 0), length = 0
        // Once round from a direction without room, so that no gap is cut in two.
        for k in 1...n {
            if arms[(shut + k) % n] >= CameraDetour.room { length += 1; continue }
            if length > best.length { best = (shut + k - length, length) }
            length = 0
        }
        guard best.length > 0 else {
            // Nowhere enough: the longest arm there is.
            middle = Double(arms.indices.max { arms[$0] < arms[$1] } ?? 0) * step
            half = 0
            return
        }
        middle = (Double(best.from) + Double(best.length - 1) / 2) * step
        // Not to the edge: between two directions the wall can come nearer.
        half = max(0, Double(best.length - 1) / 2 - 1) * step
    }

    func turn(_ time: Double) -> Double { half > 0 ? middle + half * sin(0.12 / half * time) : middle }
}
