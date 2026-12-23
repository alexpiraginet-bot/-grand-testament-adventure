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

    /// On the piers of the region only what is drawn holds him: the ropes do, the open bay beside the boat and the end do not. He
    /// falls into the lake there and pulls himself up again.
    func testHeLeavesAPierWhereNoRopeHangs() throws {
        let g = try visit(), walker = WalkedRays(g)
        XCTAssertEqual(g.world.ports.count, 4)
        for port in g.world.ports {
            let out = port.heading, right = out + .pi / 2, d = port.dock, open = (d.posts[1].suffix(2).map(\.u).reduce(0, +)) / 2
            func go(_ u: Double, _ v: Double, _ heading: Double, _ seconds: Double, jump: Bool = false, until: () -> Bool = { false }) {
                walker.put(port.point(u, v), heading)
                keep(heading, seconds, jump: jump, until: until)
            }
            func keep(_ heading: Double, _ seconds: Double, jump: Bool = false, until: () -> Bool = { false }) {
                for i in 0..<Int(seconds * 60) where !until() {
                    var input = GameInput()
                    (g.yaw, input.moveY, input.jump) = (heading, 1, jump && i % 40 == 20)
                    g.update(1.0 / 60, input, now: 1)
                }
            }
            // A rope to the right of the middle of the pier.
            go(port.length / 2, 0, right, 2)
            let held = port.coords(g.hero.pos.x, g.hero.pos.z)
            XCTAssertLessThan(held.v, 0.95, port.site.id)
            XCTAssertNotNil(port.deck(g.hero.pos.x, g.hero.pos.z), port.site.id)
            // The side without a rope, past the raised plank, and the end.
            for (u, v, heading) in [(open - 0.4, 0.0, right), (port.length + 0.4, -0.3, out)] {
                go(u, v, heading, 6) { g.motion.swimming }
                XCTAssertTrue(g.motion.swimming, "\(port.site.id) holds him at \(port.coords(g.hero.pos.x, g.hero.pos.z))")
                keep(heading, 1.2)
                XCTAssertNil(port.deck(g.hero.pos.x, g.hero.pos.z))
                // Back to the boards: he turns round, swims against them and climbs.
                var tries = 0
                while port.deck(g.hero.pos.x, g.hero.pos.z) == nil, tries < 14 {
                    tries += 1
                    keep(heading + .pi, 0.5)
                    keep(heading + .pi, 2.4, jump: true) { port.deck(g.hero.pos.x, g.hero.pos.z) != nil && g.motion.standing }
                }
                XCTAssertTrue(g.motion.standing, "\(port.site.id) does not let him up at \(port.coords(g.hero.pos.x, g.hero.pos.z))")
                XCTAssertNotNil(port.deck(g.hero.pos.x, g.hero.pos.z))
            }
        }
    }

    /// Straight south from the pier: over the line where the lake was cut off, until the shallows before the Jordan.
    func testHeSailsToTheRealEndOfTheLake() throws {
        let g = try visit(), walker = WalkedRays(g), ride = try XCTUnwrap(g.ride)
        let ray = try XCTUnwrap(walker.sail(.pi, seconds: 900))
        XCTAssertGreaterThan(ray.length, 18_000)
        XCTAssertEqual(ray.stops.map(\.cause), ["águas rasas"])
        XCTAssertFalse(ride.pilot.chart.atLimit(0, 18_000))
        // The boats that he borrows go there too.
        let water = FreeBoatWater(g.world.terrain, BoatPool(), piers: [], solids: [], story: nil)
        for z in [15_250.0, 15_360, 17_500] { XCTAssertNil(water.inspect(1, HullPlace(x: 900, z: z, heading: .pi)), "\(z)") }
    }

    /// The Jordan below the lake is crossed at the ford, on the bed, from one bank to the other and back.
    func testHeWadesTheFordOfTheJordan() throws {
        let g = try visit(), town = try XCTUnwrap(g.world.galilee)
        let way = try XCTUnwrap(town.roads.first { r in distance(r.points[0], Vec2(-260, 19_870)) < 1 && distance(r.points.last!, Vec2(190, 19_880)) < 1 }).points
        XCTAssertGreaterThan(way.count, 2)
        for path in [way, way.reversed()] {
            WalkedRays(g).put(path[0], heading(from: path[0], to: path[1]))
            var wet = false, swam = false, k = 1, frames = 0
            while k < path.count, frames < 60 * 400 {
                if distance(g.hero.pos, path[k]) < 2.5 { k += 1; continue }
                g.yaw = heading(from: g.hero.pos, to: path[k])
                var input = GameInput()
                input.moveY = 1
                g.update(1.0 / 60, input, now: 1)
                (wet, swam, frames) = (wet || g.motion.wet, swam || g.motion.swimming, frames + 1)
            }
            XCTAssertEqual(k, path.count, "he stopped at \(g.hero.pos)")
            XCTAssertTrue(wet)
            XCTAssertFalse(swam)
        }
    }

    /// Who left the smaller world finds himself at the same place in the larger one, and a place beyond the old edge is kept.
    func testAnOldVisitGoesOnInTheLargerWorld() throws {
        let store = MemoryStore(), before = try GameVillageTests.game(village: store, region: true, begins: false)
        before.visit(resume: false, now: 1)
        let there = try XCTUnwrap(before.world.galilee?.towns.first { $0.site.id == "magdala" }).center
        WalkedRays(before).put(there, 1)
        for _ in 0..<240 { before.update(1.0 / 60, GameInput(), now: 1) }
        XCTAssertTrue(before.canStand(before.hero.pos))
        before.checkpoint(now: 2)
        let left = before.hero.pos
        let now = try visit(village: store)
        XCTAssertLessThan(distance(now.hero.pos, left), 2.6)
        let far = try XCTUnwrap(now.world.galilee?.towns.first { $0.site.id == "nain" }).center
        WalkedRays(now).put(far, 2)
        for _ in 0..<240 { now.update(1.0 / 60, GameInput(), now: 3) }
        now.checkpoint(now: 4)
        XCTAssertLessThan(distance(try visit(village: store).hero.pos, now.hero.pos), 2.6)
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
