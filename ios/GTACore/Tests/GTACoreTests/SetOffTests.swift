import XCTest
@testable import GTACore

/// Setting off, stopping, going round a corner and turning on the spot: his body as the stick moves him, with the mass that he has in the game.
final class SetOffTests: XCTestCase {
    struct Picture {
        var t = 0.0, speed = 0.0, heading = 0.0, kind = MotionChoice.Kind.walk
        /// The hips against the point where he is, to his left and ahead, and their height.
        var aside = 0.0, ahead = 0.0, high = 0.0
        /// Degrees: how far the back leans ahead, and where hips, chest and head point against his heading, to the right.
        var lean = 0.0, hips = 0.0, chest = 0.0, head = 0.0
        /// Degrees that each upper arm is ahead of him.
        var arms = [0.0, 0.0], down = [true, true], slip = [0.0, 0.0]
        /// Where the ankles are from the point under him: to the left, ahead and up.
        var ankles = [Triple(), Triple()]
        /// Metres that the lowest point of each sole is above the ground, radians that a foot on the ground turned to the left, and metres that all of it slid:
        /// what turns over its ball has a point that stays.
        var air = [0.0, 0.0], pivot = [0.0, 0.0], slide = [0.0, 0.0]
        /// Degrees that the back leans to the right.
        var tilt = 0.0
        /// Metres a second squared of the worst joint.
        var jerk = 0.0, who = ""
    }

