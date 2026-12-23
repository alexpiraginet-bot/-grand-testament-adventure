import XCTest
@testable import GTACore

/// The way between the two callings: a path through grass, with people at work beside it.
final class ShoreWalkTests: XCTestCase {
    private func beyond(_ world: Cafarnaum) -> [Segment] { Array(world.routes.suffix(4)) }

    func testThePathIsNarrowOutsideTheVillageAndTheStreetsStayAsTheyWere() throws {
        let world = try Shared.world(), file = try XCTUnwrap(SceneryTests.file).get(), ground = world.trodden(file)
        let soil = file.soil, old = file.body[(file.body.startIndex + file.soilTexels.lowerBound)..<(file.body.startIndex + file.soilTexels.upperBound)]
        XCTAssertEqual(ground.texels.count, old.count)
        // Nothing is barer than it was, and the sheltered corners stay.
        XCTAssertTrue(zip(ground.texels, old).allSatisfy { $0 <= $1 })
        XCTAssertTrue(stride(from: 1, to: old.count, by: 2).allSatisfy { ground.texels[$0] == old[old.startIndex + $0] })
        for s in world.routes {
            for k in stride(from: 0.05, through: 0.95, by: 0.1) { XCTAssertGreaterThan(ground.worn(Vec2(mix(s.ax, s.bx, k), mix(s.az, s.bz, k))), 0.95) }
        }
        // The first streets, 20 m to the side.
        XCTAssertGreaterThan(ground.worn(Vec2(20, 107)), 0.9)
        // Between the two callings, at both sides of the last way.
        let last = try XCTUnwrap(world.routes.last), long = hypot(last.bx - last.ax, last.bz - last.az), dx = (last.bx - last.ax) / long, dz = (last.bz - last.az) / long
        var bare = 0, all = 0
        for d in stride(from: 30.0, through: long - 30, by: 2) {
            for off in stride(from: -30.0, through: 30, by: 2) {
                if ground.worn(Vec2(last.ax + dx * d + dz * off, last.az + dz * d - dx * off)) > 0.5 { bare += 1 }
                all += 1
            }
        }
        XCTAssertLessThan(Double(bare) / Double(all), 0.6, "the web version has 1")
        XCTAssertEqual(soil.columns * soil.rows * 2, ground.texels.count)
    }

    func testPeopleWorkBesideThePathAndTheSceneOfTheCallStaysFree() throws {
        let world = try GameVillageTests.game(region: true).world, way = beyond(world), calls = [world.terrain.meta.points.simao, world.terrain.meta.points.barco_margem].map(WorldMeta.point)
        func isThere(_ p: Vec2) -> Bool { way.contains { pathDistance($0, p) < 40 } && p.x < -30 }
        XCTAssertGreaterThan(world.dressing.labours.filter { isThere($0.route[0]) }.count, 9)
        XCTAssertGreaterThan((world.dressing.plants[.mustard] ?? []).count, 60)
        for m in world.dressing.monuments where isThere(Vec2(m.frame.x, m.frame.z)) {
            for c in calls { XCTAssertGreaterThan(distance(c, Vec2(m.frame.x, m.frame.z)), 20) }
        }
        // He walks all of it without a stop.
        for s in way {
            for k in stride(from: 0.0, through: 1, by: 0.02) {
                let p = Vec2(mix(s.ax, s.bx, k), mix(s.az, s.bz, k))
                XCTAssertFalse(world.physics.blocked(p.x, p.z), "\(p)")
            }
        }
    }
}
