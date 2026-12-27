import XCTest
@testable import GTACore
#if canImport(Metal)
import Metal
#endif

final class BlockPackerTests: XCTestCase {
    private let side = 64

    /// Cloth: a soft change of colour, a weave and a dark seam.
    private func cloth() -> [UInt8] {
        var out: [UInt8] = []
        for y in 0..<side {
            for x in 0..<side {
                let weave = 14 * sin(Double(x) * 1.3) * cos(Double(y) * 1.1), seam = x == 30 ? -60.0 : 0
                let red = 150 + Double(y) * 0.8 + weave + seam, green = 90 + Double(x) * 0.5 + weave * 0.8 + seam, blue = 60 + weave * 0.5 + seam
                out += [red, green, blue].map { UInt8(max(0, min(255, $0))) } + [255]
            }
        }
        return out
    }

    private func read(_ l: BlockPacker.Level) -> [UInt8] { l.blocks.withUnsafeBufferPointer { BlockPacker.unpack($0, width: l.width, height: l.height) } }

    private func error(_ a: [UInt8], _ b: [UInt8]) -> (mean: Double, most: Int) {
        let d = zip(a, b).map { abs(Int($0) - Int($1)) }
        return (Double(d.reduce(0, +)) / Double(d.count) * 4 / 3, d.max() ?? 0)
    }

    func testTakesAQuarterAndKeepsTheCloth() {
        let picture = cloth(), levels = BlockPacker.pack(picture, width: side, height: side, color: true)
        XCTAssertEqual(levels.map(\.width), [64, 32, 16, 8, 4, 2, 1])
        XCTAssertEqual(levels[0].blocks.count * 16 * 4, picture.count)
        XCTAssertEqual(levels[0].bytesPerRow, 256)
        let e = error(picture, read(levels[0]))
        XCTAssertLessThan(e.mean, 2.2)
        XCTAssertLessThan(e.most, 24)
    }

    func testPlainColoursComeBackExactly() {
        for c: [UInt8] in [[0, 0, 0, 255], [255, 255, 255, 255], [128, 128, 255, 255], [201, 3, 77, 255], [1, 254, 129, 255]] {
            let picture = Array(repeatElement(c, count: 64).joined())
            for color in [true, false] { for l in BlockPacker.pack(picture, width: 8, height: 8, color: color) { XCTAssertEqual(Array(read(l).prefix(4)), c) } }
        }
    }

    func testTwoColoursInOneBlockComeBackExactly() {
        // Either may be the darker one, and either may come first.
        let pairs: [([UInt8], [UInt8])] = [([250, 10, 20], [5, 90, 200]), ([5, 90, 200], [250, 10, 20]), ([0, 0, 255], [255, 255, 0])]
        for (a, b) in pairs {
            var picture: [UInt8] = []
            for i in 0..<16 { picture += (i * 7 % 3 == 0 ? a : b) + [255] }
            XCTAssertEqual(read(BlockPacker.pack(picture, width: 4, height: 4, color: false)[0]), picture)
        }
    }

    func testSmallerSizesAreHalvedAsLight() {
        var picture: [UInt8] = []
        for i in 0..<16 { picture += [UInt8](repeating: (i + i / 4) % 2 == 0 ? 255 : 0, count: 3) + [255] }
        XCTAssertEqual(read(BlockPacker.pack(picture, width: 4, height: 4, color: true)[1])[0], 188)
        XCTAssertEqual(read(BlockPacker.pack(picture, width: 4, height: 4, color: false)[1])[0], 128)
    }

    func testOddSizesAndTransparency() {
        var sky: [UInt8] = []
        for i in 0..<72 { sky += [UInt8(i), UInt8(2 * i), 200, 255] }
        let levels = BlockPacker.pack(sky, width: 12, height: 6, color: false)
        XCTAssertEqual(levels.map { [$0.width, $0.height, $0.blocks.count] }, [[12, 6, 6], [6, 3, 2], [3, 1, 1], [1, 1, 1]])
        XCTAssertTrue(BlockPacker.isOpaque(sky))
        XCTAssertFalse(BlockPacker.isOpaque(Array(sky.dropLast()) + [254]))
    }

    /// Leaves: soft edges, and nothing between them.
    private func leaves() -> [UInt8] {
        var out: [UInt8] = []
        for y in 0..<side {
            for x in 0..<side {
                let d = sin(Double(x) * 0.31 + Double(y) * 0.12) + cos(Double(y) * 0.27), edge = max(0, min(1, d * 3 + 0.5)), vein = 12 * cos(Double(x + y) * 0.9)
                out += [70 + vein + 40 * edge, 96 + vein, 34 + 20 * edge, 255 * edge].map { UInt8(max(0, min(255, $0))) }
            }
        }
        return out
    }

