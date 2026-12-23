import XCTest
@testable import GTACore

final class MoleTests: XCTestCase {
    /// The moles of the shore: they begin on dry ground, run out into the lake and stay low over it.
    func testMolesOfBasaltRunIntoTheLake() throws {
        let world = try GameVillageTests.game().world, t = world.terrain
        var stones: [Vec2] = []
        for (shape, list) in world.dressing.lists where shape.name.hasPrefix("Feira / rocha") && !shape.name.hasSuffix("longe") {
            for s in list where abs(s.x) < 512 && abs(s.z) < 512 {
                let p = Vec2(Double(s.x), Double(s.z)), bed = t.heightAt(p)
                if bed < -0.3, Double(s.y) > bed + 0.25 { stones.append(p) }
            }
        }
        // Stones held up over deeper water by others: only a mole has them.
        XCTAssertGreaterThan(stones.count, 30)
        for p in stones { XCTAssertGreaterThan(t.heightAt(p), -3) }
    }
}
