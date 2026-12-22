// The slice without rendering: walking the real village, doors, camera, saving and the meshes that are drawn.
import XCTest
@testable import GTACore

final class SimulationTests: XCTestCase {
    private func game(_ save: Save = Save(now: 0, id: "teste")) throws -> GameSimulation { GameSimulation(try Shared.world(), save: save) }

    func testNothingMovesBeforeTheStartCardCloses() throws {
        let g = try game()
        let start = g.hero.pos
        var input = GameInput()
        input.moveY = 1
        for _ in 0..<60 { XCTAssertEqual(g.update(1.0 / 60, input, now: 1), []) }
        near(g.hero.pos, start, 1e-9)
        XCTAssertNil(g.distanceToGoal)
    }

    func testWalkToTheBeachWithTheStick() throws {
        let g = try game(), goal = g.world.goals[0].at
        let route = Journey.route(g.world.routes, player: g.hero.pos, goal: goal)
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
            let c = g.camera(portrait: true)
            XCTAssertFalse(g.world.physics.cameraSolid(c.eye.x, c.eye.y, c.eye.z, radius: 0.02), "camera inside a wall at \(c.eye)")
        }
        XCTAssertEqual(done, [.missionDone(0), .missionStart(1)])
        XCTAssertEqual(g.save.progress("mc-pescadores").missionsDone, 1)
        XCTAssertGreaterThan(g.walkTime, 10)

        // The place is restored where it was, on the ground.
        let saved = g.checkpoint(now: 6000)
        let again = GameSimulation(g.world, save: saved)
        near(again.hero.pos, g.hero.pos, 1e-12)
        XCTAssertEqual(again.missions.mission, 1)
        XCTAssertEqual(again.missions.phase, .play)
        XCTAssertTrue(again.motion.standing)
    }

    func testDoorOpensFromTheStreetAndLetsTheHeroIn() throws {
        let g = try game(), h = g.world.homes[5], b = h.plan
        g.begin()
        g.world.physics.restore(open: [])
        g.hero.pos = buildingPoint(b, h.gate.x, b.d / 2 + stepRun * Double(h.steps.count) + 0.4)
        g.yaw = heading(from: g.hero.pos, to: buildingPoint(b, h.gate.x, 0))
        g.update(1.0 / 60, GameInput(), now: 1)
        XCTAssertEqual(g.action, .openDoor(h.id))
        var input = GameInput()
        input.action = true
        g.update(1.0 / 60, input, now: 1)
        for _ in 0..<60 { g.update(1.0 / 60, GameInput(), now: 1) }
        XCTAssertEqual(g.action, .closeDoor(h.id))
        input = GameInput()
        input.moveY = 1
        for _ in 0..<70 { g.update(1.0 / 60, input, now: 1) }
        XCTAssertEqual(g.world.physics.home(at: g.hero.pos)?.id, h.id)
        near(g.motion.y, b.y, 1e-6)
        let c = g.camera(portrait: true)
        XCTAssertLessThan(distance(Vec2(c.eye.x, c.eye.z), g.hero.pos), 2.5)
    }

    func testDamagedPlaceFallsBackToTheStart() throws {
        var save = Save(now: 0, id: "teste")
        let world = try Shared.world(), wall = solid(world.homes[3].plan, world.homes[3].walls[0])
        for pos in [Vec2(1e9, 0), Vec2(.nan, 1), Vec2(wall.x, wall.z)] {
            save.current = SavedPlace(episode: "mc-pescadores", mission: 0, pos: pos, heading: 0)
            near(GameSimulation(world, save: save).hero.pos, WorldMeta.point(Shared.meta.points.start), 1e-12)
        }
    }

    func testLookIsClampedAndQualityFollowsTheChip() throws {
        let g = try game()
        var input = GameInput()
        input.lookY = 10_000
        g.update(1.0 / 60, input, now: 0)
        XCTAssertEqual(g.pitch, 0.85)
        XCTAssertEqual([5, 6, 7, 8, 9, 10, 11].map { QualityTier(appleFamily: $0) }, [.essencial, .essencial, .alto, .alto, .ultra, .maximo, .maximo])
        for tier in QualityTier.allCases {
            let q = QualitySettings(tier), size = q.renderSize(width: 1320, height: 2868)
            XCTAssert(size.width <= 1320 && Double(size.width * size.height) <= q.maxPixels)
            XCTAssertLessThanOrEqual(QualitySettings(tier.lower).maxPixels, q.maxPixels)
        }
    }
}

