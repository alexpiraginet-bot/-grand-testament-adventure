import XCTest
@testable import GTACore

/// The run out of recordings. The limits come from those of the Carnegie Mellon files between 3.6 and 5 m/s, ranges within one stride: shoulders against hips
/// 21 to 49 degrees, hips to the side 13 to 27, up and down 7 to 11 cm, the heel 32 to 49 cm behind, trunk 8 to 29 degrees ahead and nodding by 5 to 13.
final class MotionRunTests: XCTestCase {
    private typealias Look = HeroFilmTests.Look
    private typealias Life = MotionWalkTests.Life
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil
    private static let ahead: (Double) -> (Double, Double, Bool) = { _ in (0, 1, true) }

    /// The run that was built out of curves had stiff hips (4 degrees), an elbow that never moved and every step like the one before.
    func testHeRunsAsAPersonWasRecorded() throws {
        let film = try HeroFilmTests.film(HeroWalkTests.men[0], seconds: 12, Self.ahead), life = Life(film, from: 3), run = film.filter { $0.time > 3 }, name = life.text
        if numbers { print("NUMEROS corre jesus", name) }
        XCTAssertGreaterThan(life.strides, 10, name)
        XCTAssertGreaterThan(life.differs, 3, "nenhum passo repete o outro, " + name)
        XCTAssertGreaterThan(life.twist, 14, "ombros contra o quadril, " + name)
        XCTAssertGreaterThan(life.hipRoll, 8, name)
        XCTAssertGreaterThan(life.bob, 5, name)
        XCTAssertLessThan(life.bob, 14, name)
        XCTAssertGreaterThan(life.heel, 28, "calcanhar atrás, " + name)
        for i in 0..<2 {
            XCTAssertGreaterThan(life.arm[i], 25, "braços, " + name)
            XCTAssertGreaterThan(life.elbow[i], 75, "cotovelos em ângulo reto, " + name)
            XCTAssertLessThan(life.elbow[i], 110, name)
            XCTAssertGreaterThan(life.elbowMoves[i], 10, name)
        }
        // Upright: the trunk no more ahead than the most upright of those runners, and the chin level.
        XCTAssertGreaterThan(life.lean, 1, name)
        XCTAssertLessThan(life.lean, 8, name)
        XCTAssertLessThan(life.nod, 9, name)
        XCTAssertLessThan(life.head, 10, name)
        let chin = run.map { m in let d = Look.local(m, Look.joint(m, "HeadTop_End")) - Look.local(m, Look.joint(m, "Head")); return Look.degrees(d.z, d.y) }
        let still = film.filter { $0.time < 0 }.map { m in let d = Look.local(m, Look.joint(m, "HeadTop_End")) - Look.local(m, Look.joint(m, "Head")); return Look.degrees(d.z, d.y) }.last!
        if numbers { print("NUMEROS queixo", chin.min()! - still, chin.max()! - still) }
        XCTAssertLessThan(chin.map { abs($0 - still) }.max()!, 5, "queixo")
        // No hand comes in front of his chest, neither across nor up to the shoulder.
        for (side, sign) in [("Left", -1.0), ("Right", 1)] {
            for m in run {
                let hand = Look.local(m, Look.joint(m, side + "Hand"))
                XCTAssertGreaterThan(hand.x * sign, 0.1, side)
                XCTAssertLessThan(hand.y, Look.joint(m, side + "Arm").y - 0.05, side)
            }
        }
    }

    /// Heavier men, each in another way, and nobody in step with the next one.
    func testTheFourRunEachInHisOwnWay() throws {
        var all: [[HeroFilmTests.Moment]] = []
        for man in HeroWalkTests.men {
            let film = try HeroFilmTests.film(man, seconds: 12, Self.ahead), life = Life(film, from: 3)
            if numbers { print("NUMEROS corre", man.0, life.text) }
            XCTAssertGreaterThan(life.differs, 3, "\(man.0) \(life.text)")
            XCTAssertGreaterThan(life.heel, 25, "\(man.0) \(life.text)")
            XCTAssertLessThan(life.lean, 15, "\(man.0) \(life.text)")
            all.append(film.filter { $0.time > 4 })
        }
        for i in all.indices {
            for j in all.indices where j > i {
                let same = zip(all[i], all[j]).filter { $0.stands == $1.stands }.count
                XCTAssertLessThan(Double(same) / Double(all[i].count), 0.8, "\(i) e \(j) em passo igual")
            }
        }
    }

