// Continuous recordings of people who walk, as ios/tools/andar/gravar.py wrote them, with what a search needs to find a moment in them.
// Source: The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura, CC BY 4.0.
import Foundation

/// Every moment lies in the axes of the way: x to the left, y up, z ahead, places in lengths of the leg from the point of the way under the body.
public struct MotionLibrary: Sendable {
    /// One recorded manner. `mean` is how the person held each part, against the way, the same on both sides.
    struct Take: Sendable {
        let name: String, mean: [SIMD4<Double>], pieces: Range<Int>
        /// How far a moment usually is from the most similar one elsewhere: what a small difference is.
        var grain: Float = 1
    }
    /// A stretch without a cut.
    struct Piece: Sendable { let start, count, take: Int }
    /// Seconds until each foot comes down and until it leaves the ground, left and right, and those of the whole stride.
    struct Beat: Sendable {
        var strike = SIMD2<Double>(1, 1), lift = SIMD2<Double>(1, 1), stride = 1.0
        func isDown(_ foot: Int) -> Bool { lift[foot] < strike[foot] }
    }
    /// What two moments are compared by: feet and their speeds, the speed of the hips, the seconds of a stride; then the way of the next 0.7 s.
    struct Feature: Sendable {
        var body = SIMD16<Float>(repeating: 0), way = SIMD8<Float>(repeating: 0)
        /// The same moment in a mirror.
        var mirrored: Feature {
            let b = body, w = way
            return Feature(body: SIMD16(-b[3], b[4], b[5], -b[0], b[1], b[2], -b[9], b[10], b[11], -b[6], b[7], b[8], -b[12], b[13], b[14], b[15]),
                           way: SIMD8(-w[0], w[1], -w[2], w[3], -w[4], w[5], -w[6], -w[7]))
        }
    }

    static let rate = 60.0, hop = 2, times = [0.2, 0.4, 0.7]
    /// How far apart two moments may be in each number and still look alike: places, speeds, the way.
    static let bodyScale: SIMD16<Float> = {
        let foot = SIMD3<Float>(9, 9, 9), fast = SIMD3<Float>(1.1, 1.1, 1.1)
        return SIMD16(foot.x, foot.y, foot.z, foot.x, foot.y, foot.z, fast.x, fast.y, fast.z, fast.x, fast.y, fast.z, 2.4, 2.4, 2.4, 7)
    }()
    private static let wayScale = SIMD8<Float>(8, 12, 6, 8, 4.5, 5.5, 3.2, 2.2)

    private(set) var takes: [Take]
    let pieces: [Piece], count: Int
    private let numbers: [Int16], columns: Int, column: [Int]
    /// Every second frame of the file, and its feet: 1 left down, 2 right down, 4 too near the end of its piece to begin there.
    private(set) var features: [Feature] = [], states: [UInt8] = []
    /// Radians to the left that he has gone round since the start of his piece, for every frame.
    private(set) var around: [Float] = []

    private struct Head: Decodable {
        struct Take: Decodable { let name: String, pieces: [[Int]], mean: [[Double]] }
        let version, columns, frames: Int, rate: Double, parts: [Int], takes: [Take]
    }

