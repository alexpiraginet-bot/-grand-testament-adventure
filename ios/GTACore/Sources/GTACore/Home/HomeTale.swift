// What the game says about the house, and its place on the map. The Gospels tell that he lived in Capernaum and that he was at home
// there. They do not tell which house it was, and the game says so once, in its own words.
import Foundation

extension GameSimulation {
    static let tale = "Mateus 4:13 conta que ele foi morar em Cafarnaum, e Marcos 2:1, que ali se soube que ele estava em casa. Qual era a casa, ninguém sabe: esta é uma escolha do jogo."

    /// Label it "Narrativa do jogo": it is no quotation.
    public var homeTale: String? { home.taleLeft > 0 ? Self.tale : nil }

    /// Once in the life of a save, when he first stands inside his own walls and nobody else speaks.
    func tellOfHome(_ dt: Double) {
        if home.taleLeft > 0 { home.taleLeft = isHome ? max(0, home.taleLeft - dt) : 0; return }
        guard !home.wasTold, isHome, missions.phase != .line, bed?.isActive != true else { return }
        (home.wasTold, home.taleLeft) = (true, 13)
        home.persist()
    }

    /// Always on the map, from the first morning.
    public var homeMarks: [LakeMark] {
        guard let house = home.house else { return [] }
        return [LakeMark(kind: .home, pin: VillageMap.pin(house), note: "Ali há pão, água, fogo e uma cama. À noite, deite-se para chegar ao dia seguinte.")]
    }
}
