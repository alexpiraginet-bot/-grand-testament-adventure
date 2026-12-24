// What the game says about the house, and its place on the map. Matthew tells that he lived in Capernaum. Which house it was nobody
// tells, and the game says so once, in its own words. The full house of Mark 2:1 is another one, with an owner of its own.
import Foundation

extension GameSimulation {
    static let tale = "Mateus 4:13 conta que ele foi morar em Cafarnaum. Qual era a casa, ninguém sabe: esta é uma escolha do jogo."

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