    /// `stick` gives the direction, the speed that it asks for and whether he runs.
    static func film(_ body: HeroBody, seconds: Double, state s: inout HeroPoseState, knows: Bool = true, runs: Bool = false, each: ((Picture) -> Void)? = nil, _ stick: (Double) -> (x: Double, z: Double, speed: Double)) -> [Picture] {
        let rig = body.rig, legs = body.feet!.legs, weight = Weight(), h = 1.0 / 60
        var out: [Picture] = [], vx = sin(s.heading) * s.motion.speed, vz = -cos(s.heading) * s.motion.speed, spin = 0.0
        var held = [(SoleVertex, Triple)?](repeating: nil, count: 2), last: [Triple]?, step: [Triple]?, soles = [[Triple]](repeating: [], count: 2), sense = [0.0, 0.0]
        let watched = rig.joints.indices.filter { i in HeroWalkTests.watched.contains { rig.joints[i].name.hasSuffix($0) } }
        for i in 0..<Int(seconds * 60) {
            let k = stick(Double(i) * h), moving = k.speed > 0
            (vx, vz) = weight.step(vx, vz, to: k.x * k.speed, k.z * k.speed, heading: s.heading, runs: runs, h)
            let speed = hypot(vx, vz), share = 0.7 * smoothstep(speed, 0.6, 3)
            let goal = moving ? atan2(mix(k.x, speed > 0 ? vx / speed : k.x, share), -mix(k.z, speed > 0 ? vz / speed : k.z, share)) : nil
            (s.heading, spin) = weight.turn(s.heading, spin, towards: goal, speed: speed, h)
            s.motion.speed = speed
            if knows { (s.motion.aim, s.motion.goal) = (moving ? k.speed : 0, goal) }
            s.position.x += vx * h
            s.position.z += vz * h
            body.update(h, s)
            rig.root.refresh()
            let place = Triple(s.position), away = Rotation3(yaw: -s.heading).inverse
            func local(_ j: Joint) -> Triple { away.turning(j.world.position - place) }
            func points(_ a: String, _ b: String) -> Double { let d = local(rig[b]!) - local(rig[a]!); return atan2(d.z, d.x) * 180 / .pi }
            var p = Picture(t: Double(i) * h, speed: speed, heading: s.heading, kind: body.gait!.walk.kind)
            let hips = local(rig["Hips"]!), neck = local(rig["Neck"]!)
            (p.aside, p.ahead, p.high) = (-hips.x, -hips.z, hips.y)
            p.lean = atan2(-(neck.z - hips.z), neck.y - hips.y) * 180 / .pi
            p.tilt = atan2(neck.x - hips.x, neck.y - hips.y) * 180 / .pi
            (p.hips, p.chest) = (points("LeftUpLeg", "RightUpLeg"), points("LeftArm", "RightArm"))
            let eyes = away * rig["Head"]!.world.turn * Self.straight(body).inverse, front = eyes.turning(.ahead)
            p.head = atan2(front.x, -front.z) * 180 / .pi
            for (n, side) in ["Left", "Right"].enumerated() {
                let a = local(rig[side + "ForeArm"]!) - local(rig[side + "Arm"]!)
                let ankle = local(rig[side + "Foot"]!)
                p.ankles[n] = Triple(-ankle.x, ankle.y, -ankle.z)
                p.arms[n] = atan2(-a.z, -a.y) * 180 / .pi
                let low = legs[n].fine.min { $0.place.y < $1.place.y }!
                p.down[n] = legs[n].isStance
                p.air[n] = low.place.y
                if p.down[n], let (v, was) = held[n], out.last?.down[n] == true { p.slip[n] = hypot(v.place.x - was.x, v.place.z - was.z) }
                held[n] = (low, low.place)
                let now = legs[n].fine.map(\.place), toward = legs[n].toward * .pi / 180
                if p.down[n], out.last?.down[n] == true {
                    p.pivot[n] = turnBetween(sense[n], toward)
                    p.slide[n] = zip(now, soles[n]).filter { $0.0.y < p.air[n] + 0.015 && $0.1.y < out.last!.air[n] + 0.015 }.map { hypot($0.x - $1.x, $0.z - $1.z) }.min() ?? 0
                }
                (soles[n], sense[n]) = (now, toward)
            }
            // In the world, where a turn of the whole body counts as well.
            let now = watched.map { rig.joints[$0].world.position }
            if let last {
                let steps = zip(now, last).map { ($0 - $1) * 60 }
                if let step { for (n, (a, b)) in zip(steps, step).enumerated() where (a - b).length * 60 > p.jerk { p.jerk = (a - b).length * 60; p.who = rig.joints[watched[n]].name } }
                step = steps
            }
            last = now
            out.append(p)
            each?(p)
        }
        return out
    }
    /// The turn of the head in the world when he only stands and looks ahead.
    private static var rests: [ObjectIdentifier: Rotation3] = [:]
    private static func straight(_ body: HeroBody) -> Rotation3 { rests[ObjectIdentifier(body)] ?? Rotation3() }

    static func standing(_ man: (String, Manner, Bearing) = HeroWalkTests.men[0], seconds: Double = 1) throws -> (HeroBody, HeroPoseState) {
        let body = try HeroWalkTests.body(man.0, man.1, man.2), s = HeroPoseState()
        body.update(1 / 60, s)
        body.rig.root.refresh()
        rests[ObjectIdentifier(body)] = body.rig["Head"]!.world.turn
        for _ in 0..<Int(seconds * 60) { body.update(1 / 60, s) }
        return (body, s)
    }

    static func table(_ name: String, _ film: [Picture], every n: Int = 4) {
        for (i, p) in film.enumerated() where i % n == 0 {
            func f(_ v: Double, _ d: Int = 0) -> String { String(format: "%6.\(d)f", v) }
            let worst = film[i..<min(film.count, i + n)].max { $0.jerk < $1.jerk }!
            print("NUMEROS \(name)", String(format: "%.2f", p.t), "\(p.kind)".padding(toLength: 6, withPad: " ", startingAt: 0), f(p.speed, 2), "rumo", f(p.heading * 180 / .pi), "anca", f(p.aside * 100, 1), f(p.ahead * 100, 1), f(p.high * 100, 1),
                  "inclina", f(p.lean, 1), "gira", f(p.hips), f(p.chest), f(p.head), "bracos", f(p.arms[0]), f(p.arms[1]), p.down[0] ? "E" : ".", p.down[1] ? "D" : ".", "pes", p.ankles.map { f($0.x * 100) + f($0.z * 100) }.joined(), "tranco", f(worst.jerk), worst.who)
        }
    }

