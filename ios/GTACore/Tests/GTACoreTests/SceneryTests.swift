// The baked village: the file itself, what can be drawn from any place and what stops the hero.
import XCTest
@testable import GTACore

final class SceneryTests: XCTestCase {
    /// Raw deflate, outside of the package because every system has its own.
    private static func inflate(_ data: Data, _ size: Int) throws -> Data {
        #if canImport(Darwin)
        return try (data as NSData).decompressed(using: .zlib) as Data
        #else
        let folder = FileManager.default.temporaryDirectory, id = UUID().uuidString
        let packed = folder.appendingPathComponent(id), full = folder.appendingPathComponent(id + ".out")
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

    private static let bytes = try? Repo.data("ios/Assets/cenario.bin")
    private static let file = bytes.map { data in Result { try SceneryFile(data, inflate: inflate) } }

    private func scenery() throws -> SceneryFile {
        guard let file = Self.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        return try file.get()
    }

    func testEveryPieceIsComplete() throws {
        let s = try scenery()
        XCTAssertGreaterThan(s.chunks.count, 10_000)
        XCTAssertEqual(s.chunks.filter(\.isDoor).count, 1)
        s.body.withUnsafeBytes { raw in
            for c in s.chunks {
                XCTAssert(c.indexCount > 0 && c.indexCount % 3 == 0 && c.vertexCount > 0 && c.vertexCount <= 65536, c.name)
                XCTAssert(c.near >= 0 && c.far > c.near && c.radius > 0 && c.radius.isFinite && c.center.x.isFinite, c.name)
                XCTAssert(c.brightness > 0 && c.instanceBrightness > 0, c.name)
                // Every ninth triangle is enough to find a wrong offset.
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
    }

    func testDamagedFilesAreRefused() throws {
        guard let bytes = Self.bytes else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        XCTAssertThrowsError(try SceneryFile(Data("GTAX".utf8) + bytes.dropFirst(4), inflate: Self.inflate))
        XCTAssertThrowsError(try SceneryFile(bytes.prefix(bytes.count / 2), inflate: Self.inflate))
        XCTAssertThrowsError(try SceneryFile(bytes) { _, _ in Data() })
    }

    /// The number of draws decides what a phone can do, so it may only grow on purpose.
    func testDrawsAroundTheRoute() throws {
        let s = try scenery(), world = try Shared.world()
        for r in stride(from: 0, to: world.routes.count, by: max(1, world.routes.count / 12)) {
            let p = world.routes[r]
            let near = s.chunks.filter { $0.exists(x: Float(p.ax), z: Float(p.az), detail: 1) }.count
            XCTAssertLessThan(near, 1600, "at \(p.ax), \(p.az)")
        }
        let wide = s.chunks.filter { $0.exists(x: 0, z: 107, detail: 1.25) }.count, small = s.chunks.filter { $0.exists(x: 0, z: 107, detail: 0.6) }.count
        XCTAssertGreaterThan(wide, small)
    }

    func testTheHeroStillReachesTheBeachAmongTheSolids() throws {
        let s = try scenery()
        let world = try Cafarnaum(meta: Repo.data("public/world/cafarnaum.json"), heights: Repo.data("public/world/cafarnaum-heights.json"),
                                  episode: Repo.data("src/data/mc-pescadores.json"), solids: s.solids)
        XCTAssertGreaterThan(world.physics.bodyCount, try Shared.world().physics.bodyCount + 100)
        let g = GameSimulation(world, save: Save(now: 0, id: "teste")), goal = world.goals[0].at
        let route = Journey.route(world.routes, player: g.hero.pos, goal: goal)
        g.begin()
        var next = 1, done: [MissionEvent] = [], seconds = 0.0
        while seconds < 180 && done.isEmpty {
            if distance(g.hero.pos, route[next]) < 1.5 && next < route.count - 1 { next += 1 }
            g.yaw = heading(from: g.hero.pos, to: route[next])
            var input = GameInput()
            input.moveY = 1
            input.run = true
            done = g.update(1.0 / 60, input, now: 5000)
            seconds += 1.0 / 60
        }
        XCTAssertEqual(done, [.missionDone(0), .missionStart(1)], "stopped at \(g.hero.pos)")
    }

    func testSoilIsWornWherePeopleWalk() throws {
        let s = try scenery(), soil = s.soil
        XCTAssertEqual(s.soilTexels.count, soil.columns * soil.rows * 2)
        func red(_ x: Double, _ z: Double) -> UInt8 {
            let i = Int((x - soil.x) / soil.width * Double(soil.columns)), j = Int((z - soil.z) / soil.depth * Double(soil.rows))
            return s.body[s.soilTexels.lowerBound + (j * soil.columns + i) * 2]
        }
        for r in Shared.routes { XCTAssertGreaterThan(red((r.ax + r.bx) / 2, (r.az + r.bz) / 2), 200) }
        XCTAssertEqual(red(-425, -170), 0)
    }

    func testGroundCoverMatchesTheOriginal() throws {
        struct Tile: Decodable {
            let ix, iz: Int
            let samples: [Sample]
            struct Sample: Decodable {
                let kind: String
                var values: [Double] = []
                init(from decoder: Decoder) throws {
                    var c = try decoder.unkeyedContainer()
                    kind = try c.decode(String.self)
                    while !c.isAtEnd { values.append(try c.decode(Double.self)) }
                }
            }
        }
        let s = try scenery()
        let tiles = try JSONDecoder().decode([Tile].self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/cover.json"))
        let field = CoverField(Shared.terrain, s.solids.cover(Shared.routes))
        for t in tiles {
            let own = field.tile(t.ix, t.iz)
            XCTAssertEqual(own.count, t.samples.count, "tile \(t.ix), \(t.iz)")
            for (a, b) in zip(own, t.samples) {
                XCTAssertEqual(a.kind.name, b.kind)
                let mine = [a.x, a.y, a.z, a.slopeX, a.slopeZ, a.heading, a.width, a.height, a.depth, a.value, Double(a.hex)]
                for (u, v) in zip(mine, b.values) { near(u, v, 2e-6, "tile \(t.ix), \(t.iz) \(b.kind)") }
            }
        }
        XCTAssertGreaterThan(tiles.reduce(0) { $0 + $1.samples.count }, 200)
    }

    func testCoverFollowsTheHeroWithoutHoles() throws {
        let s = try scenery(), field = CoverField(Shared.terrain, s.solids.cover(Shared.routes))
        let walking = GroundCover(field, plantRange: 17, dryRange: 12.5), arrived = GroundCover(field, plantRange: 17, dryRange: 12.5)
        var p = Vec2(-9.1, 35.1), most = 0
        walking.update(p, 0)
        // Running at 6 m/s, then standing still long enough for the last tiles.
        for i in 0..<900 {
            if i < 600 { p = Vec2(p.x + 0.02, p.z + 0.1) }
            walking.update(p, 1.0 / 60)
            most = max(most, walking.pieces.reduce(0) { $0 + $1.count })
        }
        arrived.update(p, 0)
        XCTAssertGreaterThan(most, 500)
        XCTAssertLessThan(most, 8192)
        // Both were filled at places less than one refresh apart, so the middle must be the same.
        func middle(_ c: GroundCover) -> Set<[Float]> {
            Set(c.pieces.joined().filter { hypot(Double($0.x) - p.x, Double($0.z) - p.z) < 10 }.map { [$0.x, $0.y, $0.z, $0.width] })
        }
        XCTAssertEqual(middle(walking), middle(arrived))
        near(walking.wake, p, 1e-6)
    }
}
