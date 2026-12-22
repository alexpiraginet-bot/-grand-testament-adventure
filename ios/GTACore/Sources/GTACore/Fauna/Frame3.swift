// The arithmetic of a skeleton in double precision: where a bone is, how it is turned and how large it is.
import Foundation

typealias Double3 = SIMD3<Double>

extension SIMD3 where Scalar == Double {
    func dot(_ b: Self) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Self) -> Self { Self(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { dot(self).squareRoot() }
    var unit: Self { let l = length; return l > 0 ? self / l : self }
    func mixed(_ b: Self, _ t: Double) -> Self { self + (b - self) * t }
    var point: Point3 { Point3(x: x, y: y, z: z) }
    var float3: Float3 { Float3(Float(x), Float(y), Float(z)) }
}

extension Rotation3 {
    var unit: Rotation3 {
        let l = (x * x + y * y + z * z + w * w).squareRoot()
        return Rotation3(x: x / l, y: y / l, z: z / l, w: w / l)
    }
    func turned(_ v: Double3) -> Double3 {
        let q = Double3(x, y, z), a = q.cross(v) + v * w
        return v + q.cross(a) * 2
    }
    init(around a: Double3, _ angle: Double) { self.init(axis: a.point, angle) }

    /// The turn that takes the three axes to these directions, each of length 1 and square to the others.
    init(axes x: Double3, _ y: Double3, _ z: Double3) {
        let trace = x.x + y.y + z.z
        if trace > 0 {
            let s = 0.5 / (trace + 1).squareRoot()
            self.init(x: (y.z - z.y) * s, y: (z.x - x.z) * s, z: (x.y - y.x) * s, w: 0.25 / s)
        } else if x.x > y.y && x.x > z.z {
            let s = 2 * (1 + x.x - y.y - z.z).squareRoot()
            self.init(x: 0.25 * s, y: (y.x + x.y) / s, z: (z.x + x.z) / s, w: (y.z - z.y) / s)
        } else if y.y > z.z {
            let s = 2 * (1 + y.y - x.x - z.z).squareRoot()
            self.init(x: (y.x + x.y) / s, y: 0.25 * s, z: (z.y + y.z) / s, w: (z.x - x.z) / s)
        } else {
            let s = 2 * (1 + z.z - x.x - y.y).squareRoot()
            self.init(x: (z.x + x.z) / s, y: (z.y + y.z) / s, z: 0.25 * s, w: (x.y - y.x) / s)
        }
    }

    /// The shortest turn between two directions of length 1.
    init(from a: Double3, to b: Double3) {
        let w = a.dot(b) + 1
        if w < 1e-12 {
            self = abs(a.x) > abs(a.z) ? Rotation3(x: -a.y, y: a.x, z: 0, w: 0).unit : Rotation3(x: 0, y: -a.z, z: a.y, w: 0).unit
        } else {
            let c = a.cross(b)
            self = Rotation3(x: c.x, y: c.y, z: c.z, w: w).unit
        }
    }

    /// Constant speed along the short way.
    func slerped(to b: Rotation3, _ t: Double) -> Rotation3 {
        if t <= 0 { return self }
        if t >= 1 { return b }
        var c = x * b.x + y * b.y + z * b.z + w * b.w
        let sign = c < 0 ? -1.0 : 1.0
        c = abs(c)
        var u = 1 - t, v = t
        if c < 0.9995 {
            let angle = acos(c), s = sin(angle)
            u = sin((1 - t) * angle) / s
            v = sin(t * angle) / s
        }
        v *= sign
        return Rotation3(x: u * x + v * b.x, y: u * y + v * b.y, z: u * z + v * b.z, w: u * w + v * b.w).unit
    }
}

struct Frame3: Equatable {
    var at = Double3(0, 0, 0), turn = Rotation3(), size = 1.0

    static func * (a: Frame3, b: Frame3) -> Frame3 { Frame3(at: a.point(b.at), turn: a.turn * b.turn, size: a.size * b.size) }
    func point(_ p: Double3) -> Double3 { at + turn.turned(p * size) }
    /// The same point as seen from inside.
    func inside(_ p: Double3) -> Double3 { turn.inverse.turned(p - at) / size }
    var inverse: Frame3 { Frame3(at: turn.inverse.turned(-at) / size, turn: turn.inverse, size: 1 / size) }
    var matrix: Mat4 { Mat4(translation: at.float3, rotation: turn.float4, scale: Float3(repeating: Float(size))) }
}

/// The approach of three.js to a moving target, whatever the length of the frame.
func damped(_ a: Double, _ b: Double, _ rate: Double, _ dt: Double) -> Double { mix(a, b, 1 - exp(-rate * dt)) }
