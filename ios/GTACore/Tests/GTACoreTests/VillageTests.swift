// Ports of test/dwellings.test.ts and test/village-body.test.ts. The 1679-home Galilee case waits for that map.
import XCTest
@testable import GTACore

final class DwellingTests: XCTestCase {
    let houses = Shared.houses
    func village() -> VillagePhysics { VillagePhysics(Shared.terrain, homes: houses) }
    func street(_ h: Dwelling, _ amount: Double) -> Vec2 { buildingPoint(h.plan, h.gate.x, h.plan.d / 2 + amount) }
    /// move() of the original, a planted body on the walking surface.
    func to(_ w: VillagePhysics, _ a: Vec2, _ b: Vec2) -> Vec2 {
        w.moveBody(a, dx: b.x - a.x, dz: b.z - a.z, feetY: w.heightAt(a.x, a.z), grounded: true)
    }

    func testEveryLotHasOneAccessAndClearPassages() {
        XCTAssertEqual(houses.count, 158)
        XCTAssertEqual(Set(houses.map(\.style)).count, 3)
        let world = village()
        world.restore(open: [])
        for h in houses {
            let b = h.plan
            XCTAssertEqual(distance(Vec2(b.x, b.z), Vec2(Shared.lots[h.id].x, Shared.lots[h.id].z)), 0)
            XCTAssertEqual(h.openings.filter { $0.kind == .gate }.count, 1)
            for part in h.walls + h.posts + h.roofs { XCTAssert(part.w > 0 && part.d > 0 && part.top > part.bottom) }
            let entrance = street(h, stepRun * Double(h.steps.count) + 0.27), inside = street(h, -1.78)
            XCTAssertFalse(world.blocked(entrance.x, entrance.z), "\(h.id) approach")
            XCTAssertGreaterThan(distance(to(world, entrance, inside), inside), 1, "\(h.id) crossed a closed door")
            XCTAssertEqual(world.toggle(h.id, from: entrance), .swing)
            world.step(1, player: entrance)
            near(to(world, entrance, inside), inside, 1e-5, "\(h.id) entry")
            near(to(world, inside, entrance), entrance, 1e-5, "\(h.id) exit")
            for o in h.openings where o.kind == .passage {
                let start = buildingPoint(b, o.x, o.z + 0.77), end = buildingPoint(b, o.x, o.z - 0.81)
                near(to(world, start, end), end, 1e-5, "\(h.id) passage")
                XCTAssertEqual(world.heightAt(end.x, end.z), b.y)
            }
            let side = buildingPoint(b, b.w / 2 - 0.65, h.partition + 0.72), beyond = buildingPoint(b, b.w / 2 + 2, h.partition + 0.72)
            XCTAssertGreaterThan(distance(to(world, side, beyond), beyond), 1.99, "\(h.id) side wall")
        }
    }

    func testFrontStepsHaveNoDiscontinuity() {
        let world = village()
        for h in houses {
            var last = h.plan.y, i = 0.0
            while i <= Double(h.steps.count) * stepRun + 0.3 {
                let p = street(h, i), y = world.heightAt(p.x, p.z)
                XCTAssertLessThan(abs(y - last), 0.08, "\(h.id) at \(i)")
                last = y
                i += 0.05
            }
        }
    }

    func testDoorPivotAndBlockerShareAPose() throws {
        let world = village(), h = houses[5]
        let door = try XCTUnwrap(world.doors[h.id])
        let initial = doorPose(h, 0), hinge = buildingPoint(initial, -initial.hx, 0), far = street(h, 1)
        world.restore(open: [])
        XCTAssertEqual(world.toggle(h.id, from: far), .swing)
        for _ in 0..<10 {
            world.step(0.05, player: far)
            near(hinge, buildingPoint(door.leaf, -door.leaf.hx, 0))
            XCTAssertTrue(world.blocked(door.leaf.x, door.leaf.z))
            let pose = doorPose(h, door.fraction)
            XCTAssertEqual([door.leaf.x, door.leaf.z, door.leaf.rot, door.leaf.bottom, door.leaf.top], [pose.x, pose.z, pose.rot, pose.bottom, pose.top])
        }
        let angle = door.fraction
        world.step(0, player: far)
        XCTAssertEqual(door.fraction, angle)
        world.step(0.8, player: far)
        XCTAssert(!door.moving && door.fraction == 1)
        XCTAssertEqual(world.toggle(h.id, from: street(h, -0.73)), .standClear)
        XCTAssertEqual(world.toggle(h.id, from: far), .swing)
        world.step(1, player: street(h, -0.73))
        XCTAssertEqual(door.fraction, 1)
        world.step(1, player: far)
        XCTAssertTrue(door.open)
        XCTAssertEqual(world.toggle(h.id, from: far), .swing)
        world.step(1, player: far)
        XCTAssertEqual(door.fraction, 0)
    }

