// The benches of the synagogue on a Sabbath: nearly everybody of the neighbourhood sits there, on two rows along three walls.
import Foundation

extension Hall {
    /// A place on a bench in metres of the hall, the row, and a number that is the same every Sabbath.
    struct BenchPlace { let u, v: Double, row, number: Int }

    /// Where the neighbours sit, close together with a gap here and there. Nobody sits where the scene needs the room.
    func benches(free: [Vec2]) -> [BenchPlace] {
        let space = 0.78, kept = free.filter(contains)
        var out: [BenchPlace] = [], n = 0
        // The feet of the upper row stand on the lower bench between those who sit there.
        func fill(_ from: Double, _ to: Double, row: Int, _ at: (Double) -> Vec2) {
            var t = from + (row == 1 ? space / 2 : 0)
            while t <= to {
                n += 1
                let wave = sin(Double(n) * 78.233) * 43758.5453, chance = wave - wave.rounded(.down), p = at(t + 0.07 * (chance - 0.5)), world = self.at(p.x, p.z)
                if chance < (row == 0 ? 0.84 : 0.6), !kept.contains(where: { squared($0, world) < 0.86 * 0.86 }) { out.append(BenchPlace(u: p.x, v: p.z, row: row, number: n)) }
                t += space
            }
        }
        for row in [0, 1] {
            let side = row == 0 ? 5.72 : 6.15
            for s in [-1.0, 1] { fill(-5.9, 5.55, row: row) { Vec2(s * side, $0) } }
            fill(-4.7, 4.7, row: row) { Vec2($0, row == 0 ? -7.12 : -7.55) }
        }
        return out
    }
}

extension EpisodeScene {
    /// Everybody on the benches, looking at him. Whoever is there already stays.
    func seatNeighbours(_ hall: Hall) {
        for b in hall.benches(free: play.episode.script.lugares.values.map { Vec2($0[0], $0[1]) }) {
            let p = hall.at(b.u, b.v), local: Double = b.v < -6.5 ? .pi : b.u < 0 ? .pi / 2 : -.pi / 2, k = b.number
            let y = game.world.floor(p.x, p.z) + (b.row == 1 ? Hall.seats[0].top : 0)
            let look: StageLook = k % 5 == 3 ? .old(k) : k % 3 == 1 ? .woman(k + 2) : .man(k + 1)
            let who = stage.enter(play.full("banco#\(k)"), look, at: p, y: y, heading: local - hall.plan.rot + 0.16 * sin(Double(k) * 2.4), .seated(Hall.seats[0].top), k % 7 == 2 ? .folded : .rest)
            who?.watches = .hero
        }
    }
}
