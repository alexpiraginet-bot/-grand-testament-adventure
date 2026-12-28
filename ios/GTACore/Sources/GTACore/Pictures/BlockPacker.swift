// Packs pictures into blocks of 4 × 4 pixels and 16 bytes (ASTC), a quarter of what RGBA8 takes in memory. It runs while the game opens,
// so the files stay small WebP. One shape of block serves what is opaque: two colours of 8 bits a channel and 8 steps between them. Where
// alpha changes there are two more: 8 steps for all four channels, or 4 for three of them and 4 of its own for the other.
import CBlocks
import Foundation

public enum BlockPacker {
    /// One size of a picture, its blocks row by row.
    public struct Level: Sendable {
        public let width, height: Int
        public let blocks: [SIMD2<UInt64>]
        public var bytesPerRow: Int { (width + 3) / 4 * 16 }
    }

    /// `pixels` is RGBA8.
    public static func isOpaque(_ pixels: [UInt8]) -> Bool {
        pixels.withUnsafeBufferPointer { p in !stride(from: 3, to: p.count, by: 4).contains { p[$0] != 255 } }
    }

    /// The picture and every half of it down to one pixel. `color` pictures are in sRGB and are halved as light. Without `alpha` it is lost.
    public static func pack(_ pixels: [UInt8], width: Int, height: Int, color: Bool, alpha: Bool = false) -> [Level] {
        precondition(pixels.count == width * height * 4)
        if alpha { prepared }
        var levels: [Level] = [], w = width, h = height, now = pixels
        while true {
            levels.append(level(now, w, h, alpha))
            if w == 1 && h == 1 { return levels }
            now = half(now, w, h, color, alpha)
            (w, h) = (max(1, w / 2), max(1, h / 2))
        }
    }

    private static let prepared: Void = blocks_prepare()

    private static func level(_ pixels: [UInt8], _ w: Int, _ h: Int, _ alpha: Bool) -> Level {
        let blocks = [SIMD2<UInt64>](unsafeUninitializedCapacity: ((w + 3) / 4) * ((h + 3) / 4)) { out, count in
            count = out.count
            out.withMemoryRebound(to: UInt64.self) { blocks_pack(pixels, Int32(w), Int32(h), alpha ? 1 : 0, $0.baseAddress!) }
        }
        return Level(width: w, height: h, blocks: blocks)
    }

