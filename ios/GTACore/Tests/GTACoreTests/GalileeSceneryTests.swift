// The baked file of the region: every chunk is valid, what the app looks for by name is there, and a phone can draw it.
import XCTest
@testable import GTACore

final class GalileeSceneryTests: XCTestCase {
    /// Raw deflate, as in SceneryTests.
    private static func inflate(_ data: Data, _ size: Int) throws -> Data {
        #if canImport(Darwin)
        return try (data as NSData).decompressed(using: .zlib) as Data
        #else
        let packed = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), full = packed.appendingPathExtension("out")
        try data.write(to: packed)
        defer { try? FileManager.default.removeItem(at: packed); try? FileManager.default.removeItem(at: full) }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", "-c", "import sys,zlib;open(sys.argv[2],'wb').write(zlib.decompress(open(sys.argv[1],'rb').read(),-15))", packed.path, full.path]
        try p.run()
        p.waitUntilExit()
        return try Data(contentsOf: full)
        #endif
    }
    private static let bytes = try? Repo.data("ios/Assets/galileia.bin")
    private static let baked = bytes.map { data in Result { try GalileeScenery(data, inflate: inflate) } }
    static func scenery() throws -> GalileeScenery {
        guard let baked = baked else { throw XCTSkip("run node ios/tools/assar-galileia.mjs first") }
        return try baked.get()
    }

    func testEveryChunkIsValid() throws {
        let g = try Self.scenery(), s = g.file
        XCTAssertGreaterThan(s.chunks.count, 20_000)
        XCTAssertLessThan(Self.bytes!.count, 60_000_000)
        XCTAssertLessThan(s.body.count, 60_000_000)
        s.body.withUnsafeBytes { raw in
            for c in s.chunks {
                XCTAssert(c.indexCount > 0 && c.indexCount % 3 == 0 && c.vertexCount > 0 && c.vertexCount <= 65536, c.name)
                XCTAssert(c.near >= 0 && c.far > c.near && c.radius > 0 && c.radius.isFinite && c.center.x.isFinite && c.center.z.isFinite, c.name)
                XCTAssert(c.brightness > 0 && c.instanceBrightness > 0 && !c.isDoor && !c.isMovable, c.name)
                if !c.isPlaced && !c.isCover {
                    // Outside the village and not beyond the region.
                    let edge = max(abs(c.center.x), abs(c.center.z))
                    XCTAssert(edge > 1500 && edge < 15360 && c.far < 500, "\(c.name) \(c.center)")
                }
                var worst = 0
                for i in stride(from: 0, to: c.indexCount, by: 27) {
                    worst = max(worst, Int(raw.loadUnaligned(fromByteOffset: s.indices.lowerBound + (c.indexStart + i) * 2, as: UInt16.self)))
                }
                XCTAssertLessThan(worst, c.vertexCount, c.name)
            }
        }
        for t in s.textures {
            XCTAssert(t.width > 0 && t.height > 0)
            if let file = t.file {
                let folder = file.hasPrefix("grove/") ? "public/" : "public/textures/"
                XCTAssert(FileManager.default.fileExists(atPath: Repo.root.appendingPathComponent(folder + file).path), file)
            } else {
                XCTAssertEqual(s.image(t)?.prefix(4), Data([0x89, 0x50, 0x4e, 0x47]))
            }
        }
        XCTAssertThrowsError(try GalileeScenery(Self.bytes!.prefix(Self.bytes!.count / 2), inflate: Self.inflate))
    }

    /// The index by place gives exactly what asking every chunk would give.
    func testOnlyWhatIsNearIsAsked() throws {
        let g = try Self.scenery(), all = g.file.chunks.indices.filter { !g.file.chunks[$0].isPlaced && !g.file.chunks[$0].isCover }
        var most = 0
        for t in Lake.galilee.towns {
            for (dx, dz) in [(0.0, 0.0), (90, 40), (-300, 500)] {
                let x = Float(t.center.x + dx), z = Float(t.center.z + dz)
                for detail: Float in [0.6, 1.25] {
                    let near = g.visible(x: x, z: z, detail: detail)
                    XCTAssertEqual(near.sorted(), all.filter { g.file.chunks[$0].exists(x: x, z: z, detail: detail) }, "\(t.site.id) \(dx) \(detail)")
                    most = max(most, near.count)
                }
            }
        }
        XCTAssertGreaterThan(most, 200)
        XCTAssertLessThan(most, 1600)
        XCTAssertEqual(g.visible(x: 0, z: 0, detail: 1.25), [])
    }

    /// The phone gets hot or cools down while he stands in the market: what is drawn is what that detail asks for, without a step.
    func testTheListFollowsTheDetailWhileHeStands() throws {
        let g = try Self.scenery(), t = try XCTUnwrap(Lake.galilee.towns.first { $0.site.id == "magdala" }), at = Vec2(t.center.x, t.center.z)
        var asked = Lookout(), list: [Int] = []
        func stand(_ detail: Double, _ x: Double = 0) -> Bool {
            let isNew = asked.isOld(at: Vec2(at.x + x, at.z), detail: detail)
            if isNew { list = g.visible(x: Float(at.x + x), z: Float(at.z), detail: Float(detail)) }
            return isNew
        }
        for detail in [0.6, 1, 0.6] {
            XCTAssertTrue(stand(detail))
            XCTAssertFalse(stand(detail))
            XCTAssertEqual(list, g.visible(x: Float(at.x), z: Float(at.z), detail: Float(detail)))
        }
        XCTAssertGreaterThan(g.visible(x: Float(at.x), z: Float(at.z), detail: 1).count, list.count)
        XCTAssertFalse(stand(0.6, 1.9))
        XCTAssertTrue(stand(0.6, 2.1))
    }

    /// Every room, stall and yard of the towns has something in it.
    func testTheTownsAreFurnished() throws {
        let g = try Self.scenery()
        var bare = 0
        for t in Lake.galilee.towns {
            for h in t.homes where !g.visible(x: Float(h.plan.x), z: Float(h.plan.z), detail: 1).contains(where: { g.file.chunks[$0].name.hasPrefix("Interior / ") }) { bare += 1 }
        }
        XCTAssertEqual(bare, 0)
        for s in Lake.galilee.stations {
            XCTAssert(g.visible(x: Float(s.x), z: Float(s.z), detail: 1).contains { g.file.chunks[$0].name.hasPrefix("Mercado / ") }, s.name)
        }
    }

    func testEverythingThatTheAppPlacesHasItsShape() throws {
        let g = try Self.scenery(), grove = GalileeGrove(Lake.galilee, obstacles: [], mobile: false, fields: true) { _, _, _ in false }
        XCTAssertEqual(Set(grove.batches.map(\.kind)).count, GroveKind.allCases.count)
        for b in grove.batches {
            let parts = try g.shapes(of: b).map { g.file.chunks[$0] }
            XCTAssert(parts.allSatisfy(\.isCover), b.name)
            if b.kind.isTree { XCTAssert(g.file.materials[parts[1].material].leaf && parts[0].size.y > 1, b.name) }
        }
        XCTAssert(g.file.materials[g.linen].twoSided)

        // The four yards with their boats: each piece is drawn once near it, and nothing far away.
        let ports = RegionalPort.plans(height: { Lake.galilee.terrain.heightAt($0, $1) }, blocked: { Lake.physics.blocked($0, $1) }, seatOffset: Floatation.station * SkiffPilot.berth.scale)
        let yards = LakeQuays(Lake.galilee, ports, catalog: People.catalog) { Lake.physics.blocked($0, $1) }, shapes = try LandingShapes(g)
        let boats = ports.map { p -> (boat: CargoBoat, pose: BoatPose) in let b = CargoBoat(p); return (b, b.pose(time: 1) { _, _ in 0 }) }
        for (i, q) in yards.quays.enumerated() {
            let near = shapes.drawn(yards, boats, hero: q.at, detail: 1, limit: 40), names = near.runs.map { g.file.chunks[$0.chunk].name }
            XCTAssertEqual(names.count, q.index == 0 ? 7 : 6, "\(names)")
            XCTAssert(names.contains("Cais / barca \(boats[i].boat.id) perto mastro"), "\(names)")
            // Of the buildings, either the full ones or their outline, never both.
            for away in [0.0, 100, 200, 340] {
                let p = Vec2(q.at.x - q.port.forward.x * away, q.at.z - q.port.forward.z * away)
                let seen = g.visible(x: Float(p.x), z: Float(p.z), detail: 1).map { g.file.chunks[$0].name }.filter { $0.hasPrefix("Cais / ") }
                XCTAssertEqual(seen.filter { $0 == "Cais / Carpintaria de margem" }.count, 1, "\(away)")
                XCTAssertEqual(seen.filter { $0 == "Cais / Estacas, cordas e tábuas" }.count, 1, "\(away)")
                XCTAssertEqual(seen.contains("Cais / Lajes das oficinas"), away < 148, "\(away)")
            }
            XCTAssert(near.instances.allSatisfy { hypot(Double($0.x) - q.at.x, Double($0.z) - q.at.z) < 70 })
        }
        XCTAssertEqual(shapes.drawn(yards, boats, hero: Vec2(0, 0), detail: 1, limit: 40).instances.count, 0)

        // The skiff at a port: a plank on each pier in sight, its ropes, and the furled sail on mast and yard.
        let terrain = Lake.galilee.terrain, ride = try XCTUnwrap(BoatRide(terrain, piers: BoatTests.piers, story: WorldMeta.point(terrain.meta.points.barco)))
        XCTAssertTrue(ride.openLake(ports))
        func names(_ hero: Vec2) -> [String] {
            let sail = ride.sail(Walker(pos: hero, heading: 0), time: 1, mobile: true)
            return shapes.drawn(yards, [], ride, sail, hero: hero, detail: 1, limit: 40).runs.map { g.file.chunks[$0.chunk].name }.filter { !$0.contains("carga") }.sorted()
        }
        XCTAssertEqual(names(ports[1].site.at), ["Cais / cabo", "Cais / manivela", "Cais / prancha"])
        XCTAssertTrue(ride.restore(at: ports[1].site.id))
        XCTAssertEqual(names(ports[1].site.at), ["Cais / amarras 1", "Cais / cabo", "Cais / manivela", "Cais / mastro", "Cais / prancha", "Cais / verga"])
    }
}
