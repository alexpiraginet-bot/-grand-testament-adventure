import XCTest
@testable import GTACore

final class LakeTests: XCTestCase {
    func testReflectionOnlyNearWater() {
        let t = Shared.terrain, shore = LakeShore(t)
        for (x, z) in [(-9.1, 35.1), (20.0, 340), (-60, 330), (0, 700), (-700, -700), (300, 100), (0, 210)] {
            var closest = Double.infinity
            for j in stride(from: -t.size / 2, through: t.size / 2, by: t.step) {
                for i in stride(from: -t.size / 2, through: t.size / 2, by: t.step) where t.heightAt(i, j) <= 0 { closest = min(closest, hypot(i - x, j - z)) }
            }
            // Between the range and the margin of one and a half cells both answers are right.
            if closest < LakeShore.range { XCTAssertTrue(shore.near(x, z), "\(x), \(z): \(closest)") }
            if closest > LakeShore.range + 45 { XCTAssertFalse(shore.near(x, z), "\(x), \(z): \(closest)") }
        }
    }

    func testTheLakeKeepsTheLastFourTouches() {
        var c = LakeContacts()
        c.strike(1, 1, strength: 0, time: 1)
        XCTAssertEqual(c.rings.map(\.w).max(), 0)
        for i in 1...6 { c.strike(Double(i), 0, strength: 2, time: Double(i)) }
        XCTAssertEqual(Set(c.rings.map(\.x)), [3, 4, 5, 6])
        XCTAssertTrue(c.rings.allSatisfy { $0.w == 1 })
    }
}
