import Foundation
import GTACore
import Metal

/// The copies of the repeated pieces that a pass can see, written one after the other.
/// The GPU would otherwise work out every vertex of all of them, only to throw most away.
final class Sieve {
    private let lists: [MTLBuffer]
    private var index = 0, used = 0, hero = Vec2(0, 0), detail: Float = 1

    /// Room for this many copies in all the passes of a frame.
    static let most = 48_000

    init(_ lists: [MTLBuffer]) { self.lists = lists }

    var list: MTLBuffer { lists[index] }

    /// Once per frame, before anything is encoded.
    func begin(_ frame: Int, hero: Vec2, detail: Double) { (index, used, self.hero, self.detail) = (frame, 0, hero, Float(detail)) }

    /// Where those copies are in `list`, right behind the ones before, and whether they are all that the piece has. Nil if there is no more room.
    func pick(_ d: Village.Draw, of scene: Village, visible: (Bulk) -> Bool) -> (copies: Range<Int>, isWhole: Bool)? {
        let count = d.chunk.instanceCount
        guard used + count <= Self.most else { return nil }
        let from = scene.instances.contents().bindMemory(to: SceneryInstance.self, capacity: d.baseInstance + count) + d.baseInstance
        let to = list.contents().bindMemory(to: SceneryInstance.self, capacity: Self.most), start = used
        // The shader decides at the very edge, so this lets one centimetre more pass.
        let measured = d.chunk.area == nil, x = Float(hero.x), z = Float(hero.z)
        let near = max(0, d.chunk.near * detail - 0.01), far = d.chunk.far * detail + 0.01
        scene.balls(of: d).withUnsafeBufferPointer { balls in
            for i in 0..<count where balls[i].w > 0 {
                if measured {
                    let dx = from[i].x - x, dz = from[i].z - z, away = dx * dx + dz * dz
                    if away < near * near || away > far * far { continue }
                }
                guard visible(Bulk(Float3(balls[i].x, balls[i].y, balls[i].z), balls[i].w)) else { continue }
                to[used] = from[i]
                used += 1
            }
        }
        return (start..<used, used - start == count)
    }

    /// The last ones are not needed: they are drawn from where they always are.
    func giveBack(_ copies: Range<Int>) { if used == copies.upperBound { used = copies.lowerBound } }
}

/// The same for lists that change from frame to frame: doors, things in motion, awnings, plants. A list of which a pass sees everything is
/// drawn from where it is.
final class Strainer {
    /// Bytes for all the passes of a frame.
    static let room = 1 << 20

    private let lists: [MTLBuffer]
    private var index = 0, used = 0

    init(_ lists: [MTLBuffer]) { self.lists = lists }

    /// Once per frame, before anything is encoded.
    func begin(_ frame: Int) { (index, used) = (frame, 0) }

    /// Binds those of `count` copies of `stride` bytes that are seen, in the order that they had, and tells how many they are.
    func bind(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, offset: Int, stride: Int, count: Int, seen: (Int) -> Bool) -> Int {
        let from = buffer.contents() + offset, to = lists[index].contents(), fits = used + count * stride <= Self.room, start = used
        var kept = 0
        if fits {
            for i in 0..<count where seen(i) {
                memcpy(to + used, from + i * stride, stride)
                used += stride
                kept += 1
            }
        } else { kept = count }
        if kept == count { used = start }
        if kept > 0 { e.setVertexBuffer(kept == count ? buffer : lists[index], offset: kept == count ? offset : start, index: 2) }
        // The next list may have another stride.
        used = (used + 15) & ~15
        return kept
    }

    /// Room for `bytes` in this frame, if `rest` more stay for others.
    func take(_ bytes: Int, leaving rest: Int = 0) -> (to: UnsafeMutableRawPointer, buffer: MTLBuffer, offset: Int)? {
        guard used + bytes + rest <= Self.room else { return nil }
        defer { used = (used + bytes + 15) & ~15 }
        return (lists[index].contents() + used, lists[index], used)
    }
}