    func testSightLineThroughADoorway() {
        let world = village(), h = houses[44], y = h.plan.y
        let a = Point3(street(h, 0.8), y: y + 1.4), b = Point3(street(h, -1.8), y: y + 1.4)
        world.restore(open: [])
        XCTAssertLessThan(world.ray(a, b), 1)
        XCTAssertFalse(world.clearLine(Vec2(a.x, a.z), Vec2(b.x, b.z)))
        world.restore(open: [h.id])
        XCTAssertEqual(world.ray(a, b), 1)
        XCTAssertTrue(world.clearLine(Vec2(a.x, a.z), Vec2(b.x, b.z)))
        XCTAssertLessThan(world.ray(Point3(x: a.x, y: y + 2.32, z: a.z), Point3(x: b.x, y: y + 2.32, z: b.z)), 1)
        let room = buildingPoint(h.plan, 1, -h.plan.d / 2 + 1)
        XCTAssertLessThan(world.ray(Point3(room, y: y + 1.6), Point3(room, y: y + 4.8)), 1)
        let o = doorPose(h, 0.45), middle = Point3(x: o.x, y: y + 1, z: o.z)
        XCTAssertEqual(impact(middle, middle, o), 0)
    }

    func testSightFilteringKeepsTheExactFirstHit() {
        for rot in [0, Double.pi / 4, 1.87, -2.33] {
            let slab = Obstacle(x: -12354.82, z: 8945.13, hx: 0.74, hz: 0.033, rot: rot, bottom: 0.6, top: 2.54)
            let behind = buildingPoint(slab, 0, 3)
            let back = Obstacle(x: behind.x, z: behind.z, hx: 2.1, hz: 0.19, rot: rot + 0.33, bottom: 0.6, top: 2.54)
            let world = VillagePhysics(Shared.terrain, homes: [], extras: [back, slab])
            func p(_ x: Double, _ z: Double, _ y: Double = 1.6) -> Point3 { Point3(buildingPoint(slab, x, z), y: y) }
            for r in [0, 0.015, 0.16, 0.32] {
                let x = slab.hx + r, z = slab.hz + r
                let lines: [(Point3, Point3)] = [
                    (p(x, z, 0), p(x, z, 4)), (p(0, 0, 4), p(0, 0, 0)), (p(0, 0), p(0, 0)),
                    (p(x - 1e-8, z - 1e-8), p(1, 4)), (p(x + 1e-8, z + 1e-8), p(4, 0)),
                    (p(x + 24, z - 24), p(x - 24, z + 24)), (p(0, -78), p(0, 7)), (p(0, 8), p(0, -4)), (p(0, 0), p(0, 1e-11)),
                    (p(0, -5, 0.6 - r), p(0, 0.2, 0.6 - r)), (p(0, -5, 2.54 + r), p(0, 0.2, 2.54 + r)),
                ]
                for (a, b) in lines { XCTAssertEqual(world.ray(a, b, radius: r), min(1, impact(a, b, slab, r), impact(a, b, back, r))) }
            }
        }
    }

    func testSlidingIsRotationIndependent() {
        for rot in [0, Double.pi / 3, Double.pi / 2, 3.45] {
            let o = Obstacle(x: 20, z: 25, hx: 0.055, hz: 4, rot: rot)
            let world = VillagePhysics(Shared.terrain, homes: [], extras: [o])
            let q = to(world, buildingPoint(o, -2, -1), buildingPoint(o, 4, 2)), local = localPoint(o, q.x, q.z)
            near(local.x, -o.hx - bodyRadius, 0.0001)
            near(local.z, 2, 0.0001)
            XCTAssertNil(contact(q.x, q.z, o, bodyRadius))
        }
    }
}

final class BodyTests: XCTestCase {
    let a = Vec2(-1.3, 0)
    func box(hx: Double = 0.55, bottom: Double = 0, top: Double = 0.48) -> Obstacle {
        Obstacle(x: 0, z: 0, hx: hx, hz: 0.22, rot: 0, bottom: bottom, top: top)
    }

