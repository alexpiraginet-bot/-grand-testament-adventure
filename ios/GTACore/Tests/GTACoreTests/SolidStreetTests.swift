// What the automatic players of RoamingPlayersTests found on their first evening, each one by itself.
import Foundation
import XCTest
@testable import GTACore

final class SolidStreetTests: XCTestCase {
    private static let shared = Result { try GameVillageTests.game(region: true, wide: true) }
    private func game() throws -> GameSimulation { let g = try Self.shared.get(); g.restart(now: 1); return g }

    private func stand(_ g: GameSimulation, _ p: Vec2, towards q: Vec2) {
        (g.hero.pos, g.hero.heading) = (p, heading(from: p, to: q))
        (g.yaw, g.pitch) = (g.hero.heading, GameSimulation.restingPitch)
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
    }
    private func push(_ g: GameSimulation, _ seconds: Double, run: Bool = false, x: Double = 0, each: () -> Void = {}) {
        for _ in 0..<Int(seconds * 30) {
            var i = GameInput()
            (i.moveX, i.moveY, i.run) = (x, 0.97, run)
            _ = g.update(1.0 / 30, i, now: 1)
            _ = g.camera(portrait: true, aspect: 0.46)
            each()
        }
    }

    /// On a slope the floor of a house lies higher than a man over the street below it. He walked into the stone under it and was gone from the picture.
    func testNobodyWalksIntoTheStoneUnderAHouse() throws {
        let g = try game(), physics = g.world.physics
        var tried = 0
        for h in physics.homes where h.plan.foundation > 1.9 {
            let b = h.plan
            for k in 0..<16 {
                let a = Double(k) * .pi / 8, far = hypot(b.w, b.d) / 2 + 0.8, from = Vec2(b.x + sin(a) * far, b.z + cos(a) * far)
                let y = physics.heightAt(from.x, from.z)
                guard y < b.y - bodyHeight - 0.02, physics.home(at: from) == nil, !physics.solids(at: from.x, from.z).contains(where: { $0.top > y + bodyStep && contact(from.x, from.z, $0, bodyRadius) != nil }) else { continue }
                tried += 1
                var p = from, feet = y
                for _ in 0..<60 {
                    p = physics.moveBody(p, dx: (b.x - from.x) / 60, dz: (b.z - from.z) / 60, feetY: feet, grounded: true)
                    feet = physics.supportAt(p.x, p.z, feetY: feet, grounded: true)
                }
                let c = cos(b.rot), s = sin(b.rot), dx = p.x - b.x, dz = p.z - b.z, x = abs(c * dx - s * dz), z = abs(s * dx + c * dz)
                XCTAssertFalse(feet < b.y - bodyHeight && x < b.w / 2 + 0.15 && z < b.d / 2 + 0.15, "half in the stone under house \(h.id), from \(from)")
            }
        }
        XCTAssertGreaterThan(tried, 10, "no house on a slope: the test shows nothing")
    }

    /// Running down from the first step he went up the baskets of the market like a stair and stood on the stall.
    func testABasketIsNoStair() throws {
        let g = try game()
        for x in [-0.2, -0.175, -0.075] {
            g.restart(now: 1)
            var top = 0.0, at = g.hero.pos
            push(g, 9, run: true, x: x) {
                let up = g.motion.y - g.world.floor(g.hero.pos.x, g.hero.pos.z)
                if g.motion.standing, up > top { (top, at) = (up, g.hero.pos) }
            }
            XCTAssertLessThan(top, 0.2, "he stands \(top) m over the street at \(at)")
        }
    }

    /// Leaning on something that lies against his shins he had no speed, and only speed moved it. A tray of fish held him for good.
    func testWhatLiesAgainstHimGivesWay() throws {
        let g = try game(), objects = try XCTUnwrap(g.objects)
        push(g, 0.2)
        var moved = 0, tried = 0
        for o in objects.current where !o.anchored && !o.carried && o.kind != .stone && o.kind != .amphora && tried < 6 {
            guard let box = o.box, o.position.y - o.half.y < g.world.terrain.heightAt(Vec2(box.x, box.z)) + 0.1 else { continue }
            for k in 0..<8 {
                let a = Double(k) * .pi / 4, middle = Vec2(box.x, box.z)
                var d = bodyRadius + 0.02
                while d < 1.2, contact(middle.x + sin(a) * d, middle.z + cos(a) * d, box, bodyRadius) != nil { d += 0.01 }
                let p = Vec2(middle.x + sin(a) * (d + 0.005), middle.z + cos(a) * (d + 0.005))
                guard g.canStand(p) else { continue }
                stand(g, p, towards: middle)
                let before = o.position
                push(g, 2.5)
                tried += 1
                if (o.position - before).size > 0.08 || distance(p, g.hero.pos) > 0.5 { moved += 1 }
                break
            }
        }
        XCTAssertGreaterThan(tried, 3)
        XCTAssertEqual(moved, tried)
    }

