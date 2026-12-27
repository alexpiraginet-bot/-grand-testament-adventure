import XCTest
@testable import GTACore

/// A pass draws the parts of a mesh that it sees: no triangle may get lost between them.
final class MeshPartsTests: XCTestCase {
    private func holds(_ b: Bulk, _ p: Float3, _ slack: Float = 0.001) -> Bool {
        let d = p - b.center
        return abs(d.x) <= b.half.x + slack && abs(d.y) <= b.half.y + slack && abs(d.z) <= b.half.z + slack && dot(d, d).squareRoot() <= b.radius + slack
    }

    /// Every part begins where the one before it ends, and holds its triangles. Tells how many parts there are.
    @discardableResult private func check(_ m: MeshParts, _ indices: [UInt32], _ what: String, _ places: (Int) -> [Float3]) -> Int {
        var next = 0, lost = 0
        for p in m.parts {
            XCTAssertEqual(p.indices.lowerBound, next, what)
            next = p.indices.upperBound
            for i in p.indices where !places(Int(indices[i])).allSatisfy({ holds(p.bulk, $0) }) { lost += 1 }
        }
        XCTAssertEqual(next, indices.count, what)
        XCTAssertEqual(lost, 0, what)
        return m.parts.count
    }

    private func place(_ m: HouseMesh, _ i: Int) -> Float3 {
        m.vertices.withUnsafeBytes { raw in
            func share(_ k: Int) -> Float { Float(raw.loadUnaligned(fromByteOffset: i * SceneryFile.vertexStride + k * 2, as: UInt16.self)) / 65535 }
            return m.low + m.size * Float3(share(0), share(1), share(2))
        }
    }

    func testHousesInParts() {
        let homes = Array(try! GameVillageTests.game().world.homes.prefix(4))
        for detail in [HouseDetail.fine, .plain, .far] {
            let m = HouseBuilder.build(homes, detail)
            XCTAssertGreaterThan(check(m.parts, m.indices, "\(detail)") { [self.place(m, $0)] }, detail == .fine ? 20 : 4)
        }
    }

    /// Half the room for the same triangles, and never a number that cannot be told.
    func testShortIndicesSayTheSame() {
        let homes = try! GameVillageTests.game().world.homes, few = HouseBuilder.build(Array(homes.prefix(4)), .fine), many = HouseBuilder.build(Array(homes.prefix(24)), .fine)
        XCTAssertTrue(few.shortIndices?.map { UInt32($0) } == few.indices)
        XCTAssertGreaterThan(many.vertices.count / SceneryFile.vertexStride, 65535)
        XCTAssertNil(many.shortIndices)
    }

    func testARunHoldsAllThatIsSeen() {
        let m = HouseBuilder.build(Array(try! GameVillageTests.game().world.homes.prefix(4)), .fine)
        var runs: [Range<Int>] = []
        m.parts.runs({ _ in true }) { runs.append($0) }
        XCTAssertEqual(runs, [0..<m.indices.count])
        // A window of six metres that moves over the houses.
        for k in 0..<12 {
            let at = m.low + m.size * (Float(k) / 11), window = Bulk(at, half: Float3(3, 9, 3))
            func touches(_ b: Bulk) -> Bool { let d = b.center - window.center; return abs(d.x) <= b.half.x + 3 && abs(d.y) <= b.half.y + 9 && abs(d.z) <= b.half.z + 3 }
            runs = []
            m.parts.runs(touches) { runs.append($0) }
            for (a, b) in zip(runs, runs.dropFirst()) { XCTAssertGreaterThanOrEqual(b.lowerBound - a.upperBound, 900) }
            var missed = 0
            for i in m.indices.indices where holds(window, place(m, Int(m.indices[i])), 0) && !runs.contains(where: { $0.contains(i) }) { missed += 1 }
            XCTAssertEqual(missed, 0, "window \(k)")
            XCTAssertLessThan(runs.reduce(0) { $0 + $1.count }, m.indices.count, "window \(k)")
        }
    }

    func testTheLandInPartsWhereverItSlides() {
        let land = GalileeLand(Lake.galilee, village: GalileeLandTests.village, mobile: true, at: Vec2(-5744, 6014))
        var parts = 0
        for s in land.sections where !s.indices.isEmpty {
            parts += check(s.parts, s.indices, "section \(s.id)") { let v = s.vertices[$0]; return [Float3(v.px, v.py, v.pz), Float3(v.px, v.py + v.rise, v.pz)] }
        }
        XCTAssertGreaterThan(parts, land.sections.count * 16)
    }

    func testTheLakeInParts() {
        let lake = WorldMeshes.lake()
        XCTAssertGreaterThan(check(lake.parts, lake.indices, "lake") { let p = lake.points[$0]; return [Float3(p.x, 0, p.y)] }, 100)
        for chop in [0.4, 1, 3, 4.2, 6, 9] {
            var most = 0.0
            for i in 0..<20_000 { let a = Double(i); most = max(most, abs(GTACore.lakeSurface(a * 1.37, a * -2.11, time: a * 0.73, depth: 3, chop: chop))) }
            XCTAssertLessThan(most, Double(WorldMeshes.lakeReach(Float(chop))), "chop \(chop)")
            XCTAssertGreaterThan(most, Double(WorldMeshes.lakeReach(Float(chop))) * 0.6, "chop \(chop)")
        }
    }
}
