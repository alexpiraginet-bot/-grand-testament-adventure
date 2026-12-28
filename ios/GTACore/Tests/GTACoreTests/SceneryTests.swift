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
    static let file = bytes.map { data in Result { try SceneryFile(data, inflate: inflate) } }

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

    /// The sun shows through awnings, sails and what hangs on a line, and not through what lies on something or is full.
    func testOnlyClothWithAirOnBothSidesIsThin() throws {
        let s = try scenery(), thin = Set(s.chunks.filter(\.isThin).map(\.name)), all = Set(s.chunks.map(\.name))
        for name in ["Toldo de pesca", "Mercado / canopy", "Mercado / cloth", "Panos tingidos 1", "Pano de sombra", "Panos no varal", "Barco / 0 vela", "Barco / longe 0 vela", "Feira / toldo", "Feira / toldo 3 longe", "Feira / tenda"] {
            XCTAssertTrue(thin.contains(name), name)
        }
        for word in ["rede", "saco", "sack", "table", "casco", "cama", "bed", "basket", "cesto", "varal", "longe"] {
            for name in all where name.lowercased().contains(word) && thin.contains(name) {
                XCTAssertTrue(["toldo", "tenda", "vela", "Panos no varal"].contains { name.contains($0) }, name)
            }
        }
        // A leaf has a rule of its own.
        for c in s.chunks where c.isThin { XCTAssertFalse(s.materials[c.material].leaf, c.name) }
        XCTAssertLessThan(thin.count, all.count / 4)
    }

    /// The plain shape of a craft gives the shadow of the full one: it stands in the same room and costs far less.
    func testTheShadowOfACraftHasItsShape() throws {
        let s = try scenery(), outlines = s.outlines
        XCTAssertEqual(outlines.count, WorkKind.allCases.count)
        for (full, plain) in outlines.map({ (s.chunks[$0], s.chunks[$1]) }) {
            XCTAssertEqual(full.castsShadow, plain.castsShadow, full.name)
            XCTAssertLessThanOrEqual(plain.indexCount, full.indexCount, full.name)
            for (a, b) in [(full.low, plain.low), (full.low + full.size, plain.low + plain.size)] { XCTAssertLessThan(max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z)), 0.03, full.name) }
        }
        XCTAssertLessThan(outlines.values.reduce(0) { $0 + s.chunks[$1].indexCount } / 3, 6000)
    }

    func testDamagedFilesAreRefused() throws {
        guard let bytes = Self.bytes else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        XCTAssertThrowsError(try SceneryFile(Data("GTAX".utf8) + bytes.dropFirst(4), inflate: Self.inflate))
        XCTAssertThrowsError(try SceneryFile(bytes.prefix(bytes.count / 2), inflate: Self.inflate))
        XCTAssertThrowsError(try SceneryFile(bytes) { _, _ in Data() })
    }

    /// The app draws a copy only if its ball is in sight, so nothing of the copy may ever lie outside of it.
    func testTheBallAroundACopyHoldsAllOfItInAnyWind() throws {
        let file = try scenery(), stride = SceneryFile.instanceStride, sway: Float = 2.8
        let copies = file.body.subdata(in: file.instances).withUnsafeBytes { Array($0.bindMemory(to: SceneryInstance.self)) }
        XCTAssertEqual(copies.count, file.instances.count / stride)
        var strongest = Air()
        strongest.wind = 60
        XCTAssertEqual(Float(strongest.sway), sway, "the ball is made for this sway")
        var checked = 0, swaying = 0
        for c in file.chunks where c.instanceCount > 0 {
            for k in Swift.stride(from: 0, to: c.instanceCount, by: max(1, c.instanceCount / 5)) {
                let i = copies[c.instanceStart + k], ball = c.ball(i), room = c.room(i)
                guard ball.w > 0 else { continue }
                let l = (0..<4).reduce(Float(0)) { $0 + Float(i.rotation[$1]) * Float(i.rotation[$1]) }.squareRoot()
                let q = Rotation3(x: Double(Float(i.rotation.x) / l), y: Double(Float(i.rotation.y) / l), z: Double(Float(i.rotation.z) / l), w: Double(Float(i.rotation.w) / l))
                for corner in 0..<8 {
                    let x = (c.low.x + (corner & 1 == 0 ? 0 : c.size.x)) * halfValue(i.scale.x), y = (c.low.y + (corner & 2 == 0 ? 0 : c.size.y)) * halfValue(i.scale.y)
                    let z = (c.low.z + (corner & 4 == 0 ? 0 : c.size.z)) * halfValue(i.scale.z)
                    let turned = q.turning(Point3(x: Double(x), y: Double(y), z: Double(z)))
                    var p = Float3(i.x + Float(turned.x), i.y + Float(turned.y), i.z + Float(turned.z))
                    if c.sways, corner & 2 != 0 {
                        // The gust of `sceneryPlace`, at one moment of the clock for each corner.
                        let t = Float(corner) * 1.7 + Float(k), swell = sin(p.x * 0.27 + p.z * 0.31 + t * 1.34), wave = sin(p.x * 1.44 - p.z * 2.82 + t * 3.32)
                        let gust = swell * 0.55 + wave * 0.29 + sin(p.x * 5.46 + p.z * 8.51 - t * 6.58) * 0.11 + 0.48, lean = 0.8 * (sway - 1)
                        p = p + Float3(gust + lean, wave * 0.13, gust * 0.5 + wave * 0.25 + lean / 2) * (c.wind * sway)
                        swaying += 1
                    }
                    let d = p - Float3(ball.x, ball.y, ball.z)
                    XCTAssertLessThanOrEqual((d.x * d.x + d.y * d.y + d.z * d.z).squareRoot(), ball.w + 0.001, "\(c.name), copy \(k), corner \(corner)")
                    for axis in 0..<3 { XCTAssertLessThanOrEqual(abs((p - room.center)[axis]), room.half[axis] + 0.001, "\(c.name), box of copy \(k), corner \(corner)") }
                }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 200)
        XCTAssertGreaterThan(swaying, 40)
        let c = try XCTUnwrap(file.chunks.first { $0.instanceCount > 0 && !$0.hangs })
        XCTAssertEqual(c.ball(copies[c.instanceStart].hidden).w, 0, "what has left its place is not drawn there")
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
                                  episode: Repo.data("src/data/mc-pescadores.json"), scenery: s)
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

    /// A mapped file stays mapped: its pictures are read where they lie in it.
    func testTheFileIsNotCopied() throws {
        guard let bytes = Self.bytes, let file = try Self.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let own = try XCTUnwrap(file.textures.lazy.compactMap(file.image).first)
        bytes.withUnsafeBytes { whole in
            own.withUnsafeBytes { part in
                XCTAssertGreaterThanOrEqual(part.baseAddress!, whole.baseAddress!)
                XCTAssertLessThanOrEqual(part.baseAddress! + part.count, whole.baseAddress! + whole.count)
            }
        }
        // A piece of other data is read as well.
        let piece = (Data([1, 2, 3]) + bytes).dropFirst(3)
        XCTAssertNotEqual(piece.startIndex, 0)
        XCTAssertEqual(try SceneryFile(piece, inflate: Self.inflate).chunks.count, file.chunks.count)
    }

    func testWhatIsWithTheGraphicsProcessorCanGo() throws {
        guard var file = try Self.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let count = file.chunks.count, picture = try XCTUnwrap(file.textures.first { file.image($0) != nil })
        file.forgetBytes()
        XCTAssertEqual(file.body.count, 0)
        XCTAssertNil(file.image(picture))
        XCTAssertEqual(file.chunks.count, count)
    }
}
