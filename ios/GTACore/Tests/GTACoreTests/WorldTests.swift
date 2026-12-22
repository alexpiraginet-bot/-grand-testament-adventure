// Ports of test/world-layout.test.ts, test/data.test.ts and the ground parts of test/village-houses.test.ts.
import XCTest
#if canImport(CryptoKit)
import CryptoKit
#endif
@testable import GTACore

final class WorldTests: XCTestCase {
    let t = Shared.terrain, routes = Shared.routes

    func testRouteIsContinuousAndVisitsTheGoalsInOrder() {
        let p = t.meta.points
        XCTAssertLessThanOrEqual(routes.count, 12)
        XCTAssertEqual([routes[0].ax, routes[0].az], p.start)
        for i in 1..<routes.count { XCTAssertEqual([routes[i].ax, routes[i].az], [routes[i - 1].bx, routes[i - 1].bz]) }
        var after = -1
        for end in [p.beach, p.simao, p.barco_margem] {
            let next = routes.indices.first { $0 > after && hypot(routes[$0].bx - end[0], routes[$0].bz - end[1]) < 1e-6 }
            after = next ?? -1
            XCTAssertNotNil(next)
        }
        XCTAssertEqual([routes.last!.bx, routes.last!.bz], p.barco_margem)
    }

    func testMissionCorridorStaysWalkable() {
        let boxes = Shared.lots.map { Obstacle(x: $0.x, z: $0.z, hx: $0.w / 2 + 0.35, hz: $0.d / 2 + 0.35, rot: $0.rot) }
        XCTAssertGreaterThanOrEqual(boxes.count, 60)
        for s in routes {
            let dx = s.bx - s.ax, dz = s.bz - s.az, l = s.length
            for i in 0...300 {
                for side in [-1.0, 0, 1] {
                    let u = Double(i) / 300
                    let x = s.ax + dx * u + dz / l * side, z = s.az + dz * u - dx / l * side
                    XCTAssertFalse(boxes.contains { insideObstacle(x, z, $0, margin: 0.3) }, "blocked at \(x), \(z)")
                    XCTAssertGreaterThan(t.heightAt(x, z), -0.55)
                }
            }
        }
    }

    func testFoundationsTouchEveryCorner() {
        for p in Shared.lots {
            for sx in [-0.5, 0.5] {
                for sz in [-0.5, 0.5] {
                    let floor = t.heightAt(buildingPoint(p, sx * p.w, sz * p.d))
                    XCTAssert(p.y >= floor && p.y - p.foundation < floor)
                }
            }
        }
    }

    func testEveryLineIsALiteralFragmentOfItsVerse() throws {
        let ep = Shared.episode
        var lines = 0
        for m in ep.missoes {
            guard let fala = m.fala else { continue }
            let parts = fala.ref.split(separator: " ")
            let key = "Mark." + parts[1].replacingOccurrences(of: ":", with: ".")
            XCTAssertEqual(parts[0], "Marcos")
            XCTAssertTrue(try XCTUnwrap(ep.versiculos[key]).contains(fala.texto))
            lines += 1
        }
        XCTAssertEqual(lines, 2)
        XCTAssertTrue(try XCTUnwrap(ep.versiculos["Mark.1.16"]).contains(ep.lugar))
        for p in ep.personagens { XCTAssertTrue(try XCTUnwrap(ep.versiculos[p.ref]).contains(p.nome)) }
        XCTAssertEqual(ep.personagens.prefix(4).map(\.nome), ep.contador.prova.map(\.nome))
        XCTAssertEqual(ep.counterTotal, 4)
        XCTAssertEqual(ep.missoes.last?.conta, 4)
        let counts = ep.missoes.map(\.conta)
        XCTAssertEqual(counts.sorted(), counts)
    }

    func testWorldFilesAgreeWithTheirDescription() throws {
        let nearHeights = try decodeHeights(Shared.nearFile), far = try decodeHeights(Shared.farFile)
        XCTAssertEqual(nearHeights.count, t.meta.n * t.meta.n)
        XCTAssertEqual(far.count, 161 * 161)
        near(Double(t.h.min()!), t.meta.relief_range_m[0], 0.011)
        near(Double(t.h.max()!), t.meta.relief_range_m[1], 0.011)
        #if canImport(CryptoKit)
        for file in [Shared.nearFile, Shared.farFile] {
            let digest = SHA256.hash(data: try XCTUnwrap(Data(base64Encoded: file.b64)))
            XCTAssertEqual(digest.map { String(format: "%02x", $0) }.joined(), file.sha256)
        }
        #endif
        XCTAssertThrowsError(try decodeHeights(HeightsFile(unit: "cm", n: 2, sha256: "", b64: "AAAA")))
        XCTAssertThrowsError(try decodeHeights(HeightsFile(unit: "cm", n: 2, sha256: "", b64: "*")))
    }

    func testLevelIsPlayable() {
        let p = t.meta.points
        func h(_ p: [Double]) -> Double { t.heightAt(p[0], p[1]) }
        XCTAssertGreaterThan(h(p.start), 1)
        for shore in [p.beach, p.simao, p.barco_margem] { XCTAssertLessThan(abs(h(shore)), 0.6) }
        XCTAssertLessThan(h(p.barco), -0.5)
        for i in 0...50 {
            let u = Double(i) / 50
            XCTAssertGreaterThan(t.heightAt(mix(p.start[0], p.beach[0], u), mix(p.start[1], p.beach[1], u)), -0.55)
        }
        let goals = episodeGoals(t.meta)
        XCTAssertEqual(goals.count, Shared.episode.missoes.count)
        for g in goals { XCTAssertGreaterThan(t.heightAt(g.at), -0.55) }
    }

    private func synthetic(_ n: Int, _ size: Double, _ f: (Double, Double) -> Double) throws -> Terrain {
        let step = size / Double(n - 1)
        let cm = (0..<(n * n)).map { i -> Int16 in
            Int16((f(Double(i % n) * step - size / 2, Double(i / n) * step - size / 2) * 100).rounded())
        }
        return try Terrain(meta: t.meta, n: n, size: size, step: step, cm: cm)
    }

    func testRenderedGroundFollowsTheTriangles() throws {
        let peak = try synthetic(5, 24) { $0 == 0 && $1 == 0 ? 4 : 0 }
        near(renderedGroundHeight(peak, -3, -3), 0)
        near(peak.heightAt(-3, -3), 1)
        near(renderedGroundHeight(peak, -1.5, -1.5), 2)
    }

    func testFootprintRangeCatchesInteriorPeaksAndEdges() throws {
        let peak = try synthetic(9, 16) { $0 == 0 && $1 == 0 ? 5 : 1 }
        near(footprintHeightRange(peak, Building(x: 0, z: 0, w: 10, d: 10, rot: 0.41)).max, 5)
        let saddle = try synthetic(3, 24) { 3 + 0.012 * $0 * $1 }
        let b = Building(x: 0, z: 0, w: 8, d: 5, rot: Double.pi / 4)
        let range = footprintHeightRange(saddle, b, segments: 4)
        var top = -Double.infinity
        for i in 0...100 {
            for j in 0...100 {
                let p = buildingPoint(b, (Double(i) / 100 - 0.5) * b.w, (Double(j) / 100 - 0.5) * b.d)
                for h in [saddle.heightAt(p), renderedGroundHeight(saddle, p.x, p.z, segments: 4)] {
                    top = max(top, h)
                    XCTAssert(h >= range.min - 1e-7 && h <= range.max + 1e-7)
                }
            }
        }
        near(range.max, top, 0.001)
    }
}
