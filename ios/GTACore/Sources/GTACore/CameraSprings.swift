// Port of src/camera.ts: critically damped springs with exact, frame-rate independent steps.
import Foundation

public enum CamSpring {
    public static let pivot = 14.0
    public static let pivotReduced = 40.0
    public static let outward = 14.0
}

public struct Spring1: Equatable, Sendable {
    public var x: Double
    public var v: Double
    public init(x: Double, v: Double = 0) { self.x = x; self.v = v }

    public mutating func step(to target: Double, omega: Double, dt: Double) {
        guard dt > 0 else { return }
        let d = x - target
        let e = exp(-omega * dt)
        let tmp = (v + omega * d) * dt
        v = (v - omega * tmp) * e
        x = target + (d + tmp) * e
    }

    /// Target moves at constant speed from t0 to t1 during dt.
    public mutating func step(from t0: Double, to t1: Double, omega: Double, dt: Double) {
        guard dt > 0 else { return }
        let u = (t1 - t0) / dt
        let k = (2 * u) / omega
        var z = Spring1(x: x - t0 + k, v: v - u)
        z.step(to: 0, omega: omega, dt: dt)
        x = t1 + z.x - k
        v = z.v + u
    }

    /// Camera boom: in at once behind a wall, out with the spring, never past `allowed`.
    @discardableResult
    public mutating func boom(allowed: Double, omega: Double, dt: Double) -> Double {
        if allowed <= x { x = allowed; v = 0; return x }
        step(to: allowed, omega: omega, dt: dt)
        if x > allowed { x = allowed; v = 0 }
        return x
    }
}

public struct Spring3: Equatable, Sendable {
    public var x: Spring1
    public var y: Spring1
    public var z: Spring1
    public init(_ p: Point3) { x = Spring1(x: p.x); y = Spring1(x: p.y); z = Spring1(x: p.z) }

    public var point: Point3 { Point3(x: x.x, y: y.x, z: z.x) }

    public mutating func step(to t: Point3, omega: Double, dt: Double) {
        x.step(to: t.x, omega: omega, dt: dt)
        y.step(to: t.y, omega: omega, dt: dt)
        z.step(to: t.z, omega: omega, dt: dt)
    }

    public mutating func step(from a: Point3, to b: Point3, omega: Double, dt: Double) {
        x.step(from: a.x, to: b.x, omega: omega, dt: dt)
        y.step(from: a.y, to: b.y, omega: omega, dt: dt)
        z.step(from: a.z, to: b.z, omega: omega, dt: dt)
    }

    public mutating func snap(_ p: Point3) { self = Spring3(p) }
}
