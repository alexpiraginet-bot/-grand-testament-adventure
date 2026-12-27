import Foundation

/// The room that a thing takes up: all of it lies in this ball and in this upright box. A wall or a piece of ground is long and thin, and
/// so is somebody who stands: around them a ball alone would hold mostly air.
public struct Bulk: Sendable {
    public var center: Float3, radius: Float, half: Float3

    public init(_ center: Float3, _ radius: Float) { (self.center, self.radius, half) = (center, radius, Float3(repeating: radius)) }

    public init(_ center: Float3, half: Float3) { (self.center, self.half, radius) = (center, half, dot(half, half).squareRoot()) }

    public init(low: Float3, high: Float3) { self.init((low + high) / 2, half: (high - low) / 2) }

    /// The height that no part of it exceeds.
    public var top: Float { center.y + min(half.y, radius) }

    /// How far it reaches from the centre along a way that is `long` long.
    @inline(__always) public func reach(_ way: Float3, _ long: Float) -> Float {
        min(radius * long, abs(way.x) * half.x + abs(way.y) * half.y + abs(way.z) * half.z)
    }

    /// Where a matrix takes it.
    public func moved(by m: Mat4) -> Bulk {
        func way(_ c: Float4) -> Float3 { Float3(c.x, c.y, c.z) }
        let (x, y, z) = (way(m.c0), way(m.c1), way(m.c2)), at = m * Float4(center.x, center.y, center.z, 1)
        func size(_ v: Float3) -> Float3 { pointwiseMax(v, v * -1) }
        var b = Bulk(Float3(at.x, at.y, at.z), half: size(x) * half.x + size(y) * half.y + size(z) * half.z)
        b.radius = min(b.radius, radius * (dot(x, x) + dot(y, y) + dot(z, z)).squareRoot())
        return b
    }
}

/// How far the skin of a body lies from each of its joints. It tells what room the body takes up in a pose without working out its vertices:
/// each of them stays between the places to which its joints would take it.
public struct BodyRoom: Sendable {
    /// The room of all of it, and that of each of its parts: who stands before the lens may have only his head in the picture.
    public struct Pose: Sendable {
        public var whole: Bulk, parts: [Bulk]
        public init(_ whole: Bulk, _ parts: [Bulk] = []) { (self.whole, self.parts) = (whole, parts) }
        @inline(__always) public func isSeen(_ visible: (Bulk) -> Bool) -> Bool { visible(whole) && (parts.isEmpty || parts.contains(where: visible)) }
    }

    private static let most = 8
    /// For each part the joints that move it, with the box of what each of them holds.
    private let parts: [[(joint: Int, middle: Float3, half: Float3)]]

    public init(_ surfaces: [[SkinnedVertex]]) {
        var starts = [0]
        for s in surfaces { starts.append(starts.last! + s.count) }
        self.init(count: starts.last!) { i in
            let k = starts.lastIndex { $0 <= i && $0 < starts.last! }!, v = surfaces[k][i - starts[k]]
            return (Float3(v.px, v.py, v.pz), v.joints, SIMD4(v.weights.x, v.weights.y, v.weights.z, v.weights.w))
        }
    }

    public init(_ mesh: SoftMesh) {
        self.init(count: mesh.vertices.count) { i in
            let v = mesh.vertices[i]
            return (mesh.place(i), SIMD4(UInt16(v.joints.x), UInt16(v.joints.y), UInt16(v.joints.z), UInt16(v.joints.w)), SIMD4(Float(v.weights.x), Float(v.weights.y), Float(v.weights.z), Float(v.weights.w)))
        }
    }

