// The awnings of the markets near him, each moving in the wind of its own place. Farther away they are still shapes of the scenery.
import Foundation

public struct Awnings {
    private let piece: SoftPiece, all: [Dressing.Awning]
    private var cells: [Int: [Int]] = [:], close: [(index: Int, wind: SoftWind)] = [], last: Vec2?
    private static let side = 48.0, margin = 3.0
    /// Wind of the day by the lake: the loops go from a breath to a gust around it.
    static let wind = 0.42

    public init(_ piece: SoftPiece, _ awnings: [Dressing.Awning]) {
        (self.piece, all) = (piece, awnings)
        for (i, a) in awnings.enumerated() { cells[Self.cell(Double(a.instance.x), Double(a.instance.z)), default: []].append(i) }
    }

    private static func cell(_ x: Double, _ z: Double) -> Int { Int((x / side).rounded(.down)) + Int((z / side).rounded(.down)) * 65536 }

    /// Those that are nearer than the distance at which the still shape takes their place, with their joints now. `detail` as in the scenery.
    public mutating func now(_ hero: Vec2, detail: Double, air: Air) -> [(body: SoftBody, instance: SceneryInstance)] {
        if last.map({ distance($0, hero) > Self.margin * 0.8 }) ?? true { gather(hero, detail) }
        return close.compactMap { index, wind in
            let a = all[index], at = Vec2(Double(a.instance.x), Double(a.instance.z))
            guard distance(at, hero) < a.change * detail else { return nil }
            var body = SoftBody(piece)
            let (from, to, share) = wind.play(SoftWind.strength(mean: Self.wind * air.sway, at: at, time: air.clock), time: air.clock)
            body.pose(from, to, share: share)
            return (body, a.instance)
        }
    }

    private mutating func gather(_ hero: Vec2, _ detail: Double) {
        last = hero
        let reach = (all.map(\.change).max() ?? 0) * detail + Self.margin, n = Int((reach / Self.side).rounded(.up))
        close = []
        for j in -n...n { for i in -n...n {
            for k in cells[Self.cell(hero.x + Double(i) * Self.side, hero.z + Double(j) * Self.side)] ?? [] {
                let a = all[k], at = Vec2(Double(a.instance.x), Double(a.instance.z))
                if distance(at, hero) < a.change * detail + Self.margin, let wind = SoftWind(piece, at: at) { close.append((k, wind)) }
            }
        } }
    }
}
