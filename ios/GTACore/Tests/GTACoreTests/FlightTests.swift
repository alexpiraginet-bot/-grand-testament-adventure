import XCTest
@testable import GTACore

/// The stairs outside the houses: GTACore/Fair/Flights.swift.
final class FlightTests: XCTestCase {
    /// He walks up every one of them with the ordinary step, onto the terrace, and down again.
    func testEveryStairLeadsToItsTerrace() throws {
        let world = try GameVillageTests.game().world, flights = world.dressing.flights, physics = world.physics
        XCTAssertGreaterThan(flights.count, 20)
        var stuck: [String] = []
        for f in flights {
            let b = f.home, first = f.steps[0], last = f.steps[f.steps.count - 1], way = last.z > first.z ? 1.0 : -1, side = first.x > 0 ? 1.0 : -1
            let roof = b.y + last.top + (f.steps[1].top - first.top), x = first.x + side * 0.12
            // Before the first step, on the landing, and two metres into the terrace.
            let path = [(x, first.z - way * 0.75), (x, last.z), (first.x - side * 2, last.z)].map { buildingPoint(b, $0.0, $0.1) }
            var p = path[0], feet = physics.supportAt(p.x, p.z, feetY: world.floor(p.x, p.z) + 0.05, grounded: true), high = feet
            func walk(to goal: Vec2) -> Bool {
                for _ in 0..<900 {
                    let dx = goal.x - p.x, dz = goal.z - p.z, d = hypot(dx, dz)
                    if d < 0.06 { return true }
                    let s = min(d, 1.3 / 60)
                    p = physics.moveBody(p, dx: dx / d * s, dz: dz / d * s, feetY: feet, grounded: true)
                    feet = physics.supportAt(p.x, p.z, feetY: feet, grounded: true)
                    high = max(high, feet)
                }
                return false
            }
            let up = walk(to: path[1]) && walk(to: path[2]) && abs(feet - roof) < 0.02
            let down = up && walk(to: path[1]) && walk(to: path[0]) && feet < roof - 1.6
            if !down { stuck.append("(\(Int(b.x)), \(Int(b.z))) up \(up) feet \(feet) roof \(roof) high \(high)") }
        }
        XCTAssertEqual(stuck, [])
    }

    /// The house carries the stairs of its own place and no other.
    func testHousesCarryTheirStairs() throws {
        let world = try GameVillageTests.game().world, homes = world.homes + (world.galilee?.homes ?? []), built = world.dressing.dwellings(homes)
        XCTAssertEqual(built.count, homes.count)
        XCTAssertEqual(built.filter { !$0.stair.isEmpty }.count, world.dressing.flights.count)
        let one = try XCTUnwrap(built.first { !$0.stair.isEmpty })
        var bare = one
        bare.stair = []
        for detail in HouseDetail.allCases {
            XCTAssertGreaterThan(HouseBuilder.build([one], detail).indices.count, HouseBuilder.build([bare], detail).indices.count)
        }
    }
}
