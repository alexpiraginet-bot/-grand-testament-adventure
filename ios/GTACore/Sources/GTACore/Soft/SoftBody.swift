// The joints of one soft thing in one moment.
import Foundation

/// A clip of a piece at some second of it. Clip −1 is the thing at rest.
public struct SoftPlay: Equatable, Sendable {
    public var clip: Int, time: Double
    public init(_ clip: Int, _ time: Double) { self.clip = clip; self.time = time }
    public static let rest = SoftPlay(-1, 0)
}

public struct SoftBody: Sendable {
    public let piece: SoftPiece
    /// From the thing at rest to where it is now, one for each joint: what the vertex function needs. At most 64, so 4 096 bytes.
    public private(set) var joints: [Mat4]

    public init(_ piece: SoftPiece) { self.piece = piece; joints = [Mat4](repeating: .identity, count: piece.joints.count) }

    /// `share` of `b` over `a`. Nothing is allocated here.
    public mutating func pose(_ a: SoftPlay, _ b: SoftPlay = .rest, share: Double = 0) {
        let k = Float(clamp(share)), from = Moment(a, piece), to = Moment(b, piece)
        for j in piece.joints.indices {
            var (q, p) = k < 1 ? piece.joint(j, from) : piece.joint(j, to)
            if k > 0, k < 1 {
                let (r, s) = piece.joint(j, to)
                q = nearby(q, r, k)
                p += (s - p) * k
            }
            joints[j] = skinning(turn: q, place: p, rest: piece.joints[j])
        }
    }

    /// Joints that something else drives, such as a rope.
    public mutating func pose(_ matrices: [Mat4]) {
        guard matrices.count == joints.count else { return }
        for j in joints.indices { joints[j] = matrices[j] }
    }

    /// Where a vertex is now, as the vertex function finds it. For tests and for things that hang on it.
    public func place(_ i: Int, of mesh: SoftMesh) -> Float3 {
        let v = mesh.vertices[i], p = mesh.place(i)
        var out = Float3()
        for k in 0..<4 where v.weights[k] > 0 { out += joints[Int(v.joints[k])].point(p) * Float(v.weights[k]) }
        return out / 255
    }
}

/// Two frames of a clip and how far the time is between them.
struct Moment {
    var clip = -1, a = 0, b = 0, k: Float = 0

    init(_ play: SoftPlay, _ piece: SoftPiece) {
        guard piece.clips.indices.contains(play.clip), play.time.isFinite else { return }
        clip = play.clip
        let c = piece.clips[clip], n = c.frames
        var f = play.time * SoftFile.rate
        if c.loops { f -= (f / Double(n)).rounded(.down) * Double(n) } else { f = clamp(f, 0, Double(n - 1)) }
        a = min(Int(f), n - 1)
        b = c.loops ? (a + 1) % n : min(a + 1, n - 1)
        k = Float(f - Double(a))
    }
}

extension SoftPiece {
    func joint(_ j: Int, _ m: Moment) -> (Float4, Float3) {
        guard m.clip >= 0 else { return (Float4(0, 0, 0, 1), joints[j]) }
        let c = clips[m.clip], a = m.a * joints.count + j, b = m.b * joints.count + j
        let p = c.places[a], q = c.places[b], from = Float3(Float(p.x), Float(p.y), Float(p.z)), to = Float3(Float(q.x), Float(q.y), Float(q.z))
        return (nearby(Float4(c.turns[a]) / 32767, Float4(c.turns[b]) / 32767, m.k), c.low + c.step * (from + (to - from) * m.k))
    }
}

/// Straight blend of two turns by the short way. Between frames and between clips that are alike it is as good as the round one.
@inline(__always) private func nearby(_ a: Float4, _ b: Float4, _ k: Float) -> Float4 {
    let q = a * (1 - k) + ((a * b).sum() < 0 ? -b : b) * k, l = (q * q).sum()
    return l > 1e-9 ? q / l.squareRoot() : a
}

/// Turns around `rest` and goes to `place`.
@inline(__always) func skinning(turn q: Float4, place p: Float3, rest r: Float3, scale: Float3 = Float3(1, 1, 1)) -> Mat4 {
    var m = Mat4(translation: p, rotation: q, scale: scale)
    let moved = m.c0 * r.x + m.c1 * r.y + m.c2 * r.z
    m.c3 -= Float4(moved.x, moved.y, moved.z, 0)
    return m
}