    // MARK: Corners

    struct Corner { let angle, pace: Double, k: Int, film: [Picture], still: Picture }

    /// He walks ahead, and in one of eight moments of his stride the stick goes over to `angle` degrees to the right.
    static func corner(_ angle: Double, _ pace: Double, _ k: Int, _ man: (String, Manner, Bearing) = HeroWalkTests.men[0], seconds: Double = 1.5, each: ((HeroBody, Picture) -> Void)? = nil) throws -> Corner {
        var (body, s) = try standing(man, seconds: 0.1)
        let still = film(body, seconds: 0.02, state: &s) { _ in (0, 0, 0) }[0], runs = pace > 2.5, a = angle * .pi / 180
        _ = film(body, seconds: (runs ? 2.5 : 1.4) + 0.14 * Double(k), state: &s, runs: runs) { _ in (0, -1, pace) }
        return Corner(angle: angle, pace: pace, k: k, film: film(body, seconds: seconds, state: &s, runs: runs, each: { each?(body, $0) }) { _ in (sin(a), -cos(a), pace) }, still: still)
    }
    static func corners(_ angles: [Double], _ paces: [Double], _ phases: [Int]) throws -> [Corner] {
        try angles.flatMap { a in try paces.flatMap { p in try phases.map { try corner(a, p, $0) } } }
    }
    private static let walked = Result { try corners([45, -45, 90, -90, 135, -135, 180, -180], [1.45, 1.9], [0, 3, 5, 7]) }
    private static let run = Result { try corners([45, -45, 90, -90, 180, -180], [4.6], [0, 3, 5]) }

    /// Whoever walks has always one foot on the ground, also in the sharpest corner, and it neither slides nor draws him down on his knee.
    func testWhoeverWalksRoundACornerNeverLeavesTheGround() throws {
        for c in try Self.walked.get() {
            let name = "\(c.angle) at \(c.pace), \(c.k)"
            XCTAssertEqual(c.film.filter { !$0.down[0] && !$0.down[1] }.count, 0, "pictures without a foot that carries, " + name)
            XCTAssertEqual(c.film.filter { min($0.air[0], $0.air[1]) > 0.012 }.count, 0, "pictures with both soles in the air, " + name)
            XCTAssertLessThan(c.film.flatMap(\.slide).max()!, 0.010, "slide in a picture, " + name)
            XCTAssertGreaterThan(c.film.map(\.high).min()!, 0.80, "height of the hips, " + name)
            XCTAssertLessThan(c.film.map(\.jerk).max()!, 440, "jerk, " + name)
        }
    }
    /// And not only he.
    func testTheOthersNeitherLeaveTheGroundInACorner() throws {
        for (i, man) in HeroWalkTests.men.enumerated().dropFirst() {
            for angle in [90.0, -135] {
                let c = try Self.corner(angle, 1.45, 2 * i, man)
                XCTAssertEqual(c.film.filter { !$0.down[0] && !$0.down[1] }.count, 0, "\(man.0), \(angle)")
                XCTAssertEqual(c.film.filter { min($0.air[0], $0.air[1]) > 0.012 }.count, 0, "\(man.0), \(angle)")
            }
        }
    }

    /// He is upright and in command, whatever the stick does: 3 degrees at a walk and 5 in the run is all that he leans.
    func testHeStaysUprightInACorner() throws {
        for (list, held, most) in [(try Self.walked.get(), 3.0, 3.5), (try Self.run.get(), 5.0, 5.0)] {
            for c in list {
                let ahead = c.film.map { $0.lean - c.still.lean }, side = c.film.map { $0.tilt - c.still.tilt }, name = "\(c.angle) at \(c.pace), \(c.k)"
                XCTAssertLessThan(ahead.map(abs).max()!, held + 0.05, "forward, " + name)
                // To the side his trunk also sways with every step, as it does straight ahead. What he keeps for a third of a second is a lean.
                XCTAssertLessThan(side.map(abs).max()!, most, "to the side, " + name)
                for i in 0..<side.count - 20 { XCTAssertLessThan(abs(side[i..<i + 20].reduce(0, +) / 20), held, "held to the side, " + name) }
            }
        }
    }

