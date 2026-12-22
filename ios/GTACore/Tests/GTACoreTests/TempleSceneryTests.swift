// The baked court of the Temple, the shapes that move in it and the bodies of the people.
import XCTest
@testable import GTACore

final class TempleSceneryTests: XCTestCase {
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

    private static let file = (try? Repo.data("ios/Assets/templo.bin")).map { data in Result { try SceneryFile(data, inflate: inflate) } }

    private func scenery() throws -> SceneryFile {
        guard let file = Self.file else { throw XCTSkip("run node ios/tools/assar-templo.mjs first") }
        return try file.get()
    }

    private func temple() -> TempleSimulation { TempleSimulation(TempleTests.data, save: Save(now: 0, id: "teste")) }

    func testEveryPieceIsComplete() throws {
        let s = try scenery()
        XCTAssertEqual(s.chunks.filter { !$0.isPlaced }.count, 31)
        XCTAssertEqual(s.chunks.filter(\.isPlaced).count, 11)
        XCTAssertEqual(s.chunks.reduce(0) { $0 + $1.instanceCount }, s.instances.count / SceneryFile.instanceStride)
        s.body.withUnsafeBytes { raw in
            for c in s.chunks {
                XCTAssert(c.indexCount > 0 && c.indexCount % 3 == 0 && c.vertexCount > 0 && c.vertexCount <= 65536, c.name)
                XCTAssert(c.near == 0 && c.far == 1e6 && c.radius > 0 && c.radius.isFinite && c.center.x.isFinite, c.name)
                XCTAssert(c.brightness > 0 && c.instanceBrightness > 0 && c.area == nil && !c.name.isEmpty, c.name)
                var facing = 0, away = 0, worst = 0
                func corner(_ i: Int) -> (at: Float3, normal: Float3) {
                    let k = Int(raw.loadUnaligned(fromByteOffset: s.indices.lowerBound + (c.indexStart + i) * 2, as: UInt16.self))
                    worst = max(worst, k)
                    let v = s.vertices.lowerBound + (c.vertexStart + k) * SceneryFile.vertexStride
                    func u(_ o: Int) -> Float { Float(raw.loadUnaligned(fromByteOffset: v + o, as: UInt16.self)) / 65535 }
                    func n(_ o: Int) -> Float { Float(raw.loadUnaligned(fromByteOffset: v + o, as: Int16.self)) / 32767 }
                    let (x, y) = (n(8), n(10)), z = 1 - abs(x) - abs(y), t = max(0, -z)
                    return (c.low + c.size * Float3(u(0), u(2), u(4)), normalized(Float3(x + (x < 0 ? t : -t), y + (y < 0 ? t : -t), z)))
                }
                for i in stride(from: 0, to: c.indexCount, by: 3) {
                    let a = corner(i), b = corner(i + 1), d = corner(i + 2), across = cross(b.at - a.at, d.at - a.at), side = dot(across, a.normal + b.normal + d.normal)
                    if dot(across, across) < 1e-12 { continue }
                    if side > 0 { facing += 1 } else { away += 1 }
                }
                XCTAssertLessThan(worst, c.vertexCount, c.name)
                // A face seen from its front has to be lit on its front. Leaves have two, and the far hills carry their light in their colours.
                let m = s.materials[c.material]
                if !m.twoSided && m.lit { XCTAssertLessThan(Double(away), 0.01 * Double(facing), "\(c.name): \(away) of \(facing + away)") }
            }
        }
        for t in s.textures {
            if let file = t.file {
                XCTAssert(FileManager.default.fileExists(atPath: Repo.root.appendingPathComponent((file.hasPrefix("grove/") ? "public/" : "public/textures/") + file).path), file)
            } else {
                XCTAssertEqual(s.image(t)?.prefix(4), Data([0x89, 0x50, 0x4e, 0x47]))
            }
        }
    }

    /// The walls that are drawn are those that stop him.
    func testTheDrawnColumnsStandWhereTheCourtSays() throws {
        let s = try scenery(), columns = try XCTUnwrap(s.chunks.first { $0.name == "Colunas" })
        let drawn = s.body.withUnsafeBytes { raw in
            (0..<columns.instanceCount).map { raw.loadUnaligned(fromByteOffset: s.instances.lowerBound + (columns.instanceStart + $0) * SceneryFile.instanceStride, as: SceneryInstance.self) }
        }
        XCTAssertEqual(drawn.count, TempleTests.court.columns.count)
        for (d, c) in zip(drawn, TempleTests.court.columns) { near(Vec2(Double(d.x), Double(d.z)), c.at, 1e-5) }
    }