final class MeshTests: XCTestCase {
    /// Every triangle faces the way its normals point.
    private func check(_ c: MeshChunk, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssert(!c.indices.isEmpty && c.indices.count % 3 == 0, what, file: file, line: line)
        XCTAssertLessThan(Int(c.indices.max() ?? 0), c.vertices.count, what, file: file, line: line)
        var wrong = 0
        for i in stride(from: 0, to: c.indices.count, by: 3) {
            let v = (0..<3).map { c.vertices[Int(c.indices[i + $0])] }
            let p = v.map { Float3($0.px, $0.py, $0.pz) }
            let face = cross(p[1] - p[0], p[2] - p[0])
            let n = Float3(v[0].nx + v[1].nx + v[2].nx, v[0].ny + v[1].ny + v[2].ny, v[0].nz + v[1].nz + v[2].nz)
            if dot(face, n) <= 0 { wrong += 1 }
        }
        XCTAssertEqual(wrong, 0, what, file: file, line: line)
    }

    func testLayoutsMatchTheShaders() {
        XCTAssertEqual(MemoryLayout<StaticVertex>.stride, 48)
        XCTAssertEqual(MemoryLayout<SkinnedVertex>.stride, 52)
        XCTAssertEqual(MemoryLayout<Mat4>.stride, 64)
    }

    func testGroundIsTheSurfaceTheFeetUse() throws {
        let t = Shared.terrain, chunks = WorldMeshes.ground(t)
        XCTAssertEqual(chunks.reduce(0) { $0 + $1.indices.count / 3 }, 2 * (t.n - 1) * (t.n - 1))
        for c in chunks { check(c, "ground") }
        for c in chunks.prefix(8) {
            for i in stride(from: 0, to: c.indices.count, by: 99) {
                let v = (0..<3).map { c.vertices[Int(c.indices[i + $0])] }
                let x = Double(v[0].px + v[1].px + v[2].px) / 3, z = Double(v[0].pz + v[1].pz + v[2].pz) / 3
                near(renderedGroundHeight(t, x, z), Double(v[0].py + v[1].py + v[2].py) / 3, 1e-3)
            }
        }
        let far = try decodeHeights(Shared.farFile)
        check(WorldMeshes.distant(far, n: 161, size: 30000), "distant")
    }

    func testHousesDoorAndLake() throws {
        let homes = try Shared.world().homes, sectors = WorldMeshes.houses(homes)
        for (i, c) in sectors.enumerated() { check(c, "sector \(i)") }
        check(WorldMeshes.doorLeaf(), "door")
        let triangles = sectors.reduce(0) { $0 + $1.indices.count / 3 }
        XCTAssertLessThan(triangles, 600_000)
        let lake = WorldMeshes.lake()
        XCTAssertLessThan(Int(lake.indices.max()!), lake.points.count)
        for i in stride(from: 0, to: lake.indices.count, by: 3) {
            let p = (0..<3).map { lake.points[Int(lake.indices[i + $0])] }
            let a = p[1] - p[0], b = p[2] - p[0]
            XCTAssertGreaterThan(a.y * b.x - a.x * b.y, 0)
        }
    }

    func testMatrices() {
        let eye = Float3(3, 4, 5), view = Mat4.look(from: eye, to: Float3(3, 4, -20))
        let p = view.point(Float3(4, 6, -5))
        near(Double(p.x), 1, 1e-5); near(Double(p.y), 2, 1e-5); near(Double(p.z), -10, 1e-5)
        let clip = Mat4.perspective(fovY: .pi / 2, aspect: 1, near: 0.1) * Float4(p.x, p.y, p.z, 1)
        near(Double(clip.w), 10, 1e-5)
        near(Double(clip.z / clip.w), 0.01, 1e-6)
        let box = Mat4.orthographic(halfWidth: 2, halfHeight: 2, near: 1, far: 5)
        near(Double((box * Float4(0, 0, -1, 1)).z), 0, 1e-6)
        near(Double((box * Float4(0, 0, -5, 1)).z), 1, 1e-6)
        let turned = Mat4.rotationY(.pi - 0.7).point(Float3(0, 0, 1))
        near(Double(turned.x), sin(0.7), 1e-5); near(Double(turned.z), -cos(0.7), 1e-5)
    }

    func testPathMaskCoversTheRoute() {
        let mask = PathMask(Shared.routes)
        for s in Shared.routes where mask.contains(s.ax, s.az) {
            XCTAssertGreaterThan(mask.value((s.ax + s.bx) / 2, (s.az + s.bz) / 2), 0.9)
        }
        XCTAssertEqual(mask.value(-300, -300), 0)
    }
}

