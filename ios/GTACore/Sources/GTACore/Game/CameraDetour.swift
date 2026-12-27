// With a wall at his back there is no room for the eye behind him, and it comes so near that he leaves the picture. While the street lies open ahead that
// is what the player wants to see. With another wall right ahead he would see nothing but stone: then the eye steps aside to where there is room.
import Foundation

struct CameraDetour {
    /// So long the arm has to be for him to be seen from the shoulders down, and nearer than `tight` he begins to leave the picture.
    static let room = 1.35, tight = 1.0
    /// Nearer than this ahead there is nothing to look at.
    static let blind = 3.0
    /// How far aside, in radians: with the street open only so far that nobody notices.
    static let little = 0.5, most = 1.45
    private static let step = 0.15

    private(set) var aside = Spring1(x: 0)
    private var goal = 0.0, holds = 0.0

    mutating func reset() { self = CameraDetour() }

    /// `arm` is how far the eye can go behind him when it stands that much aside, and `ahead` how far one sees from there.
    mutating func update(_ dt: Double, snaps: Bool, arm: (Double) -> Double, ahead: () -> Double) {
        holds = max(0, holds - dt)
        let next = choose(arm, ahead)
        // Not to and fro: once aside it stays there for a moment.
        if goal == 0 || next != 0 || holds == 0 || snaps { if next != 0 { holds = 0.35 }; goal = next }
        if snaps { aside = Spring1(x: goal) } else { aside.step(to: goal, omega: goal == 0 ? 6 : 28, dt: dt) }
    }

    private func choose(_ arm: (Double) -> Double, _ ahead: () -> Double) -> Double {
        if arm(0) >= (goal == 0 ? Self.tight : Self.room) { return 0 }
        // Where it is now is as good as ever.
        if goal != 0, abs(goal) <= Self.little || ahead() < Self.blind * 1.3, arm(goal) >= Self.room, arm(goal - Self.step * (goal > 0 ? 1 : -1)) < Self.room { return goal }
        let far = ahead() < Self.blind * (goal == 0 ? 1 : 1.3) ? Self.most : Self.little, first = goal < 0 ? -1.0 : 1
        for a in stride(from: Self.step, through: far, by: Self.step) {
            for side in [first, -first] where arm(side * a) >= Self.room { return side * a }
        }
        return 0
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
