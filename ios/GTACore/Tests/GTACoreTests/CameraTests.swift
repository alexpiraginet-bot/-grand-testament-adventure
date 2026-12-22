// Port of test/camera.test.ts.
import XCTest
@testable import GTACore

final class CameraTests: XCTestCase {
    let pivot = CamSpring.pivot, outward = CamSpring.outward

    func testSamePlaceAndSpeedWhateverTheFrameRate() {
        for dt in [1.0 / 144, 1.0 / 60, 1.0 / 30, 0.25] {
            var fine = Spring1(x: 3, v: -1), coarse = fine
            let n = Int((0.5 / dt).rounded())
            for _ in 0..<n { fine.step(to: 0, omega: pivot, dt: dt) }
            coarse.step(to: 0, omega: pivot, dt: Double(n) * dt)
            near(fine.x, coarse.x, 1e-12)
            near(fine.v, coarse.v, 1e-12)
        }
    }

    func testSettlesWithoutOvershoot() {
        var s = Spring1(x: 1), t = 0.0, low = 1.0
        let settle = 4.744 / pivot
        while t < settle { s.step(to: 0, omega: pivot, dt: 0.001); t += 0.001; low = min(low, s.x) }
        near(s.x, 0.05, 0.002)
        XCTAssertGreaterThanOrEqual(low, 0)
        XCTAssertLessThan(settle, 0.36)
    }

    func testTrailBehindARunner() {
        let v = 5.2, lag = 2 * v / pivot
        for dt in [1.0 / 144, 1.0 / 60, 1.0 / 30, 0.1, 0.25] {
            var s = Spring1(x: 0), x = 0.0, t = 0.0
            while t < 4 { s.step(from: x, to: x + v * dt, omega: pivot, dt: dt); x += v * dt; t += dt }
            near(x - s.x, lag, 1e-6)
        }
        near(lag, 0.742857, 1e-6)
        var held = Spring1(x: 0), x = 0.0, t = 0.0
        while t < 4 { x += v / 30; held.step(to: x, omega: pivot, dt: 1.0 / 30); t += 1.0 / 30 }
        XCTAssertGreaterThan(lag - (x - held.x), 0.08)
    }

    func testMovingTargetIsExact() {
        var a = Spring1(x: 2, v: -3), b = a
        let dt = 0.5 / 50
        for i in 0..<50 { a.step(from: 10 + 4 * Double(i) * dt, to: 10 + 4 * Double(i + 1) * dt, omega: pivot, dt: dt) }
        b.step(from: 10, to: 12, omega: pivot, dt: 0.5)
        near(a.x, b.x, 1e-9)
        near(a.v, b.v, 1e-9)
        var c = Spring1(x: 1, v: 0.5), d = c
        c.step(from: 3, to: 3, omega: 9, dt: 0.2)
        d.step(to: 3, omega: 9, dt: 0.2)
        near(c.x, d.x, 1e-12)
        near(c.v, d.v, 1e-12)
        let origin = Point3(x: 0, y: 1, z: 2)
        var p = Spring3(origin)
        p.step(from: origin, to: Point3(x: 1, y: 1, z: 2), omega: 10, dt: 0)
        XCTAssertEqual(p, Spring3(origin))
        p.step(from: origin, to: Point3(x: 1, y: 1, z: 2), omega: 10, dt: 0.1)
        XCTAssert(p.x.x > 0 && p.y.x == 1 && p.z.x == 2)
    }

    func testInvalidStepsChangeNothingAndSnapClearsVelocity() {
        var s = Spring1(x: 2, v: 1)
        for dt in [0, -1, Double.nan] { s.step(to: 0, omega: 10, dt: dt) }
        XCTAssertEqual(s, Spring1(x: 2, v: 1))
        var p = Spring3(Point3(x: 1, y: 2, z: 3))
        p.step(to: Point3(x: 9, y: 9, z: 9), omega: 10, dt: 0.1)
        p.snap(Point3(x: 4, y: 5, z: 6))
        XCTAssertEqual(p, Spring3(Point3(x: 4, y: 5, z: 6)))
    }

    func testBoomInAtOnceOutWithTheSpring() {
        var b = Spring1(x: 4.4)
        XCTAssertEqual(b.boom(allowed: 1.2, omega: outward, dt: 1.0 / 60), 1.2)
        let first = b.boom(allowed: 4.4, omega: outward, dt: 1.0 / 60)
        XCTAssert(first > 1.2 && first < 1.5)
        var t = 1.0 / 60
        while t < 4.744 / outward { b.boom(allowed: 4.4, omega: outward, dt: 1.0 / 60); t += 1.0 / 60 }
        XCTAssertGreaterThan(b.x, 4.4 - 0.05 * 3.2 - 0.01)
        for i in 0..<120 {
            let allowed = 4.4 - Double(i) * 0.03
            XCTAssertLessThanOrEqual(b.boom(allowed: allowed, omega: outward, dt: 1.0 / 60), allowed)
        }
        var c = Spring1(x: 1, v: 50)
        XCTAssertLessThanOrEqual(c.boom(allowed: 2, omega: outward, dt: 5), 2)
    }
}
