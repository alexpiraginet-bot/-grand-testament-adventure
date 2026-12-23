import XCTest
@testable import GTACore

final class InlandTests: XCTestCase {
    /// A straight coast: the ground rises one centimetre a metre from the third column on.
    func testDistanceGrowsFromTheEdgeOfTheWater() {
        let n = 40, step = 10.0, h = (0..<n * n).map { Float(Double($0 % n) * step - 25) * 0.01 }
        let d = metresInland(h, side: n, step: step, most: 200)
        for j in [0, 17, n - 1] {
            XCTAssertEqual(d[j * n + 1], 0)
            for i in 3..<20 { XCTAssertEqual(d[j * n + i], Float(i) * 10 - 25, accuracy: i < 5 ? 1.6 : 0.01) }
        }
        XCTAssertEqual(d.max(), 200)
    }

    func testRoundLakeIsNearlyRoundAllAround() {
        let n = 81, h = (0..<n * n).map { k in Float(hypot(Double(k % n) - 40, Double(k / n) - 40) - 8) }
        let d = metresInland(h, side: n, step: 1)
        for turn in 0..<16 {
            let a = Double(turn) * .pi / 8, i = Int((40 + 30 * cos(a)).rounded()), j = Int((40 + 30 * sin(a)).rounded())
            let real = hypot(Double(i) - 40, Double(j) - 40) - 8
            XCTAssertEqual(Double(d[j * n + i]), real, accuracy: real * 0.09 + 0.4)
        }
    }

    func testTheBeachOfTheStoryIsNarrow() throws {
        let t = try Shared.world().terrain, d = metresInland(t.h, side: t.n, step: t.step), start = WorldMeta.point(t.meta.points.start)
        func at(_ p: Vec2) -> Float { d[Int(((p.z + t.size / 2) / t.step).rounded()) * t.n + Int(((p.x + t.size / 2) / t.step).rounded())] }
        XCTAssertLessThan(at(WorldMeta.point(t.meta.points.simao)), 14)
        XCTAssertGreaterThan(at(start), 120)
    }
}
