// The bread that he shares in the open street: it comes out of his mantle, every piece is in somebody's hand, and those who come for it
// stand before him with room between them.
import Foundation
import XCTest
@testable import GTACore

final class BreadInTheStreetTests: XCTestCase {
    private static let places = [(Vec2(-12, 325), Double.pi), (Vec2(10, 40), 3.0), (Vec2(-3.6, 77), 3.01), (Vec2(-3.6, 60), 3.01), (Vec2(10, 55), 3.0)]

    /// He stands there with one loaf in the bag, and somebody is near. They walk with the recorded steps, as on the phone.
    private func player(_ at: Vec2, _ heading: Double, after seconds: Double) throws -> WayPlayer {
        let p = try WayPlayer(at: at, heading: heading, missions: MissionPlayer.book()), g = p.g
        g.yaw = heading
        g.people!.crowd.hasMass = true
        g.life.bag.bread = 1
        p.run(seconds)
        XCTAssertTrue(p.run(30) { g.gestures.refusal(.breakBread) == nil }, "\(at): nobody is near")
        return p
    }
    /// Where the loaf lies in his mantle: under the palm of the hand that goes there.
    private static let fold = CarePose.fold - Triple(0.1, 0, 0)
    private func place(_ m: Mat4) -> Triple { Triple(Double(m.c3.x), Double(m.c3.y), Double(m.c3.z)) }

    /// Nobody holds bread in the air: each piece touches the closed right hand of the one who took it, until he has eaten it.
    func testEveryPieceIsInAHand() throws {
        for (at, h) in Self.places.prefix(3) {
            let p = try player(at, h, after: 1), g = p.g, people = g.people!
            var seen = 0, far = 0.0, had: Set<Int> = []
            p.each = {
                let hands = people.circle.guests.filter { $0.bread > 0 }.compactMap { a in people.fist(of: a.r.id).map { (a.r.id, $0) } }
                XCTAssertEqual(people.drawn.filter { $0.bread != nil }.count, hands.count)
                for (id, fist) in hands {
                    guard let piece = people.drawn.first(where: { $0.id == id })?.bread else { XCTFail("\(at): \(id) has none"); continue }
                    seen += 1
                    // The nearest edge of the bread, from the middle of the closed hand.
                    let grip = self.place(fist), points = [Float3(0, 0.01, 0), Float3(0.04, 0.01, 0), Float3(0.09, 0.01, 0), Float3(0, 0.01, 0.06), Float3(0, 0.01, -0.06)]
                    far = max(far, points.map { q in let w = piece.point(q); return (Triple(Double(w.x), Double(w.y), Double(w.z)) - grip).length }.min()!)
                }
                for a in people.circle.guests where a.bread > 0 { had.insert(a.r.id) }
            }
            p.run(0.2, gesture: .breakBread)
            XCTAssertTrue(p.run(40) { !g.gestures.isActive }, "\(at)")
            XCTAssertGreaterThan(seen, 60, "\(at)")
            XCTAssertLessThan(far, 0.05, "\(at): a piece is in nobody's hand")
            XCTAssertTrue(p.run(60) { people.circle.guests.allSatisfy { $0.bread == 0 } }, "\(at): they eat it")
            XCTAssertGreaterThanOrEqual(had.count, 2, "\(at)")
            for id in had { XCTAssertEqual(people.crowd.people[id].piece, 0, "\(at): \(id) keeps it in his hand for ever") }
        }
    }

    /// Whoever stands between the camera and him is taken out of the picture, and his bread with him: it used to hang there alone.
    func testTheBreadOfSomebodyWhoIsNotSeenIsNotSeenEither() throws {
        let p = try player(Vec2(-12, 325), .pi, after: 1), g = p.g, people = g.people!
        p.run(0.2, gesture: .breakBread)
        XCTAssertTrue(p.run(30) { people.circle.guests.contains { $0.bread > 0 } })
        let a = try XCTUnwrap(people.circle.guests.first { $0.bread > 0 }), way = heading(from: a.r.pos, to: g.hero.pos)
        let eye = Point3(x: a.r.pos.x - sin(way) * 0.7, y: a.r.y + 1.7, z: a.r.pos.z + cos(way) * 0.7)
        let shown = people.drawn.clear(of: CameraPose(eye: eye, target: Point3(g.hero.pos, y: g.motion.y + 1.4), fov: 52), passes: true)
        let own = try XCTUnwrap(shown.first { $0.id == a.r.id })
        XCTAssertLessThan(own.fade, 0.4)
        // The painter leaves out what is in the hands of whoever is hardly there, so the bread has to be his.
        XCTAssertNotNil(own.bread)
        XCTAssertLessThanOrEqual(g.breadInHands.count, 2, "only what he himself holds is drawn without a person")
    }

