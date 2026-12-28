import XCTest
@testable import GTACore

/// The height of the hips from one picture to the next. When a foot came down they fell to it within a single picture: 6 cm at 4.6 m/s, 12 at a kerb.
///
/// The limits come from the recordings themselves, on legs as long as his: walking, their hips never sink faster than 0.30 m/s, running at 4.3 m/s not faster
/// than 0.96, and from one picture to the next (30 a second) that speed changes by 0.10 and 0.30 m/s at most. Played at his speed and at 60 and 120 pictures a
/// second the run comes to 0.98 and 0.35. The other legs, the soles and the seams between two recordings add to that; each test says how much it allows.
final class HeroHipsTests: XCTestCase {
    private typealias Ground = (_ x: Double, _ z: Double) -> Double
    /// `body` is the ground that the simulation knows, where it is another one than that under the sandals.
    private struct Ride { var name: String, seconds: Double, from: Double, ground: Ground = { _, _ in 9 }, body: Ground? = nil, stick: (Double) -> (Double, Double, Bool) }
    /// The fastest way down and the greatest change of speed between two pictures, in m/s.
    private struct Worst { var down = 0.0, kick = 0.0, at = 0.0 }

    private func ride(_ man: (String, Manner, Bearing), _ r: Ride, _ rate: Double) throws -> Worst {
        let body = try HeroWalkTests.body(man.0, man.1, man.2, ground: r.ground), walker = Walker(), motion = Traversal(), under = r.body ?? r.ground
        let space = TravelSpace { x, z, _, _ in under(x, z) }, dt = 1 / rate
        motion.reset(walker.pos, floor: 9)
        var s = HeroPoseState(), t = -1.0, last: Double?, speed: Double?, worst = Worst()
        while t < r.seconds {
            t += dt
            let (x, y, run) = t < 0 ? (0, 0, false) : r.stick(t)
            var d = Drive(x: x, z: -y, run: run)
            d.hasWeight = true
            motion.update(dt, walker, d, space)
            (s.position, s.heading) = (Point3(walker.pos, y: motion.y), walker.heading)
            s.motion = motion.pose
            s.motion.speed = hypot(motion.vx, motion.vz)
            body.update(dt, s)
            body.rig.root.refresh()
            let hips = body.rig["Hips"]!.world.position.y, now = last.map { (hips - $0) / dt }
            if t > r.from, let now {
                worst.down = min(worst.down, now)
                if let speed, abs(now - speed) > abs(worst.kick) { (worst.kick, worst.at) = (now - speed, t) }
            }
            (last, speed) = (hips, now)
        }
        XCTAssertFalse(motion.pose.air > 0, "\(r.name): he should have stayed on his feet")
        if ProcessInfo.processInfo.environment["NUMEROS"] != nil { print("NUMEROS quadril", man.0, r.name, rate, worst) }
        return worst
    }
    private func check(_ men: [(String, Manner, Bearing)], _ rides: [Ride], down: Double, kick: Double) throws {
        for man in men { for r in rides { for rate in [60.0, 120] {
            let w = try ride(man, r, rate), name = "\(man.0), \(r.name), \(rate) quadros/s, aos \(w.at) s"
            XCTAssertGreaterThan(w.down, -down, name)
            XCTAssertLessThan(abs(w.kick), kick, name)
        } } }
    }

    /// The recorded run with a quarter more on the way down, and less than twice its greatest change. Without the repair 4.6 and 4.2 m/s for Jesus.
    func testTheHipsOfARunnerDoNotFallToTheFootThatLands() throws {
        let rides = [Ride(name: "corre a 4,6", seconds: 9, from: 3) { _ in (0, 1, true) }, Ride(name: "corre a 3,1", seconds: 7, from: 3) { _ in (0, 0.67, true) },
                     Ride(name: "parte correndo", seconds: 1.5, from: 0) { _ in (0, 1, true) }, Ride(name: "corre em curva", seconds: 7, from: 2) { (sin($0 * 0.9), cos($0 * 0.9), true) }]
        try check(HeroWalkTests.men, rides, down: 1.25, kick: 0.6)
    }