    private init(count: Int, _ vertex: (Int) -> (at: Float3, joints: SIMD4<UInt16>, weights: SIMD4<Float>)) {
        typealias Box = (low: Float3, high: Float3)
        func grown(_ b: Box?, _ p: Float3) -> Box { b.map { (pointwiseMin($0.low, p), pointwiseMax($0.high, p)) } ?? (p, p) }
        func chief(_ v: (at: Float3, joints: SIMD4<UInt16>, weights: SIMD4<Float>)) -> Int {
            var k = 0
            for i in 1..<4 where v.weights[i] > v.weights[k] { k = i }
            return Int(v.joints[k])
        }
        // What each joint holds more than any other does, as the body was made.
        var own: [Int: Box] = [:]
        for i in 0..<count { let v = vertex(i), j = chief(v); own[j] = grown(own[j], v.at) }
        func box(_ g: some Sequence<Int>) -> Box { g.reduce(nil as Box?) { grown(grown($0, own[$1]!.low), own[$1]!.high) }! }
        func long(_ b: Box) -> Float { (b.high - b.low).max() }
        // The longest part is cut in two as long as there may be more of them.
        var groups = own.isEmpty ? [] : [own.keys.sorted()]
        while groups.count < Self.most, let k = groups.indices.filter({ groups[$0].count > 1 }).max(by: { long(box(groups[$0])) < long(box(groups[$1])) }) {
            let b = box(groups[k]), size = b.high - b.low, axis = size.x >= size.y && size.x >= size.z ? 0 : size.y >= size.z ? 1 : 2
            let along = groups[k].sorted { own[$0]!.low[axis] + own[$0]!.high[axis] < own[$1]!.low[axis] + own[$1]!.high[axis] }
            let cut = (1..<along.count).min { max(long(box(along[..<$0])), long(box(along[$0...]))) < max(long(box(along[..<$1])), long(box(along[$1...]))) }!
            groups[k] = Array(along[..<cut])
            groups.append(Array(along[cut...]))
        }
        var part: [Int: Int] = [:]
        for (k, g) in groups.enumerated() { for j in g { part[j] = k } }
        var held = [[Int: Box]](repeating: [:], count: groups.count)
        for i in 0..<count {
            let v = vertex(i), k = part[chief(v)]!
            for n in 0..<4 where v.weights[n] > 0 { let j = Int(v.joints[n]); held[k][j] = grown(held[k][j], v.at) }
        }
        parts = held.map { h in h.keys.sorted().map { ($0, (h[$0]!.low + h[$0]!.high) / 2, (h[$0]!.high - h[$0]!.low) / 2) } }
    }

    /// `joints` gives the matrix of each, `root` takes the model to the world, and `more` is what cloth and wind add to every side.
    public func taken(root: Mat4, more: Float, _ joints: (Int) -> Mat4) -> Pose {
        var all = (Float3(repeating: .infinity), Float3(repeating: -.infinity)), made: [Bulk] = []
        made.reserveCapacity(parts.count)
        for part in parts {
            var low = Float4(repeating: .infinity), high = Float4(repeating: -.infinity)
            for p in part {
                // The last row of a joint is free for other numbers, as those of the folds.
                var joint = joints(p.joint)
                (joint.c0.w, joint.c1.w, joint.c2.w, joint.c3.w) = (0, 0, 0, 1)
                // As `Bulk.moved`, without the ball: this runs for every joint of everybody in every frame.
                let m = root * joint, zero = Float4(repeating: 0)
                func size(_ v: Float4) -> Float4 { v.replacing(with: zero - v, where: v .< zero) }
                let at = m.c0 * p.middle.x + m.c1 * p.middle.y + m.c2 * p.middle.z + m.c3, half = size(m.c0) * p.half.x + size(m.c1) * p.half.y + size(m.c2) * p.half.z
                let from = at - half, to = at + half
                low.replace(with: from, where: from .< low)
                high.replace(with: to, where: to .> high)
            }
            let least = Float3(low.x - more, low.y - more, low.z - more), most = Float3(high.x + more, high.y + more, high.z + more)
            made.append(Bulk(low: least, high: most))
            all = (pointwiseMin(all.0, least), pointwiseMax(all.1, most))
        }
        return Pose(Bulk(low: all.0, high: all.1), made)
    }
}