    func testEverythingThatMovesIsPlaced() throws {
        let s = try scenery(), shapes = try TempleShapes(s), g = temple()
        XCTAssertThrowsError(try TempleShapes(XCTUnwrap(SceneryTests.file).get()), "the village has no court")
        let (all, runs) = shapes.drawn(g, limit: 4096)
        var count: [String: Int] = [:]
        for r in runs { count[String(s.chunks[r.chunk].name.dropFirst(9)), default: 0] += r.instances.count }
        XCTAssertEqual(count, ["mesa": 5, "cadeira": 4, "banco": 5, "gaiola": g.court.cages.count, "caixa": 5, "moeda": 200, "contato": 1 + g.court.people.count + 6,
                               "folha norte Travessas e pranchas": 1, "folha norte Ferragens e argola": 1, "folha sul Travessas e pranchas": 1, "folha sul Ferragens e argola": 1])
        XCTAssertEqual(runs.last?.instances.upperBound, all.count)
        // The squares of the bytes are the colours of the original.
        let money = try XCTUnwrap(runs.first { s.chunks[$0.chunk].name == "Templo / moeda" })
        for (i, e) in TempleReference.shared.coins.enumerated() {
            for (k, v) in e.enumerated() { near(pow(Double(all[money.instances.lowerBound + i].color >> (8 * k) & 255) / 255, 2), v, 0.005, "coin \(i)") }
        }
        XCTAssertEqual(shapes.drawn(g, limit: 40).instances.count, 40)
        for (i, e) in TempleReference.shared.leaves.enumerated() {
            near(TempleDoor.hinges[i], Vec2(e[0], e[1]), 1e-9)
            near((i == 0 ? 1 : -1) * TempleDoor.swing, e[2], 1e-5)
        }
    }

    func testPeopleSitAsTheBonesOfTheOriginalBend() throws {
        let catalog = try PersonCatalog(json: Repo.data("src/data/portraits.json"))
        for e in TempleReference.shared.seated {
            let actor = PersonActor(PersonFigure(catalog.people[e.id]!)), spec = actor.figure.spec
            let r = Resident(id: 0, model: 0, palette: 0, occupation: 0, purpose: .neighbour, station: nil, watch: nil, deck: false, route: [], pos: Vec2(0, 0), y: 0,
                             heading: 0, height: spec.rig.height, build: 1, stride: 0, phase: 0, pace: 0, wait: 0)
            (r.time, r.gesture) = (1.7, .work)
            actor.update(r, dt: 1.0 / 60, distance: 5, portrait: false)
            let joints = TempleCrowd.sit(actor.joints, spec, e.k)
            for (j, p) in zip([5, 8, 9, 10, 14, 20, 21, 22], e.places) {
                let pivot = spec.rig.joints[j].pivot, at = joints[j].point(Float3(Float(pivot[0]), Float(pivot[1]), Float(pivot[2])))
                for (a, b) in zip([at.x, at.y, at.z], p) { near(Double(a), b, 2e-4, "\(e.id) \(e.k) \(spec.rig.joints[j].name)") }
            }
            if e.id == "tecela" && e.k == 1 {
                // The front edge of the longest robe falls before her shins: under the knees and over the floor.
                let hip = spec.rig.joints[17].pivot, edge = joints[17].point(Float3(Float(hip[0]), Float(0.06 * spec.rig.height), Float(hip[2])))
                XCTAssert(edge.y > 0.05 && Double(edge.y) < e.places[1][1] && Double(edge.z) > 0.2, "\(edge)")
            }
        }
    }

    func testTheAirGoesOnUnderTheQuestion() {
        let g = temple()
        g.begin()
        g.askToLeave()
        var air = 0
        for _ in 0..<1200 {
            g.update(1.0 / 60, GameInput(), now: 0)
            air += g.cues.filter { $0.tone == .air }.count
        }
        XCTAssertEqual(air, 3, "20 seconds")
        XCTAssertEqual(g.time, 0)
    }

    func testTheCrowdIsDrawnAndLeaves() throws {
        let g = temple(), crowd = TempleCrowd(g, catalog: try PersonCatalog(json: Repo.data("src/data/portraits.json")))
        g.begin()
        g.update(1.0 / 60, GameInput(), now: 0)
        var people = crowd.update(g, 1.0 / 60, eye: g.camera(aspect: 0.5).eye)
        XCTAssertEqual(people.map(\.id), Array(0..<g.court.people.count + 6))
        for p in people {
            XCTAssertEqual(crowd.joints(of: p.id).count, 31)
            XCTAssert(crowd.joints(of: p.id).allSatisfy { $0.c3.x.isFinite && $0.c3.y.isFinite })
        }
        // On his seat the head of a changer is lower than on his feet.
        let changer = try XCTUnwrap(g.people.people.first { $0.spot.seated })
        let seated = crowd.joints(of: 0)[5].c3.y
        changer.seated = 0
        people = crowd.update(g, 1.0 / 60, eye: g.camera(aspect: 0.5).eye)
        near(Double(crowd.joints(of: 0)[5].c3.y - seated), 0.372 * 1.02, 0.02)
        changer.mode = .gone
        XCTAssertEqual(crowd.update(g, 1.0 / 60, eye: g.camera(aspect: 0.5).eye).count, people.count - 1)
    }
}
