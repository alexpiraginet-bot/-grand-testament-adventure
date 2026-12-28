// What feet leave behind in sand and dust: where each sole came down, for how long it is still to be seen, and the picture of it for the ground.
import Foundation

/// A foot under somebody.
struct Sole {
    /// The middle of the sandal on what it stands on.
    var at: Point3
    /// Where the toes point, as every heading.
    var heading: Double
    /// It carries him, and does not slide.
    var isDown: Bool
}

/// The moment in which a foot or a hoof comes down.
public struct Footfall: Sendable {
    public enum Sole: Sendable { case left, right, hoof }
    public var at: Point3, heading: Double, sole: Sole
    /// Of a grown man the sandal has 28 cm.
    public var length = 0.28
    /// Metres per second over the ground.
    public var speed: Double
}

/// Watches the feet of those near the eye and tells when one comes down.
struct Treads {
    private struct Known { var down: [Bool], last: [Point3?], seen: Int }
    private var known: [Int: Known] = [:], round = 0

    /// Once in a frame, before the first `falls`: who was not seen in the last one is forgotten.
    mutating func begin() {
        round += 1
        if known.contains(where: { $0.value.seen < round - 1 }) { known = known.filter { $0.value.seen >= round - 1 } }
    }

    /// Those of the soles that came down in this frame. Who appears with his feet on the ground has not stepped there.
    mutating func falls(_ id: Int, _ soles: [Sole]) -> [Int] {
        guard var k = known[id], k.down.count == soles.count, k.seen >= round - 1 else {
            known[id] = Known(down: soles.map(\.isDown), last: soles.map { _ in nil }, seen: round)
            return []
        }
        var out: [Int] = []
        for (i, s) in soles.enumerated() {
            // Somebody who shifts his weight on the spot treads into his own prints.
            if s.isDown, !k.down[i], k.last[i].map({ hypot($0.x - s.at.x, $0.z - s.at.z) > 0.12 }) ?? true {
                out.append(i)
                k.last[i] = s.at
            }
            k.down[i] = s.isDown
        }
        k.seen = round
        known[id] = k
        return out
    }
}

public struct Footprints: Sendable {
    public struct Print: Sendable {
        public let at: Vec2, y, heading: Double, sole: Footfall.Sole, length, time: Double
        /// 0…1: how hard it was pressed, and how much the water has taken of it.
        public let depth: Double
        public internal(set) var washed = 0.0
    }
    /// His own keep a share of the room, so that a crowd does not wipe the way that he came.
    static let room = (own: 100, others: 150)
    /// Seconds for which a print stays: the sand of the beach keeps it longer than a street on which others walk.
    static let life = (sand: 170.0, dust: 75.0)

    /// The oldest first.
    public private(set) var own: [Print] = [], others: [Print] = []

    public init() {}

    /// The bottom of the lake keeps none.
    mutating func press(_ f: Footfall, isOwn: Bool, time: Double) {
        guard f.at.y > -0.03 else { return }
        let p = Print(at: Vec2(f.at.x, f.at.z), y: f.at.y, heading: f.heading, sole: f.sole, length: f.length, time: time, depth: clamp(0.72 + 0.09 * f.speed, 0, 1))
        if isOwn { Self.add(p, &own, Self.room.own) } else { Self.add(p, &others, Self.room.others) }
    }
    private static func add(_ p: Print, _ list: inout [Print], _ most: Int) {
        if list.count >= most { list.removeFirst(list.count - most + 1) }
        list.append(p)
    }

    /// `water` is how high the lake reaches at a place now. Rain washes the streets.
    mutating func update(_ dt: Double, time: Double, rain: Double, water: (Vec2) -> Double) {
        func age(_ list: inout [Print]) {
            for i in list.indices where list[i].washed < 1 {
                var gone = rain * dt / 14
                // Each wave takes a part of what it covers.
                if list[i].y < 0.09 { gone += smoothstep(water(list[i].at) - list[i].y, -0.004, 0.012) * dt / 0.8 }
                if gone > 0 { list[i].washed = min(1, list[i].washed + gone) }
            }
            if list.contains(where: { $0.washed >= 1 || time - $0.time > Self.span($0) }) { list.removeAll { $0.washed >= 1 || time - $0.time > Self.span($0) } }
        }
        age(&own)
        age(&others)
    }