    /// The elbow goes back behind him, but not up to the shoulder, as it did in some of the recordings (82 to 91 degrees).
    func testNoElbowFliesUpBehind() throws {
        for man in HeroWalkTests.men {
            for v in [0.6, 1.0] {
                let run = try HeroFilmTests.film(man, seconds: 14) { _ in (0, v, true) }.filter { $0.time > 0 }
                for side in ["Left", "Right"] {
                    let behind = run.map { m in let d = Look.local(m, Look.joint(m, side + "ForeArm")) - Look.local(m, Look.joint(m, side + "Arm")); return Look.degrees(-d.z, -d.y) }
                    if numbers { print("NUMEROS cotovelo atrás \(man.0) \(v) \(side): \(behind.min()!) a \(behind.max()!)") }
                    XCTAssertLessThan(behind.max()!, 62, "\(man.0) \(v) \(side)")
                }
            }
        }
    }

    /// Whoever lets go of the stick at full speed catches himself with a few real steps, and then he stands.
    func testHeStopsInAFewSteps() throws {
        for release in [3.0, 3.1, 3.2, 3.3] {
            let film = try HeroFilmTests.film(HeroWalkTests.men[0], seconds: 6) { $0 < release ? (0, 1, true) : (0, 0, false) }, stop = film.filter { $0.time >= release }
            let still = try XCTUnwrap(stop.first { $0.speed < 0.06 }), brakes = stop.filter { $0.time <= still.time }
            var strikes = 0
            for i in 0..<2 { strikes += zip(brakes, brakes.dropFirst()).filter { !$0.stands[i] && $1.stands[i] }.count }
            if numbers { print("NUMEROS para em \(still.time - release) s com \(strikes) passos, \(hypot(still.place.x - brakes[0].place.x, still.place.z - brakes[0].place.z)) m") }
            XCTAssertGreaterThan(strikes, 2)
            XCTAssertLessThan(strikes, 6)
        }
    }

    /// When he has stopped he lets his arms down to his sides. They do not stay off the body as they were in the run.
    func testTheArmsComeDownWhenHeStops() throws {
        for man in HeroWalkTests.men {
            let film = try HeroFilmTests.film(man, seconds: 6) { $0 < 3 ? (0, 1, true) : (0, 0, false) }
            let stands = try XCTUnwrap(film.first { $0.time > 3 && $0.speed < 0.06 }).time
            // Hanging: the elbow is nearly straight.
            for (i, (side, sign)) in [("Left", -1.0), ("Right", 1)].enumerated() {
                let hangs: [(still: Bool, out: Double)] = film.filter { $0.time > 3 }.compactMap { m in
                    let a = Look.local(m, Look.joint(m, side + "Arm")), b = Look.local(m, Look.joint(m, side + "ForeArm")), c = Look.local(m, Look.joint(m, side + "Hand"))
                    return (b - a).unit.dot((c - b).unit) > 0.77 ? (m.time > stands + 0.4, Look.degrees((c.x - a.x) * sign, hypot(c.y - a.y, c.z - a.z))) : nil
                }
                if numbers { print("NUMEROS braço ao lado \(man.0) \(side): \(hangs.map(\.out).max() ?? 0), de pé \(hangs.filter(\.still).map(\.out).max() ?? 0) em \(hangs.count) quadros") }
                XCTAssertGreaterThan(hangs.count, 10)
                XCTAssertLessThan(hangs.map(\.out).max() ?? 90, 25, "\(man.0) \(side)")
                XCTAssertLessThan(hangs.filter(\.still).map(\.out).max() ?? 90, 18, "\(man.0) \(side)")
            }
        }
    }

