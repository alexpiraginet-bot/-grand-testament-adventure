// What the player sees of those who come to him: whom he teaches is in the picture, nobody listens before an open door, and whoever walks
// with him does not stay behind.
import Foundation
import XCTest
@testable import GTACore

final class CircleInThePictureTests: XCTestCase {
    private func player(_ at: Vec2, _ heading: Double, after seconds: Double = 1) throws -> WayPlayer {
        let p = try WayPlayer(at: at, heading: heading, missions: MissionPlayer.book())
        p.g.yaw = heading
        // They walk with the recorded steps, as on the phone, and those are not so fast.
        p.g.people!.crowd.hasMass = true
        p.run(seconds)
        return p
    }
    /// That point is inside the picture, and nothing is before it.
    private func isSeen(_ q: Point3, _ g: GameSimulation, _ aspect: Double) -> Bool {
        let c = g.camera(portrait: aspect < 1, aspect: aspect), f = Triple(c.target) - Triple(c.eye), fwd = f / f.length
        let right = Triple(-fwd.z, 0, fwd.x) / hypot(fwd.x, fwd.z), up = Triple(right.y * fwd.z - right.z * fwd.y, right.z * fwd.x - right.x * fwd.z, right.x * fwd.y - right.y * fwd.x)
        let d = Triple(q) - Triple(c.eye), z = (d * fwd).sum(), t = tan(c.fov * .pi / 360)
        guard z > 0.4, abs((d * right).sum()) < z * t * aspect * 0.97, abs((d * up).sum()) < z * t * 0.97 else { return false }
        return g.world.physics.cameraRay(c.eye, q, radius: 0.05) > 0.97
    }

    // MARK: Ensinar

    private static let lessons = [(Vec2(-3.6, 77), 3.01), (Vec2(-6, 40), 0.6), (Vec2(-3.6, 60), 3.0), (Vec2(10, 55), 3.0), (Vec2(-12, 325), Double.pi), (Vec2(-20, 30), 1.0)]

    /// Most of his listeners are in the picture of a phone on its side, and the camera is neither at his back nor among the wares of a stall.
    func testThePlayerSeesWhomHeTeaches() throws {
        for (at, h) in Self.lessons {
            let p = try player(at, h), g = p.g, circle = g.people!.circle
            p.run(40, gesture: .teach)
            let there = circle.of(.lesson).filter { $0.phase == .staying }.map { Point3($0.r.pos, y: $0.r.y + ($0.sits ? 0.8 : 1.5)) }
            XCTAssertGreaterThanOrEqual(there.count, 3, "\(at)")
            let seen = there.filter { isSeen($0, g, 1.78) }.count
            XCTAssertGreaterThanOrEqual(Double(seen), Double(there.count) * 0.5, "\(at): \(seen) of \(there.count)")
            XCTAssertGreaterThanOrEqual(seen, 2, "\(at)")
            let eye = g.camera(portrait: false, aspect: 1.78).eye
            XCTAssertGreaterThan(hypot(eye.x - at.x, eye.z - at.z), 1.6, "\(at): the camera is at his back")
            XCTAssertFalse(g.gestures.isAtCounter(Vec2(eye.x, eye.z), 0.2), "\(at): the camera is among the wares")
            // He looks at them, and not past them.
            let middle = there.reduce(0) { $0 + turnBetween(g.hero.heading, heading(from: g.hero.pos, to: Vec2($1.x, $1.z))) } / Double(there.count)
            XCTAssertLessThan(abs(middle), 0.7, "\(at)")
        }
    }