    /// The pole of an awning, no thicker than a wrist, passed behind him and the picture jumped into his head.
    func testAPoleDoesNotPullTheCameraIn() throws {
        let g = try game(), physics = g.world.physics
        var poles = 0
        for o in physics.surfaces(near: g.hero.pos, within: 30) where max(o.hx, o.hz) <= 0.08 && o.top - o.bottom > 1.5 && poles < 12 {
            for k in 0..<8 {
                let a = Double(k) * .pi / 4, p = Vec2(o.x + sin(a) * 0.5, o.z + cos(a) * 0.5), q = Vec2(o.x + sin(a) * 3.2, o.z + cos(a) * 3.2), y = physics.heightAt(p.x, p.z)
                // On both sides of the pole the way back is free.
                let isOpen = [-0.45, 0.45].allSatisfy { side in
                    let aside = Vec2(cos(a) * side, -sin(a) * side), back = Vec2(o.x - sin(a) * 2.4 + aside.x, o.z - cos(a) * 2.4 + aside.z)
                    return physics.cameraRay(Point3(Vec2(p.x + aside.x, p.z + aside.z), y: y + 1.55), Point3(back, y: y + 2.3), radius: 0.2) == 1
                }
                guard g.canStand(p), isOpen else { continue }
                stand(g, p, towards: q)
                _ = g.camera(portrait: true, aspect: 0.46)
                push(g, 0.1)
                XCTAssertGreaterThan(g.boom.x, 2, "with a pole \(o.x), \(o.z) behind him")
                poles += 1
                break
            }
        }
        XCTAssertGreaterThan(poles, 3)
    }

    /// Neither he nor the neighbour can step aside between two stalls: the neighbour turns his shoulder for a moment, and then he is a body again.
    func testWhoCannotStepAsideLetsHimBy() throws {
        let g = try GameVillageTests.game(region: true, wide: true)
        for _ in 0..<30 { _ = g.update(1.0 / 30, GameInput(), now: 1) }
        let crowd = try XCTUnwrap(g.people?.crowd), r = try XCTUnwrap(crowd.near.first)
        let p = Vec2(r.pos.x, r.pos.z - 0.62), step = { crowd.blocks(p.x, p.z + 0.2, from: p) }
        XCTAssertTrue(step())
        crowd.squeeze(p, 0, -1)
        XCTAssertTrue(step(), "who is behind him has nothing to do with it")
        crowd.squeeze(p, 0, 1)
        XCTAssertFalse(step())
        for _ in 0..<60 { crowd.update(player: p, dt: 1.0 / 30) }
        let q = Vec2(r.pos.x, r.pos.z - 0.62)
        XCTAssertTrue(crowd.blocks(q.x, q.z + 0.2, from: q))
    }

    /// A hen in a passage does not hold him for good. A donkey does.
    func testHeStepsOverAHenAndNotOverADonkey() {
        for kind in [AnimalKind.chicken, .donkey] {
            let a = Animal(id: "a", kind: kind, scale: 1, seed: 1, pos: Vec2(0, 0.7), y: 0, heading: 0), space = AnimalSpace { _ in false }
            let feet = AnimalSpace.Feet(y: 0), p = Vec2(0, 0), blocks = { space.blocks(0, 0.5, from: p, feet) }
            space.sync([a])
            XCTAssertTrue(blocks())
            space.stepOver(p, 0, 1)
            space.sync([a])
            XCTAssertEqual(blocks(), kind == .donkey)
            // Once he is past it, it is a hen like any other.
            _ = space.pass(Vec2(0, 3), dx: 0, dz: 0.1, feet)
            space.sync([a])
            XCTAssertTrue(blocks())
        }
    }
}
