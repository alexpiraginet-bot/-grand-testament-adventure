import XCTest
@testable import GTACore

/// What fills the streets and the shore beyond the original: GTACore/Fair.
final class DressingTests: XCTestCase {
    func testEveryPieceExistsInTheScenery() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let known = Set(try file.get().chunks.map(\.name)), dressing = try GameVillageTests.game().world.dressing
        XCTAssertGreaterThan(dressing.lists.count, 40)
        XCTAssertEqual(Set(dressing.lists.keys.map(\.name)).subtracting(known).sorted(), [])
    }

    private func reaches(_ o: Obstacle, _ p: Vec2) -> Bool {
        let c = cos(o.rot), s = sin(o.rot), dx = p.x - o.x, dz = p.z - o.z
        let x = abs(dx * c - dz * s), z = abs(dx * s + dz * c)
        return x < o.hx + 0.35 && z < o.hz + 0.35
    }

    /// Nobody left a fish, a sack or a jar in the air: each one rests on the ground or on something that stands there.
    func testNothingFloats() throws {
        let world = try GameVillageTests.game().world, dressing = world.dressing
        var lost: [String] = [], tops = dressing.solids.map { (id: "", solid: $0) }
        for t in dressing.loose { if let box = t.box { tops.append((id: t.id, solid: box)) } }
        for thing in dressing.loose {
            let low = thing.center.y - thing.half.y, p = Vec2(thing.center.x, thing.center.z), gap = low - max(world.terrain.heightAt(p), world.physics.heightAt(p.x, p.z))
            if gap < 0.16 { continue }
            // Something with a top right under it.
            var held = false
            for o in tops where o.id != thing.id && abs(o.solid.top - low) < 0.3 && reaches(o.solid, p) { held = true }
            if !held {
                let height = (gap * 100).rounded() / 100, x = p.x.rounded(), z = p.z.rounded()
                lost.append("\(thing.id) \(thing.kind) \(height) m, \(x) \(z)")
            }
        }
        XCTAssertLessThan(lost.count, 1, lost.joined(separator: "; "))
        var baskets: [Vec2] = []
        for (shape, list) in dressing.lists where shape.name == "Feira / cesto" { baskets += list.map { Vec2(Double($0.x), Double($0.z)) } }
        for (shape, list) in dressing.lists where shape.name.hasPrefix("Mesa de pescados") && !shape.moves {
            for i in list {
                let p = Vec2(Double(i.x), Double(i.z)), gap = Double(i.y) - world.terrain.heightAt(p)
                // In a basket, or on a low table where people eat.
                let basket = baskets.contains { distance($0, p) < 0.05 }, table = dressing.solids.contains { abs($0.top - Double(i.y)) < 0.03 && reaches($0, p) }
                XCTAssertTrue(gap < 0.1 || gap > 0.45 || basket || table, "peixe no ar em \(p.x), \(p.z): \(gap)")
            }
        }
    }

    /// A stone that is drawn over the ankle has a body, or nobody would believe the ground. The lower ones are stepped over.
    func testNobodyWalksThroughAStone() throws {
        guard let file = try SceneryTests.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        for region in [false, true] {
            let world = try GameVillageTests.game(region: region).world, drawn = world.dressing.chunks(file, first: 0)
            var ghosts: [String] = [], seen = 0, tall = 0
            for c in drawn.chunks where c.near == 0 && (c.name.hasPrefix("Feira / rocha") || c.name.hasPrefix("Feira / afloramento")) {
                for i in drawn.instances[c.instanceStart..<c.instanceStart + c.instanceCount] {
                    let p = Vec2(Double(i.x), Double(i.z)), ground = world.terrain.heightAt(p), high = Double(i.y) + Double(c.low.y + c.size.y) * Double(halfValue(i.scale.y)) - ground
                    seen += 1
                    // Over a door or in the lake nobody walks.
                    guard high > 0.22, ground > 0.05, Double(i.y) < ground + 0.4 else { continue }
                    tall += 1
                    if !world.physics.blocked(p.x, p.z) { ghosts.append("\(c.name) \((high * 100).rounded() / 100) m, \((p.x * 10).rounded() / 10) \((p.z * 10).rounded() / 10)") }
                }
            }
            print("RASTRO pedras", region, seen, tall, ghosts.count)
            XCTAssertGreaterThan(tall, 300)
            XCTAssertEqual(ghosts.sorted(), [], "of \(seen)")
        }
    }

    /// Whatever is drawn over his knee is there for him too. Left out is what he may walk through, or under, or what the bench of the potter keeps itself.
    func testNothingOverTheKneeIsOnlyAPicture() throws {
        guard let file = try SceneryTests.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let world = try GameVillageTests.game(region: true).world
        let open = ["grass-", "herb-", "bush-", "reed-", "Madeiramento", "Feira / estacas", "Casa / mat", "Interior / bedding", "trestle"]
        var ghosts: [String: [String]] = [:], seen = 0
        func ask(_ c: SceneryChunk, _ i: SceneryInstance) {
            let p = Vec2(Double(i.x), Double(i.z)), ground = world.terrain.heightAt(p), k = Double(halfValue(i.scale.y))
            let high = Double(i.y) + Double(c.low.y + c.size.y) * k - ground, low = Double(i.y) + Double(c.low.y) * k - ground
            // Loose things have their body in the physics of the objects.
            guard i.scale.w == 0, high > 0.45, low < 0.35, ground > 0.05, !open.contains(where: { c.name.hasPrefix($0) }) else { return }
            seen += 1
            if !world.physics.blocked(p.x, p.z) { ghosts[c.name, default: []].append("\(p.x.rounded()) \(p.z.rounded())") }
        }
        file.body.withUnsafeBytes { raw in
            for c in file.chunks where c.near == 0 && !Dressing.replaces(c) {
                for k in c.instanceStart..<c.instanceStart + c.instanceCount { ask(c, raw.loadUnaligned(fromByteOffset: file.instances.lowerBound + k * SceneryFile.instanceStride, as: SceneryInstance.self)) }
            }
        }
        let drawn = world.dressing.chunks(file, first: 0)
        for c in drawn.chunks where c.near == 0 { for i in drawn.instances[c.instanceStart..<c.instanceStart + c.instanceCount] { ask(c, i) } }
        XCTAssertGreaterThan(seen, 5000)
        XCTAssertEqual(ghosts.map { "\($0.key): \($0.value.count), \($0.value.prefix(4).joined(separator: ", "))" }.sorted(), [], "of \(seen)")
    }

    /// Some 200,000 lengths of dry-stone wall stand in the region, each with a plainer copy for the distance: 32 bytes for each place.
    func testAShapeAndItsCopyShareTheirPlaces() throws {
        guard let file = try SceneryTests.file?.get() else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let world = try GameVillageTests.game(region: true, wide: true).world, drawn = world.dressing.chunks(file, first: 0), known = Set(file.chunks.map(\.name))
        func key(_ i: SceneryInstance) -> [Float] { [i.x, i.y, i.z, Float(i.rotation.y), Float(i.scale.x), Float(i.scale.w)] }
        var found: [Dressing.Shape: [SceneryInstance]] = [:]
        for c in drawn.chunks {
            let own = drawn.instances[c.instanceStart..<c.instanceStart + c.instanceCount]
            found[.init(name: c.name, near: c.near, far: c.far, moves: c.isMovable, light: c.instanceBrightness), default: []] += own
            // No list reaches across more than one square, or far places would be asked with near ones.
            let side = Float(min(120, max(26, Double(c.far) * 0.8))) * 1.2
            for v in [own.map(\.x), own.map(\.z)] { XCTAssertLessThan(v.max()! - v.min()!, side, c.name) }
        }
        for (shape, list) in world.dressing.lists where known.contains(shape.name) && !shape.moves && !shape.name.hasPrefix("Feira / rocha") {
            let own = found[shape] ?? []
            XCTAssertEqual(own.count, list.count, shape.name)
            XCTAssertTrue(own.map(key).sorted { $0.lexicographicallyPrecedes($1) } == list.map(key).sorted { $0.lexicographicallyPrecedes($1) }, shape.name)
        }
        let asked = drawn.chunks.reduce(0) { $0 + $1.instanceCount }
        XCTAssertGreaterThan(asked, 300_000)
        XCTAssertLessThan(Double(drawn.instances.count), Double(asked) * 0.7)
    }

    func testBeachedBoatsLieInTheSandAndApart() throws {
        let world = try GameVillageTests.game().world, hulls = world.dressing.hulls
        XCTAssertGreaterThan(hulls.count, 6)
        for (i, a) in hulls.enumerated() {
            let p = Vec2(Double(a.instance.x), Double(a.instance.z))
            XCTAssertLessThan(abs(Double(a.instance.y) - world.terrain.heightAt(p)), 0.9)
            for b in hulls.dropFirst(i + 1) { XCTAssertGreaterThan(hypot(Double(b.instance.x) - p.x, Double(b.instance.z) - p.z), 2) }
        }
    }
}

