// The rooms that the app furnishes by itself, held against those of the baked file: the same shapes in the same places.
import XCTest
@testable import GTACore

final class RoomsTests: XCTestCase {
    private struct Placed { let at: SIMD3<Double>, turn: SIMD4<Double>, size: SIMD3<Double>
        /// Linear, as it is drawn.
        let color: SIMD3<Double>
    }
    private func read(_ i: SceneryInstance, _ light: Float = 1) -> Placed {
        Placed(at: SIMD3(Double(i.x), Double(i.y), Double(i.z)), turn: SIMD4((0..<4).map { Double(i.rotation[$0]) / 32767 }),
               size: SIMD3((0..<3).map { Double(halfValue(i.scale[$0])) }), 
               color: SIMD3((0..<3).map { pow(Double(i.color >> ($0 * 8) & 255) / 255, 2) * Double(light) }))
    }

    func testTheRoomsAreThoseOfTheBakedFile() throws {
        let s = try GalileeSceneryTests.scenery().file
        var baked: [String: [SIMD2<Int>: [Placed]]] = [:], fars: [String: Set<Float>] = [:]
        s.body.withUnsafeBytes { raw in
            for c in s.chunks where c.name.hasPrefix("Interior / ") || c.name.hasPrefix("Casa / ") {
                fars[c.name, default: []].insert(c.far)
                for i in c.instanceStart..<c.instanceStart + c.instanceCount {
                    let p = read(raw.loadUnaligned(fromByteOffset: s.instances.lowerBound + i * SceneryFile.instanceStride, as: SceneryInstance.self), c.instanceBrightness)
                    baked[c.name, default: [:]][SIMD2(Int((p.at.x / 4).rounded(.down)), Int((p.at.z / 4).rounded(.down))), default: []].append(p)
                }
            }
        }
        for (name, far) in fars.sorted(by: { $0.key < $1.key }) { print("RASTRO", name, far.sorted(), baked[name]!.values.reduce(0) { $0 + $1.count }) }
        var worst: [String: Double] = [:], lost: [String: Int] = [:], total = 0, colors = 0
        for h in Lake.galilee.homes {
            var d = Dressing()
            d.furnish(h)
            for (shape, list) in d.lists {
                for one in list {
                    let p = read(one), cx = Int((p.at.x / 4).rounded(.down)), cz = Int((p.at.z / 4).rounded(.down))
                    total += 1
                    var best = Double.infinity, tone = false
                    for i in -1...1 { for j in -1...1 { for q in baked[shape.name]?[SIMD2(cx + i, cz + j)] ?? [] {
                        let move = p.at - q.at, size = p.size - q.size, turn = 1 - abs((p.turn * q.turn).sum())
                        let e = (move * move).sum().squareRoot() + (size * size).sum().squareRoot() + turn * 4
                        if e < best { best = e; tone = (0..<3).allSatisfy { abs(p.color[$0] - q.color[$0]) < 0.012 } }
                    } } }
                    if best > 0.02 { lost[shape.name, default: 0] += 1 } else { worst[shape.name] = max(worst[shape.name] ?? 0, best); colors += tone ? 0 : 1 }
                }
            }
        }
        print("RASTRO peças", total, "cores", colors, "pior", worst, "fora do lugar", lost)
        XCTAssertEqual(lost, [:])
        XCTAssertEqual(colors, 0)
        XCTAssertGreaterThan(total, 20_000)
    }
}