    /// Whoever lives there can go in and out.
    func testNobodyListensBeforeADoor() throws {
        var before: [(Vec2, Double)] = []
        // He stands before a house and speaks towards its door.
        for home in try WayPlayer(at: Vec2(-3.6, 77), missions: MissionPlayer.book()).g.world.physics.homes.prefix(16) {
            let at = buildingPoint(home.plan, home.gate.x, home.plan.d / 2 + 3.4)
            before.append((at, heading(from: at, to: home.doorstep)))
        }
        var asked = 0
        for (at, h) in Self.lessons + before {
            let p = try player(at, h, after: 0.2), g = p.g
            p.run(0.1, gesture: .teach)
            asked += g.gestures.lesson.places.count
            for q in g.gestures.lesson.places {
                for home in g.world.physics.homes where distance(home.doorstep, q) < 3 {
                    let own = localPoint(home.plan, q.x, q.z)
                    XCTAssertFalse(abs(own.x - home.gate.x) < 0.7 && (-0.2...2).contains(own.z - home.plan.d / 2), "\(at): \(q) is before the door of house \(home.id)")
                }
            }
        }
        XCTAssertGreaterThan(asked, 30)
    }

    /// Somebody was asked who finds no way: he goes on with what he did, and another one gets his place.
    func testWhoeverFindsNoWayIsFreeAgain() throws {
        let p = try player(Vec2(-3.6, 77), 3), g = p.g, people = g.people!, circle = people.circle
        p.run(0.1, gesture: .teach)
        let home = try XCTUnwrap(g.world.physics.homes.first), inside = Vec2(home.plan.x, home.plan.z)
        let r = try XCTUnwrap(people.crowd.near.first { circle.isFree($0, hour: people.hour) }), at = r.pos
        let a = circle.ask(r, .lesson, to: inside)
        XCTAssertTrue(p.run(20) { a.phase == .leaving }, "he stands there and waits for a way")
        XCTAssertLessThan(distance(r.pos, at), 0.1)
        XCTAssertTrue(p.run(6) { circle[r.id] == nil }, "he stands there for ever")
        XCTAssertFalse(people.crowd.guests.contains(r.id))
        p.run(2)
        XCTAssertEqual(g.gestures.lesson.again, [inside], "nobody else gets his place")
    }

    // MARK: Chamar

    /// Up to three, one after the other.
    private func call(_ p: WayPlayer) -> [Resident] {
        let g = p.g, people = g.people!, circle = people.circle
        for _ in 0..<3 {
            _ = p.run(20) {
                for r in people.crowd.near.prefix(30) where circle.isFree(r, hour: people.hour) && distance(r.pos, g.hero.pos) < 6 {
                    g.hero.heading = heading(from: g.hero.pos, to: r.pos)
                    if g.gestures.refusal(.call) == nil { return true }
                }
                return false
            }
            p.run(4.4, gesture: .call)
        }
        return circle.followers.map(\.r)
    }

    /// Two or three walk with him through the narrow street, past people and stalls: nobody is lost, and when he stands they come up to him.
    func testNobodyWhoWalksWithHimStaysBehind() throws {
        var most = 0
        for (at, way) in [(Vec2(-3.6, 60), Double.pi), (Vec2(-3.6, 60), 0), (Vec2(10, 55), 3), (Vec2(-12, 325), 0)] {
            for warm in [1.0, 6, 13] {
                let p = try player(at, 3, after: warm), g = p.g, circle = g.people!.circle, name = "\(at) \(way), \(warm) s", all = call(p)
                most = max(most, all.count)
                XCTAssertFalse(all.isEmpty, name)
                var far = all.map { _ in 0.0 }
                g.yaw = way
                let end = p.clock + 12
                p.each = { if p.clock > end - 8 { for (i, r) in all.enumerated() { far[i] = max(far[i], distance(r.pos, g.hero.pos)) } } }
                p.run(12, stick: Vec2(0, 1))
                p.each = nil
                far.sort()
                XCTAssertLessThan(far[0], 5, "\(name): the first one")
                XCTAssertLessThan(far.last!, 8.5, "\(name): the last one")
                p.run(6)
                for r in all where circle[r.id]?.phase == .following { XCTAssertLessThan(distance(r.pos, g.hero.pos), 4.2, "\(name): \(r.id) does not come up to him") }
                XCTAssertEqual(circle.followers.count, all.count, name)
            }
        }
        XCTAssertGreaterThan(most, 1)
    }
}