    /// He gives it out of his hand into another one.
    func testItGoesFromHandToHand() throws {
        let p = try player(Vec2(-12, 325), .pi, after: 1), g = p.g, people = g.people!
        guard g.body != nil else { throw XCTSkip("the private hero was not imported") }
        var before: [Int: Double] = [:], gaps: [Double] = []
        p.each = {
            for a in people.circle.guests {
                if a.bread > 0, before[a.r.id] ?? 0 == 0, let fist = people.fist(of: a.r.id) { gaps.append((self.place(fist) - Triple(g.offered)).length) }
                before[a.r.id] = a.bread
            }
        }
        p.run(0.2, gesture: .breakBread)
        XCTAssertTrue(p.run(40) { !g.gestures.isActive })
        XCTAssertGreaterThanOrEqual(gaps.count, 3)
        for gap in gaps { XCTAssertLessThan(gap, 0.13, "his hand is not there when the bread changes over") }
    }

    /// The loaf is first seen where his hand is in the fold of his mantle, and it goes back there: it is nowhere at once.
    func testTheLoafComesOutOfHisMantle() throws {
        for walksOff in [false, true] {
            let p = try player(Vec2(-3.6, 60), 3.01, after: 1), g = p.g
            guard g.body != nil else { throw XCTSkip("the private hero was not imported") }
            var path: [Triple] = [], last: Triple?, jump = 0.0
            p.each = {
                guard g.gestures.act == .breakBread, let m = g.breadInHands.first, g.gestures.loafInHands != nil else { last = nil; return }
                // In his own frame: to his right, up, and to his back.
                let at = Triple(Double(m.c3.x) - g.hero.pos.x, Double(m.c3.y) - g.motion.y, Double(m.c3.z) - g.hero.pos.z), c = cos(g.hero.heading), s = sin(g.hero.heading)
                let own = Triple(at.x * c + at.z * s, at.y, at.z * c - at.x * s)
                if let last { jump = max(jump, (own - last).length) }
                path.append(own)
                last = own
            }
            p.run(3.2, gesture: .breakBread)
            XCTAssertGreaterThan(path.count, 20)
            if walksOff { p.run(1.6, stick: Vec2(0, 1)) } else { g.gestures.stop(); p.run(2.5) }
            XCTAssertFalse(g.gestures.isActive, "walks off: \(walksOff)")
            for (name, at) in [("comes", path.first), ("goes", path.last)] {
                let at = try XCTUnwrap(at)
                XCTAssertLessThan((at - Self.fold).length, 0.16, "it \(name) at \(at), walks off: \(walksOff)")
            }
            XCTAssertLessThan(jump, 0.12, "walks off: \(walksOff)")
            XCTAssertEqual(g.life.bag.bread, 1, "nobody had a piece yet")
        }
    }

    /// The same in the mission of the five loaves.
    func testTheLoafComesOutOfHisMantleInTheMission() throws {
        let p = try MissionPlayer("mc-paes", step: 7, region: true, isAlone: true), g = p.g
        guard g.body != nil else { throw XCTSkip("the private hero was not imported") }
        XCTAssertEqual(p.play.step.id, "partir")
        p.press("Partir os pães")
        func own() -> Triple? {
            g.breadInHands.first.map { m in
                let at = Triple(Double(m.c3.x) - g.hero.pos.x, Double(m.c3.y) - g.motion.y, Double(m.c3.z) - g.hero.pos.z), c = cos(g.hero.heading), s = sin(g.hero.heading)
                return Triple(at.x * c + at.z * s, at.y, at.z * c - at.x * s)
            }
        }
        XCTAssertTrue(p.run(6) { own() != nil }, p.where)
        XCTAssertLessThan((try XCTUnwrap(own()) - Self.fold).length, 0.16)
        var last = own(), at = last, jump = 0.0
        XCTAssertTrue(p.run(12) {
            at = own() ?? at
            if let a = last, let b = own() { jump = max(jump, (a - b).length) }
            last = own()
            return last == nil
        }, p.where)
        XCTAssertLessThan((try XCTUnwrap(at) - Self.fold).length, 0.16)
        XCTAssertLessThan(jump, 0.12)
    }

