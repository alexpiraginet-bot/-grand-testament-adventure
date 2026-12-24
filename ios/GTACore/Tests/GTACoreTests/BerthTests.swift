// A scene may give him a place in the skiff instead of the oars: he sits there and teaches, or lies and sleeps, and the boat goes nearer
// to the land than he may row, and back again.
import Foundation
import XCTest
@testable import GTACore

final class BerthTests: XCTestCase {
    private func run(_ g: GameSimulation, _ seconds: Double, _ y: Double = 0, until: () -> Bool = { false }) {
        var i = GameInput()
        i.moveY = y
        for _ in 0..<Int(seconds * 60) where !until() { _ = g.update(1.0 / 60, i, now: 0) }
    }
    private func afloat() throws -> (GameSimulation, BoatRide) {
        let g = try GameVillageTests.game(), ride = try XCTUnwrap(g.ride)
        g.hero.pos = Vec2(24.36, 355.6)
        g.motion.reset(g.hero.pos, floor: g.world.floor(24.36, 355.6))
        run(g, 0.4)
        for _ in 0..<12 where g.target?.label != "Embarcar" { g.switchTarget() }
        XCTAssertEqual(g.target?.label, "Embarcar")
        var press = GameInput()
        press.action = true
        _ = g.update(1.0 / 60, press, now: 0)
        run(g, 25) { ride.pilot.phase == .free }
        XCTAssertEqual(ride.pilot.phase, .free)
        return (g, ride)
    }

    func testHeSitsAndLiesWhereTheSceneWants() throws {
        let (g, ride) = try afloat()
        run(g, 1)
        let oars = ride.seat
        ride.berth = BoatRide.Berth(ahead: 1.8, up: 0.165)
        ride.berth!.sit = 1
        run(g, 1, 1)
        // The stick does not reach the oars, and the button does not offer the way home over the head of the scene.
        XCTAssertLessThan(hypot(ride.velocity.x, ride.velocity.z), 0.35)
        XCTAssertEqual(ride.targets(g.hero.pos).count, 0)
        XCTAssertNil(ride.wrists)
        XCTAssertGreaterThan(distance(g.hero.pos, Vec2(oars.x, oars.z)), 1)
        XCTAssertEqual(g.motion.y, ride.point(1.8, 0.165).y, accuracy: 0.05)
        XCTAssertEqual(g.stance(0).motion.seat?.weight ?? 0, 1, accuracy: 0.01)
        ride.berth = BoatRide.Berth(ahead: -0.55, up: 0.6)
        ride.berth!.lie = 1
        ride.berth!.sleeps = true
        run(g, 0.5)
        XCTAssertEqual(g.stance(0).repose, 1)
        XCTAssertTrue(g.stance(0).isAsleep)
        // Somebody rows for him: the stick is his.
        ride.isRowedForHim = true
        run(g, 3, 1)
        XCTAssertGreaterThan(hypot(ride.velocity.x, ride.velocity.z), 0.5)
        ride.berth = nil
        ride.isRowedForHim = false
        run(g, 0.5)
        XCTAssertEqual(g.stance(0).repose, 0)
        XCTAssertNotNil(ride.wrists)
    }

    func testTheBoatLiesOffTheBeachAndGoesBackToDeepWater() throws {
        let (g, ride) = try afloat()
        g.yaw = .pi / 2
        // Out of the channel to the east, where the scene begins.
        run(g, 60) { ride.pilot.heading = .pi / 2 - 0.55; return ride.pilot.pos.x > 41 }
        let out = ride.pilot.pos, limit = ride.pilot.chart.margin(42, 347)
        XCTAssertLessThan(limit, 0.39, "he could row there himself")
        ride.pilot.mooring = (Vec2(42, 347), 0)
        run(g, 0.2)
        XCTAssertTrue(ride.pilot.isMoored)
        run(g, 60) { ride.pilot.isThere }
        XCTAssertTrue(ride.pilot.isThere, "\(ride.pilot.pos) \(ride.pilot.heading)")
        XCTAssertEqual(ride.targets(g.hero.pos).count, 0)
        ride.pilot.mooring = nil
        run(g, 60) { !ride.pilot.isMoored }
        XCTAssertFalse(ride.pilot.isMoored)
        XCTAssertLessThan(distance(ride.pilot.pos, out), 1.5)
        XCTAssertGreaterThan(ride.pilot.chart.margin(ride.pilot.pos.x, ride.pilot.pos.z), 0)
        // And from there the usual way home.
        XCTAssertTrue(ride.targets(g.hero.pos).contains { $0.label.hasPrefix("Voltar") })
        var press = GameInput()
        press.action = true
        for _ in 0..<12 where g.target?.label != "Voltar ao cais" { g.switchTarget() }
        _ = g.update(1.0 / 60, press, now: 0)
        run(g, 90) { ride.pilot.phase == .moored }
        XCTAssertEqual(ride.pilot.phase, .moored)
    }
}