    private static func span(_ p: Print) -> Double { p.y < 0.9 ? life.sand : life.dust }

    /// How much of a print is left, 0…1, and how far its edges have crumbled.
    static func left(_ p: Print, at time: Double) -> (depth: Double, crumbled: Double) {
        let age = (time - p.time) / span(p)
        return (p.depth * clamp(1 - p.washed) * (1 - smoothstep(age, 0.45, 1)) * smoothstep(time - p.time, 0, 0.09), clamp(max(age * 1.4, p.washed)))
    }

    /// What the ground near the eye shows: at most `most` prints, the newest of them.
    public func field(eye: Vec2, toward: Vec2, time: Double, most: Int) -> PrintField {
        var field = PrintField(around: Vec2(eye.x + toward.x * PrintField.ahead, eye.z + toward.z * PrintField.ahead))
        for (list, share) in [(own, min(most * 2 / 5, Self.room.own)), (others, min(most - most * 2 / 5, Self.room.others))] where share > 0 {
            // The last ones before the room ends are already faint, so that none disappears at a stroke.
            for (rank, p) in list.suffix(share).reversed().enumerated() {
                let left = Self.left(p, at: time), last = 1 - smoothstep(Double(rank), 0.55 * Double(share), Double(share) - 1), far = 1 - smoothstep(hypot(p.at.x - eye.x, p.at.z - eye.z), 10, 14)
                let depth = left.depth * last * far
                if depth > 0.01 { field.add(p, depth: depth, crumbled: left.crumbled) }
            }
        }
        return field
    }
}

/// The prints near the eye as the ground shader looks them up: a field of squares, each with the numbers of up to four prints that reach into it.
/// `PrintField` of Shaders.metal has the same layout.
public struct PrintField: Sendable {
    public static let squares = 48, square = 0.5, ahead = 6.5, most = 255
    /// Bytes for the shader.
    public static let stride = 16 + squares * squares * 4 + most * 32

    /// The corner to the north-west.
    public let origin: Vec2
    public private(set) var numbers = [SIMD4<UInt8>](repeating: .zero, count: squares * squares)
    /// x, z, sine and cosine of the heading; then the length beside that of a man, the depth, the side (−1 left, 1 right, 0 a hoof) and how crumbled it is.
    public private(set) var prints: [SIMD8<Float>] = []

    init(around p: Vec2) {
        let half = Double(Self.squares) / 2 * Self.square
        origin = Vec2(((p.x - half) / Self.square).rounded(.down) * Self.square, ((p.z - half) / Self.square).rounded(.down) * Self.square)
    }

    /// The first four that reach into a square stay: the caller begins with the newest.
    mutating func add(_ p: Footprints.Print, depth: Double, crumbled: Double) {
        guard prints.count < Self.most else { return }
        let size = p.sole == .hoof ? 0.3 : p.length / 0.28, reach = 0.19 * size
        func at(_ v: Double, _ o: Double) -> Int { Int(((v - o) / Self.square).rounded(.down)) }
        let xs = at(p.at.x - reach, origin.x)...at(p.at.x + reach, origin.x), zs = at(p.at.z - reach, origin.z)...at(p.at.z + reach, origin.z)
        guard xs.lowerBound >= 0, zs.lowerBound >= 0, xs.upperBound < Self.squares, zs.upperBound < Self.squares else { return }
        prints.append(SIMD8(Float(p.at.x), Float(p.at.z), Float(sin(p.heading)), Float(cos(p.heading)), Float(p.length / 0.28), Float(depth),
                            p.sole == .left ? -1 : p.sole == .right ? 1 : 0, Float(crumbled)))
        let number = UInt8(prints.count)
        for z in zs { for x in xs {
            let i = z * Self.squares + x
            for k in 0..<4 where numbers[i][k] == 0 { numbers[i][k] = number; break }
        } }
    }

    /// Writes it as the shader reads it.
    public func write(to memory: UnsafeMutableRawPointer) {
        memory.storeBytes(of: SIMD4<Float>(Float(origin.x), Float(origin.z), Float(1 / Self.square), Float(prints.count)), as: SIMD4<Float>.self)
        guard !prints.isEmpty else { return }
        numbers.withUnsafeBytes { memory.advanced(by: 16).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        prints.withUnsafeBytes { memory.advanced(by: 16 + numbers.count * 4).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    }
}
