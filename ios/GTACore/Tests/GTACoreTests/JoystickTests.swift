// Port of test/joystick.test.ts.
import XCTest
@testable import GTACore

final class JoystickTests: XCTestCase {
    let rest = ScreenPoint(x: 72, y: 712)

    func testOriginStaysNearTheRestingStick() {
        XCTAssertEqual(Joystick.origin(rest: rest, touch: ScreenPoint(x: 80, y: 700)), rest)
        XCTAssertEqual(Joystick.origin(rest: rest, touch: ScreenPoint(x: rest.x + Joystick.capture - 0.5, y: rest.y)), rest)
        let beyond = ScreenPoint(x: rest.x + Joystick.capture + 0.5, y: rest.y)
        XCTAssertEqual(Joystick.origin(rest: rest, touch: beyond), beyond)
        XCTAssertEqual(Joystick.origin(rest: rest, touch: ScreenPoint(x: 70, y: 500)), ScreenPoint(x: 70, y: 500))
    }

    func testReading() {
        func read(_ dx: Double, _ dy: Double) -> Stick { Joystick.vector(origin: rest, touch: ScreenPoint(x: rest.x + dx, y: rest.y + dy)) }
        XCTAssertEqual(read(0, 0), .zero)
        let half = read(0, -Joystick.radius / 2)
        XCTAssert(half.y == 0.5 && half.x == 0 && !half.run)
        let right = read(Joystick.radius / 4, 0)
        XCTAssert(right.x == 0.25 && right.y == 0)
        let far = read(300, 400)
        near(hypot(far.x, far.y), 1, 1e-12)
        near(hypot(far.knob.x, far.knob.y), Joystick.radius, 1e-9)
        XCTAssert(far.y < 0 && far.run)
        XCTAssertFalse(read(0, -Joystick.radius * Joystick.runRatio + 0.5).run)
        XCTAssertTrue(read(0, -Joystick.radius * Joystick.runRatio - 0.5).run)
    }
}