/// GTACore/Homes/Monument.swift and GTACore/Fair/Landmarks.swift.
final class MonumentTests: XCTestCase {
    func testEveryTownHasItsOwnAndNobodyIsShutIn() throws {
        let world = try GameVillageTests.game(region: true).world, all = world.dressing.monuments, towns = try XCTUnwrap(world.galilee).towns
        func home(_ m: Monument) -> String { abs(m.frame.x) < 430 && abs(m.frame.z) < 600 ? "capernaum" : towns.min { distance($0.center, Vec2(m.frame.x, m.frame.z)) < distance($1.center, Vec2(m.frame.x, m.frame.z)) }!.site.id }
        let count = Dictionary(grouping: all.filter { $0.kind != .home && $0.kind != .tomb }, by: { "\(home($0)) \($0.kind)" }).mapValues(\.count)
        XCTAssertEqual(count, ["tiberias gate": 1, "tiberias hall": 1, "magdala hall": 1, "magdala vats": 3, "chorazin threshing": 2, "bethsaida racks": 4, "gennesaret watchtower": 3,
                               "magdala quay": 1, "magdala tower": 1, "tiberias works": 2, "gennesaret garden": 16, "gennesaret vineyard": 10, "capernaum racks": 2])
        // The things of his house stand in Capernaum, which is not one of these towns.
        XCTAssertEqual(all.filter { $0.kind == .home }.count, 1)
        // The tombs of Mark 5 are cut into the bank of the eastern shore, far from every town.
        let tombs = all.filter { $0.kind == .tomb }
        XCTAssertEqual(tombs.count, 3)
        for t in tombs { XCTAssertTrue(towns.allSatisfy { distance($0.center, Vec2(t.frame.x, t.frame.z)) > 1500 }) }
        for m in all {
            // The steps of a quay are walked on.
            for o in m.solids where o.top - o.bottom > 2.7 || m.kind != .quay { XCTAssertTrue(world.physics.blocked(o.x, o.z), "\(m.kind)") }
            if m.kind == .quay { continue }
            let front = buildingPoint(m.frame, 0, Monument.room(m.kind).hz + (m.kind == .hall ? 3 : 0.7))
            XCTAssertFalse(world.physics.blocked(front.x, front.z), "\(m.kind) sem frente")
        }
        // The stairs of the halls are climbed step by step.
        for m in all where m.kind == .hall {
            var feet = world.terrain.heightAt(buildingPoint(m.frame, 0.6, 10.2)), last = feet
            for v in stride(from: 10.2, through: 5.2, by: -0.1) {
                let p = buildingPoint(m.frame, 0.6, v)
                feet = world.physics.supportAt(p.x, p.z, feetY: feet, grounded: true)
                XCTAssertLessThan(feet - last, bodyStep + 0.001)
                last = feet
            }
            near(feet, m.frame.y + 0.62 + m.frame.foundation, 0.02, "alto da escada")
        }
        // From the beach to the kerb of the quay, wherever nothing was left on it.
        let quay = try XCTUnwrap(all.first { $0.kind == .quay })
        var reached = 0
        for u in stride(from: -13.0, through: 13, by: 1) {
            let foot = buildingPoint(quay.frame, u, -3.6)
            var feet = world.terrain.heightAt(foot)
            guard !world.physics.blocked(foot.x, foot.z) else { continue }
            for v in stride(from: -3.6, through: 2, by: 0.1) {
                let p = buildingPoint(quay.frame, u, v), next = world.physics.supportAt(p.x, p.z, feetY: feet, grounded: true)
                XCTAssertLessThan(next - feet, bodyStep + 0.001, "degrau alto no cais em \(u), \(v)")
                feet = next
            }
            if abs(feet - Monument.quayTop) < 0.02 { reached += 1 }
        }
        XCTAssertGreaterThan(reached, 12)
        // The way through the gate.
        let gate = try XCTUnwrap(all.first { $0.kind == .gate })
        for v in stride(from: -7.0, through: 7, by: 0.5) {
            let p = buildingPoint(gate.frame, 0, v)
            XCTAssertFalse(world.physics.blocked(p.x, p.z), "o portão fecha em \(v)")
        }
    }

