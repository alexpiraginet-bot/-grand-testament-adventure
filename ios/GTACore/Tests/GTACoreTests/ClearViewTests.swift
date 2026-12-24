import XCTest
@testable import GTACore

/// Who stands in front of the lens leaves the picture, and nobody else does.
final class ClearViewTests: XCTestCase {
    /// The camera of the walk: 4.7 m behind him, 2.6 m high, and he stands at the origin.
    private let camera = CameraPose(eye: Point3(x: 0, y: 2.6, z: 4.7), target: Point3(x: 0, y: 1.5, z: 0), fov: 55)

    private func seen(_ x: Double, _ z: Double, height: Double = 1.75) -> Double { camera.seen(Point3(x: x, y: 0, z: z), height: height) }

    func testWhoStandsBetweenTheEyeAndHimLeavesThePicture() {
        // 1.6 m before the lens, his head reaches into the way to the feet of the hero.
        XCTAssertLessThan(seen(0, 3.1), 0.05)
        XCTAssertLessThan(seen(0.2, 2.9), 0.05)
        // Right under the lens nobody of 1.75 m is in the picture.
        XCTAssertEqual(seen(0, 4.6), 1, accuracy: 0.001)
        // A camera that a wall pushes down to his shoulder stands in the middle of who is there.
        let low = CameraPose(eye: Point3(x: 0, y: 1.7, z: 2.2), target: Point3(x: 0, y: 1.5, z: 0), fov: 55)
        XCTAssertLessThan(low.seen(Point3(x: 0.1, y: 0, z: 2.1)), 0.05)
    }

    func testAllOthersStay() {
        XCTAssertEqual(seen(1.3, 3.1), 1)
        XCTAssertEqual(seen(0, -1), 1)
        // Beside him, and in front of him at arm's length.
        XCTAssertEqual(seen(0.7, 0.2), 1)
        XCTAssertEqual(seen(0, 0.8), 1)
        // Behind the eye.
        XCTAssertEqual(seen(0, 6), 1)
        // Who lies on the ground hides nothing.
        XCTAssertEqual(seen(0, 3.1, height: 0.4), 1)
    }

    func testNobodyJumpsOutOfThePicture() {
        var last = seen(-2, 3.0)
        for i in 1...400 {
            let now = seen(-2 + Double(i) * 0.01, 3.0)
            XCTAssertLessThan(abs(now - last), 0.07)
            last = now
        }
    }
}