    private static let light: [Float] = (0..<256).map { i in
        let v = Float(i) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    private static let shade: [UInt8] = (0...8192).map { i in
        let v = Float(i) / 8192
        return UInt8((255 * (v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055)).rounded())
    }

    private static func half(_ pixels: [UInt8], _ w: Int, _ h: Int, _ color: Bool, _ alpha: Bool) -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: max(1, w / 2) * max(1, h / 2) * 4) { out, count in
            count = out.count
            blocks_half(pixels, Int32(w), Int32(h), color ? light : nil, color ? shade : nil, alpha ? 1 : 0, out.baseAddress!)
        }
    }

    // MARK: Reading back

    /// RGBA8 again, as the graphics chip reads these blocks. For the tests and for the preview without Metal.
    public static func unpack(_ blocks: UnsafeBufferPointer<SIMD2<UInt64>>, width: Int, height: Int) -> [UInt8] {
        let columns = (width + 3) / 4
        var out = [UInt8](repeating: 255, count: width * height * 4)
        for (n, block) in blocks.enumerated() {
            if block.x & 0x1FFFF != 0x53 | 8 << 13 {
                let four = clear(block)
                for i in 0..<16 where n % columns * 4 + i % 4 < width && n / columns * 4 + i / 4 < height {
                    let at = ((n / columns * 4 + i / 4) * width + n % columns * 4 + i % 4) * 4
                    for k in 0..<4 { out[at + k] = four[i][k] }
                }
                continue
            }
            func colour(_ bit: UInt64) -> Int { Int(bit == 57 ? (block.x >> 57 | (block.y & 1) << 7) : (block.x >> bit) & 255) }
            let a = [colour(17), colour(33), colour(49)], b = [colour(25), colour(41), colour(57)], steps = block.y
            for i in 0..<16 {
                let x = n % columns * 4 + i % 4, y = n / columns * 4 + i / 4
                if x >= width || y >= height { continue }
                let turned = Int(steps >> UInt64(61 - 3 * i) & 7), s = turned >> 2 | turned & 2 | (turned & 1) << 2, six = s << 3 | s, share = six > 32 ? six + 1 : six
                for k in 0..<3 { out[(y * width + x) * 4 + k] = UInt8((a[k] * 257 * (64 - share) + b[k] * 257 * share + 32) >> 14) }
            }
        }
        return out
    }

    /// The 16 pixels of a block with alpha, read bit by bit as the format is described.
    private static func clear(_ block: SIMD2<UInt64>) -> [SIMD4<UInt8>] {
        func bits(_ at: Int, _ count: Int) -> Int { (0..<count).reduce(0) { $0 | Int(($1 + at < 64 ? block.x >> UInt64($1 + at) : block.y >> UInt64($1 + at - 64)) & 1) << $1 } }
        let mode = bits(0, 11), hasTwo = mode == 0x442
        precondition((hasTwo || mode == 0x53) && bits(11, 6) == 12 << 2, "another kind of block")
        // Eight numbers, each of some bits and one of three values; five of these share 8 bits.
        let own = hasTwo ? 4 : 6
        var ends: [Int] = [], at = 17
        while ends.count < 8 {
            var low: [Int] = [], t = 0, k = 0
            for w in [2, 2, 1, 2, 1] where ends.count + low.count < 8 {
                low.append(bits(at, own))
                t |= bits(at + own, w) << k
                (at, k) = (at + own + w, k + w)
            }
            var three = [0, 0, 0, 0, 0], c = t & 31
            if t >> 2 & 7 == 7 { c = (t >> 5 & 7) << 2 | t & 3; (three[3], three[4]) = (2, 2) }
            else if t >> 5 & 3 == 3 { (three[3], three[4]) = (t >> 7, 2) } else { (three[3], three[4]) = (t >> 5 & 3, t >> 7) }
            func pair(_ v: Int) -> Int { v & 2 | (v & 1 & ~(v >> 1)) }
            if c & 3 == 3 { (three[0], three[1], three[2]) = (pair(c >> 2 & 3), c >> 4, 2) }
            else if c >> 2 & 3 == 3 { (three[0], three[1], three[2]) = (c & 3, 2, 2) } else { (three[0], three[1], three[2]) = (pair(c & 3), c >> 2 & 3, c >> 4) }
            for (v, three) in zip(low, three) {
                let all = v & 1 == 1 ? 0x1FF : 0, x = v >> 1, b = own == 4 ? x << 6 | x : x << 4 | x >> 4
                ends.append(all & 0x80 | ((three * (own == 4 ? 22 : 5) + b) ^ all) >> 2)
            }
        }
        precondition(ends[0] + ends[2] + ends[4] <= ends[1] + ends[3] + ends[5], "another order of the colours")
        // The steps run backwards from the last bit.
        func step(_ i: Int, _ count: Int) -> Int {
            let v = (0..<count).reduce(0) { $0 | bits(127 - i * count - $1, 1) << $1 }, six = count == 2 ? v * 21 : v * 9
            return six > 32 ? six + 1 : six
        }
        let alone = bits(62, 2)
        return (0..<16).map { i in
            var p = SIMD4<UInt8>()
            for k in 0..<4 {
                let share = hasTwo ? step(2 * i + (k == alone ? 1 : 0), 2) : step(i, 3)
                p[k] = UInt8((ends[2 * k] * 257 * (64 - share) + ends[2 * k + 1] * 257 * share + 32) >> 14)
            }
            return p
        }
    }
}