    func testAlphaTakesAQuarterToo() {
        let picture = leaves(), levels = BlockPacker.pack(picture, width: side, height: side, color: true, alpha: true), seen = read(levels[0])
        XCTAssertEqual(levels[0].blocks.count * 16 * 4, picture.count)
        // In small steps: the compiler of the Mac gives up on what is long.
        var kinds = Set<UInt64>()
        for b in levels[0].blocks { let mode = b.x & 0x7FF, ends = (b.x >> 13) & 15; kinds.insert(mode | (ends << 11)) }
        XCTAssertGreaterThan(kinds.count, 2, "the three kinds of block")
        var off = [Int](repeating: 0, count: picture.count), alpha = 0, colour = 0
        for i in picture.indices {
            off[i] = abs(Int(picture[i]) - Int(seen[i]))
            if i % 4 == 3 { alpha += off[i] } else { colour += off[i] }
        }
        let points = Double(picture.count / 4)
        XCTAssertLessThan(Double(alpha) / points, 3)
        XCTAssertLessThan(Double(colour) / (points * 3), 2.5)
        // What is whole stays whole, and nothing stays nothing.
        for i in stride(from: 3, to: picture.count, by: 4) where picture[i] == 0 || picture[i] == 255 { XCTAssertLessThan(off[i], 40) }
        for i in 0..<side * side / 16 {
            /// Where the alpha of the sixteen points of this block lies.
            let places: [Int] = (0..<16).map { (k: Int) -> Int in
                let row = i / 16 * 4 + k / 4, column = i % 16 * 4 + k % 4
                return (row * side + column) * 4 + 3
            }
            if places.contains(where: { picture[$0] != 0 }) { continue }
            for at in places { XCTAssertEqual(seen[at], 0) }
        }
    }

    func testAlphaIsHalvedToo() {
        var picture: [UInt8] = []
        for i in 0..<16 { picture += [100, 100, 100, i % 4 < 2 ? 0 : 255] }
        let levels = BlockPacker.pack(picture, width: 4, height: 4, color: true, alpha: true)
        XCTAssertEqual([3, 7, 11, 15].map { read(levels[1])[$0] }, [0, 255, 0, 255])
        XCTAssertLessThan(abs(Int(read(levels[2])[3]) - 128), 4)
    }

    #if canImport(Metal)
    /// The chip itself must read what `unpack` reads: this is what proves the shape of the blocks.
    func testTheGraphicsChipReadsTheSameColours() throws {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.apple2), let queue = device.makeCommandQueue()
        else { throw XCTSkip("no Apple graphics chip here") }
        for level in [BlockPacker.pack(cloth(), width: side, height: side, color: false)[0], BlockPacker.pack(leaves(), width: side, height: side, color: false, alpha: true)[0]] {
            let expected = read(level)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .astc_4x4_ldr, width: side, height: side, mipmapped: false)
            d.usage = .shaderRead
            d.storageMode = .shared
            let packed = try XCTUnwrap(device.makeTexture(descriptor: d))
            level.blocks.withUnsafeBytes { packed.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: level.bytesPerRow) }
            let source = """
            #include <metal_stdlib>
            using namespace metal;
            kernel void read(texture2d<float> from [[texture(0)]], device uchar4 *to [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
                to[at.y * from.get_width() + at.x] = uchar4(round(from.read(at) * 255));
            }
            """
            let library = try device.makeLibrary(source: source, options: nil)
            let state = try device.makeComputePipelineState(function: XCTUnwrap(library.makeFunction(name: "read")))
            let out = try XCTUnwrap(device.makeBuffer(length: side * side * 4, options: .storageModeShared))
            let commands = try XCTUnwrap(queue.makeCommandBuffer()), e = try XCTUnwrap(commands.makeComputeCommandEncoder())
            e.setComputePipelineState(state)
            e.setTexture(packed, index: 0)
            e.setBuffer(out, offset: 0, index: 0)
            e.dispatchThreadgroups(MTLSize(width: side / 8, height: side / 8, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            e.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            XCTAssertNil(commands.error)
            let seen = Array(UnsafeBufferPointer(start: out.contents().assumingMemoryBound(to: UInt8.self), count: side * side * 4))
            XCTAssertLessThanOrEqual(error(seen, expected).most, 1)
        }
    }
    #endif
}
