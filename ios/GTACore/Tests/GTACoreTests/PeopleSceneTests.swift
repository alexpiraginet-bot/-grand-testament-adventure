import Foundation
import XCTest
@testable import GTACore

final class PeopleSceneTests: XCTestCase {
    private func town(_ activity: StreetActivity = .light) -> Townspeople {
        let people = Townspeople(Street.complete, catalog: People.catalog, physics: Street.physics, activity: activity)
        people.portraits = Set(PersonCatalog.cast)
        return people
    }

    func testTheSamePeopleAreDrawnWithTheSameDetail() {
        for view in PeopleReference.shared.views {
            let people = town(StreetActivity(rawValue: view.level)!)
            people.portraits.remove("oleiro")
            var frames = view.frames[...]
            for i in 0..<240 {
                let a = i < 120 ? Double(i) * 0.02 : 3 + Double(i) * 0.01, reach = i < 60 ? 2.4 : 4.4
                let p = Vec2(view.place[0] + Double(i) * 0.01, view.place[1]), y = Street.physics.heightAt(p.x, p.z)
                func round(_ v: Double) -> Double { (v * 1e7).rounded() / 1e7 }
                let eye = Point3(x: round(p.x - sin(a) * reach), y: round(y + 2.4), z: round(p.z + cos(a) * reach))
                let drawn = people.update(player: p, feetY: y, dt: i == 0 ? 0 : 1 / 60, eye: eye)
                guard let f = frames.first, f.frame == i else { continue }
                frames.removeFirst()
                XCTAssertEqual(drawn.map { [$0.id, $0.level, $0.palette] }, f.seen, "\(view.level) frame \(i)")
                var cargo: [String: Int] = [:]
                for case let b? in drawn.map(\.basket) { cargo["portage-\(b.kind.rawValue)-\(b.level)", default: 0] += 1 }
                XCTAssertEqual(cargo, Dictionary(uniqueKeysWithValues: f.cargo.map { ($0[0].text, $0[1].int) }), "\(view.level) frame \(i)")
            }
            XCTAssert(frames.isEmpty)
        }
    }

