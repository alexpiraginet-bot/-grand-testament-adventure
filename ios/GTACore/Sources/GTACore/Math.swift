import Foundation

/// Ground-plane point in metres: x grows east, z grows south.
public struct Vec2: Equatable, Codable, Sendable {
    public var x: Double
    public var z: Double
    public init(x: Double, z: Double) { self.x = x; self.z = z }
    public init(_ x: Double, _ z: Double) { self.x = x; self.z = z }
}

public struct Point3: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }
    public init(_ p: Vec2, y: Double) { x = p.x; self.y = y; z = p.z }
}

@inlinable public func clamp(_ n: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { max(lo, min(hi, n)) }
@inlinable public func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inlinable public func ease(_ t: Double) -> Double {
    let f = clamp(t)
    return f * f * (3 - 2 * f)
}
@inlinable public func lerpAngle(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + atan2(sin(b - a), cos(b - a)) * t
}
@inlinable public func towards(_ a: Double, _ b: Double, _ step: Double) -> Double { a + clamp(b - a, -step, step) }
@inlinable public func distance(_ a: Vec2, _ b: Vec2) -> Double { hypot(a.x - b.x, a.z - b.z) }