    func testBenchBlocksSupportsAndLetsGo() {
        let world = VillagePhysics(Shared.flat, homes: [], extras: [box()])
        near(world.moveBody(a, dx: 2, dz: 0, feetY: 0, grounded: true).x, -0.55 - bodyRadius, 0.0001)
        XCTAssertEqual(world.supportAt(0, 0, feetY: 0.4, grounded: false), 0)
        XCTAssertEqual(world.supportAt(0, 0, feetY: 0.7, grounded: false), 0.48)
        XCTAssertLessThan(world.moveBody(a, dx: 1.3, dz: 0, feetY: 0.479, grounded: false).x, -0.84)
        let onTop = world.moveBody(a, dx: 1.3, dz: 0, feetY: 0.48, grounded: false)
        near(onTop.x, 0, 1e-6)
        for d in [-1.0, 1] {
            let edge = world.moveBody(onTop, dx: 1.1 * d, dz: 0, feetY: 0.48, grounded: true)
            near(edge.x, 1.1 * d, 1e-6)
            XCTAssertEqual(world.supportAt(edge.x, edge.z, feetY: 0.48, grounded: false), 0)
        }
    }

    func testOnlyPlantedFeetStepUpAndTheHeadNeedsRoom() {
        let world = VillagePhysics(Shared.flat, homes: [])
        world.addBody(box(top: bodyStep))
        XCTAssertEqual(world.supportAt(0, 0, feetY: 0, grounded: true), bodyStep)
        XCTAssertEqual(world.supportAt(0, 0, feetY: 0, grounded: false), 0)
        near(world.moveBody(a, dx: 1.3, dz: 0, feetY: 0, grounded: true).x, 0, 1e-6)
        XCTAssertLessThan(world.moveBody(a, dx: 1.3, dz: 0, feetY: 0, grounded: false).x, -0.84)
        world.addBody(box(hx: 1.5, bottom: bodyHeight + 0.21, top: 2.1))
        XCTAssertLessThan(world.moveBody(a, dx: 1.3, dz: 0, feetY: 0, grounded: true).x, -0.84)
        XCTAssertEqual(world.ceilingAt(0, 0, feetY: 0), bodyHeight + 0.21)
        XCTAssertFalse(world.blocked(0, 0))
        XCTAssertFalse(world.cameraSolid(0, 0.15, 0))
        XCTAssertEqual(world.bodyCount, 0)
        let tall = VillagePhysics(Shared.flat, homes: [], extras: [box(top: bodyStep + 0.001)])
        XCTAssertLessThan(tall.moveBody(a, dx: 1.3, dz: 0, feetY: 0, grounded: true).x, -0.84)
    }

    func testThinWallsCannotBeTunnelled() {
        for rot in [0, Double.pi / 3, Double.pi / 2, 3.45] {
            let wall = Obstacle(x: 8.002, z: -7.991, hx: 0.013, hz: 5, rot: rot)
            let world = VillagePhysics(Shared.flat, homes: [], extras: [wall])
            let start = buildingPoint(wall, -2, -1), end = buildingPoint(wall, 4, 2)
            let p = world.moveBody(start, dx: end.x - start.x, dz: end.z - start.z, feetY: 3, grounded: false)
            let local = localPoint(wall, p.x, p.z)
            near(local.x, -wall.hx - bodyRadius, 1e-4)
            near(local.z, 2, 1e-4)
            XCTAssertEqual(world.ceilingAt(wall.x, wall.z, feetY: 0), .infinity)
            XCTAssertEqual(world.supportAt(wall.x, wall.z, feetY: 100, grounded: true), 0)
        }
    }

    func testGradualExitFromAnOverlap() {
        let world = VillagePhysics(Shared.flat, homes: [])
        world.addBody(box())
        let stuck = Vec2(-0.6, 0)
        XCTAssertEqual(world.moveBody(stuck, dx: 0.04, dz: 0, feetY: 0, grounded: true), stuck)
        near(world.moveBody(stuck, dx: -0.04, dz: 0, feetY: 0, grounded: true).x, -0.64, 1e-6)
        let out = world.moveBody(stuck, dx: -0.6, dz: 0, feetY: 0, grounded: true) { x, _ in x < -1.1 }
        XCTAssert(out.x < -1 && out.x >= -1.1)
    }
}