    func testWhatIsDrawnStandsWhereThePersonStands() {
        let people = town(), a = Street.complete.market[2].approach, y = Street.physics.heightAt(a.x, a.z)
        for _ in 0..<90 { people.update(player: a, feetY: y, dt: 1 / 60, eye: Point3(x: a.x, y: y + 2, z: a.z + 4)) }
        XCTAssertGreaterThan(people.drawn.count, 20)
        XCTAssertEqual(Set(people.drawn.map(\.id)).count, people.drawn.count)
        for d in people.drawn {
            let r = people.crowd.people[d.id], joints = people.joints(of: d.id)
            XCTAssertEqual(d.figure, PersonCatalog.cast[r.model])
            XCTAssertEqual(joints.count, 31)
            XCTAssert(joints.allSatisfy { m in [m.c0, m.c1, m.c2, m.c3].allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite } })
            near(Double(d.root.c3.x), r.pos.x, 1e-4); near(Double(d.root.c3.y), r.y, 1e-4); near(Double(d.root.c3.z), r.pos.z, 1e-4)
            // The face of the mesh, +z, looks along the heading.
            let ahead = Vec2(Double(d.root.c2.x), Double(d.root.c2.z)), size = hypot(ahead.x, ahead.z)
            near(ahead.x / size, sin(r.heading), 1e-5); near(ahead.z / size, -cos(r.heading), 1e-5)
            if let b = d.basket {
                // At the belly, in front of the person and within reach of the arms.
                let up = Double(b.transform.c3.y) - r.y, out = hypot(Double(b.transform.c3.x) - r.pos.x, Double(b.transform.c3.z) - r.pos.z)
                XCTAssert(up > 0.7 && up < 1.3 && out > 0.15 && out < 0.6, "basket at \(up), \(out)")
            }
        }
        XCTAssertTrue(people.joints(of: -1).isEmpty)
    }

    /// The real movement of the hero, with the same space `GameSimulation` builds.
    func testTheHeroAndThePeopleNeverWalkThroughEachOther() {
        let people = town(), crowd = people.crowd, physics = Street.physics, terrain = Street.village.terrain
        let hero = Walker(), motion = Traversal(), touch = residentRadius + heroRadius
        let walk = PeopleReference.shared.walks[1].stops.map { Vec2($0[0], $0[1]) }
        hero.pos = walk[0]
        motion.reset(hero.pos, floor: physics.heightAt(hero.pos.x, hero.pos.z))
        var next = 1, contacts = 0, travelled = 0.0, closest = Double.infinity
        for i in 0..<(60 * 60) {
            let goal = walk[next % walk.count], dx = goal.x - hero.pos.x, dz = goal.z - hero.pos.z, d = hypot(dx, dz)
            if d < 0.7 { next += 1 }
            // Every fourth ten seconds the hero stands still and people have to go around.
            let still = (i / 600) % 4 == 3
            var drive = Drive()
            if !still { drive.x = dx / max(d, 0.001); drive.z = dz / max(d, 0.001); drive.run = (i / 600) % 2 == 1 }
            var space = TravelSpace { physics.supportAt($0, $1, feetY: $2, grounded: $3) }
            space.move = { p, dx, dz, y, standing in
                crowd.moveHero(physics, p, dx: dx, dz: dz, feetY: y, grounded: standing) { !terrain.inside($0, $1, margin: 60) }
            }
            let before = hero.pos
            motion.update(1 / 60, hero, drive, space)
            travelled += distance(before, hero.pos)
            let y = physics.heightAt(hero.pos.x, hero.pos.z)
            if crowd.brush(hero.pos, vx: motion.vx, vz: motion.vz, feetY: y) != nil { contacts += 1 }
            people.update(player: hero.pos, feetY: y, dt: 1 / 60, eye: Point3(x: hero.pos.x, y: y + 2, z: hero.pos.z + 4))
            for r in crowd.near.prefix(6) { closest = min(closest, distance(r.pos, hero.pos)) }
        }
        XCTAssertGreaterThan(closest, touch - 0.02, "somebody was \(closest) m from the hero")
        XCTAssertGreaterThan(travelled, 40)
        XCTAssertGreaterThan(contacts, 0)
        print("closest \(closest) m, \(contacts) contacts, \(travelled) m walked")
    }

    func testAGreetedPersonStopsAndTurnsToTheHero() throws {
        let people = town(), crowd = people.crowd
        let a = Street.complete.market[2].approach
        crowd.update(player: a, dt: 0)
        let r = try XCTUnwrap(crowd.near.first { $0.walks && $0.partner == nil && $0.station == nil })
        let p = Vec2(r.pos.x + 1.4, r.pos.z), y = r.y
        crowd.update(player: p, dt: 1 / 60)
        XCTAssert(crowd.talkable(p).contains { $0.resident == r.id && $0.label.hasPrefix("Falar · ") })
        XCTAssertNotNil(crowd.greet(r.id))
        let place = r.pos
        for _ in 0..<150 { people.update(player: p, feetY: y, dt: 1 / 60, eye: Point3(x: p.x + 3, y: y + 2, z: p.z)) }
        XCTAssertEqual(r.gesture, .greet)
        XCTAssertLessThan(distance(r.pos, place), 0.2)
        XCTAssertGreaterThan(cos(r.heading - heading(from: r.pos, to: p)), 0.8)
        for _ in 0..<200 { people.update(player: p, feetY: y, dt: 1 / 60, eye: Point3(x: p.x + 3, y: y + 2, z: p.z)) }
        XCTAssertNotEqual(r.gesture, .greet)
        XCTAssertNil(crowd.greet(-1))
    }

    /// Not a limit for a phone: it only shows a change that makes the frame many times dearer.
    func testAFrameOfTheStreetIsCheap() {
        for activity in [StreetActivity.light, .high] {
            let people = town(activity), a = Street.complete.market[2].approach, y = Street.physics.heightAt(a.x, a.z)
            people.update(player: a, feetY: y, dt: 0, eye: Point3(x: a.x, y: y + 2, z: a.z + 4))
            let begin = Date(), frames = 300
            for i in 0..<frames {
                let turn = Double(i) * 0.01
                people.update(player: a, feetY: y, dt: 1 / 60, eye: Point3(x: a.x - sin(turn) * 4, y: y + 2, z: a.z + cos(turn) * 4))
            }
            let ms = Date().timeIntervalSince(begin) * 1000 / Double(frames)
            print("\(activity): \(people.crowd.near.count) near, \(people.drawn.count) drawn, \(ms) ms a frame")
            XCTAssertLessThan(ms, 60)
        }
    }
}
