import XCTest
@testable import GTACore

/// The hero led by the stick, with the mass that he has in the game: starts, stops, turns and runs as a player sees them.
final class HeroFilmTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil
    /// One picture of a film.
    struct Moment {
        var time = 0.0, speed = 0.0, heading = 0.0, place = Vec2(0, 0), at: [Triple] = [], stands = [false, false], low = [Triple(), Triple()], balls = [Triple(), Triple()]
    }
    static let watched = ["Hips", "Spine2", "Neck", "Head", "HeadTop_End"] + ["Left", "Right"].flatMap { s in ["Arm", "ForeArm", "Hand", "HandMiddle1", "HandMiddle3", "HandIndex1", "HandPinky1", "HandThumb1", "UpLeg", "Leg", "Foot", "ToeBase"].map { s + $0 } }
    static let stillFor = 1.0

    /// `stick` gives the push to the right and ahead and the run button at a time. Before 0 he stands.
    static func film(_ man: (String, Manner, Bearing), seconds: Double, skin: ((Double, [Float3]) -> Void)? = nil, _ stick: (Double) -> (Double, Double, Bool)) throws -> [Moment] {
        let body = try HeroWalkTests.body(man.0, man.1, man.2), walker = Walker(), motion = Traversal()
        let model = skin == nil ? nil : try SkinnedModel(glb: Repo.data("ios/PrivateAssets/\(man.0).glb"), walk: "walk")
        let space = TravelSpace { _, _, _, _ in 0 }
        motion.reset(walker.pos, floor: 0)
        let rig = body.rig, joints = watched.map { rig[$0]! }, dt = 1.0 / 60
        var out: [Moment] = [], s = HeroPoseState(), t = -stillFor
        while t < seconds {
            t += dt
            let (x, y, run) = t < 0 ? (0, 0, false) : stick(t)
            var d = Drive(x: x, z: -y, run: run)
            d.hasWeight = true
            motion.update(dt, walker, d, space)
            (s.position, s.heading) = (Point3(walker.pos, y: 0), walker.heading)
            s.motion = motion.pose
            s.motion.speed = hypot(motion.vx, motion.vz)
            body.update(dt, s)
            rig.root.refresh()
            if let skin, let model {
                let bones = model.jointMatrices(of: rig, seenFrom: Placement(position: Triple(s.position), turn: Rotation3(yaw: -s.heading)))
                skin(t, model.vertices.map { SkinnedModel.skin($0, bones) })
            }
            var m = Moment(time: t, speed: s.motion.speed, heading: walker.heading, place: walker.pos, at: joints.map(\.world.position))
            for (i, leg) in body.feet!.legs.enumerated() {
                m.stands[i] = leg.isStance
                m.balls[i] = leg.middle.place
                m.low[i] = leg.fine.map(\.place).min { $0.y < $1.y }!
            }
            out.append(m)
        }
        return out
    }

    // MARK: What the films have to show

    /// A film, asked for what an eye would see in it.
    struct Look {
        let film: [Moment], tall: Double
        init(_ film: [Moment]) {
            self.film = film
            let still = film.filter { $0.time > -0.3 && $0.time < 0 }
            tall = still.map { Look.hips($0) }.reduce(0, +) / Double(still.count)
        }
        static func joint(_ m: Moment, _ name: String) -> Triple { m.at[HeroFilmTests.watched.firstIndex(of: name)!] }
        static func hips(_ m: Moment) -> Double { (joint(m, "LeftUpLeg").y + joint(m, "RightUpLeg").y) / 2 }
        /// To his right, up and ahead of the place where he is.
        static func local(_ m: Moment, _ p: Triple) -> Triple {
            let x = p.x - m.place.x, z = p.z - m.place.z
            return Triple(x * cos(m.heading) + z * sin(m.heading), p.y, x * sin(m.heading) - z * cos(m.heading))
        }
        static func degrees(_ y: Double, _ x: Double) -> Double { atan2(y, x) * 180 / .pi }
        func part(_ a: Double, _ b: Double = .infinity) -> [Moment] { film.filter { $0.time >= a && $0.time <= b } }
        /// How far the hips are below where they are when he stands.
        func drop(_ m: Moment) -> Double { tall - Look.hips(m) }
        /// The trunk ahead of upright.
        func lean(_ m: Moment) -> Double {
            let d = Look.local(m, Look.joint(m, "Neck")) - Look.local(m, Look.joint(m, "Hips"))
            return Look.degrees(d.z, d.y)
        }
        func apart(_ m: Moment) -> Double {
            let d = Look.joint(m, "LeftFoot") - Look.joint(m, "RightFoot")
            return hypot(d.x, d.z)
        }
        func arm(_ m: Moment, _ side: String) -> Double {
            let d = Look.local(m, Look.joint(m, side + "ForeArm")) - Look.local(m, Look.joint(m, side + "Arm"))
            return Look.degrees(d.z, -d.y)
        }
        /// Length of the steps that end on a foot, and how far its sole went along right over the ground before.
        func steps(_ i: Int, from: Double) -> (length: Double, skim: Double) {
            var all: [Double] = [], skims: [Double] = []
            for k in 1..<film.count where film[k].time > from && film[k].stands[i] && !film[k - 1].stands[i] {
                let m = film[k], names = ["LeftFoot", "RightFoot"]
                all.append(Look.local(m, Look.joint(m, names[i])).z - Look.local(m, Look.joint(m, names[1 - i])).z)
                var way = 0.0, j = k
                while j > 0, !film[j - 1].stands[i], film[j - 1].low[i].y < 0.006 {
                    let d = film[j].low[i] - film[j - 1].low[i]
                    way += hypot(d.x, d.z)
                    j -= 1
                }
                skims.append(way)
            }
            return (all.reduce(0, +) / Double(max(1, all.count)), skims.reduce(0, +) / Double(max(1, skims.count)))
        }
        /// How far the hips go from one side to the other in every single stride, from one step of the left foot to its next one.
        func sways(from: Double) -> [Double] {
            let falls = (1..<film.count).filter { film[$0].time > from && film[$0].stands[0] && !film[$0 - 1].stands[0] }
            return zip(falls, falls.dropFirst()).map { a, b in
                let side = film[a..<b].map { m in (Look.local(m, Look.joint(m, "RightUpLeg")).x + Look.local(m, Look.joint(m, "LeftUpLeg")).x) / 2 }
                return side.max()! - side.min()!
            }
        }
    }

    /// Nobody limps: over many strides both steps are as long, though no single step is quite like the next. The feet swing clear of the ground, and the
    /// weight goes from one leg to the other.
    func testBothStepsAreAlikeAndTheWeightGoesOver() throws {
        for (man, push) in [(0, 0.8), (0, 1), (1, 0.8), (2, 0.8), (3, 0.8), (4, 0.8)] {
            let who = HeroWalkTests.men[man], look = Look(try Self.film(who, seconds: 40) { _ in (0, push, false) }), name = "\(who.0) \(push)"
            let left = look.steps(0, from: 2.5), right = look.steps(1, from: 2.5), walk = look.part(2.5)
            XCTAssertEqual(left.length, right.length, accuracy: 0.02, name)
            XCTAssertLessThan(max(left.skim, right.skim), 0.12, name)
            let tilt = walk.map { m in Look.degrees(Look.joint(m, "RightUpLeg").y - Look.joint(m, "LeftUpLeg").y, 0.2) }
            XCTAssertGreaterThan(tilt.max()! - tilt.min()!, 5, name)
            // The recorded people sway by 4 to 5.5 cm in most strides and by 7 in the widest. Two wide steps of different strides say nothing about it.
            let sways = look.sways(from: 2.5).sorted()
            XCTAssertGreaterThan(sways.count, 30, name)
            XCTAssertGreaterThan(sways[sways.count / 2], 0.04, name)
            XCTAssertLessThan(sways[sways.count / 2], 0.06, name)
            XCTAssertLessThan(sways.last!, 0.075, name)
        }
    }

    /// He runs as upright as he walks: high on his legs, with an arm on each side of him and moments in the air.
    func testHeRunsHighAndUpright() throws {
        let look = Look(try Self.film(HeroWalkTests.men[0], seconds: 14) { _ in (0, 1, true) }), run = look.part(3)
        // The recorded runners come down by 9 to 10 centimetres of his size in the middle of a step, and rise again by 7 to 11.
        XCTAssertLessThan(run.map(look.drop).max()!, 0.10)
        XCTAssertLessThan(run.map { abs(look.lean($0)) }.max()!, 9)
        XCTAssertGreaterThan(Double(run.filter { $0.stands == [false, false] }.count) / Double(run.count), 0.3)
        for (side, sign) in [("Left", -1.0), ("Right", 1)] {
            XCTAssertGreaterThan(run.map { Look.local($0, Look.joint($0, side + "Hand")).x * sign }.min()!, 0.15, side)
        }
        // The arm goes ahead with the leg of the other side.
        let swing = run.map { m in look.arm(m, "Right") * (Look.local(m, Look.joint(m, "LeftLeg")).z - Look.local(m, Look.joint(m, "RightLeg")).z) }
        XCTAssertGreaterThan(swing.reduce(0, +), 0)
    }

    /// Whoever runs closes both hands, and the palms look at each other. The joints of the left hand are a mirror of those of the right one.
    func testTheHandsOfARunnerClose() throws {
        for man in HeroWalkTests.men {
            let body = try HeroWalkTests.body(man.0, man.1, man.2)
            var s = HeroPoseState(), inside = [0.0, 0.0]
            for f in 0..<300 {
                s.motion.speed = f < 60 ? 0 : Motion.runSpeed
                s.position.z -= s.motion.speed / 60
                body.update(1.0 / 60, s)
                guard f == 59 || (f > 240 && f % 5 == 0) else { continue }
                body.rig.root.refresh()
                for (i, side) in ["Left", "Right"].enumerated() {
                    func at(_ joint: String) throws -> Triple { try XCTUnwrap(body.rig[side + "Hand" + joint]).world.position }
                    let wrist = try at(""), across = (try at("Index1") - wrist).cross(try at("Pinky1") - wrist).unit
                    let fingers = (try at("Middle3") - (try at("Middle1"))).unit, name = "\(man.0) \(side) \(f)"
                    // The palm is where the fingers bend to when he stands: not every body has its fingers named in the same order.
                    if f == 59 { inside[i] = fingers.dot(across) > 0 ? 1 : -1; continue }
                    let palm = across * inside[i]
                    XCTAssertGreaterThan(fingers.dot(palm), 0.6, name)
                    if numbers { print("NUMEROS palma \(name) \(palm.x * (i == 0 ? 1 : -1))") }
                    XCTAssertGreaterThan(palm.x * (i == 0 ? 1 : -1), 0.6, name)
                    XCTAssertLessThan(palm.y, 0.35, name)
                }
            }
        }
    }

    /// The arms hang clear of the body, as in the film that all of this is measured by. In a run the one behind stands off more than the one ahead,
    /// which comes round before the belly. Only the mantle holds his left arm there.
    func testTheArmsStandOffFromTheBody() throws {
        for man in HeroWalkTests.men {
            for run in [false, true] {
                let look = Look(try Self.film(man, seconds: 12) { _ in (0, run ? 1 : 0.8, run) }), all = look.part(3), isHis = man.0 == HeroWalkTests.men[0].0
                for (side, sign) in [("Left", -1.0), ("Right", 1)] {
                    let out = all.map { m -> (ahead: Bool, angle: Double) in
                        let d = Look.local(m, Look.joint(m, side + "ForeArm")) - Look.local(m, Look.joint(m, side + "Arm"))
                        return (d.z > 0, Look.degrees(d.x * sign, -d.y))
                    }
                    func mean(_ v: [(ahead: Bool, angle: Double)]) -> Double { v.map(\.angle).reduce(0, +) / Double(max(1, v.count)) }
                    let name = "\(man.0) \(side) \(run ? "corre" : "anda")", back = mean(out.filter { !$0.ahead }), front = mean(out.filter(\.ahead))
                    if numbers { print("NUMEROS \(name): \(mean(out)), atrás \(back), à frente \(front)") }
                    if run, isHis, side == "Left" { continue }
                    XCTAssertGreaterThan(mean(out), 16, name)
                    XCTAssertLessThan(mean(out), 27, name)
                    if run { XCTAssertGreaterThan(back, front + 2, name) }
                }
            }
        }
    }

    /// With the last step the hands are down: none of them swings ahead once more after he stands.
    func testTheHandsComeToRestWithTheLastStep() throws {
        for (man, push) in [(0, 0.743), (0, 1), (1, 0.8), (3, 0.8)] {
            // The step that he is in when the stick is let go is another one each time.
            for start in [3.0, 3.15, 3.3, 3.45] {
                let who = HeroWalkTests.men[man], look = Look(try Self.film(who, seconds: start + 2.6) { (0, $0 < start ? push : 0, false) }), name = "\(who.0) \(push) \(start)"
                let stands = try XCTUnwrap(look.part(start).first { $0.speed < 0.06 }).time
                for side in ["Left", "Right"] {
                    func ahead(_ m: Moment) -> Double { Look.local(m, Look.joint(m, side + "Hand")).z - Look.local(m, Look.joint(m, side + "Arm")).z }
                    // After that he may look for a stance to rest in.
                    let after = look.part(stands, stands + 1.1).map(ahead), rest = after.last!
                    var rise = 0.0, least = after[0]
                    for z in after { least = min(least, z); rise = max(rise, z - max(least, rest)) }
                    if numbers { print("NUMEROS para \(name) \(side): de pé \(after[0]), no máximo \(after.max()!), sobe \(rise), fica \(rest)") }
                    XCTAssertLessThan(after.max()!, 0.15, name + side)
                    XCTAssertLessThan(rise, man == 0 ? 0.03 : 0.05, name + side)
                    for z in look.part(stands + 0.8, stands + 1.1).map(ahead) { XCTAssertEqual(z, rest, accuracy: 0.015, name + side) }
                }
            }
        }
    }

    /// Out of the run he stops with short steps: he does not sit back, and his feet are together when he stands.
    func testHeStopsARunOnShortSteps() throws {
        let look = Look(try Self.film(HeroWalkTests.men[0], seconds: 6) { $0 < 3 ? (0, 1, true) : (0, 0, false) }), stop = look.part(3)
        XCTAssertGreaterThan(stop.map(look.lean).min()!, -3)
        XCTAssertLessThan(stop.map(look.drop).max()!, 0.105)
        XCTAssertLessThan(look.apart(try XCTUnwrap(stop.first { $0.speed < 0.06 })), 0.25)
        XCTAssertLessThan(look.part(4.8).map(look.apart).max()!, 0.22)
    }

    /// A half turn takes its time, and he walks off with a step no longer than the others.
    func testAHalfTurnIsStepped() throws {
        for start in [0.0, 3] {
            let look = Look(try Self.film(HeroWalkTests.men[0], seconds: start + 2.4) { (0, $0 < start ? 0.8 : -0.8, false) }), turn = look.part(start), first = turn[0].heading
            let round = turn.map { abs($0.heading - first) }, whole = round.last!
            XCTAssertGreaterThan(turn[round.firstIndex { $0 > 0.95 * whole }!].time - turn[round.firstIndex { $0 > 0.05 * whole }!].time, 0.6)
            XCTAssertLessThan(turn.map(look.apart).max()!, 0.71, "longo demais depois de \(start)")
            XCTAssertLessThan(turn.map(look.drop).max()!, 0.085)
            // Each foot goes its own steps round.
            for i in 0..<2 { XCTAssertGreaterThan(zip(turn, turn.dropFirst()).filter { $0.stands[i] && !$1.stands[i] }.count, 1) }
        }
    }

    /// From standing the first steps are the short ones.
    func testTheFirstStepsAreShort() throws {
        let look = Look(try Self.film(HeroWalkTests.men[0], seconds: 2.2) { _ in (0, 0.8, false) }), start = look.part(0)
        XCTAssertLessThan(start.map(look.apart).max()!, 0.70)
        // The first two hardly lower him.
        XCTAssertLessThan(start.filter { $0.time < 1.1 }.map(look.drop).max()!, 0.06)
        XCTAssertLessThan(start.map(look.lean).max()!, 7)
    }

    /// The mantle lies on the back of his left arm. It would go through the cloth if it swung behind him, except in a run, where the cloth streams.
    func testTheArmUnderTheMantleStaysAhead() throws {
        for (push, run) in [(0.8, false), (1, false), (1, true)] {
            let look = Look(try Self.film(HeroWalkTests.men[0], seconds: 5) { _ in (0, push, run) }), arm = look.part(3).map { look.arm($0, "Left") }
            XCTAssertGreaterThan(arm.min()!, run ? -24 : -5)
            XCTAssertGreaterThan(arm.max()! - arm.min()!, 12, "braço parado")
        }
    }

    /// The films that somebody who looks for faults would take. FILME names a folder for their numbers.
    func testFilms() throws {
        guard let folder = ProcessInfo.processInfo.environment["FILME"] else { throw XCTSkip("Só com FILME") }
        let he = HeroWalkTests.men[0]
        var films: [(String, (String, Manner, Bearing), Double, (Double) -> (Double, Double, Bool))] = [
            ("anda", he, 9, { _ in (0, 0.8, false) }), ("cheio", he, 9, { _ in (0, 1, false) }), ("lento", he, 9, { _ in (0, 0.388, false) }),
            ("corre", he, 6, { _ in (0, 1, true) }), ("freia", he, 6, { ($0 < 3 ? (0, 1, true) : (0, 0, false)) }),
            ("para", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, 0, false)) }), ("meia", he, 4, { _ in (0, -0.8, false) }),
            ("volta", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, -0.8, false)) }), ("acelera", he, 6, { ($0 < 3 ? (0, 0.8, false) : (0, 1, true)) }),
        ]
        for man in HeroWalkTests.men.dropFirst() { films.append((man.0, man, 9, { _ in (0, 0.8, false) })) }
        for (name, man, seconds, stick) in films {
            // One vertex after the other, three numbers of four bytes, every third picture of the films in which cloth meets cloth.
            var cloth = Data(), count = 0
            let shown: [String: ClosedRange<Double>] = ["anda": 4...6.2, "cheio": 4...6, "corre": 4...5.4, "meia": 0...2.4, "volta": 3...5.4, "freia": 3...5]
            let f = try Self.film(man, seconds: seconds, skin: shown[name].map { range in { t, v in
                guard range.contains(t) else { return }
                count += 1
                if count % 3 == 0 { v.flatMap { [$0.x, $0.y, $0.z] }.withUnsafeBytes { cloth.append(contentsOf: $0) } }
            } }, stick)
            if !cloth.isEmpty { try cloth.write(to: URL(fileURLWithPath: "\(folder)/\(name).pele")) }
            var text = "t,v,h,px,pz," + Self.watched.flatMap { n in ["x", "y", "z"].map { n + "." + $0 } }.joined(separator: ",") + ",sl,sr,llx,lly,llz,lrx,lry,lrz\n"
            for m in f {
                var row = [m.time, m.speed, m.heading, m.place.x, m.place.z]
                for p in m.at { row += [p.x, p.y, p.z] }
                row += [m.stands[0] ? 1 : 0, m.stands[1] ? 1 : 0]
                for p in m.low { row += [p.x, p.y, p.z] }
                text += row.map { String(format: "%.5f", $0) }.joined(separator: ",") + "\n"
            }
            try text.write(toFile: "\(folder)/\(name).csv", atomically: true, encoding: .utf8)
        }
    }
}
