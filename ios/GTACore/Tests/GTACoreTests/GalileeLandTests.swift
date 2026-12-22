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
    private static let village = WorldMeshes.ground(Lake.village.terrain)

    private func close(_ a: Double, _ b: Double, _ what: String, _ relative: Double = 1e-5) { near(a, b, max(0.02, abs(b) * relative), what) }
    private func sum(_ n: Int, _ value: (Int) -> Double) -> Double { (0..<n).reduce(0.0) { $0 + value($1) * Double($1 % 7 + 1) } }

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
                close(land.sections.reduce(0) { n, s in n + sum(s.indices.count) { Double(s.indices[$0]) } }, e.index, what)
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

    func testTheHousesHaveTheSameWallsBeamsAndRoofs() {
        let homes = Lake.plan.homes
        for e in Self.reference.houses {
            var whole = HouseShell(), far = HouseShell()
            whole.add(homes[e.id])
            far.addSilhouette(homes[e.id])
            for (kind, shell, meshes) in [("whole", whole, e.whole), ("far", far, e.far)] {
                XCTAssertEqual(shell.parts.filter { !$0.1.indices.isEmpty }.count, meshes.count)
                for m in meshes {
                    let f = shell.parts.first { $0.0.rawValue == m.name }!.1, what = "\(kind) house \(e.id) \(m.name)"
                    XCTAssertEqual([f.positions.count, f.indices.count], [m.vertices, m.indices], what)
                    guard f.positions.count == m.vertices else { continue }
                    let n = m.vertices
                    if kind == "whole" { close(sum(f.indices.count) { Double(f.indices[$0]) }, m.index, what) }
                    for k in 0..<3 {
                        close(sum(n) { Double(f.positions[$0][k]) }, m.position[k], what + " position", 2e-6)
                        // The original keeps the colour of the distant stone in bytes, cut at white.
                        close(sum(n) { Double(kind == "far" && m.name == "stone" ? min(1, f.colors[$0][k]) : f.colors[$0][k]) }, m.color[k], what + " colour", kind == "far" ? 6e-3 : 1e-4)
                    }
                    for k in 0..<2 { close(sum(n) { Double(f.uvs[$0][k]) }, m.uv[k], what + " uv", 1e-4) }
                    for s in m.samples {
                        let i = Int(s[0]), p = f.positions[i], u = f.uvs[i], c = f.colors[i], normal = f.normals[i]
                        for (a, b) in zip([p.x, p.y, p.z, u.x, u.y], s[1...]) { near(Double(a), b, 2e-3, what) }
                        if kind == "whole" { for (a, b) in zip([c.x, c.y, c.z], s[6...]) { near(Double(a), b, 1e-3, what) } }
                        if s.count > 9 { for (a, b) in zip([normal.x, normal.y, normal.z], s[9...]) { near(Double(a), b, 0.03, what + " light \(i)") } }
                    }
                }
            }
        }
    }

    func testPackedHousesKeepTheirShape() {
        let block = HouseSectors(Lake.galilee.homes, mobile: true).blocks[40]
        var shell = HouseShell()
        for h in block.homes { shell.add(h) }
        for (mesh, (surface, f)) in zip(block.whole(), shell.parts) {
            XCTAssertEqual(mesh.surface, surface)
            XCTAssertEqual(mesh.vertices.count, f.positions.count * SceneryFile.vertexStride)
            XCTAssertEqual(mesh.castsShadow, surface != .paving)
            mesh.vertices.withUnsafeBytes { raw in
                for i in stride(from: 0, to: f.positions.count, by: 23) {
                    func word(_ at: Int) -> UInt16 { raw.loadUnaligned(fromByteOffset: i * 24 + at, as: UInt16.self) }
                    let p = mesh.low + mesh.size * Float3(Float(word(0)), Float(word(2)), Float(word(4))) / 65535
                    let u = Float(Int16(bitPattern: word(8))) / 32767, v = Float(Int16(bitPattern: word(10))) / 32767
                    var n = Float3(u, v, 1 - abs(u) - abs(v))
                    if n.z < 0 { (n.x, n.y) = ((1 - abs(v)) * (u < 0 ? -1 : 1), (1 - abs(u)) * (v < 0 ? -1 : 1)) }
                    let q = f.positions[i], root = Float(raw[i * 24 + 12]) / 255, color = root * root * mesh.brightness
                    XCTAssertLessThan(max(abs(p.x - q.x), abs(p.y - q.y), abs(p.z - q.z)), 2e-3)
                    XCTAssertGreaterThan(dot(normalized(n), f.normals[i]), 0.9999)
                    near(Double(color), Double(f.colors[i].x), 0.02, "colour")
                }
            }
        }
        XCTAssertEqual(block.silhouette().map(\.surface), [.stone, .earth])
    }

    func testWhichHousesAreWholeAroundHim() {
        for e in Self.reference.sectors {
            let sectors = HouseSectors(Lake.plan.homes, mobile: e.mobile)
            XCTAssertEqual(sectors.blocks.count, e.sectors)
            XCTAssertEqual(sectors.blocks.reduce(0) { $0 + $1.homes.count }, Lake.plan.homes.count)
            for w in e.walks {
                let found = sectors.update(Vec2(w.at[0], w.at[1])), what = "mobile \(e.mobile) at \(w.at)"
                XCTAssertEqual(found.map { $0.near.flatMap { sectors.blocks[$0].homes.map(\.id) }.sorted() }, w.homes.map { $0.sorted() }, what)
                XCTAssertEqual([sectors.blocks.filter(\.isNear).count, sectors.blocks.filter(\.isFar).count], [w.near, w.distant], what)
                guard let found else { continue }
                XCTAssertEqual(Set(found.needed.prefix(found.near.count)), Set(found.near), what)
                XCTAssertLessThanOrEqual(found.needed.count, sectors.limit, what)
            }
        }
    }
}
