import XCTest
@testable import GTACore

final class NearThingsTests: XCTestCase {
    /// `HouseView` shows the stones of a monument from 60 m on. He runs at less than 8 m/s, so they have three seconds to be made.
    func testWhatHeRunsToIsReadyInTime() {
        let places = (0..<40).map { Vec2(Double($0 % 8) * 70, Double($0 / 8) * 90) }
        var things = NearThings(places, near: 90, far: 120), since: [Int: Double] = [:], made = 0
        for step in 0..<6000 {
            let t = Double(step) / 60, p = Vec2(-100 + 8 * t, 180 + 60 * sin(t / 9)), change = things.update(p)
            for i in change.new { XCTAssertNil(since[i]); since[i] = t; made += 1 }
            for i in change.old { XCTAssertNotNil(since.removeValue(forKey: i)); XCTAssertGreaterThan(distance(places[i], p), 120) }
            for i in places.indices where distance(places[i], p) < 60 { XCTAssertGreaterThan(t - (since[i] ?? t), t < 6 ? -1 : 3, "\(i) at \(t)") }
            XCTAssertEqual(Set(since.keys), things.held)
        }
        XCTAssertGreaterThan(made, 15)
        XCTAssertLessThan(things.held.count, 14)
    }

    /// Whoever walks up and down at the edge does not make the same thing again and again.
    func testNothingIsMadeTwiceAtTheEdge() {
        var things = NearThings([Vec2(0, 0)], near: 90, far: 120), made = 0
        for step in 0..<600 { made += things.update(Vec2(100 + 14 * sin(Double(step) / 20), 0)).new.count }
        XCTAssertEqual(made, 1)
    }
}
