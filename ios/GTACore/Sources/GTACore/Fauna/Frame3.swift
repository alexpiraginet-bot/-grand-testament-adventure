// The arithmetic of a skeleton in double precision: where a bone is, how it is turned and how large it is.
import Foundation

typealias Double3 = SIMD3<Double>

extension SIMD3 where Scalar == Double {
    func mixed(_ b: Self, _ t: Double) -> Self { mixed(with: b, t) }
    var point: Point3 { Point3(self) }
    var float3: Float3 { Float3(Float(x), Float(y), Float(z)) }
}

extension Rotation3 {
    init(around a: Double3, _ angle: Double) { self.init(axis: a, angle) }
}

struct Frame3: Equatable {
    var at = Double3(0, 0, 0), turn = Rotation3(), size = 1.0

    static func * (a: Frame3, b: Frame3) -> Frame3 { Frame3(at: a.point(b.at), turn: a.turn * b.turn, size: a.size * b.size) }
    func point(_ p: Double3) -> Double3 { at + turn.turning(p * size) }
    /// The same point as seen from inside.
    func inside(_ p: Double3) -> Double3 { turn.inverse.turning(p - at) / size }
    var inverse: Frame3 { Frame3(at: turn.inverse.turning(-at) / size, turn: turn.inverse, size: 1 / size) }
    var matrix: Mat4 { Mat4(translation: at.float3, rotation: turn.float4, scale: Float3(repeating: Float(size))) }
}

/// The approach of three.js to a moving target, whatever the length of the frame.
func damped(_ a: Double, _ b: Double, _ rate: Double, _ dt: Double) -> Double { mix(a, b, 1 - exp(-rate * dt)) }