    /// Seconds until eyes, chest and hips have done a third of the turn.
    private func order(_ film: [Picture], _ angle: Double) -> (eyes: Double, chest: Double, hips: Double) {
        func when(_ part: (Picture) -> Double) -> Double {
            film.first { let turned = $0.heading * 180 / .pi + part($0) - film[0].heading * 180 / .pi - part(film[0]); return turned * (angle < 0 ? -1 : 1) > abs(angle) / 3 }?.t ?? 9
        }
        return (when(\.head), when(\.chest), when(\.hips))
    }
    /// The turn is led by the eyes, then comes the chest, then the hips. Walking, chest and hips also turn against each other with every step,
    /// so the order shows in the mean of the moments of a stride and not in each of them.
    func testTheEyesGoFirstAndTheHipsLast() throws {
        for angle in [90.0, -90, 180, -180] {
            var (body, s) = try Self.standing(seconds: 0.5)
            let a = angle * .pi / 180, turn = Self.film(body, seconds: 1.4, state: &s) { _ in (sin(a), -cos(a), 0.01) }
            var all = [("on the spot", [order(turn, angle)])]
            if abs(angle) == 90 { all.append(("walking", try (0..<8).map { order(try Self.corner(angle, 1.45, $0).film, angle) })) }
            for (name, times) in all {
                let n = Double(times.count), eyes = times.map(\.eyes).reduce(0, +) / n, chest = times.map(\.chest).reduce(0, +) / n, hips = times.map(\.hips).reduce(0, +) / n
                if asks["NUMEROS"] != nil { print("NUMEROS ordem", angle, name, String(format: "%.3f %.3f %.3f", eyes, chest, hips), times.map { String(format: "%.2f/%.2f/%.2f", $0.eyes, $0.chest, $0.hips) }) }
                XCTAssertLessThan(eyes, chest - 0.03, "eyes before the chest, \(angle) \(name)")
                XCTAssertLessThan(chest, hips - 0.015, "chest before the hips, \(angle) \(name)")
                XCTAssertLessThan(hips, 1, "and he does turn, \(angle) \(name)")
            }
        }
    }

    /// Whoever lands from a jump at a run goes on running with the first step, and does not set off as from standing.
    func testHeRunsOnWhereHeLands() throws {
        for pace in [1.45, 4.6] {
            let (body, start) = try Self.standing(seconds: 0.1)
            var s = start
            func go(_ seconds: Double, air: Double) {
                for _ in 0..<Int(seconds * 60) {
                    (s.motion.speed, s.motion.air) = (pace, air)
                    s.position.z -= pace / 60
                    body.update(1 / 60, s)
                }
            }
            go(1.5, air: 0)
            go(0.6, air: 1)
            for i in 1...20 {
                go(1.0 / 60, air: max(0, 1 - Double(i) * 0.16))
                let walk = body.gait!.walk
                XCTAssertFalse(walk.kind.isWhole, "\(pace), picture \(i): \(walk.kind)")
                XCTAssertEqual(walk.kind.isRun, pace > 2, "\(pace), picture \(i): \(walk.kind)")
            }
        }
    }

    // MARK: On the spot