    func testMeshesStayWithinTheirBudgetAndTheirGround() {
        for kind in Monument.Kind.allCases {
            let room = Monument.room(kind), m = Monument(kind: kind, frame: Building(x: 0, z: 0, w: 1, d: 1, foundation: 0.4, rot: 0))
            for (fine, limit) in [(true, 12500), (false, 1000)] {
                let mesh = m.build(isFine: fine)
                XCTAssertLessThan(mesh.triangles, limit, "\(kind)")
                XCTAssertLessThan(Double(max(-mesh.low.x, mesh.low.x + mesh.size.x)), room.hx + 0.35, "\(kind)")
                XCTAssertLessThan(Double(max(-mesh.low.z, mesh.low.z + mesh.size.z)), room.hz + (kind == .hall ? 1.2 : 0.35), "\(kind)")
            }
        }
    }

    /// GTACore/Fair/Plantings.swift: every plant in one bed that holds it, reeds at the water, and nothing that grows on a way.
    func testWhatIsPlantedStaysInItsPlace() throws {
        let world = try GameVillageTests.game(region: true).world, (plants, beds) = world.dressing.planted(try XCTUnwrap(SceneryTests.file).get()), lanes = try XCTUnwrap(world.galilee).lanes
        XCTAssertEqual(beds.map(\.first), beds.indices.map { i in beds[..<i].reduce(0) { $0 + $1.count } })
        XCTAssertEqual(beds.reduce(0) { $0 + $1.count }, plants.count)
        XCTAssertEqual(Set(beds.map(\.kind)).count, PlantBed.Kind.allCases.count)
        for b in beds {
            for p in plants[b.first..<b.first + b.count] {
                let d = Float3(p.x, p.y, p.z) - b.center
                XCTAssertLessThan(dot(d, d).squareRoot(), b.radius)
                let ground = world.terrain.heightAt(Double(p.x), Double(p.z))
                if b.kind == .reed { XCTAssertTrue(ground > -0.7 && ground < 0.3) } else { XCTAssertGreaterThan(ground, 0.05, "\(b.kind)") }
                // The shrubs of the web version stand on the foundations of the houses too.
                XCTAssertLessThan(abs(Double(p.y) - ground), b.kind == .thorn || b.kind == .mustard ? 0.9 : 0.45, "\(b.kind)")
            }
        }
        let roads = lanes.flatMap { l in zip(l.points, l.points.dropFirst()).map { Segment(ax: $0.x, az: $0.z, bx: $1.x, bz: $1.z, r: 0) } }
        for p in stride(from: 0, to: plants.count, by: 97).map({ plants[$0] }) {
            let at = Vec2(Double(p.x), Double(p.z))
            XCTAssertFalse(roads.contains { min($0.ax, $0.bx) - 2 < at.x && at.x < max($0.ax, $0.bx) + 2 && pathDistance($0, at) < 0.6 }, "uma planta no caminho em \(at)")
        }
    }

