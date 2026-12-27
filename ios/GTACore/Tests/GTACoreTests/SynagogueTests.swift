// The synagogue: its ground is its own, he goes in by the door and by nothing else, and the houses around it keep their doors.
import Foundation
import XCTest
@testable import GTACore

final class SynagogueTests: XCTestCase {
    private func game() throws -> GameSimulation { try GameVillageTests.game(village: PhoneMemory(), region: false) }

    func testItStandsOnFreeGround() throws {
        let world = try game().world, h = try XCTUnwrap(world.physics.halls.first)
        let own = Set(world.physics.surfaces(near: Vec2(h.plan.x, h.plan.z), within: 14).filter { o in (h.solids + h.ground).contains { abs($0.x - o.x) < 1e-9 && abs($0.z - o.z) < 1e-9 && abs($0.top - o.top) < 1e-9 } }.map(ObjectIdentifier.init))
        XCTAssertGreaterThan(own.count, 40)
        for o in world.physics.surfaces(near: Vec2(h.plan.x, h.plan.z), within: 14) where !own.contains(ObjectIdentifier(o)) {
            for f in h.footprint { XCTAssertFalse(collide(f, Footprint(x: o.x, z: o.z, hx: o.hx, hz: o.hz, rot: o.rot), 0), "\(o.x), \(o.z) stands in the synagogue") }
        }
        for lane in world.routes { for f in h.footprint { XCTAssertFalse(pathIntersects(lane, f)) } }
        for home in world.homes { XCTAssertFalse(h.contains(Vec2(home.plan.x, home.plan.z))) }
        XCTAssertGreaterThan(h.plan.foundation, 0.2)
        XCTAssertLessThan(h.plan.foundation, 1.4)
        XCTAssertLessThanOrEqual(h.steps.count, 7)
    }

    /// Bushes and grass of the baked village stood there before it was built.
    func testNothingGrowsOnItsFloor() throws {
        guard let file = SceneryTests.file else { throw XCTSkip("run node ios/tools/assar-cenario.mjs first") }
        let s = try file.get(), world = try game().world, h = try XCTUnwrap(world.physics.halls.first), gone = s.cleared(under: world.physics.halls)
        XCTAssertGreaterThan(gone.count, 6)
        XCTAssertLessThan(gone.count, 60, "only what is under the building")
        for (_, piece) in gone {
            XCTAssertEqual(piece.scale, [0, 0, 0, piece.scale.w])
            XCTAssertLessThan(distance(Vec2(Double(piece.x), Double(piece.z)), Vec2(h.plan.x, h.plan.z)), 16)
        }
        // The burnet and the mustard that take the places of those bushes, too: their blossoms came through the stones.
        for p in world.dressing.planted(s).plants { XCTAssertFalse(h.contains(Vec2(Double(p.x), Double(p.z))), "\(p)") }
        XCTAssertTrue(s.cleared(under: []).isEmpty)
    }

    /// With the stick alone: from the square up the steps, through the door and between the columns to the scroll.
    func testHeGoesInByTheDoorOnly() throws {
        let g = try game(), h = try XCTUnwrap(g.world.physics.halls.first), mesh = { (p: Vec2) in !g.world.physics.blocked(p.x, p.z) }
        var nearest = 9.0
        func walk(_ from: Vec2, _ to: Vec2, _ seconds: Double) -> Vec2 {
            g.put(at: from, heading: heading(from: from, to: to))
            for _ in 0..<Int(seconds * 30) where distance(g.hero.pos, to) > 0.3 {
                nearest = min(nearest, distance(g.hero.pos, h.at(Hall.table.x, Hall.table.z)))
                g.yaw = heading(from: g.hero.pos, to: to)
                var i = GameInput()
                i.moveY = 1
                g.update(1.0 / 30, i, now: 1)
            }
            return g.hero.pos
        }
        let out = Hall.deep / 2
        XCTAssertLessThan(distance(walk(h.at(0, out + 7), h.at(0, -1.8), 25), h.at(0, -1.8)), 0.4)
        XCTAssertEqual(g.motion.y, h.plan.y, accuracy: 0.01)
        XCTAssertTrue(g.world.physics.isRoofed(g.hero.pos, feet: g.motion.y))
        XCTAssertTrue(mesh(h.at(0, 0)))
        // The walls hold on every side, and nobody walks through the scroll.
        for (a, b) in [(h.at(-10, 2), h.at(0, 2)), (h.at(10, -4), h.at(0, -4)), (h.at(0, -out - 3), h.at(0, 0)), (h.at(4.5, out + 3), h.at(4.5, 0))] {
            XCTAssertFalse(h.contains(walk(a, b, 9)), "\(a) \(b)")
        }
        nearest = 9
        XCTAssertLessThan(distance(walk(h.at(0, -1.2), h.at(0, -5.5), 9), h.at(0, -5.5)), 0.5, "he goes round the table")
        XCTAssertGreaterThan(nearest, 0.6, "and never through it")
        // Out again and down the steps.
        XCTAssertLessThan(distance(walk(h.at(0, 3), h.at(0.4, out + 6), 15), h.at(0.4, out + 6)), 0.5)
        XCTAssertEqual(g.motion.y, g.world.floor(g.hero.pos.x, g.hero.pos.z), accuracy: 0.02)
    }

    /// The camera stays in the room with him, and the way on foot leads in.
    func testTheRoomIsKnown() throws {
        let g = try game(), h = try XCTUnwrap(g.world.physics.halls.first)
        g.put(at: h.at(0, 1), heading: .pi)
        for turn in 0..<12 {
            g.yaw = Double(turn) * .pi / 6
            for _ in 0..<40 { g.update(1.0 / 30, GameInput(), now: 1) }
            let eye = g.camera(portrait: true).eye
            XCTAssertTrue(h.contains(Vec2(eye.x, eye.z)), "turn \(turn)")
            XCTAssertLessThan(eye.y, h.plan.y + Hall.high)
        }
        let way = FootpathSearch(g.stage!.ground.mesh, from: h.at(2, 13), to: h.at(-2, -1)).finish().points
        XCTAssertGreaterThan(way.count, 1)
        XCTAssertLessThan(distance(way.last ?? Vec2(0, 0), h.at(-2, -1)), 0.8)
        for fine in [false, true] {
            let m = h.build(isFine: fine)
            print("SINAGOGA", fine, m.vertices.count / 24, m.indices.count / 3)
            XCTAssertLessThan(m.indices.count / 3, fine ? 90_000 : 14_000)
        }
    }
}