    /// Wider than the recording (0.30 and 0.10), because with the stick all the way his leg gets to its end at some steps and the hips give there: 0.67 and 0.43
    /// at the worst, in one of the five. That is less than a centimetre in a picture. Without the repair 1.06 and 1.39 for Jesus.
    func testTheHipsOfAWalkerGoSoftly() throws {
        let rides = [Ride(name: "anda", seconds: 9, from: 3) { _ in (0, 0.8, false) }, Ride(name: "anda depressa", seconds: 9, from: 3) { _ in (0, 1, false) },
                     Ride(name: "parte andando", seconds: 1.5, from: 0) { _ in (0, 0.8, false) }, Ride(name: "anda em curva", seconds: 8, from: 2) { (0.8 * sin($0 * 1.3), 0.8 * cos($0 * 1.3), false) },
                     Ride(name: "para de andar", seconds: 4, from: 2.5) { $0 < 2.5 ? (0, 0.8, false) : (0, 0, false) }]
        try check(HeroWalkTests.men, rides, down: 0.75, kick: 0.6)
    }

    /// A slope of 12 percent takes a runner down by another 0.55 m/s.
    func testTheHipsGoWithASlope() throws {
        let up: Ground = { _, z in 9 - z * 0.12 }, down: Ground = { _, z in 9 + z * 0.12 }
        try check([HeroWalkTests.men[0]], [Ride(name: "corre morro abaixo", seconds: 7, from: 3, ground: down) { _ in (0, 1, true) },
                                           Ride(name: "corre morro acima", seconds: 7, from: 3, ground: up) { _ in (0, 1, true) }], down: 1.8, kick: 0.6)
        try check([HeroWalkTests.men[0]], [Ride(name: "anda morro abaixo", seconds: 7, from: 3, ground: down) { _ in (0, 0.8, false) },
                                           Ride(name: "anda morro acima", seconds: 7, from: 3, ground: up) { _ in (0, 0.8, false) }], down: 0.95, kick: 0.6)
    }

    /// The steps of a house, where the point under him goes over slopes with a flat in each and the sandal stands on the tread, and a kerb of 12 cm, which lifts that
    /// point at once. He gets down a kerb within a quarter of a second, at most at 1.5 m/s: the hips fell by all of it within one picture (14 m/s).
    func testTheHipsTakeStepsAndKerbsSoftly() throws {
        let rise = 0.16, count = 8.0, edge = 0.045 / stepRun
        func steps(_ isUp: Bool, _ shape: @escaping (Double) -> Double) -> Ground { { _, z in
            let u = (-z - 3) / stepRun, w = isUp ? count - u : u
            return (isUp ? 9 + rise * count : 9) - rise * (w <= 0 ? 0 : w >= count + edge ? count : shape(w))
        } }
        let slope: (Double) -> Double = { w in floor(w) + clamp((w - floor(w) - 0.33) / 0.67) }
        let tread: (Double) -> Double = { w in let i = max(1, floor(w)); return w < 1 ? 0 : i - 1 + smoothstep(w - i, 0, edge) }
        let walk: (Double) -> (Double, Double, Bool) = { _ in (0, 0.8, false) }
        try check([HeroWalkTests.men[0]], [Ride(name: "sobe a escada", seconds: 5, from: 1, ground: steps(true, tread), body: steps(true, slope), stick: walk),
                                           Ride(name: "desce a escada", seconds: 5, from: 1, ground: steps(false, tread), body: steps(false, slope), stick: walk),
                                           Ride(name: "guias", seconds: 9, from: 1.2, ground: Self.kerbs, stick: walk)], down: 1.7, kick: 1)
    }
    private static let kerbs: Ground = { _, z in z < -3 && Int(((-z - 3) / 1.7).rounded(.down)) & 1 == 0 ? 9.12 : 9 }

    /// Simon comes to stand with the ankle over the edge of a kerb, and when his heel went up its ground was 12 cm lower at once: the hips fell by 9 cm in a
    /// picture. With the foot that stays on the edge it is 2.3.
    func testAFootOnAnEdgeCarriesHim() throws {
        for rate in [60.0, 120] {
            let w = try ride(HeroWalkTests.men[1], Ride(name: "guias", seconds: 9, from: 1.2, ground: Self.kerbs) { _ in (0, 0.8, false) }, rate)
            XCTAssertGreaterThan(w.down / rate, -0.03, "\(rate) quadros/s, aos \(w.at) s")
        }
    }
}
