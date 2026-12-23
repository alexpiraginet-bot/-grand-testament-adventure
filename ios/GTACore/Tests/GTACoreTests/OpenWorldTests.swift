// How far the world goes: nothing that cannot be seen may stop him, on foot or on the lake.
import Foundation
import XCTest
@testable import GTACore

final class OpenWorldTests: XCTestCase {
    private func visit(village: KeyValueStore? = nil) throws -> GameSimulation {
        let g = try GameVillageTests.game(village: village, region: true, wide: true, begins: false)
        g.visit(resume: village != nil, now: 1)
        return g
    }

    /// The old edge at 15.3 km, the end of the mapped land at 30.7 km, a corner of it, and a place far beyond.
    func testHeWalksOverEveryEdgeOfTheMap() throws {
        let g = try visit(), walker = WalkedRays(g)
        for half in [15360.0, 30720] {
            for side in 0..<4 {
                let heading = Double(side) * .pi / 2, ways = [Vec2(sin(heading), -cos(heading)), Vec2(cos(heading), sin(heading))]
                var crossed = 0
                for off in [-9000.0, -2500, 4100, 11000] {
                    let from = Vec2(ways[0].x * (half - 30) + ways[1].x * off, ways[0].z * (half - 30) + ways[1].z * off)
                    // The lake and the river lie there: he would swim, which other tests do.
                    if g.world.terrain.heightAt(from) < 0.3 || !g.canStand(from) { continue }
                    let ray = walker.walk(from: from, heading, seconds: 36)
                    let gone = max(abs(g.hero.pos.x), abs(g.hero.pos.z))
                    XCTAssertGreaterThan(gone, half + 40, "\(from) towards \(side): \(ray.stops.map(\.cause))")
                    near(g.motion.y, g.world.floor(g.hero.pos.x, g.hero.pos.z), 0.6, "his feet are on the ground at \(g.hero.pos)")
                    crossed += 1
                }
                XCTAssertGreaterThan(crossed, 1, "\(half) \(side)")
            }
        }
        for from in [Vec2(30700, 30700), Vec2(-52000, 9000), Vec2(140_000, -75_000)] {
            let ray = walker.walk(from: from, .pi * 0.75, seconds: 30)
            XCTAssertGreaterThan(ray.length, 60, "\(from) \(ray.stops.map(\.cause))")
            XCTAssertFalse(ray.isTrapped)
        }
    }

    /// The land has neither a step nor a hole: over the edge of the survey, over the end of the map and at its corners.
    func testTheGroundGoesOnWithoutAStep() throws {
        let t = Lake.wide.terrain
        for half in [15360.0, 30720] {
            for v in stride(from: -half * 0.98, through: half * 0.98, by: 173) {
                for p in [Vec2(half, v), Vec2(-half, v), Vec2(v, half), Vec2(v, -half)] {
                    let out = Vec2(abs(p.x) == half ? p.x * (1 + 0.02 / half) : p.x, abs(p.z) == half ? p.z * (1 + 0.02 / half) : p.z)
                    near(t.heightAt(p), t.heightAt(out), 0.06, "\(p)")
                }
            }
        }
        for p in [Vec2(1e7, -3e6), Vec2(-61440, 61440), Vec2(.infinity, 0), Vec2(.nan, .nan)] { XCTAssertTrue(t.heightAt(p).isFinite) }
        XCTAssertTrue(t.inside(4e5, -4e5, margin: 60))
        XCTAssertFalse(t.inside(.nan, 0))
    }

    /// `RAIOS=folder PARTE=2/6` writes every ray of that part as JSON, for ios/tools/mundo/raios.mjs, which draws the map of them.
    func testSurvey() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["RAIOS"] else { throw XCTSkip("only on request: RAIOS=folder") }
        let part = (env["PARTE"] ?? "1/1").split(separator: "/").compactMap { Int($0) }
        // ANTES=1 walks the world without the wider land, for the picture of before.
        let g = try GameVillageTests.game(region: true, wide: env["ANTES"] == nil, begins: false)
        g.visit(resume: false, now: 1)
        let walker = WalkedRays(g)
        var rays: [WalkedRay] = [], k = 0
        for (from, seconds) in walker.origins() {
            for i in 0..<8 {
                k += 1
                if k % part[1] != part[0] - 1 { continue }
                rays.append(walker.walk(from: from, (Double(i) + 0.13) * .pi / 4, seconds: seconds))
            }
        }
        for i in 0..<16 where (k + i) % part[1] == part[0] - 1 { if let r = walker.sail(Double(i) * .pi / 8, seconds: 900) { rays.append(r) } }
        try JSONEncoder().encode(rays).write(to: URL(fileURLWithPath: folder).appendingPathComponent("raios-\(part[0]).json"))
        var causes: [String: Int] = [:]
        for r in rays { for s in r.stops { causes[s.cause, default: 0] += 1 } }
        print("RASTRO", rays.count, "raios,", rays.filter(\.isTrapped).count, "presos,", causes.sorted { $0.value > $1.value }.map { "\($0.key): \($0.value)" }.joined(separator: "; "))
    }
}
