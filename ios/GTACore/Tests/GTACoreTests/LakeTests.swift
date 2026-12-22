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

    func testRingsFollowStepsAndStrokes() {
        var c = LakeContacts()
        c.wade(Vec2(0, 0), speed: 1.4, ground: 0.2, time: 1)
        XCTAssertEqual(c.rings.map(\.w).max(), 0, "a dry step leaves no ring")
        for i in 0..<120 { c.wade(Vec2(Double(i) * 1.4 / 60, 0), speed: 1.4, ground: -0.2, time: 1 + Double(i) / 60) }
        XCTAssertEqual(c.rings.filter { $0.w > 0 }.count, 4)
        var s = LakeContacts(), touches = 0
        for i in 0..<240 {
            let before = s.rings
            s.swim(Vec2(0, 0), heading: 0, stroke: Double(i) / 60 * .pi, speed: 1, swimming: true, entry: 0, time: Double(i) / 60)
            if before != s.rings { touches += 1 }
        }
        XCTAssertEqual(touches, 4, "two strokes in four seconds: hands and feet of each")
        XCTAssertTrue(s.rings.allSatisfy { abs($0.x) < 0.4 && $0.w > 0 })
    }
}
