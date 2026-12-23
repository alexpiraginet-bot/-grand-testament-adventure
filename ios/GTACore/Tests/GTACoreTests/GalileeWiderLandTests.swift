// The land that goes with him beyond the region: the same ground as the one he walks on, whole, and without cracks.
import Foundation
import XCTest
@testable import GTACore

final class GalileeWiderLandTests: XCTestCase {
    private static let village = WorldMeshes.ground(Lake.village.terrain)

    /// Every place of the ground around the eye lies under one triangle, and at the height of `heightAt` near him.
    private func inspect(_ land: GalileeLand, _ eye: Vec2, reach: Double, _ what: String) {
        var edges: [SIMD2<Int64>: Int] = [:], area = 0.0, low = Vec2(.infinity, .infinity), high = Vec2(-.infinity, -.infinity), worst = 0.0
        for s in land.sections {
            for i in stride(from: 0, to: s.indices.count, by: 3) {
                let v = (0..<3).map { s.vertices[Int(s.indices[i + $0])] }
                let twice = Double((v[1].pz - v[0].pz) * (v[2].px - v[0].px) - (v[1].px - v[0].px) * (v[2].pz - v[0].pz))
                XCTAssertGreaterThan(twice, 0, what)
                area += twice / 2
                func key(_ p: LandVertex) -> Int64 { Int64(p.px.rounded()) &* 4_000_037 &+ Int64(p.pz.rounded()) }
                for k in 0..<3 { edges[SIMD2(key(v[k]), key(v[(k + 1) % 3])), default: 0] += 1 }
            }
            for v in s.vertices {
                (low.x, low.z, high.x, high.z) = (min(low.x, Double(v.px)), min(low.z, Double(v.pz)), max(high.x, Double(v.px)), max(high.z, Double(v.pz)))
                let d = hypot(Double(v.px) - eye.x, Double(v.pz) - eye.z)
                if d < 900 { worst = max(worst, abs(Double(v.py) - Lake.wide.terrain.heightAt(Double(v.px), Double(v.pz)))) }
            }
        }
        XCTAssertLessThan(worst, 0.03, what)
        // The whole square is covered once, but for the village, which has its own ground.
        let hole = max(0, min(high.x, 1536) - max(low.x, -1536)) * max(0, min(high.z, 1536) - max(low.z, -1536))
        near(area, (high.x - low.x) * (high.z - low.z) - hole, 2000, "\(what) area")
        XCTAssertGreaterThan(min(eye.x - low.x, high.x - eye.x, eye.z - low.z, high.z - eye.z), reach, what)
        // An edge without a neighbour lies on the outside or around the village.
        var open = 0
        for (e, n) in edges {
            XCTAssertEqual(n, 1, what)
            if edges[SIMD2(e.y, e.x)] == nil { open += 1 }
        }
        let around = 2 * ((high.x - low.x) + (high.z - low.z)) / 24 + 1100
        XCTAssertLessThan(Double(open), around, "\(what): cracks")
    }

    func testTheGroundGoesWithHimWithoutHolesOrCracks() {
        for mobile in [true, false] {
            let start = Vec2(-14000, 9000), land = GalileeLand(Lake.wide, village: Self.village, mobile: mobile, at: start)
            inspect(land, start, reach: 18000, "start mobile \(mobile)")
            // On to the west over the old edge, as fast as the longest run of a donkey, then far away at once.
            var at = start, rebuilt = 0
            while at.x > -24000 { at.x -= 40; rebuilt += land.update(at).count }
            for _ in 0..<400 { rebuilt += land.update(at).count }
            XCTAssertEqual(land.pending, 0)
            inspect(land, at, reach: 17500, "after the way, mobile \(mobile)")
            for p in [Vec2(9700, 25000), Vec2(-70000, 41000), Vec2(300, 200)] {
                _ = land.update(p)
                for _ in 0..<400 { _ = land.update(p) }
                inspect(land, p, reach: 17500, "jump to \(p)")
            }
            print("RASTRO mobile", mobile, "seções refeitas", rebuilt, "triângulos", land.sections.reduce(0) { $0 + $1.indices.count } / 3, "vértices", land.sections.reduce(0) { $0 + $1.vertices.count })
        }
    }

    /// What a frame costs while he crosses the country: never the whole ground at once.
    func testOneFrameBuildsOnlyAPart() {
        let land = GalileeLand(Lake.wide, village: Self.village, mobile: true, at: Vec2(-14000, 9000))
        var most = 0, slowest = 0.0, at = Vec2(-14000, 9000)
        while at.x > -21000 {
            at.x -= 0.25 * 8
            let begin = Date(), changed = land.update(at)
            slowest = max(slowest, Date().timeIntervalSince(begin))
            most = max(most, changed.count)
        }
        print("RASTRO maior número de seções num quadro", most, "tempo", slowest)
        XCTAssertLessThan(most, 90)
    }

    func testTheShadersReadTheSameHeights() throws {
        let t = Lake.wide.terrain, meadow = Meadow(t) { _ in 0 }, all = try XCTUnwrap(ReliefTexels.all(t, meadow)), region = try XCTUnwrap(t.region), wider = try XCTUnwrap(t.wider)
        XCTAssertEqual([all.side, all.rows, all.texels.count], [1281, 2562, 1281 * 2562])
        for k in stride(from: 0, to: 1281 * 1281, by: 379) {
            let near_ = ReliefTexels.unpack(all.texels[k]), far = ReliefTexels.unpack(all.texels[1281 * 1281 + k])
            near(near_.height, Double(region.h[k]), 0.0126)
            near(near_.inland, Double(meadow.far[k]), 0.801)
            near(far.height, Double(wider.h[k]) / 10, 0.001)
            near(far.inland, Double(meadow.farthest[k]), 0.801)
        }
    }

    /// The roads of the wider land reach the edge of the old one where its roads end, and none runs through water that is over his knees.
    func testTheRoadsOfTheWiderLand() throws {
        let g = Lake.wide, t = g.terrain
        XCTAssertEqual(g.towns.map(\.site.id), GalileeSite.everywhere.map(\.id))
        XCTAssertEqual(Set(g.towns.flatMap(\.homes).map(\.id)).count, g.towns.reduce(0) { $0 + $1.homes.count })
        let names = Set(g.roads.map(\.id))
        XCTAssertEqual(names.count, g.roads.count)
        XCTAssertGreaterThan(g.roads.count, 40)
        for r in g.roads.dropFirst(Lake.galilee.roads.count) {
            for (a, b) in zip(r.points, r.points.dropFirst()) {
                let n = max(1, Int(distance(a, b) / 6))
                for k in 0...n {
                    let p = Vec2(mix(a.x, b.x, Double(k) / Double(n)), mix(a.z, b.z, Double(k) / Double(n)))
                    XCTAssertGreaterThan(t.heightAt(p), -0.75, "\(r.id) \(p)")
                }
                XCTAssertLessThan(abs(t.heightAt(a) - t.heightAt(b)) / max(12, distance(a, b)), 0.42, "\(r.id) \(a)")
            }
        }
    }
}
