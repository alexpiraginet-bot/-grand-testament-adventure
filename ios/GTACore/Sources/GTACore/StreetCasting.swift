// Which body plays whom when there are more figures than the ten of the web version. The plan of the streets, its random draws and its tests
// stay as they are: only what is drawn changes. An app without the later figures shows the ten.
import Foundation

/// What somebody of the streets looks like.
public struct Costume: Equatable, Sendable {
    /// Key of `PersonCatalog.people`.
    public let figure: String
    /// In the colours the figure was made with, not dyed.
    public let isNatural: Bool
}

/// A figure and whom it can play. Sex and age are those of the wardrobe: they decide the label and the walk.
struct StreetRole {
    let id: String
    let female, senior: Bool
    let trades: [Service]
    /// Suits those who work on the pier, and those who travel between the towns.
    let deck, road: Bool

    init(_ id: String, female: Bool = false, senior: Bool = false, _ trades: [Service] = [], deck: Bool = false, road: Bool = false) {
        (self.id, self.female, self.senior, self.trades, self.deck, self.road) = (id, female, senior, trades, deck, road)
    }

    /// In the order of the wardrobes, and then the later ones.
    static let all = [
        StreetRole("pescador", [.fish], deck: true), StreetRole("padeira", female: true, [.bakery]), StreetRole("oleiro", senior: true, [.potter]),
        StreetRole("feirante", female: true, senior: true, [.fruit]), StreetRole("cordoeiro", [.grains], deck: true), StreetRole("tecela", female: true),
        StreetRole("escriba"), StreetRole("viajante", road: true), StreetRole("hortela", female: true, [.fruit]), StreetRole("anciao", senior: true),
        StreetRole("matriarca", female: true, senior: true, [.fruit]), StreetRole("moca", female: true, [.well]), StreetRole("forneira", female: true, [.bakery]),
        StreetRole("mestre", senior: true, [.potter]), StreetRole("estivador", [.fish], deck: true), StreetRole("mercador", [.grains], road: true),
        StreetRole("pastor", road: true), StreetRole("tintureira", female: true, [.fruit]),
    ]

    func suits(_ r: Resident) -> Double {
        if let s = r.station { return trades.contains(s.kind) ? 1 : 0 }
        if r.deck { return deck ? 1 : 0 }
        return r.loop && road ? 0.7 : 0
    }
}

enum StreetCasting {
    /// Faces are told apart up to here, in metres.
    static let sight = 26.0

    /// By id. nil without later figures: then each wears the figure of its wardrobe.
    static func costumes(_ people: [Resident], _ catalog: PersonCatalog) -> [Int: Costume]? {
        if catalog.later.isEmpty { return nil }
        let known = Set(PersonCatalog.cast + catalog.later), roles = StreetRole.all.filter { known.contains($0.id) }
        struct Square: Hashable { let x, z: Int }
        struct Seen { let at: Vec2, id: Int, costume: Costume }
        var squares: [Square: [Seen]] = [:], used: [String: Int] = [:], out: [Int: Costume] = [:]
        func square(_ p: Vec2) -> Square { Square(x: Int((p.x / sight).rounded(.down)), z: Int((p.z / sight).rounded(.down))) }
        var dice = SeededRandom(70_213)
        for r in people {
            let wardrobe = Wardrobe.all[r.model]
            // A traveller of the region walks for kilometres: only the company beside him counts.
            let stops = r.loop || r.route.isEmpty ? [r.pos] : r.route
            var near: [String: Double] = [:], natural: Set<String> = []
            for p in stops {
                let s = square(p)
                for x in s.x - 1...s.x + 1 {
                    for z in s.z - 1...s.z + 1 {
                        for o in squares[Square(x: x, z: z)] ?? [] {
                            let d = squared(o.at, p)
                            if d > sight * sight { continue }
                            near[o.costume.figure] = min(near[o.costume.figure] ?? .infinity, d)
                            if o.costume.isNatural { natural.insert(o.costume.figure) }
                        }
                    }
                }
            }
            let few = roles.map { used[$0.id] ?? 0 }.min() ?? 0
            var best = -Double.infinity, chosen = roles[r.model]
            // Only the ten have a measured grip for a basket.
            let carries = cargo(for: r) != nil
            for role in roles where role.female == wardrobe.female && role.senior == wardrobe.senior && !(carries && catalog.later.contains(role.id)) {
                var score = 0.6 * dice.next() + 1.4 * role.suits(r) - 0.02 * Double((used[role.id] ?? 0) - few)
                if let d = near[role.id] { score -= 60 / (4 + d) + 1 }
                if let company = r.travellingWith ?? r.partner, out[company]?.figure == role.id { score -= 20 }
                if score > best { (best, chosen) = (score, role) }
            }
            // The ten have textures too dark to be shown undyed.
            let costume = Costume(figure: chosen.id, isNatural: catalog.later.contains(chosen.id) && !natural.contains(chosen.id))
            out[r.id] = costume
            used[chosen.id, default: 0] += 1
            for p in stops { squares[square(p), default: []].append(Seen(at: p, id: r.id, costume: costume)) }
        }
        return out
    }
}
