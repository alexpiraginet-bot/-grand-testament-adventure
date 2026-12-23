// Packs opaque pictures into blocks of 4 × 4 pixels and 16 bytes (ASTC), a quarter of what RGBA8 takes in memory. It runs while the game
// opens, so the files stay small WebP. One shape of block serves all: two colours of 8 bits a channel and 8 steps between them.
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

    /// The picture and every half of it down to one pixel. `color` pictures are in sRGB and are halved as light. Alpha is lost.
    public static func pack(_ pixels: [UInt8], width: Int, height: Int, color: Bool) -> [Level] {
        precondition(pixels.count == width * height * 4)
        var levels: [Level] = [], w = width, h = height, now = pixels
        while true {
            levels.append(level(now, w, h))
            if w == 1 && h == 1 { return levels }
            now = half(now, w, h, color)
            (w, h) = (max(1, w / 2), max(1, h / 2))
        }
    }

    private static func level(_ pixels: [UInt8], _ w: Int, _ h: Int) -> Level {
        let blocks = [SIMD2<UInt64>](unsafeUninitializedCapacity: ((w + 3) / 4) * ((h + 3) / 4)) { out, count in
            count = out.count
            out.withMemoryRebound(to: UInt64.self) { blocks_pack(pixels, Int32(w), Int32(h), $0.baseAddress!) }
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

    private static func half(_ pixels: [UInt8], _ w: Int, _ h: Int, _ color: Bool) -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: max(1, w / 2) * max(1, h / 2) * 4) { out, count in
            count = out.count
            blocks_half(pixels, Int32(w), Int32(h), color ? light : nil, color ? shade : nil, out.baseAddress!)
        }
    }

    // MARK: Reading back

    /// RGBA8 again, as the graphics chip reads these blocks. For the tests and for the preview without Metal.
    public static func unpack(_ blocks: UnsafeBufferPointer<SIMD2<UInt64>>, width: Int, height: Int) -> [UInt8] {
        let columns = (width + 3) / 4
        var out = [UInt8](repeating: 255, count: width * height * 4)
        for (n, block) in blocks.enumerated() {
            precondition(block.x & 0x1FFFF == 0x53 | 8 << 13, "another kind of block")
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
}
