import XCTest
@testable import GTACore

/// GTACore/Fair/Labours.swift: people at work away from the counters.
final class LabourTests: XCTestCase {
    func testEveryPlaceOfWorkHasItsPeople() throws {
        let game = try GameVillageTests.game(region: true), crowd = try XCTUnwrap(game.people?.crowd), dressing = game.world.dressing
        let hands = crowd.people.filter { $0.purpose == .labour }
        XCTAssertGreaterThan(hands.count, 70)
        XCTAssertGreaterThan(hands.filter(\.isLow).count, 40)
        for kind in [Monument.Kind.garden, .vineyard, .works, .vats, .racks] {
            let all = dressing.monuments.filter { $0.kind == kind }
            let kept = all.filter { m in hands.contains { distance($0.pos, Vec2(m.frame.x, m.frame.z)) < 7 } }
            XCTAssertGreaterThan(Double(kept.count), 0.6 * Double(all.count), "\(kind)")
        }
        // On the quay they stand on its slabs, and nowhere on the lake.
        let quay = try XCTUnwrap(dressing.floors.first)
        let there = crowd.people.filter { distance($0.pos, Vec2(quay.x, quay.z)) < quay.hx && $0.y == quay.top }
        XCTAssertGreaterThan(there.count, 6)
        XCTAssertTrue(there.contains { cargo(for: $0) != nil })
    }

    /// From the first bend to the walk to the next plants, and back up when the hero greets.
    func testTheyBendMoveOnAndRiseToAnswer() throws {
        let game = try GameVillageTests.game(region: true), crowd = try XCTUnwrap(game.people?.crowd)
        let r = try XCTUnwrap(crowd.people.first { $0.isLow && $0.route.count == 4 }), by = Vec2(r.pos.x + 7, r.pos.z)
        var seen = Set<Gesture>(), stops = Set<Int>()
        for _ in 0..<60 * 40 {
            crowd.update(player: by, dt: 1.0 / 60)
            seen.insert(r.gesture)
            if r.speed == 0 { stops.insert(r.next) }
            XCTAssertTrue(r.speed == 0 || r.gesture != .tend)
        }
        XCTAssertTrue(seen.contains(.tend) && seen.contains(.idle))
        XCTAssertGreaterThan(stops.count, 1)
        crowd.update(player: Vec2(r.pos.x + 1, r.pos.z), dt: 1.0 / 60)
        XCTAssertNotNil(crowd.greet(r.id))
        crowd.update(player: Vec2(r.pos.x + 1, r.pos.z), dt: 1.0 / 60)
        XCTAssertEqual(r.gesture, .greet)
    }

    /// The feet stay where they stood, the hands come near the ground and the head stays over the knees.
    func testABentBackKeepsItsFeetOnTheGround() throws {
        for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
            let figure = PersonFigure(spec), upright = PersonActor(figure), bent = PersonActor(figure)
            var state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0)
            upright.update(state, dt: 0.1, distance: 3, portrait: false)
            state.gesture = .tend
            for i in 0..<120 {
                state.time = Double(i) / 30
                bent.update(state, dt: 1.0 / 30, distance: 3, portrait: false)
                for ankle in [9, 21] { XCTAssertEqual(bent.joint(ankle).y, upright.joint(ankle).y, accuracy: 0.02, spec.id) }
            }
            XCTAssertLessThan(min(bent.joint(14).y, bent.joint(26).y), 0.52, spec.id)
            XCTAssertLessThan(bent.joint(5).y, upright.joint(5).y - 0.3, spec.id)
        }
    }
}
