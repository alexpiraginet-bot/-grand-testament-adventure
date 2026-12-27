import Foundation
import XCTest
@testable import GTACore

private struct LandReference: Decodable {
    struct Look: Decodable { let at: [Double]; let frames, triangles, vertices, pending, shadows: Int; let levels: [Int]; let index: Double; let sums: [Double]; let samples: [[Double]] }
    struct Field: Decodable { let page, count, resolution, stride, size, segments, pages, lookup, cover, road: Int; let samples: [[Int]] }
    struct Mesh: Decodable { let name: String; let vertices, indices: Int; let index: Double; let position, uv, color: [Double]; let samples: [[Double]] }
    struct House: Decodable { let id: Int; let whole, far: [Mesh] }
    struct Walk: Decodable { let at: [Double]; let homes: [Int]?; let near, distant: Int }
    struct Sectors: Decodable { let mobile: Bool; let sectors: Int; let walks: [Walk] }
    struct Picture: Decodable { let bytes, total: Int; let samples: [[Int]] }
    let picture: Picture
    let lands: [[Look]]
    let fields: [Field]
    let houses: [House]
    let sectors: [Sectors]
    let hillside: [[Int]]
}

/// The ground, the roads and the houses that the app builds around the player, against what the original draws.
final class GalileeLandTests: XCTestCase {
    private static let reference = try! JSONDecoder().decode(LandReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-land.json"))
    static let village = WorldMeshes.ground(Lake.village.terrain)

    private func close(_ a: Double, _ b: Double, _ what: String, _ relative: Double = 1e-5) { near(a, b, max(0.02, abs(b) * relative), what) }
    private func sum(_ n: Int, _ value: (Int) -> Double) -> Double { (0..<n).reduce(0.0) { $0 + value($1) * Double($1 % 7 + 1) } }

    /// The triangles of a section as the web version lists them: row after row of cells in each patch, and then the hills around the map.
    /// Here those of each few cells lie together.
    private func byRow(_ s: GalileeLand.Section, _ land: GalileeLand) -> [UInt32] {
        var all: [UInt32] = [], before = 0
        for t in s.tiles.compactMap({ land.grid[$0] }) {
            let step = Float(GalileeLand.steps[t.level]), n = 768 / GalileeLand.steps[t.level], across = max(1, n / 16), inner = t.parts[across * across - 1].indices.upperBound
            let faces = stride(from: before, to: before + inner, by: 3).map { i -> (cell: Int, at: Int) in
                let mid = (0..<3).reduce(SIMD2<Float>(0, 0)) { let v = s.vertices[Int(s.indices[i + $1])]; return $0 + SIMD2(v.px, v.pz) / 3 } - SIMD2(Float(t.x), Float(t.z))
                return (Int(mid.y / step) * n + Int(mid.x / step), i)
            }
            for f in faces.sorted(by: { ($0.cell, $0.at) < ($1.cell, $1.at) }) { all += s.indices[f.at..<f.at + 3] }
            all += s.indices[before + inner..<before + t.indices.count]
            before += t.indices.count
        }
        return all
    }

    func testTheGroundAroundHimHasTheSameTriangles() {
        for (mobile, looks) in zip([true, false], Self.reference.lands) {
            let land = GalileeLand(Lake.galilee, village: Self.village, mobile: mobile)
            for e in looks {
                var changed = Set<Int>()
                for _ in 0..<e.frames { changed.formUnion(land.update(Vec2(e.at[0], e.at[1]))) }
                let what = "mobile \(mobile) at \(e.at)"
                XCTAssertEqual((0..<5).map { l in land.grid.filter { $0?.level == l }.count }, e.levels, what)
                XCTAssertEqual([land.sections.reduce(0) { $0 + $1.indices.count } / 3, land.sections.reduce(0) { $0 + $1.vertices.count }], [e.triangles, e.vertices], what)
                XCTAssertEqual([land.pending, land.sections.filter(\.castsShadow).count, land.sections.count], [e.pending, e.shadows, 100], what)
                close(land.sections.reduce(0) { n, s in let rows = byRow(s, land); return n + sum(rows.count) { Double(rows[$0]) } }, e.index, what)
                if e.frames > 0 { XCTAssertFalse(changed.isEmpty, what) }
                var sums = [Double](repeating: 0, count: 18)
                for s in land.sections {
                    s.vertices.withUnsafeBytes { raw in
                        let v = raw.bindMemory(to: Float.self)
                        for i in 0..<s.vertices.count {
                            let border = max(abs(v[i * 18]), abs(v[i * 18 + 2])) == 1536, weight = Double(i % 7 + 1)
                            for k in 0..<18 where !(border && k > 2 && k < 15) { sums[k] += Double(v[i * 18 + k]) * weight }
                        }
                    }
                }
                for k in 0..<18 { near(sums[k], e.sums[k], max(2, abs(e.sums[k]) * 2e-5), "\(what) component \(k)") }
                for s in e.samples {
                    let v = land.sections[Int(s[0])].vertices[Int(s[1])], mine = withUnsafeBytes(of: v) { Array($0.bindMemory(to: Float.self)) }
                    for k in 0..<18 { near(Double(mine[k]), s[k + 2], k < 3 || k > 14 ? 6e-3 : 2e-3, "\(what) section \(s[0]) vertex \(s[1]) component \(k)") }
                }
            }
        }
    }

    func testTheReliefOfTheMapHasTheSameColours() throws {
        let e = Self.reference.picture, p = try XCTUnwrap(Lake.galilee.terrain.region).picture()
        XCTAssertEqual([p.rgba.count, p.side], [e.bytes, 1280])
        for s in e.samples { XCTAssertEqual(Int(p.rgba[s[0]]), s[1], "byte \(s[0])") }
        var total = 0
        for i in p.rgba.indices { total += Int(p.rgba[i]) * (i % 7 + 1) }
        XCTAssertEqual(total, e.total)
    }

    /// The village is drawn with the records of the region: the same places and light, and the colour of the hills only outside its grid of houses.
    func testTheVillageHasTheRecordsOfTheRegion() {
        let made = WorldMeshes.land(Self.village, Lake.village.terrain)
        XCTAssertEqual(made.count, Self.village.count)
        for (a, b) in zip(made, Self.village) {
            XCTAssertEqual(a.vertices.count, b.vertices.count)
            XCTAssertEqual(a.indices, b.indices)
            for i in stride(from: 0, to: a.vertices.count, by: 97) {
                let v = withUnsafeBytes(of: a.vertices[i]) { Array($0.bindMemory(to: Float.self)) }, p = b.vertices[i]
                XCTAssertEqual([v[0], v[1], v[2]], [p.px, p.py, p.pz])
                let n = v[3] * v[3] + v[4] * v[4] + v[5] * v[5]
                near(Double(n), 1, 1e-2, "normal")
            }
        }
    }

    /// No crack where the region meets the village: the same places, light and colours on both sides.
    func testTheBorderWithTheVillageIsWelded() {
        let land = GalileeLand(Lake.galilee, village: Self.village, mobile: true, at: Vec2(1500, -900))
        var village: [Int: StaticVertex] = [:], found = Set<Int>()
        for v in Self.village.flatMap(\.vertices) where max(abs(v.px), abs(v.pz)) == 1536 { village[Int(v.px) + Int(v.pz) * 65536] = v }
        for v in land.sections.flatMap(\.vertices) where max(abs(v.px), abs(v.pz)) == 1536 {
            let key = Int(v.px) + Int(v.pz) * 65536
            guard let o = village[key] else { XCTFail("\(v.px) \(v.pz)"); continue }
            found.insert(key)
            XCTAssertEqual([v.py, v.nx, v.ny, v.nz, v.r, v.g, v.b, v.rise], [o.py, o.nx, o.ny, o.nz, o.r, o.g, o.b, 0])
        }
        XCTAssertEqual(village.count, 1024)
        XCTAssertEqual(found.count, 1024)
    }

    func testEveryTriangleLooksUpAndStaysInItsBox() {
        let land = GalileeLand(Lake.galilee, village: Self.village, mobile: true, at: Vec2(-5744, 6014))
        for s in land.sections {
            for i in stride(from: 0, to: s.indices.count, by: 3) {
                let a = s.vertices[Int(s.indices[i])], b = s.vertices[Int(s.indices[i + 1])], c = s.vertices[Int(s.indices[i + 2])]
                XCTAssertGreaterThan((b.pz - a.pz) * (c.px - a.px) - (b.px - a.px) * (c.pz - a.pz), 0)
            }
            XCTAssert(s.vertices.allSatisfy { v in
                let y = [v.py, v.py + v.rise]
                return v.px >= s.low.x - 0.01 && v.px <= s.high.x + 0.01 && v.pz >= s.low.z - 0.01 && v.pz <= s.high.z + 0.01 && y.min()! >= s.low.y && y.max()! <= s.high.y
            }, "section \(s.id)")
        }
    }

    func testTheSlopesOfTheVillageFromAfar() {
        let mine = villageHillside(Lake.village.terrain)
        for e in Self.reference.hillside { for k in 0..<4 { XCTAssertLessThanOrEqual(abs(Int(mine[e[0] * 4 + k]) - e[k + 1]), 1, "point \(e[0]) \(k)") } }
        XCTAssertGreaterThan(Self.reference.hillside.count, 100)
    }

    func testTheRoadsAsOnePicture() {
        for (mobile, e) in zip([true, false], Self.reference.fields) {
            let f = RoadField(Lake.galilee.lanes, mobile: mobile)!
            XCTAssertEqual([f.page, f.count, f.resolution, f.stride, f.size, f.segments, f.pages], [e.page, e.count, e.resolution, e.stride, e.size, e.segments, e.pages])
            XCTAssertEqual(f.lookup.enumerated().reduce(0) { $0 + Int($1.element) * ($1.offset % 7 + 1) }, e.lookup)
            close(Double(f.coverage.reduce(0) { $0 + Int($1) }), Double(e.cover), "cover")
            close(Double(f.coverage.filter { $0 == 255 }.count), Double(e.road), "road", 1e-3)
            for s in e.samples { XCTAssertLessThanOrEqual(abs(Int(f.coverage[s[0]]) - s[1]), 1, "texel \(s[0])") }
            if !mobile { continue }
            // In the middle of every road there is road, and beside it there is none.
            for road in Lake.galilee.roads {
                let i = road.points.count / 2, a = road.points[i - 1], b = road.points[i], x = (a.x + b.x) / 2, z = (a.z + b.z) / 2
                XCTAssertGreaterThan(f.mask(x, z), 0.6, road.id)
            }
            XCTAssertEqual(f.mask(12000, 12000), 0)
        }
        XCTAssertNil(RoadField([], mobile: true))
    }

    /// The picture for the card leaves out empty pages. It must say the same everywhere: on the roads, in the yards and where nothing is.
    func testTheTrimmedPictureSaysTheSame() {
        for (g, half) in [(Lake.galilee, GalileeLand.half), (Lake.wide, Lake.wide.terrain.extent / 2)] { for mobile in [true, false] {
            let full = RoadField(g.lanes, yards: g.yards, mobile: mobile, half: half)!, trim = full.trimmed()
            XCTAssertLessThan(trim.pages, full.pages)
            XCTAssertLessThan(trim.size, full.size)
            XCTAssertEqual(trim.coverage.count, trim.size * trim.size)
            XCTAssertEqual(trim.trodden.count, trim.coverage.count)
            var places: [Vec2] = [], painted = 0, most = 0.0
            for l in g.lanes { for (a, b) in zip(l.points, l.points.dropFirst()) { for side in [-9.0, -1, 0, 2, 7] { places.append(Vec2((a.x + b.x) / 2 + side, (a.z + b.z) / 2 - side / 2)) } } }
            for y in g.yards { for side in [0.0, 5, 11] { places.append(Vec2(y.x + y.hx + side, y.z - side)) } }
            for i in 0..<4000 { places.append(Vec2(Double(i * 7919 % 30011) - 15005, Double(i * 6101 % 30013) - 15006)) }
            for p in places {
                let a = (full.mask(p.x, p.z), full.yard(p.x, p.z)), b = (trim.mask(p.x, p.z), trim.yard(p.x, p.z))
                if a.0 > 0 || a.1 > 0 { painted += 1 }
                most = max(most, abs(a.0 - b.0), abs(a.1 - b.1))
            }
            XCTAssertLessThan(most, 1e-9)
            XCTAssertGreaterThan(painted, 1000)
        } }
    }
}
