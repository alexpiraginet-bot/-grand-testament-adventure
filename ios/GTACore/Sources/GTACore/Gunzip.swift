// Small gzip reader (RFC 1951 and 1952). The people's meshes are shipped compressed and this package has no zlib.
import Foundation

public enum GunzipError: Error, Equatable { case header, truncated, corrupt, size, checksum }

extension Array<UInt8> {
    /// The four bytes from here on, the lowest first.
    func word(_ o: Int) -> Int { Int(self[o]) | Int(self[o + 1]) << 8 | Int(self[o + 2]) << 16 | Int(self[o + 3]) << 24 }
}

/// Inflates one gzip member whose final size is known. Anything else, including a wrong checksum, is an error.
public func gunzip(_ data: Data, size: Int) throws -> [UInt8] {
    let input = [UInt8](data)
    guard input.count >= 18, input[0] == 0x1F, input[1] == 0x8B, input[2] == 8, input[3] & 0xE0 == 0, size >= 0 else { throw GunzipError.header }
    var at = 10
    let flags = input[3]
    if flags & 4 != 0 {
        guard at + 2 <= input.count else { throw GunzipError.header }
        at += 2 + Int(input[at]) + Int(input[at + 1]) << 8
    }
    for flag in [UInt8(8), 16] where flags & flag != 0 {
        while at < input.count, input[at] != 0 { at += 1 }
        at += 1
    }
    if flags & 2 != 0 { at += 2 }
    guard at + 8 < input.count else { throw GunzipError.header }

    var out = [UInt8](repeating: 0, count: size)
    let end = try input.withUnsafeBufferPointer { source in
        try out.withUnsafeMutableBufferPointer { target -> Int in
            var inflater = Inflater(source: source, at: at, target: target)
            return try inflater.run()
        }
    }
    guard end + 8 <= input.count else { throw GunzipError.truncated }
    guard input.word(end + 4) == Int(UInt32(truncatingIfNeeded: size)) else { throw GunzipError.size }
    guard input.word(end) == Int(crc32(out)) else { throw GunzipError.checksum }
    return out
}