    /// He turns with small steps under his body: one foot stands as still as a stone while the other one goes round, and both never turn on their soles.
    func testHeTurnsOnTheSpotWithSmallSteps() throws {
        for (angle, steps) in [(45.0, 2...3), (-45, 2...3), (90, 2...4), (-90, 2...4), (180, 4...6), (-180, 4...6)] {
            var (body, s) = try Self.standing(seconds: 0.5)
            let a = angle * .pi / 180
            var toward: [[Double]] = [], gone = 0.0
            let from = s.position, film = Self.film(body, seconds: 2, state: &s, each: { _ in toward.append(body.feet!.legs.map(\.toward)) }) { _ in (sin(a), -cos(a), 0.01) }
            gone = hypot(s.position.x - from.x, s.position.z - from.z)
            XCTAssertLessThan(gone, 0.03)
            XCTAssertEqual(film.filter { !$0.down[0] && !$0.down[1] }.count, 0, "\(angle): both feet up")
            XCTAssertLessThan(film.flatMap(\.slide).max()!, 0.002, "\(angle): slide")
            XCTAssertLessThan(film.flatMap { $0.pivot.map(abs) }.max()! * 180 / .pi, 0.5, "\(angle): degrees that a foot turned on its sole in a picture")
            let lifts = (0..<2).map { n in zip(film, film.dropFirst()).filter { $0.down[n] && !$1.down[n] }.count }
            XCTAssertTrue(steps.contains(lifts[0] + lifts[1]), "\(angle): \(lifts) steps")
            // No foot turns farther than he wants to look and has to come back.
            if abs(angle) < 180 { XCTAssertLessThan(toward.flatMap { $0 }.map { -$0 * (angle < 0 ? -1 : 1) - abs(angle) }.max()!, 0.5, "\(angle): degrees past where he looks") }
            // The feet stay under him and come to rest side by side, where he looks.
            XCTAssertLessThan(film.flatMap(\.ankles).map { hypot($0.x, $0.z) }.max()!, 0.17, "\(angle)")
            for foot in toward.last! { XCTAssertEqual(abs(foot), abs(angle), accuracy: 6, "\(angle)") }
            // The weight goes over the one that stays.
            let least = film.filter { $0.down[0] != $0.down[1] }.map { $0.down[0] ? $0.aside : -$0.aside }
            XCTAssertGreaterThan(least.max()!, 0.015, "\(angle)")
            XCTAssertLessThan(film.map(\.jerk).max()!, 160, "\(angle): jerk")
        }
    }
}

// MARK: Numbers to look at

