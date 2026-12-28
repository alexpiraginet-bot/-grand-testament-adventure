import XCTest
@testable import GTACore

/// The bodies of the characters on flat ground, walked with a given speed.
final class HeroWalkTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil
    /// What a film of the walk would show, in numbers.
    struct Film {
        var slip: [Double] = [], gap: [Double] = [], strikes: [Double] = [], jump = 0.0, jumpOf = "", turn = 0.0, turnOf = "", hips: [Double] = []
        /// Most that a foot slid during one contact, and the most that a foot which carries was over or under the ground.
        var worstSlip: Double { slip.max() ?? 0 }
        var worstGap: Double { gap.map(abs).max() ?? 0 }
    }

    static func body(_ file: String = "jesus-medio", _ manner: Manner = .upright, _ bearing: Bearing = .command, ground: @escaping (Double, Double) -> Double = { _, _ in 0 }) throws -> HeroBody {
        let path = "ios/PrivateAssets/\(file).glb"
        guard FileManager.default.fileExists(atPath: Repo.root.appendingPathComponent(path).path) else { throw XCTSkip("Sem o corpo em \(path)") }
        let model = try SkinnedModel(glb: Repo.data(path), walk: "walk")
        return try XCTUnwrap(HeroBody(model, bearing: bearing, hasWeight: true, walks: Walks.library.get(), manner: manner, ground: ground))
    }

    /// `drive` gives speed and heading at a time.
    static func film(_ body: HeroBody, seconds: Double, from: Double = 0, state s: inout HeroPoseState, _ drive: (Double) -> (Double, Double)) -> Film {
        var out = Film(), t = 0.0
        let rig = body.rig, dt = 1.0 / 60
        let legs = body.feet!.legs
        var held = [(SoleVertex, Triple)?](repeating: nil, count: 2), slid = [0.0, 0.0], down = [false, false]
        var last: [(Triple, Rotation3)]?, step: [Triple]?, spin: [Double]?
        while t < seconds {
            t += dt
            let (speed, heading) = drive(t)
            s.heading = heading
            s.motion.speed = speed
            s.position.x += sin(heading) * speed * dt
            s.position.z -= cos(heading) * speed * dt
            body.update(dt, s)
            rig.root.refresh()
            // Against the place of the body, so that only what the joints do counts.
            let frame = Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading)).inverse
            let now = rig.joints.map { (frame.point($0.world.position), frame.turn * $0.world.turn) }
            let shows = t > from
            if let last {
                let steps = zip(now, last).map { ($0.0 - $1.0) / dt }, spins = zip(now, last).map { a, b in 2 * acos(min(1, abs((a.1.inverse * b.1).w))) / dt }
                if let step, let spin, shows {
                    for i in now.indices {
                        let name = rig.joints[i].name
                        guard Self.watched.contains(where: { name.hasSuffix($0) }) else { continue }
                        let a = (steps[i] - step[i]).length, b = abs(spins[i] - spin[i])
                        if a > out.jump { (out.jump, out.jumpOf) = (a, "\(name) at \(String(format: "%.2f", t))") }
                        if b > out.turn { (out.turn, out.turnOf) = (b, "\(name) at \(String(format: "%.2f", t))") }
                    }
                }
                (step, spin) = (steps, spins)
            }
            last = now
            for i in 0..<2 {
                let low = legs[i].fine.min { $0.place.y < $1.place.y }!, stands = legs[i].isStance
                if stands, shows { out.gap.append(low.place.y) }
                if stands, !down[i] { slid[i] = 0; held[i] = nil; if shows { out.strikes.append(t) } }
                if stands, let (v, p) = held[i] { slid[i] += hypot(v.place.x - p.x, v.place.z - p.z) }
                if !stands, down[i], shows { out.slip.append(slid[i]) }
                held[i] = (low, low.place)
                down[i] = stands
            }
            if shows { out.hips.append(rig["Hips"]!.world.position.y) }
        }
        return out
    }
    static let watched = ["Hips", "Spine", "Spine2", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot"]

    /// The five who have this kind of body, each in his own manner.
    static let men: [(String, Manner, Bearing)] = [("jesus-medio", .upright, .command), ("simao", .heavy, .recorded), ("andre", .common, .recorded), ("tiago", .hurried, .recorded), ("joao", .cheerful, .recorded)]

    private func standing(_ man: (String, Manner, Bearing), ground: @escaping (Double, Double) -> Double = { _, _ in 0 }) throws -> (HeroBody, HeroPoseState) {
        let body = try Self.body(man.0, man.1, man.2, ground: ground), s = HeroPoseState()
        for _ in 0..<60 { body.update(1 / 60, s) }
        return (body, s)
    }

    func testAnEvenWalkHasTheStepsOfAPersonAndFeetThatStay() throws {
        for man in Self.men {
            for v in [1.0, 1.45, 1.9] {
                var (body, s) = try standing(man)
                let f = Self.film(body, seconds: 5, from: 2, state: &s) { _ in (v, 0) }
                let steps = Double(f.strikes.count - 1) / (f.strikes.last! - f.strikes.first!) * 60
                if v == 1.45 {
                    XCTAssertGreaterThan(steps, 100, man.0)
                    XCTAssertLessThan(steps, 125, man.0)
                    XCTAssertLessThan(f.worstSlip, 0.015, "\(man.0) desliza")
                }
                XCTAssertLessThan(f.worstSlip, 0.02, "\(man.0) a \(v)")
                XCTAssertLessThan(f.worstGap, 0.015, "\(man.0) a \(v): sola fora do chão")
                XCTAssertLessThan(f.jump, 6.5, "\(man.0) a \(v): \(f.jumpOf)")
            }
        }
    }

    func testNothingJumpsFromStandingToRunningAndBack() throws {
        for man in Self.men {
            var (body, s) = try standing(man)
            let parts: [(String, Double, (Double) -> (Double, Double))] = [
                ("parte", 1.5, { (min(1.45, 4.4 * $0), 0) }), ("acelera", 1.5, { (min(Motion.runSpeed, 1.45 + 6.2 * $0), 0) }), ("corre", 2, { _ in (Motion.runSpeed, 0) }),
                ("volta a andar", 1.5, { (max(1.45, Motion.runSpeed - 5.4 * $0), 0) }), ("para", 1.5, { (max(0, 1.45 - 3.7 * $0), 0) }),
            ]
            for (name, seconds, drive) in parts {
                let f = Self.film(body, seconds: seconds, state: &s, drive)
                XCTAssertLessThan(f.worstSlip, 0.025, "\(man.0) \(name)")
                XCTAssertLessThan(f.worstGap, 0.015, "\(man.0) \(name)")
                // In the recordings of runners the ankle changes its speed by up to 9.7 m/s from one picture to the next.
                XCTAssertLessThan(f.jump, name == "parte" || name == "para" ? 7.5 : 8.2, "\(man.0) \(name): \(f.jumpOf)")
            }
        }
    }

    /// Stops at every moment of the stride end on both feet, without a slide.
    func testAStopEndsOnBothFeet() throws {
        for i in 0..<8 {
            var (body, s) = try standing(Self.men[0])
            _ = Self.film(body, seconds: 2 + Double(i) * 0.13, state: &s) { _ in (1.45, 0) }
            let f = Self.film(body, seconds: 1.8, state: &s) { (max(0, 1.45 - 3.7 * $0), 0) }
            XCTAssertLessThan(f.worstSlip, 0.025)
            XCTAssertLessThan(f.jump, 6.5, f.jumpOf)
            XCTAssertTrue(body.feet!.legs.allSatisfy(\.isStance))
        }
    }

    func testABendAndATurnOnTheSpotLeaveTheFeetWhereTheyAre() throws {
        var (body, s) = try standing(Self.men[0])
        _ = Self.film(body, seconds: 2, state: &s) { _ in (1.45, 0) }
        let bend = Self.film(body, seconds: 3, state: &s) { (1.45, 0.9 * $0) }
        let end = s.heading
        _ = Self.film(body, seconds: 1.5, state: &s) { (max(0, 1.45 - 3.7 * $0), end) }
        let spot = Self.film(body, seconds: 1.6, state: &s) { (0, end + 2.4 * smoothstep($0, 0, 0.8)) }
        XCTAssertLessThan(bend.worstSlip, 0.03)
        XCTAssertLessThan(bend.jump, 8, bend.jumpOf)
        XCTAssertLessThan(bend.worstGap, 0.015)
        XCTAssertLessThan(spot.worstSlip, 0.03)
        XCTAssertLessThan(spot.jump, 4, spot.jumpOf)
    }

    /// Somebody speaks to him and the simulation looks there within half a second. His body comes after it as a man was recorded: a step for the foot that
    /// opens the way, one for the other, and none of the speed of a figure on a turntable.
    func testHeTurnsOnHisPlaceStepByStep() throws {
        for (man, goal) in [(0, 45.0), (0, 90), (0, -90), (0, 180), (0, -135), (1, 90), (3, 180)] {
            var (body, s) = try standing(Self.men[man]), was = body.facing, fastest = 0.0, farthest = 0.0, lifted = [0, 0], stood = [true, true], wrung = 0.0, jump = 0.0, places: [Triple] = [], speeds: [Triple] = []
            let name = "\(Self.men[man].0) \(goal)", from = body.facing, legs = body.feet!.legs, joints = Self.watched.compactMap { body.rig[$0] }
            func toes(_ side: String) -> Double {
                let d = body.rig[side + "ToeBase"]!.world.position - body.rig[side + "Foot"]!.world.position
                return turnBetween(body.facing, atan2(d.x, -d.z))
            }
            let rest = [toes("Left"), toes("Right")]
            let f = Self.film(body, seconds: 3, state: &s) { t in
                fastest = max(fastest, abs(turnBetween(was, body.facing)) * 60 * 180 / .pi)
                was = body.facing
                farthest = max(farthest, abs(turnBetween(from, was)) * 180 / .pi)
                XCTAssertTrue(legs.contains(where: \.isStance), name)
                for (i, side) in ["Left", "Right"].enumerated() {
                    if stood[i], !legs[i].isStance { lifted[i] += 1 }
                    stood[i] = legs[i].isStance
                    if stood[i] { wrung = max(wrung, abs(turnBetween(rest[i], toes(side))) * 180 / .pi) }
                }
                let now = joints.map { $0.world.position }, went = zip(now, places).map { ($0 - $1) * 60 }
                for (a, b) in zip(went, speeds) { jump = max(jump, (a - b).length) }
                (places, speeds) = (now, went)
                return (0, from + goal.radians * (1 - exp(-7 * t)))
            }
            if numbers { print("NUMEROS gira \(name): \(Int(fastest))°/s, ergue \(lifted), pé torcido \(Int(wrung))°, escorrega \(f.worstSlip), salto \(jump)") }
            XCTAssertLessThan(fastest, 230, name)
            XCTAssertLessThan(abs(turnBetween(from + goal.radians, body.facing)), 0.05, name)
            XCTAssertLessThan(farthest, abs(goal) + 6, name)
            XCTAssertGreaterThan(lifted.min()!, 0, name)
            XCTAssertLessThan(lifted.max()!, 4, name)
            // The man who was recorded had gone round by 70 degrees over the foot that stays before he lifted it.
            XCTAssertLessThan(wrung, 72, name)
            XCTAssertLessThan(f.worstSlip, 0.02, name)
            XCTAssertLessThan(jump, 3, name)
        }
    }

    /// Uphill, downhill and over treads the soles stay on what is there.
    func testSolesStayOnSlopesAndTreads() throws {
        let grounds: [(String, (Double, Double) -> Double)] = [
            ("sobe", { _, z in -z * 0.2 }), ("desce", { _, z in z * 0.2 }), ("degraus", { _, z in max(0, floor((-z - 2) / 0.4)) * 0.16 }),
        ]
        for (name, ground) in grounds {
            var (body, s) = try standing(Self.men[0], ground: ground)
            var worst = (0.0, 0.0), t = 0.0, last = s.position.y
            while t < 4.5 {
                t += 1 / 60.0
                s.motion.speed = min(1.2, t * 3)
                s.position.z -= s.motion.speed / 60
                // The body itself follows the ground softly, as in the game.
                last += (ground(s.position.x, s.position.z) - last) * (1 - exp(-12 / 60.0))
                s.position.y = last
                body.update(1 / 60, s)
                body.rig.root.refresh()
                guard t > 1 else { continue }
                for leg in body.feet!.legs where leg.isStance {
                    let gap = leg.fine.map { $0.place.y - ground($0.place.x, $0.place.z) }.min()!
                    worst = (min(worst.0, gap), max(worst.1, gap))
                }
            }
            XCTAssertGreaterThan(worst.0, -0.03, name)
            XCTAssertLessThan(worst.1, 0.06, name)
        }
    }

    /// The sound of a step, the prints and the wake go by the clock of the delivered walk: it strikes when the drawn foot comes down.
    func testTheClockStrikesWithTheDrawnFeet() throws {
        var (body, s) = try standing(Self.men[0])
        _ = Self.film(body, seconds: 2, state: &s) { _ in (1.45, 0) }
        var down = body.feet!.legs.map(\.isStance), checked = 0
        for _ in 0..<240 {
            s.motion.speed = 1.45
            s.position.z -= 1.45 / 60
            body.update(1 / 60, s)
            for (i, leg) in body.feet!.legs.enumerated() {
                if leg.isStance, !down[i] {
                    // In the delivered walk the right foot strikes at 0.256 s and the left one half a stride later.
                    let at = (body.gait!.clock - 0.256) / strideSeconds + (leg.isLeft ? 0.5 : 0), off = at - at.rounded()
                    XCTAssertLessThan(abs(off), 0.04, leg.isLeft ? "esquerdo" : "direito")
                    checked += 1
                }
                down[i] = leg.isStance
            }
        }
        XCTAssertGreaterThan(checked, 6)
    }

    /// He walks as upright as he stands, looks ahead, and his arms and ribs still live.
    func testHeKeepsHisBearingAndHisLife() throws {
        for v in [1.45, 1.9] {
            var (body, s) = try standing(Self.men[0])
            _ = Self.film(body, seconds: 2, state: &s) { _ in (v, 0) }
            var gaze: [Double] = [], ribs: [Double] = [], arm: [Double] = [], hips: [Double] = []
            let rig = body.rig
            func angle(_ a: Joint, _ b: Joint) -> Double { let d = b.world.position - a.world.position; return atan2(-d.z, d.x) * 180 / .pi }
            for _ in 0..<130 {
                s.motion.speed = v
                s.position.z -= v / 60
                body.update(1 / 60, s)
                rig.root.refresh()
                let top = rig["HeadTop_End"]!.world.position - rig["Head"]!.world.position, back = rig["Neck"]!.world.position - rig["Hips"]!.world.position
                gaze.append(atan2(-top.z, top.y) * 180 / .pi)
                XCTAssertLessThan(atan2(-back.z, back.y) * 180 / .pi, 10, "curvado")
                hips.append(angle(rig["LeftUpLeg"]!, rig["RightUpLeg"]!))
                ribs.append(angle(rig["LeftArm"]!, rig["RightArm"]!))
                let upper = rig["LeftForeArm"]!.world.position - rig["LeftArm"]!.world.position
                arm.append(atan2(-upper.z, -upper.y) * 180 / .pi)
            }
            func span(_ x: [Double]) -> Double { x.max()! - x.min()! }
            let a = hips.reduce(0, +) / 130, b = ribs.reduce(0, +) / 130
            let against = zip(hips, ribs).reduce(0) { $0 + ($1.0 - a) * ($1.1 - b) }
            XCTAssertLessThan(gaze.map(abs).max()!, 6, "olhar")
            XCTAssertGreaterThan(span(arm), 18, "braços parados")
            XCTAssertGreaterThan(span(hips), 9)
            XCTAssertGreaterThan(span(ribs), 8)
            XCTAssertLessThan(against, 0, "ombros giram com o quadril")
            XCTAssertGreaterThan(span(zip(ribs, hips).map { $0 - $1 }), 14, "tronco duro")
        }
    }

    /// One of the recordings nods over one leg only. Nobody here may, and he stays upright also in a run.
    func testTheTrunkDoesNotNod() throws {
        for man in Self.men {
            for v in [1.45, 1.9, Motion.runSpeed] {
                var (body, s) = try standing(man)
                _ = Self.film(body, seconds: 2, state: &s) { _ in (v, 0) }
                var leans: [Double] = []
                for _ in 0..<130 {
                    s.motion.speed = v
                    s.position.z -= v / 60
                    body.update(1 / 60, s)
                    body.rig.root.refresh()
                    let back = body.rig["Neck"]!.world.position - body.rig["Hips"]!.world.position
                    leans.append(atan2(-back.z, back.y) * 180 / .pi)
                }
                // The trunk of a recorded runner goes ahead by 5 to 13 degrees with every step that catches him.
                XCTAssertLessThan(leans.max()! - leans.min()!, v > 3 ? 8 : 6.5, "\(man.0) \(v)")
                XCTAssertLessThan(leans.max()!, man.2 == .command ? (v > 3 ? 9 : 7) : 15, "\(man.0) \(v)")
            }
        }
    }

    func testTheStickRestsOnACalmWalk() {
        let w = Weight()
        XCTAssertEqual(w.walking(0), 0, accuracy: 1e-9)
        XCTAssertEqual(w.walking(0.8), 1.45, accuracy: 0.001)
        XCTAssertEqual(w.walking(0.95), 1.9, accuracy: 0.001)
        for i in 1...100 { XCTAssertGreaterThanOrEqual(w.walking(Double(i) / 100), w.walking(Double(i - 1) / 100)) }
    }
}
