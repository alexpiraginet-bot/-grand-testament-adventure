// The people of the fairs: buyers before the counters, neighbours who talk by the walls and those who come and go. The web version
// has fewer; a tall screen shows only a narrow slice of the street, so its people have to stand closer along the way.
import Foundation

/// A stretch of street with a market, from where it is busiest.
public struct Fairway: Sendable {
    let way: [Segment], length: Double
    /// Metres from one group of people to the next, and the places where nobody walks into a scene.
    var gap = 1.5, clear: [Vec2] = []
}

extension RoutinePlanner {
    func throng() {
        for s in plan.market.suffix(plan.market.count - plan.firstOfFair) where s.merchant != nil { buyers(s) }
        for f in plan.fairs { passage(f) }
        toil()
    }

    /// At both ends of the counter; its middle is left to the hero.
    private func buyers(_ s: Station) {
        for side in r() < 0.5 ? [-1.0, 1] : [1.0, -1] where r() < 0.72 {
            for _ in 0..<5 {
                let p = buildingPoint(s, side * (0.86 + r() * 0.5), 0.92 + r() * 0.5)
                guard free(p, 1.0, vendor: true) else { continue }
                add(p, heading(from: p, to: buildingPoint(s, side * 0.3, 0)), Job(purpose: .shopper, watch: s.at, wait: 4 + r() * 9))
                break
            }
        }
    }

    private func passage(_ f: Fairway) {
        var gone = 0.0
        for s in f.way {
            let dx = s.bx - s.ax, dz = s.bz - s.az, length = hypot(dx, dz)
            guard length > 2, gone < f.length else { gone += length; continue }
            func at(_ d: Double, _ off: Double) -> Vec2 { Vec2(s.ax + (dx * d + dz * off) / length, s.az + (dz * d - dx * off) / length) }
            var d = 1.2
            while d < min(length - 0.6, f.length - gone) {
                for side in [-1.0, 1] {
                    let off = side * (0.98 + r() * r() * 2.4), p = at(d, off)
                    guard free(p, 1.22), !f.clear.contains(where: { distance($0, p) < 19 }) else { continue }
                    if abs(off) > 1.9 && r() < 0.42, pair(p, step(p, 1.26 + r() * 0.3, r() * 2 * .pi), 0, stay: r() < 0.7) { continue }
                    // They keep to their side, so that nobody walks into the hero.
                    let on = (r() < 0.5 ? -1.0 : 1) * (5 + r() * 11)
                    for reach in [on, on / 2, -on / 2] {
                        let q = at(max(0.6, min(length - 0.6, d + reach)), off + side * (r() - 0.4) * 0.6)
                        guard squared(p, q) > 6, space.clear(p, q), !f.clear.contains(where: { distance($0, q) < 19 }) else { continue }
                        add(p, heading(from: p, to: q), Job(purpose: .traveller, wait: r() < 0.25 ? r() * 4 : 0, route: [p, q]))
                        break
                    }
                }
                d += f.gap + r() * 1.3
            }
            gone += length
        }
    }
}