extension SetOffTests {
    private var asks: [String: String] { ProcessInfo.processInfo.environment }
    private func line(_ i: Int, _ body: HeroBody, _ p: Picture) {
        let g = body.gait!.walk, legs = body.feet!.legs
        print("NUMEROS q", String(format: "%2d %4.2f rumo %4.0f corpo %4.0f", i, p.speed, p.heading * 57.3, body.facing * 57.3), g.kind, g.at, String(format: "%.2f", g.rate), g.feet.map { ($0.isDown ? "X" : "-") + String(format: "%.2f", $0.done) },
              p.down[0] ? "E" : ".", p.down[1] ? "D" : ".", p.ankles.map { String(format: "%4.0f %4.0f %3.0f", $0.x * 100, $0.z * 100, $0.y * 100) },
              String(format: "pe %4.0f %4.0f alto %.0f anca %3.0f inclina %.0f %.0f gira %4.0f %4.0f %4.0f pressa %.0f tranco %.0f %@", legs[0].toward, legs[1].toward, p.high * 100, p.aside * 100, p.lean, p.tilt, p.hips, p.chest, p.head, body.feet!.hurry, p.jerk, p.who.replacingOccurrences(of: "mixamorig:", with: "")),
              String(format: "desliza %.1f %.1f volta %.1f %.1f ar %.1f %.1f", p.slide[0] * 100, p.slide[1] * 100, p.pivot[0] * 57.3, p.pivot[1] * 57.3, p.air[0] * 100, p.air[1] * 100))
    }
    /// `CANTO="angle speed phase seconds"`, picture by picture.
    func testShowsOneCorner() throws {
        let w = (asks["CANTO"] ?? "").split(separator: " ").compactMap { Double($0) }
        guard w.count == 4 else { return }
        var i = 0
        _ = try Self.corner(w[0], w[1], Int(w[2]), seconds: w[3]) { self.line(i, $0, $1); i += 1 }
    }
    /// `GIRO="angle speed seconds"` from standing. A speed of 0.01 turns him without going.
    func testShowsOneTurn() throws {
        let w = (asks["GIRO"] ?? "").split(separator: " ").compactMap { Double($0) }
        guard w.count == 3 else { return }
        var (body, s) = try Self.standing(seconds: 0.5), i = 0
        let a = w[0] * .pi / 180
        _ = Self.film(body, seconds: w[2], state: &s, each: { self.line(i, body, $0); i += 1 }) { _ in (sin(a), -cos(a), w[1]) }
    }
    /// `CURVA="from to"`: he winds his way, and each foot on the ground against where it came down.
    func testShowsAWindingWay() throws {
        let w = (asks["CURVA"] ?? "").split(separator: " ").compactMap { Double($0) }
        guard w.count == 2 else { return }
        var (body, s) = try Self.standing(seconds: 0.3), from = [Triple(), Triple()], mid = [Triple(), Triple()], down = [false, false]
        _ = Self.film(body, seconds: w[1], state: &s, each: { p in
            var text = ""
            for (n, leg) in body.feet!.legs.enumerated() {
                let ball = body.rig[["Left", "Right"][n] + "ToeBase"]!.world.position, m = leg.middle.place
                if p.down[n], !down[n] { (from[n], mid[n]) = (ball, m) }
                down[n] = p.down[n]
                text += p.down[n] ? String(format: " | junta %4.1f meio %4.1f alt %4.1f gira %4.0f", hypot(ball.x - from[n].x, ball.z - from[n].z) * 100, hypot(m.x - mid[n].x, m.z - mid[n].z) * 100, body.rig[["Left", "Right"][n] + "Foot"]!.world.position.y * 100, leg.toward) + (leg.isTwisted ? " T" : "  ") : " |" + String(repeating: " ", count: 55)
            }
            if p.t > w[0] { print("NUMEROS w", String(format: "%.2f %.2f rumo %.0f corpo %.0f desliza %.1f %.1f", p.t, p.speed, p.heading * 57.3, body.facing * 57.3, p.slide[0] * 100, p.slide[1] * 100), text) }
        }) { t in let x = 0.6 * sin(t * 0.7), z = 0.7, l = hypot(x, z); return (x / l, -z / l, l * 1.9) }
    }
    /// `CANTOS="walk"` or `"run"`: the worst of every corner in all eight moments.
    func testShowsCorners() throws {
        guard let what = asks["CANTOS"] else { return }
        for (angle, pace) in what == "run" ? [(0.0, 4.6), (45, 4.6), (90, 4.6), (180, 4.6)] : [(0.0, 1.45), (0, 1.9), (45, 1.45), (90, 1.45), (135, 1.45), (180, 1.45), (90, 1.9), (180, 1.9)] {
            for side in angle == 0 ? [1.0] : [1.0, -1] {
                let lines = try (0..<8).map { k in
                    let c = try Self.corner(angle * side, pace, k), film = c.film, lean = film.map { $0.lean - c.still.lean }
                    return String(format: "%2d/%2d %4.1f %4.1f..%3.1f %3.1f %4.1f %3.0f", film.filter { !$0.down[0] && !$0.down[1] }.count, film.filter { min($0.air[0], $0.air[1]) > 0.012 }.count,
                                  film.map(\.high).min()! * 100, lean.min()!, lean.max()!, film.map { abs($0.tilt - c.still.tilt) }.max()!, film.flatMap(\.slide).max()! * 100, film.map(\.jerk).max()!)
                }
                print("NUMEROS canto", Int(angle * side), pace, lines.joined(separator: " | "))
            }
        }
    }
}
