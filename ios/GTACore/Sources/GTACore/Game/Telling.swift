// What the interface says about what he is doing now, in the order of src/main.ts.
import Foundation

public struct Doing: Equatable, Sendable {
    public let activity, objective, detail: String
}

extension GameSimulation {
    /// The three lines that take the place of the mission while he is at the well, with an animal, led by somebody or above the street.
    public var doing: Doing? {
        let speaks = missions.phase == .line
        func say(_ i: (String, String, String)?) -> Doing? { i.map { Doing(activity: $0.0, objective: $0.1, detail: $0.2) } }
        if draw.isActive, !speaks { return Doing(activity: "Poço", objective: draw.objective, detail: "Mova o analógico para soltar.") }
        if let bond = animals?.bond, bond.isActive, !speaks {
            return Doing(activity: "Jumento", objective: bond.isApproaching ? "Chegue pela lateral" : "Carinho no pescoço",
                         detail: "Para parar, mova-se ou escolha Cancelar carinho.")
        }
        if let guide = say(visit?.info) { return guide }
        return speaks ? nil : say(animals?.trip.status) ?? say(roofs?.info)
    }

    /// Where a donkey waits for a rider.
    public var yardMarks: [LakeMark] {
        (animals?.trip.pins(hero.pos) ?? []).map { LakeMark(kind: .mount, pin: MapPin(at: $0.pos, label: $0.label), note: $0.note) }
    }
}
