import Foundation

/// A mesh in parts, each of which lies in one place, so that a pass sends only the parts that it shows.
public struct MeshParts: Sendable {
    public struct Part: Sendable {
        public var indices: Range<Int>, bulk: Bulk
        public init(_ indices: Range<Int>, _ bulk: Bulk) { (self.indices, self.bulk) = (indices, bulk) }
    }
    public private(set) var parts: [Part]

    public init(_ parts: [Part] = []) { self.parts = parts }

    /// Puts the triangles of each square of `side` metres together, one square beside the next, and leaves their order inside of it.
    /// `place` tells where a vertex is.
    public init(cutting indices: inout [UInt32], side: Float, _ place: (Int) -> Float3) {
        var squares: [SIMD2<Int32>: Int] = [:], keys: [SIMD2<Int32>] = [], owner = [Int32](repeating: 0, count: indices.count / 3), counts: [Int] = []
        var low: [Float3] = [], high: [Float3] = []
        for t in owner.indices {
            let a = place(Int(indices[t * 3])), b = place(Int(indices[t * 3 + 1])), c = place(Int(indices[t * 3 + 2]))
            let key = SIMD2(Int32(((a.x + b.x + c.x) / 3 / side).rounded(.down)), Int32(((a.z + b.z + c.z) / 3 / side).rounded(.down)))
            var k = squares[key] ?? -1
            if k < 0 {
                k = keys.count
                squares[key] = k
                keys.append(key); counts.append(0); low.append(a); high.append(a)
            }
            owner[t] = Int32(k)
            counts[k] += 3
            low[k] = pointwiseMin(low[k], pointwiseMin(a, pointwiseMin(b, c)))
            high[k] = pointwiseMax(high[k], pointwiseMax(a, pointwiseMax(b, c)))
        }
        // Along a curve that stays near itself, so that what is seen together also lies together in the list.
        let first = keys.reduce(SIMD2<Int32>(.max, .max)) { pointwiseMin($0, $1) }
        func along(_ k: Int) -> UInt64 { let d = keys[k] &- first; return Self.spread(UInt32(d.x)) | Self.spread(UInt32(d.y)) << 1 }
        let order = keys.indices.map { (at: along($0), k: $0) }.sorted { $0.at < $1.at }.map(\.k)
        var starts = [Int](repeating: 0, count: keys.count), next = 0
        parts = order.map { k in
            starts[k] = next
            next += counts[k]
            return Part(starts[k]..<next, Bulk(low: low[k], high: high[k]))
        }
        var sorted = [UInt32](repeating: 0, count: next)
        for t in owner.indices {
            let k = Int(owner[t])
            for i in 0..<3 { sorted[starts[k] + i] = indices[t * 3 + i] }
            starts[k] += 3
        }
        indices = sorted
    }

    /// The bits of a number with room between them for those of another.
    private static func spread(_ v: UInt32) -> UInt64 {
        var x = UInt64(v)
        x = (x | x << 16) & 0x0000_ffff_0000_ffff
        x = (x | x << 8) & 0x00ff_00ff_00ff_00ff
        x = (x | x << 4) & 0x0f0f_0f0f_0f0f_0f0f
        x = (x | x << 2) & 0x3333_3333_3333_3333
        return (x | x << 1) & 0x5555_5555_5555_5555
    }

    /// All of it moved, and thicker.
    public func moved(by way: Float3, thicker: Float3) -> MeshParts {
        MeshParts(parts.map { Part($0.indices, Bulk($0.bulk.center + way, half: $0.bulk.half + thicker)) })
    }

    /// The stretches of the list to draw. What lies between two parts that are seen goes along when it is shorter than `gap` indices:
    /// a few triangles in vain cost less than one more call.
    public func runs(gap: Int = 900, _ visible: (Bulk) -> Bool, _ draw: (Range<Int>) -> Void) {
        var run = 0..<0
        for p in parts where visible(p.bulk) {
            if run.isEmpty { run = p.indices; continue }
            if p.indices.lowerBound - run.upperBound < gap { run = run.lowerBound..<p.indices.upperBound; continue }
            draw(run)
            run = p.indices
        }
        if !run.isEmpty { draw(run) }
    }
}