final class SkinnedModelTests: XCTestCase {
    /// A two-joint strip with one walk channel, assembled here. It never appears in the game.
    private func strip(clip: String = "walk") -> Data {
        var bin = Data()
        func put(_ v: [Float]) { for f in v { withUnsafeBytes(of: f.bitPattern.littleEndian) { bin.append(contentsOf: $0) } } }
        put([-0.1, 0, 0, 0.1, 0, 0, 0, 1, 0])
        put([0, 0, 1, 0, 0, 1, 0, 0, 1])
        put([0, 0, 1, 0, 0.5, 1])
        bin.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0])
        put([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
        bin.append(contentsOf: [0, 0, 1, 0, 2, 0, 0, 0])
        let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        put(identity)
        put(identity)
        put([0, 1])
        put([0, 0, 0, 0, 1, 0])
        let json = """
        {"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[2,0]}],
        "nodes":[{"name":"root","children":[1]},{"name":"tip"},{"mesh":0,"skin":0}],
        "skins":[{"joints":[0,1],"inverseBindMatrices":6}],
        "meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"TEXCOORD_0":2,"JOINTS_0":3,"WEIGHTS_0":4},"indices":5}]}],
        "animations":[{"name":"\(clip)","channels":[{"sampler":0,"target":{"node":1,"path":"translation"}}],"samplers":[{"input":7,"output":8}]}],
        "bufferViews":[{"byteOffset":0,"byteLength":36},{"byteOffset":36,"byteLength":36},{"byteOffset":72,"byteLength":24},
        {"byteOffset":96,"byteLength":12},{"byteOffset":108,"byteLength":48},{"byteOffset":156,"byteLength":8},
        {"byteOffset":164,"byteLength":128},{"byteOffset":292,"byteLength":8},{"byteOffset":300,"byteLength":24}],
        "accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":1,"componentType":5126,"count":3,"type":"VEC3"},
        {"bufferView":2,"componentType":5126,"count":3,"type":"VEC2"},{"bufferView":3,"componentType":5121,"count":3,"type":"VEC4"},
        {"bufferView":4,"componentType":5126,"count":3,"type":"VEC4"},{"bufferView":5,"componentType":5123,"count":3,"type":"SCALAR"},
        {"bufferView":6,"componentType":5126,"count":2,"type":"MAT4"},{"bufferView":7,"componentType":5126,"count":2,"type":"SCALAR"},
        {"bufferView":8,"componentType":5126,"count":2,"type":"VEC3"}]}
        """
        var text = Data(json.utf8)
        while text.count % 4 != 0 { text.append(32) }
        var out = Data()
        func word(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { out.append(contentsOf: $0) } }
        word(0x46546C67); word(2); word(28 + text.count + bin.count)
        word(text.count); word(0x4E4F534A); out.append(text)
        word(bin.count); word(0x004E4942); out.append(bin)
        return out
    }

    func testReadsSkinsAndPlaysTheWalk() throws {
        let m = try SkinnedModel(glb: strip())
        XCTAssert(m.vertices.count == 3 && m.indices == [0, 1, 2] && m.jointCount == 2 && m.duration == 1)
        let half = m.jointMatrices(time: 0.5, walk: 1)
        near(Double(SkinnedModel.skin(m.vertices[2], half).y), 1.5, 1e-6)
        near(Double(SkinnedModel.skin(m.vertices[0], half).y), 0, 1e-6)
        XCTAssertEqual(m.repairedVertices, 0)
        XCTAssertEqual(m.standingOffset, 0)
    }

    func testDamagedFilesAreRefusedNotReplaced() {
        XCTAssertThrowsError(try SkinnedModel(glb: Data()))
        XCTAssertThrowsError(try SkinnedModel(glb: Data(repeating: 7, count: 64)))
        XCTAssertThrowsError(try SkinnedModel(glb: strip(clip: "run")))
        let good = strip()
        for cut in [good.count - 1, good.count / 2, 24] { XCTAssertThrowsError(try SkinnedModel(glb: good.prefix(cut))) }
        var badIndex = good
        badIndex[badIndex.count - 324 + 156] = 9
        XCTAssertThrowsError(try SkinnedModel(glb: badIndex))
    }

    /// Runs only where the private mesh was imported (ios/tools/importar-heroi.mjs). It is not in the repository.
    func testRealHeroWhenImported() throws {
        let url = Repo.root.appendingPathComponent("ios/PrivateAssets/heroi.glb")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("private hero not imported on this machine") }
        let m = try SkinnedModel(glb: data)
        XCTAssert(m.vertices.count == 13003 && m.indices.count == 52443 && m.jointCount == 65)
        XCTAssertEqual(m.repairedVertices, 515)
        near(Double(m.duration), 2.3333, 1e-3)
        XCTAssert(m.standingHeight > 1.68 && m.standingHeight < 1.8, "height \(m.standingHeight)")
        XCTAssert(m.baseColor != nil && m.normalMap != nil && m.roughness != nil)
        // The clip is in place and stays upright, with the feet close to the ground.
        for k in 0..<12 {
            let pose = m.jointMatrices(time: Float(k) * m.duration / 12, walk: 1)
            let points = m.vertices.map { SkinnedModel.skin($0, pose) }
            let low = points.map(\.y).min()! + m.standingOffset, high = points.map(\.y).max()! + m.standingOffset
            XCTAssert(low > -0.08 && low < 0.08, "frame \(k) feet \(low)")
            XCTAssert(high > 1.6 && high < 1.85, "frame \(k) head \(high)")
            XCTAssertLessThan(points.map { abs($0.x) }.max()!, 0.9)
        }
    }
}
