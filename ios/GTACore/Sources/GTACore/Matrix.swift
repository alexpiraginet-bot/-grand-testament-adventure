// Column-major float matrices with the memory layout of float4x4 in Metal. No simd module, so it builds anywhere.
import Foundation

public typealias Float3 = SIMD3<Float>
public typealias Float4 = SIMD4<Float>

public func dot(_ a: Float3, _ b: Float3) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
public func cross(_ a: Float3, _ b: Float3) -> Float3 {
    Float3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
func cross(_ a: Triple, _ b: Triple) -> Triple { Triple(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
public func normalized(_ a: Float3) -> Float3 {
    let l = dot(a, a).squareRoot()
    return l > 1e-12 ? a / l : Float3(0, 1, 0)
}

public struct Mat4: Equatable, Sendable {
    public var c0, c1, c2, c3: Float4
    public init(_ c0: Float4, _ c1: Float4, _ c2: Float4, _ c3: Float4) { self.c0 = c0; self.c1 = c1; self.c2 = c2; self.c3 = c3 }
    /// The matrices of a file, each of 16 numbers, column after column.
    static func list(_ m: [Float]) -> [Mat4] {
        stride(from: 0, to: m.count - 15, by: 16).map { o in
            func column(_ c: Int) -> Float4 { Float4(m[o + c], m[o + c + 1], m[o + c + 2], m[o + c + 3]) }
            return Mat4(column(0), column(4), column(8), column(12))
        }
    }
    public static let identity = Mat4(Float4(1, 0, 0, 0), Float4(0, 1, 0, 0), Float4(0, 0, 1, 0), Float4(0, 0, 0, 1))

    public static func * (m: Mat4, v: Float4) -> Float4 {
        let xy = m.c0 * v.x + m.c1 * v.y
        let zw = m.c2 * v.z + m.c3 * v.w
        return xy + zw
    }
    public static func * (a: Mat4, b: Mat4) -> Mat4 { Mat4(a * b.c0, a * b.c1, a * b.c2, a * b.c3) }

    public func point(_ p: Float3) -> Float3 {
        let v = self * Float4(p.x, p.y, p.z, 1)
        return Float3(v.x, v.y, v.z)
    }

    public static func translation(_ t: Float3) -> Mat4 {
        Mat4(Float4(1, 0, 0, 0), Float4(0, 1, 0, 0), Float4(0, 0, 1, 0), Float4(t.x, t.y, t.z, 1))
    }

    public static func rotationY(_ a: Float) -> Mat4 {
        let c = cos(a), s = sin(a)
        return Mat4(Float4(c, 0, -s, 0), Float4(0, 1, 0, 0), Float4(s, 0, c, 0), Float4(0, 0, 0, 1))
    }

    public init(translation t: Float3, rotation q: Float4, scale s: Float3) {
        let x = q.x, y = q.y, z = q.z, w = q.w
        let xx = x * x, yy = y * y, zz = z * z
        let xy = x * y, xz = x * z, yz = y * z
        let wx = w * x, wy = w * y, wz = w * z
        c0 = Float4(1 - 2 * (yy + zz), 2 * (xy + wz), 2 * (xz - wy), 0) * s.x
        c1 = Float4(2 * (xy - wz), 1 - 2 * (xx + zz), 2 * (yz + wx), 0) * s.y
        c2 = Float4(2 * (xz + wy), 2 * (yz - wx), 1 - 2 * (xx + yy), 0) * s.z
        c3 = Float4(t.x, t.y, t.z, 1)
    }

    /// Right-handed view, looking down -Z.
    public static func look(from eye: Float3, to target: Float3, up: Float3 = Float3(0, 1, 0)) -> Mat4 {
        let back = normalized(eye - target)
        let right = normalized(cross(up, back))
        let top = cross(back, right)
        return Mat4(Float4(right.x, top.x, back.x, 0), Float4(right.y, top.y, back.y, 0), Float4(right.z, top.z, back.z, 0),
                    Float4(-dot(right, eye), -dot(top, eye), -dot(back, eye), 1))
    }

    /// Infinite far plane with reversed depth: 1 at `near`, 0 at infinity.
    public static func perspective(fovY: Float, aspect: Float, near: Float) -> Mat4 {
        let f = 1 / tan(fovY / 2)
        return Mat4(Float4(f / aspect, 0, 0, 0), Float4(0, f, 0, 0), Float4(0, 0, 0, -1), Float4(0, 0, near, 0))
    }

    /// Orthographic box in front of the eye, depth 0 at near and 1 at far.
    public static func orthographic(halfWidth w: Float, halfHeight h: Float, near: Float, far: Float) -> Mat4 {
        let d = 1 / (near - far)
        return Mat4(Float4(1 / w, 0, 0, 0), Float4(0, 1 / h, 0, 0), Float4(0, 0, d, 0), Float4(0, 0, near * d, 1))
    }
}

/// Shortest-path spherical interpolation.
public func slerp(_ a: Float4, _ b: Float4, _ t: Float) -> Float4 {
    var end = b
    var d = (a * b).sum()
    if d < 0 { d = -d; end = -b }
    if d > 0.9995 {
        let q = a + (end - a) * t
        return q / (q * q).sum().squareRoot()
    }
    let angle = acos(d), s = sin(angle)
    return a * (sin((1 - t) * angle) / s) + end * (sin(t * angle) / s)
}