private let crcTable: [UInt32] = (0..<256).map { n in
    (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
}
public func crc32(_ bytes: [UInt8]) -> UInt32 {
    ~crcTable.withUnsafeBufferPointer { table in
        bytes.withUnsafeBufferPointer { b in
            var c = ~UInt32(0)
            for v in b { c = table[Int((c ^ UInt32(v)) & 255)] ^ (c >> 8) }
            return c
        }
    }
}

private struct Inflater {
    let source: UnsafeBufferPointer<UInt8>
    var at: Int
    let target: UnsafeMutableBufferPointer<UInt8>
    var filled = 0
    var bits: UInt64 = 0
    var held = 0

    /// A table with one entry per code of `width` bits: symbol << 4 | length. Length 0 marks an unused code.
    struct Table { var width = 0; var entries: [UInt16] = [] }

    init(source: UnsafeBufferPointer<UInt8>, at: Int, target: UnsafeMutableBufferPointer<UInt8>) {
        self.source = source; self.at = at; self.target = target
    }

    /// Past the end the stream reads as zeros. `take` checks that no such bit is ever used.
    @inline(__always) mutating func fill() {
        while held <= 48 {
            if at < source.count { bits |= UInt64(source[at]) << UInt64(held) }
            at += 1
            held += 8
        }
    }
    @inline(__always) mutating func take(_ n: Int) throws -> Int {
        if held < n { fill() }
        let value = Int(bits & ((1 << UInt64(n)) - 1))
        bits >>= UInt64(n)
        held -= n
        if at > source.count, at - held / 8 > source.count { throw GunzipError.truncated }
        return value
    }

    @inline(__always) mutating func symbol(_ t: Table) throws -> Int {
        if held < 15 { fill() }
        let entry = t.entries[Int(bits & ((1 << UInt64(t.width)) - 1))]
        let length = Int(entry & 15)
        guard length > 0 else { throw GunzipError.corrupt }
        _ = try take(length)
        return Int(entry >> 4)
    }

    static func table(_ lengths: ArraySlice<UInt8>, incomplete: Bool = false) throws -> Table {
        var count = [Int](repeating: 0, count: 16), next = [Int](repeating: 0, count: 16)
        for l in lengths { count[Int(l)] += 1 }
        count[0] = 0
        guard let width = count.lastIndex(where: { $0 > 0 }) else {
            // A block of literals only may leave the distance alphabet empty.
            if incomplete { return Table(width: 1, entries: [0, 0]) }
            throw GunzipError.corrupt
        }
        var code = 0, left = 1
        for l in 1...15 {
            left = left * 2 - count[l]
            guard left >= 0 else { throw GunzipError.corrupt }
            code = (code + count[l - 1]) << 1
            next[l] = code
        }
        guard left == 0 || (incomplete && width == 1) else { throw GunzipError.corrupt }
        var entries = [UInt16](repeating: 0, count: 1 << width)
        for (i, l) in lengths.enumerated() where l > 0 {
            let length = Int(l)
            var c = next[length], reversed = 0
            next[length] += 1
            for _ in 0..<length { reversed = reversed << 1 | c & 1; c >>= 1 }
            while reversed < entries.count { entries[reversed] = UInt16(i << 4 | length); reversed += 1 << length }
        }
        return Table(width: width, entries: entries)
    }

    static let fixed: (Table, Table) = {
        let lengths = [UInt8](repeating: 8, count: 144) + [UInt8](repeating: 9, count: 112) + [UInt8](repeating: 7, count: 24) + [UInt8](repeating: 8, count: 8)
        return (try! table(lengths[...]), try! table([UInt8](repeating: 5, count: 32)[...]))
    }()
    static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    static let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    /// Returns the position of the first byte after the compressed stream.
    mutating func run() throws -> Int {
        var last = false
        while !last {
            last = try take(1) == 1
            switch try take(2) {
            case 0: try stored()
            case 1: try codes(Self.fixed.0, Self.fixed.1)
            case 2:
                let (literals, distances) = try dynamic()
                try codes(literals, distances)
            default: throw GunzipError.corrupt
            }
        }
        guard filled == target.count else { throw GunzipError.size }
        return at - held / 8
    }

    private mutating func stored() throws {
        _ = try take(held % 8)
        let n = try take(16), check = try take(16)
        guard n == check ^ 0xFFFF else { throw GunzipError.corrupt }
        let start = at - held / 8
        guard start + n <= source.count else { throw GunzipError.truncated }
        guard filled + n <= target.count else { throw GunzipError.size }
        for i in 0..<n { target[filled + i] = source[start + i] }
        filled += n
        at = start + n
        bits = 0; held = 0
    }

    private mutating func dynamic() throws -> (Table, Table) {
        let literals = try take(5) + 257, distances = try take(5) + 1, codes = try take(4) + 4
        guard literals <= 286, distances <= 30 else { throw GunzipError.corrupt }
        var small = [UInt8](repeating: 0, count: 19)
        for i in 0..<codes { small[Self.order[i]] = UInt8(try take(3)) }
        let lengthCodes = try Self.table(small[...])
        var lengths: [UInt8] = []
        lengths.reserveCapacity(literals + distances)
        while lengths.count < literals + distances {
            let s = try symbol(lengthCodes)
            switch s {
            case 0..<16: lengths.append(UInt8(s))
            case 16:
                guard let previous = lengths.last else { throw GunzipError.corrupt }
                lengths.append(contentsOf: repeatElement(previous, count: 3 + (try take(2))))
            case 17: lengths.append(contentsOf: repeatElement(0, count: 3 + (try take(3))))
            default: lengths.append(contentsOf: repeatElement(0, count: 11 + (try take(7))))
            }
        }
        guard lengths.count == literals + distances, lengths[256] > 0 else { throw GunzipError.corrupt }
        return (try Self.table(lengths[..<literals], incomplete: true), try Self.table(lengths[literals...], incomplete: true))
    }

    private mutating func codes(_ literals: Table, _ distances: Table) throws {
        while true {
            let s = try symbol(literals)
            if s < 256 {
                guard filled < target.count else { throw GunzipError.size }
                target[filled] = UInt8(s)
                filled += 1
                continue
            }
            if s == 256 { return }
            guard s < 286 else { throw GunzipError.corrupt }
            let length = Self.lengthBase[s - 257] + (try take(Self.lengthExtra[s - 257]))
            let d = try symbol(distances)
            guard d < 30 else { throw GunzipError.corrupt }
            let distance = Self.distanceBase[d] + (try take(Self.distanceExtra[d]))
            guard distance <= filled else { throw GunzipError.corrupt }
            guard filled + length <= target.count else { throw GunzipError.size }
            for i in filled..<(filled + length) { target[i] = target[i - distance] }
            filled += length
        }
    }
}