    /// The balls of the old shore give their places to rocks of the same size.
    func testRocksOfTheWorkshopReplaceTheBallsOfTheShore() throws {
        guard let baked = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let file = try baked.get(), old = file.chunks.filter { Dressing.replaces($0) && !Dressing.isShrub($0) }, count = old.reduce(0) { $0 + $1.instanceCount }
        XCTAssertGreaterThan(count, 20)
        let bare = Dressing().chunks(file, first: 0), terrain = try DiscipleTests.game(mission: 0, at: Vec2(-9.1, 35.1), looking: 3).world.terrain
        XCTAssertGreaterThanOrEqual(bare.instances.count, count)
        XCTAssertTrue(bare.chunks.allSatisfy { $0.name.hasPrefix("Feira / rocha") })
        XCTAssertGreaterThan(old.filter { $0.name.isEmpty }.reduce(0) { $0 + $1.instanceCount }, 1000, "the black stones of the fields")
        // None of them is larger than a cart.
        for i in bare.instances {
            XCTAssertLessThan(max(halfValue(i.scale.x), halfValue(i.scale.z)), 3)
            // On its ground or under the shore, also on the hills.
            XCTAssertLessThan(abs(Double(i.y) - terrain.heightAt(Double(i.x), Double(i.z))), 2.5)
        }
    }
}