    /// A runner is carried by one foot after the other, and none of them slides. The skin of the heel hangs in part on the shin, which draws it along by some
    /// millimetres while the foot stands still.
    func testNoFootOfARunnerSlides() throws {
        for man in HeroWalkTests.men {
            for (name, stick) in [("corre", Self.ahead), ("curvas", { t in (0.6 * sin(t * 0.8), 0.8, true) })] as [(String, (Double) -> (Double, Double, Bool))] {
                let body = try HeroWalkTests.body(man.0, man.1, man.2), walker = Walker(), motion = Traversal(), space = TravelSpace { _, _, _, _ in 0 }
                motion.reset(walker.pos, floor: 0)
                var s = HeroPoseState(), slid = [0.0, 0.0], skin = [0.0, 0.0], held = [(SoleVertex, Triple, Triple)?](repeating: nil, count: 2), worst = 0.0, thick = 0.0, sum = 0.0, steps = 0.0
                func foot(_ v: SoleVertex, _ isLeft: Bool) -> Triple {
                    let bones = [body.rig[isLeft ? "LeftFoot" : "RightFoot"]!, body.rig[isLeft ? "LeftToeBase" : "RightToeBase"]!], parts = v.parts.filter { p in bones.contains { $0 === p.joint } }
                    return parts.reduce(Triple()) { $0 + $1.joint.world.point($1.point) * $1.weight } * (1 / parts.reduce(0) { $0 + $1.weight })
                }
                for f in 0..<540 {
                    let (x, y, run) = f < 60 ? (0, 0, false) : stick(Double(f - 60) / 60)
                    var d = Drive(x: x, z: -y, run: run)
                    d.hasWeight = true
                    motion.update(1.0 / 60, walker, d, space)
                    (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
                    s.motion = motion.pose
                    s.motion.speed = hypot(motion.vx, motion.vz)
                    body.update(1.0 / 60, s)
                    body.rig.root.refresh()
                    for (i, leg) in body.feet!.legs.enumerated() {
                        if leg.isStance {
                            if let (v, p, q) = held[i] {
                                let now = foot(v, leg.isLeft)
                                slid[i] += hypot(now.x - q.x, now.z - q.z)
                                skin[i] += hypot(v.place.x - p.x, v.place.z - p.z)
                            }
                            let low = leg.fine.min { $0.place.y < $1.place.y }!
                            held[i] = (low, low.place, foot(low, leg.isLeft))
                        } else {
                            if held[i] != nil, f > 180 { (worst, thick, sum, steps) = (max(worst, slid[i]), max(thick, skin[i]), sum + slid[i], steps + 1) }
                            (held[i], slid[i], skin[i]) = (nil, 0, 0)
                        }
                    }
                }
                if numbers { print("NUMEROS corre \(man.0) \(name) desliza \(worst) no pior passo, com a pele \(thick), \(sum / max(1, steps)) na média de \(Int(steps))") }
                XCTAssertGreaterThan(steps, 15)
                XCTAssertLessThan(sum / max(1, steps), 0.002, "\(man.0) \(name)")
                XCTAssertLessThan(worst, 0.005, "\(man.0) \(name)")
                XCTAssertLessThan(thick, 0.025, "\(man.0) \(name), com a pele")
            }
        }
    }

    /// What the recordings give way to carry him at the speeds of the game. Those people ran at 4.2 m/s and jogged at 3.4.
    func testHowFarTheRunIsBent() throws {
        let library = try XCTUnwrap(try Walks.library.get().motions)
        for m in [Manner.upright, .heavy, .common, .hurried, .cheerful] {
            for v in [3, 3.6, 4.4, Motion.runSpeed, 5.2] {
                var w = try XCTUnwrap(MotionWalk(library, m.recordings, seed: 3)), rate = 0.0, reach = 0.0
                w.begin(left: true, done: 0, speed: v, leg: 0.87)
                for i in 0..<900 {
                    _ = w.seek(1 / 60, speed: v, turning: 0, leg: 0.87)
                    w.advance(1 / 60, speed: v, strideRate: MotionWalk.cadence(v, leg: 0.87), leg: 0.87)
                    if i >= 300 { rate += w.rate / 600; reach += w.reach / 600 }
                }
                if numbers { print("NUMEROS corre \(m) \(v): tempo \(String(format: "%.2f", rate)) passo \(String(format: "%.2f", reach)) \(w.take)") }
                XCTAssertEqual(rate, 1, accuracy: 0.2, "\(m) a \(v): tempo")
                XCTAssertEqual(reach, 1, accuracy: 0.15, "\(m) a \(v): passo")
            }
        }
    }
}