    public init(_ data: Data) throws {
        func broken(_ text: String) -> WalkLibrary.Broken { WalkLibrary.Broken(text) }
        guard data.count > 8, data.prefix(4) == Data("PMOV".utf8) else { throw broken("As gravações de movimento não abriram.") }
        let long = Int(data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }), first = 8 + long
        guard data.count > first else { throw broken("As gravações de movimento estão incompletas.") }
        let head = try JSONDecoder().decode(Head.self, from: data.subdata(in: data.startIndex + 8..<data.startIndex + first)), parts = WalkPose.Part.allCases.count
        guard head.version == 1, head.rate == Self.rate, head.columns == 3 * head.parts.count + 16, head.parts.allSatisfy({ (0..<parts).contains($0) }),
              data.count == first + 2 * head.columns * head.frames, head.takes.allSatisfy({ $0.mean.count == parts && $0.mean.allSatisfy { $0.count == 4 } })
        else { throw broken("As gravações de movimento são de outra versão.") }
        columns = head.columns
        count = head.frames
        column = head.parts
        numbers = data.withUnsafeBytes { raw in (0..<head.columns * head.frames).map { Int16(littleEndian: raw.loadUnaligned(fromByteOffset: first + 2 * $0, as: Int16.self)) } }
        var takes: [Take] = [], pieces: [Piece] = []
        for (i, t) in head.takes.enumerated() {
            let from = pieces.count
            for p in t.pieces {
                guard p.count == 2, p[0] >= 0, p[1] > 8, p[0] + p[1] <= head.frames else { throw broken("Um trecho gravado está quebrado.") }
                pieces.append(Piece(start: p[0], count: p[1], take: i))
            }
            takes.append(Take(name: t.name, mean: t.mean.map { SIMD4($0[0], $0[1], $0[2], $0[3]) }, pieces: from..<pieces.count))
        }
        (self.takes, self.pieces) = (takes, pieces)
        var features = [Feature](repeating: Feature(), count: (count + 1) / Self.hop), states = [UInt8](repeating: 4, count: features.count)
        for p in pieces {
            for i in stride(from: (p.start + 1) / 2 * 2, to: p.start + p.count - 1, by: Self.hop) {
                features[i / Self.hop] = feature(i, p)
                let b = beat(i, mirrored: false)
                states[i / Self.hop] = (b.isDown(0) ? 1 : 0) | (b.isDown(1) ? 2 : 0) | (i + 20 > p.start + p.count ? 4 : 0)
            }
        }
        (self.features, self.states) = (features, states)
        var around = [Float](repeating: 0, count: count)
        for p in pieces { for i in p.start + 1..<p.start + p.count { around[i] = around[i - 1] + Float((way(i - 1).bend + way(i).bend) / 2 / Self.rate) } }
        self.around = around
        for k in self.takes.indices { self.takes[k].grain = grain(self.takes[k]) }
    }

    private func grain(_ t: Take) -> Float {
        var all: [Int] = [], near: [Float] = []
        for p in t.pieces { for i in (pieces[p].start + 1) / 2..<(pieces[p].start + pieces[p].count - 1) / 2 where states[i] & 4 == 0 { all.append(i) } }
        for i in stride(from: 0, to: all.count, by: max(1, all.count / 24)) {
            var best = Float.infinity
            for j in all where abs(j - all[i]) > 20 && states[j] == states[all[i]] { best = min(best, Self.distance(features[j], features[all[i]])) }
            if best < .infinity { near.append(best) }
        }
        return near.isEmpty ? 1 : max(0.05, near.sorted()[near.count / 2])
    }
    static func distance(_ a: Feature, _ b: Feature) -> Float {
        let d = a.body - b.body, w = a.way - b.way
        return (d * d).sum() + (w * w).sum()
    }

    func take(_ name: String) -> Int? { takes.firstIndex { $0.name == name } }

    private func number(_ frame: Int, _ c: Int) -> Double { Double(numbers[frame * columns + c]) }
    private func place(_ frame: Int, _ i: Int) -> SIMD3<Double> {
        let c = 3 * column.count + 3 * i
        return SIMD3(number(frame, c), number(frame, c + 1), number(frame, c + 2)) / 10000
    }
    /// Lengths of the leg per second, and radians per second to the left.
    func way(_ frame: Int) -> (speed: Double, bend: Double) { let c = 3 * column.count + 9; return (number(frame, c) / 4096, number(frame, c + 1) / 4096) }
    func beat(_ frame: Int, mirrored: Bool) -> Beat {
        let c = 3 * column.count + 11, l = SIMD2(number(frame, c + 1), number(frame, c + 2)) / 1000, r = SIMD2(number(frame, c + 3), number(frame, c + 4)) / 1000
        let a = mirrored ? r : l, b = mirrored ? l : r
        return Beat(strike: SIMD2(a.x, b.x), lift: SIMD2(a.y, b.y), stride: number(frame, c) / 4096)
    }

    private func feature(_ i: Int, _ p: Piece) -> Feature {
        let a = max(p.start, i - 1), b = min(p.start + p.count - 1, i + 1), seconds = Double(b - a) / Self.rate
        func speed(_ k: Int) -> SIMD3<Double> { (place(b, k) - place(a, k)) / seconds }
        var f = Feature(), x = 0.0, z = 0.0, yaw = 0.0, k = 0, at = i
        for (n, v) in [place(i, 1), place(i, 2), speed(1), speed(2), speed(0)].enumerated() { for j in 0..<3 { f.body[3 * n + j] = Float(v[j]) } }
        f.body[15] = Float(beat(i, mirrored: false).stride)
        // Where his way takes him. Behind the end of a piece it goes on as it was.
        for n in 1...Int(Self.times.last! * Self.rate + 0.5) {
            let w = way(at)
            yaw += w.bend / Self.rate
            x += sin(yaw) * w.speed / Self.rate
            z += cos(yaw) * w.speed / Self.rate
            at = min(at + 1, p.start + p.count - 1)
            if n == Int((Self.times[k] * Self.rate).rounded()) {
                f.way[2 * k] = Float(x)
                f.way[2 * k + 1] = Float(z)
                if k > 0 { f.way[5 + k] = Float(yaw) }
                k += 1
            }
        }
        return Self.scaled(f)
    }
    static func scaled(_ f: Feature) -> Feature { Feature(body: f.body * bodyScale, way: f.way * wayScale) }

    /// Only the place of the hips, of the left ankle or of the right one, 0 to 2.
    func place(_ at: Double, _ p: Piece, _ j: Int, mirrored: Bool) -> SIMD3<Double> {
        let x = clamp(at, Double(p.start), Double(p.start + p.count - 1)), i = min(p.start + p.count - 2, Int(x)), k = x - Double(i)
        let n = mirrored && j > 0 ? 3 - j : j, v = place(i, n) * (1 - k) + place(i + 1, n) * k
        return mirrored ? v * SIMD3(-1.0, 1, 1) : v
    }

    /// The body between two frames, into a pose that is there already.
    func sample(_ at: Double, _ p: Piece, mirrored: Bool, into pose: inout WalkPose) {
        let x = clamp(at, Double(p.start), Double(p.start + p.count - 1)), i = min(p.start + p.count - 2, Int(x)), k = x - Double(i), low = 1 / 32767.0
        numbers.withUnsafeBufferPointer { n in
            let a = i * columns, b = a + columns
            for (c, part) in column.enumerated() {
                func turn(_ o: Int) -> SIMD4<Double> {
                    let v = SIMD3(Double(n[o + 3 * c]), Double(n[o + 3 * c + 1]), Double(n[o + 3 * c + 2])) * low
                    return SIMD4(v.x, v.y, v.z, max(0, 1 - (v * v).sum()).squareRoot())
                }
                let q = turn(a), r = turn(b), m = q * (1 - k) + ((q * r).sum() < 0 ? -r : r) * k, one = m / (m * m).sum().squareRoot()
                if mirrored { pose.turns[WalkPose.mirrored[part]] = SIMD4(one.x, -one.y, -one.z, one.w) } else { pose.turns[part] = one }
            }
        }
        func point(_ j: Int) -> SIMD3<Double> { place(i, j) * (1 - k) + place(i + 1, j) * k }
        let over = SIMD3(-1.0, 1, 1)
        if mirrored { (pose.hips, pose.left, pose.right) = (point(0) * over, point(2) * over, point(1) * over) } else { (pose.hips, pose.left, pose.right) = (point(0), point(1), point(2)) }
    }
}
