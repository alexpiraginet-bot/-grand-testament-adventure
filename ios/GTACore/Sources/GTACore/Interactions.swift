// Who receives the action button: port of the rules of src/interactions.ts. One button, one receiver, and the label on
// screen is always the thing that receives it.
import Foundation

public struct ActionTarget: Equatable, Sendable {
    public enum Kind: Int, Sendable { case act, talk }
    /// How close the hero must be, the height a gesture can bridge and how far off his heading a target may be.
    public static func reach(_ kind: Kind) -> Double { kind == .act ? 1.5 : 2.5 }
    public static let rise = 0.5, cone = 100 * Double.pi / 180

    public let action: GameSimulation.Action
    public let kind: Kind
    public let label: String
    public let anchor: Vec2
    public let height: Double
    /// Just outside its own surface, for the line of sight.
    public var sight: Vec2?
    /// Costs something, so it never comes before the free choice at the same place.
    public var explicit = false
    /// Its own rules already said that he can reach it.
    public var reached = false
    /// A symbol of its own for the button.
    public var symbol: String?

    func off(_ hero: Walker) -> Double {
        guard distance(hero.pos, anchor) > 1e-6 else { return 0 }
        let a = GTACore.heading(from: hero.pos, to: anchor) - hero.heading
        return abs(atan2(sin(a), cos(a)))
    }

    func reachable(_ hero: Walker, height feet: Double, clearLine: (Vec2, Vec2) -> Bool) -> Bool {
        reached || distance(hero.pos, anchor) <= Self.reach(kind) && abs(feet - height) <= Self.rise && off(hero) <= Self.cone
            && clearLine(hero.pos, sight ?? anchor)
    }

    /// Things to do before people to talk to, then the one most squarely in front of him, then the nearest.
    static func ranked(_ targets: [ActionTarget], _ hero: Walker, height: Double, clearLine: (Vec2, Vec2) -> Bool) -> [ActionTarget] {
        targets.enumerated().filter { $0.element.reachable(hero, height: height, clearLine: clearLine) }
            .map { (order: ($0.element.kind.rawValue, $0.element.off(hero), distance(hero.pos, $0.element.anchor), $0.element.explicit ? 1 : 0, $0.offset), target: $0.element) }
            .sorted { $0.order < $1.order }.map(\.target)
    }
}