    /// Whenever he does it: they stand before him with room between them, nobody stays on the way, and everybody gets a piece.
    func testNobodyCrowdsHim() throws {
        for (at, h) in Self.places {
            for warm in [1.0, 7.5, 20] {
                let p = try player(at, h, after: warm), g = p.g, circle = g.people!.circle, name = "\(at), \(warm) s"
                var close = 9.0, pair = 9.0, late = 0.0
                p.each = {
                    guard g.gestures.loaf.isOpen else { return }
                    let list = circle.of(.bread)
                    for a in list {
                        if a.phase == .staying, a.age > 0.5 { close = min(close, distance(a.r.pos, g.hero.pos)) }
                        if a.phase == .coming { late = max(late, a.age) }
                        for b in list where b.r.id > a.r.id && (a.phase == .staying || b.phase == .staying) { pair = min(pair, distance(a.r.pos, b.r.pos)) }
                    }
                }
                p.run(0.2, gesture: .breakBread)
                let n = g.gestures.loaf.takers.count
                XCTAssertGreaterThan(n, 0, name)
                XCTAssertTrue(p.run(32) { !g.gestures.isActive }, name)
                XCTAssertEqual(g.gestures.loaf.served.count, n, name)
                XCTAssertEqual(g.life.bag.bread, 0, name)
                XCTAssertGreaterThan(close, 0.85, "\(name): somebody stands in his hands")
                XCTAssertGreaterThan(pair, 0.55, "\(name): two stand in each other")
                XCTAssertLessThan(late, 11, "\(name): somebody does not come up to him")
            }
        }
    }

    /// Neither a head nor a post stands across the picture while he shares it.
    func testThePictureIsFreeWhileHeSharesIt() throws {
        for (at, h) in [(Vec2(10, 40), 3.0), (Vec2(-3.6, 60), 3.01), (Vec2(-12, 325), Double.pi)] {
            let p = try player(at, h, after: 1), g = p.g, crowd = g.people!.crowd
            var all = 0, heads = 0, posts = 0
            p.each = {
                guard g.gestures.loaf.isOpen, g.gestures.loaf.progress > 0.5 else { return }
                let c = g.camera(portrait: false, aspect: 1.78), eye = Vec2(c.eye.x, c.eye.z), f = heading(from: eye, to: g.hero.pos), reach = distance(eye, g.hero.pos)
                func seen(_ q: Vec2) -> (ahead: Double, across: Double) { let x = q.x - eye.x, z = q.z - eye.z; return (x * sin(f) - z * cos(f), x * cos(f) + z * sin(f)) }
                all += 1
                if crowd.near.prefix(20).contains(where: { let s = seen($0.pos); return s.ahead > 0.1 && s.ahead < reach - 0.3 && abs(s.across) < 0.35 }) { heads += 1 }
                if g.world.physics.poles(near: eye).contains(where: { let s = seen(Vec2($0.x, $0.z)); return s.ahead > 0.1 && s.ahead < reach && abs(s.across) < 0.3 && $0.top > c.eye.y - 0.5 }) { posts += 1 }
            }
            p.run(0.2, gesture: .breakBread)
            XCTAssertTrue(p.run(32) { !g.gestures.isActive }, "\(at)")
            XCTAssertGreaterThan(all, 60)
            XCTAssertLessThan(Double(heads), Double(all) * 0.2, "\(at): somebody stands before the camera")
            XCTAssertLessThan(Double(posts), Double(all) * 0.1, "\(at): a post stands before the camera")
        }
    }
}
