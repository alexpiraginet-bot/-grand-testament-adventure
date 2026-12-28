import XCTest
@testable import GTACore

/// The recordings that go on and on, and the bodies that walk with them. The limits come from the raw recordings, ranges within one stride, median of all:
/// Proud and Heavyset of 100STYLE for a slow walk, the people of the Carnegie Mellon files above 0.9 m/s. Those bend and stretch the elbow by 12 to 19 degrees.
final class MotionWalkTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil
    private func walk(_ choices: [MotionChoice] = Manner.upright.recordings, seed: UInt32 = 1) throws -> MotionWalk {
        try XCTUnwrap(MotionWalk(XCTUnwrap(try Walks.library.get().motions), choices, seed: seed))
    }

    /// What an eye sees in a walk: degrees and centimetres, each as the range within a stride.
    struct Life {
        var strides = 0, twist = 0.0, hipRoll = 0.0, shoulderRoll = 0.0, sway = 0.0, bob = 0.0, heel = 0.0, head = 0.0, nod = 0.0, lean = 0.0
        /// From the side: the least lean of the trunk, and the mean one of the line from the hips to the head.
        var least = 0.0, ear = 0.0
        var thumb = [0.0, 0.0]
        /// Left and right: the swing of the upper arm, how far the elbow is bent on the mean, and how much that changes.
        var arm = [0.0, 0.0], elbow = [0.0, 0.0], elbowMoves = [0.0, 0.0]
        /// Degrees between two strides that follow each other, over the turns of hips, shoulders, arms and elbows.
        var differs = 0.0

        init(_ film: [HeroFilmTests.Moment], from: Double) {
            typealias Look = HeroFilmTests.Look
            let part = film.filter { $0.time >= from }
            func at(_ m: HeroFilmTests.Moment, _ n: String) -> Triple { Look.local(m, Look.joint(m, n)) }
            /// Yaw and roll of the line from the right one to the left one.
            func line(_ m: HeroFilmTests.Moment, _ n: String) -> (Double, Double) { let d = at(m, "Right" + n) - at(m, "Left" + n); return (Look.degrees(d.z, d.x), Look.degrees(d.y, hypot(d.x, d.z))) }
            func bend(_ m: HeroFilmTests.Moment, _ s: String) -> Double {
                let u = (at(m, s + "ForeArm") - at(m, s + "Arm")).unit, v = (at(m, s + "Hand") - at(m, s + "ForeArm")).unit
                return acos(clamp(u.dot(v), -1, 1)) * 180 / .pi
            }
            func swing(_ m: HeroFilmTests.Moment, _ s: String) -> Double { let d = at(m, s + "ForeArm") - at(m, s + "Arm"); return Look.degrees(d.z, -d.y) }
            let hips = part.map { line($0, "UpLeg") }, ribs = part.map { line($0, "Arm") }
            let turns: [[Double]] = [hips.map(\.0), ribs.map(\.0), hips.map(\.1), ribs.map(\.1), part.map { swing($0, "Left") }, part.map { swing($0, "Right") }, part.map { bend($0, "Left") }, part.map { bend($0, "Right") }]
            let begins = part.indices.dropFirst().filter { part[$0].stands[0] && !part[$0 - 1].stands[0] }
            let whole = zip(begins, begins.dropFirst()).filter { $0.1 - $0.0 > 30 }.map { $0.0..<$0.1 }
            strides = whole.count
            guard !whole.isEmpty else { return }
            func median(_ x: [Double]) -> Double { x.sorted()[x.count / 2] }
            func range(_ x: [Double]) -> Double { median(whole.map { x[$0].max()! - x[$0].min()! }) }
            twist = range(zip(ribs, hips).map { $0.0 - $1.0 })
            (hipRoll, shoulderRoll) = (range(turns[2]), range(turns[3]))
            sway = range(part.map { (at($0, "LeftUpLeg").x + at($0, "RightUpLeg").x) * 50 })
            bob = range(part.map { Look.hips($0) * 100 })
            heel = range(part.map { Look.joint($0, "LeftFoot").y * 100 })
            head = range(part.map { at($0, "Head").x * 100 })
            let trunk = part.map { m in let d = at(m, "Neck") - at(m, "Hips"); return Look.degrees(d.z, d.y) }
            nod = range(trunk)
            lean = trunk.reduce(0, +) / Double(trunk.count)
            least = trunk.min()!
            ear = part.reduce(0) { let d = at($1, "Head") - at($1, "Hips"); return $0 + Look.degrees(d.z, d.y) } / Double(part.count)
            for (i, side) in ["Left", "Right"].enumerated() {
                // Across the hand to the side of the thumb, without what goes along it. Some hands have the names of their fingers the other way round.
                let ways = part.map { m -> Triple in
                    let wrist = at(m, side + "Hand"), along = (at(m, side + "HandMiddle1") - wrist).unit
                    var d = at(m, side + "HandIndex1") - at(m, side + "HandPinky1")
                    if d.dot(at(m, side + "HandThumb1") - wrist) < 0 { d = d * -1 }
                    return (d - along * d.dot(along)).unit
                }
                let sum = ways.reduce(Triple()) { $0 + $1 }
                thumb[i] = Look.degrees(i == 0 ? sum.x : -sum.x, sum.z)
            }
            for i in 0..<2 {
                arm[i] = range(turns[4 + i])
                elbow[i] = turns[6 + i].reduce(0, +) / Double(part.count)
                elbowMoves[i] = range(turns[6 + i])
            }
            var sum = 0.0, count = 0.0
            for (a, b) in zip(whole, whole.dropFirst()) {
                for k in 0..<40 {
                    let u = Double(k) / 40, i = a.lowerBound + Int(u * Double(a.count)), j = b.lowerBound + Int(u * Double(b.count))
                    for t in turns { sum += (t[i] - t[j]) * (t[i] - t[j]); count += 1 }
                }
            }
            differs = count > 0 ? (sum / count).squareRoot() : 0
        }
        var text: String {
            func f(_ x: Double) -> String { String(format: "%.1f", x) }
            return "twist \(f(twist)) roll \(f(hipRoll))/\(f(shoulderRoll)) sway \(f(sway)) bob \(f(bob)) heel \(f(heel)) head \(f(head)) nod \(f(nod)) lean \(f(lean)) arm \(f(arm[0]))/\(f(arm[1])) elbow \(f(elbow[0]))/\(f(elbow[1])) moves \(f(elbowMoves[0]))/\(f(elbowMoves[1])) thumb \(f(thumb[0]))/\(f(thumb[1])) least \(f(least)) ear \(f(ear)) differs \(f(differs)) strides \(strides)"
        }
    }

    /// He walks as a person was recorded. The even loop that was here before stood out by steps that were all the same: 0.4 degrees apart.
    func testHeWalksAsAPersonWasRecorded() throws {
        for (push, steps) in [(0.8, "calmo"), (1, "cheio")] {
            let film = try HeroFilmTests.film(HeroWalkTests.men[0], seconds: 14) { _ in (0, push, false) }, life = Life(film, from: 3), name = "\(steps): \(life.text)"
            if numbers { print("NUMEROS jesus", name) }
            XCTAssertGreaterThan(life.strides, 8, name)
            XCTAssertGreaterThan(life.differs, 2, "nenhum passo repete o outro, " + name)
            XCTAssertGreaterThan(life.twist, 14, "ombros contra o quadril, " + name)
            XCTAssertGreaterThan(life.hipRoll, 3.5, name)
            XCTAssertGreaterThan(life.shoulderRoll, 5, name)
            // The weight is seen to go from leg to leg.
            XCTAssertGreaterThan(life.sway, 3.6, name)
            XCTAssertLessThan(life.sway, 7, name)
            XCTAssertGreaterThan(life.bob, 2.5, name)
            XCTAssertLessThan(life.bob, 7, name)
            XCTAssertGreaterThan(life.heel, 11, "calcanhar atrás, " + name)
            for i in 0..<2 {
                XCTAssertGreaterThan(life.arm[i], 13, name)
                // As the arm hangs in the film that all of this is measured by. It was 27 to 42 until the forearm was seen to go before the belly.
                XCTAssertGreaterThan(life.elbow[i], 10, "braços esticados, " + name)
                XCTAssertLessThan(life.elbow[i], 25, "antebraços à frente da barriga, " + name)
                XCTAssertGreaterThan(life.elbowMoves[i], 12, name)
                // The thumb ahead and the palm to the thigh: 0 is straight ahead, more turns the back of the hand ahead, less opens the palm that way.
                XCTAssertGreaterThan(life.thumb[i], 0, "palma aberta para a frente, " + name)
                XCTAssertLessThan(life.thumb[i], 35, name)
            }
            // Upright and in command, with a calm head: from the side the neck stands over the hips or a hair ahead of them, never behind, and so do the ears.
            XCTAssertGreaterThan(life.lean, 1, name)
            XCTAssertLessThan(life.lean, 4, name)
            XCTAssertGreaterThan(life.least, -1, "inclinado para trás, " + name)
            XCTAssertGreaterThan(life.ear, 0, name)
            XCTAssertLessThan(life.ear, 5, name)
            XCTAssertLessThan(life.nod, 5, name)
            XCTAssertLessThan(life.head, 12, name)
        }
    }

    /// Who walks calmly with empty hands lets them hang beside his thighs. From behind they are seen there: outside the outline of trunk and skirt and below
    /// the hips in six of eight moments of every stride, his right one and both of the others. His left one is under the mantle.
    func testTheHandsAreSeenFromBehindBesideTheThighs() throws {
        typealias Look = HeroFilmTests.Look
        for (n, man) in HeroWalkTests.men.enumerated() {
            guard let body = try? Repo.data("ios/PrivateAssets/\(man.0).glb") else { throw XCTSkip("no private model here") }
            let model = try SkinnedModel(glb: body, walk: "walk")
            let ofArms = model.jointNames.map { name in ["LeftArm", "RightArm", "ForeArm", "Hand", "sleeve"].contains { name.contains($0) } }
            let trunk = model.vertices.indices.filter { i in
                let v = model.vertices[i], w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w]
                return (0..<4).reduce(Float(0)) { $0 + (ofArms[Int(v.joints[$1])] ? w[$1] : 0) } < 0.3
            }
            for push in n == 0 ? [0.743, 1] : [0.743] {
                /// To his right and up, metres.
                var skins: [[SIMD2<Float>]] = []
                let film = try HeroFilmTests.film(man, seconds: 9, skin: { t, v in skins.append(t > 3 ? trunk.map { SIMD2(v[$0].x, v[$0].y) } : []) }) { _ in (0, push, false) }
                let falls = film.indices.dropFirst().filter { film[$0].time > 3 && film[$0].stands[0] && !film[$0 - 1].stands[0] }
                XCTAssertGreaterThan(falls.count, 4)
                for (side, sign) in [("Left", -1.0), ("Right", 1)] where n > 0 || side == "Right" {
                    var seen: [Int] = [], bends: [Double] = [], folds = 0.0, eighths = [Double](repeating: 0, count: 8)
                    for (a, b) in zip(falls, falls.dropFirst()) {
                        seen.append((0..<8).filter { k in
                            let i = a + (b - a) * k / 8, m = film[i], hand = (Look.local(m, Look.joint(m, side + "Hand")) + Look.local(m, Look.joint(m, side + "HandMiddle1"))) * 0.5
                            let edge = skins[i].filter { abs(Double($0.y) - hand.y) < 0.05 }.map { Double($0.x) * sign }.max() ?? 0
                            return hand.x * sign > edge && hand.y < Look.hips(m)
                        }.count)
                        for i in a..<b {
                            func at(_ j: String) -> Triple { Look.joint(film[i], side + j) }
                            func turn(_ a: String, _ b: String, _ c: String) -> Double { acos(clamp((at(b) - at(a)).unit.dot((at(c) - at(b)).unit), -1, 1)) * 180 / .pi }
                            bends.append(turn("Arm", "ForeArm", "Hand"))
                            for k in 0..<8 where i == a + (b - a) * k / 8 { eighths[k] += bends.last! / Double(falls.count - 1) }
                            folds += turn("Hand", "HandMiddle1", "HandMiddle3")
                        }
                    }
                    bends.sort()
                    let name = "\(man.0) \(push) \(side): \(seen) de 8, cotovelo \(Int(bends[bends.count / 20])) a \(Int(bends[bends.count * 19 / 20]))°, média \(Int(bends.reduce(0, +) / Double(bends.count)))°, dedos \(Int(folds / Double(bends.count)))°"
                    if numbers { print("NUMEROS mão \(name); pela passada \(eighths.map { Int($0.rounded()) })") }
                    XCTAssertGreaterThanOrEqual(seen.min()!, 6, name)
                    XCTAssertGreaterThan(bends[bends.count / 20], 8, name)
                    XCTAssertLessThan(bends[bends.count * 19 / 20], 29, name)
                    XCTAssert(24...50 ~= folds / Double(bends.count), "neither a board nor a claw, " + name)
                }
            }
        }
    }

    /// The four walk each in his own manner, and nobody in step with the next one.
    func testTheFourWalkEachInHisOwnWay() throws {
        var films: [(String, [HeroFilmTests.Moment], Life)] = []
        for man in HeroWalkTests.men {
            let film = try HeroFilmTests.film(man, seconds: 14) { _ in (0, 0.8, false) }, life = Life(film, from: 3)
            if numbers { print("NUMEROS", man.0, life.text) }
            XCTAssertGreaterThan(life.differs, 2, "\(man.0) \(life.text)")
            XCTAssertGreaterThan(life.twist, 12, "\(man.0) \(life.text)")
            XCTAssertGreaterThan(max(life.arm[0], life.arm[1]), 12, "\(man.0) \(life.text)")
            XCTAssertLessThan(life.bob, 7.5, "\(man.0) \(life.text)")
            for i in 0..<2 { XCTAssert(10...25 ~= life.elbow[i], "\(man.0) \(life.text)") }
            films.append((man.0, film, life))
        }
        for i in films.indices {
            for j in films.indices where j > i {
                // Moments at which both have the same feet on the ground. In step that would be nearly all of them.
                let a = films[i].1.filter { $0.time > 6 }, b = films[j].1.filter { $0.time > 6 }, same = zip(a, b).filter { $0.stands == $1.stands }.count
                XCTAssertLessThan(Double(same) / Double(a.count), 0.85, "\(films[i].0) e \(films[j].0) em passo igual")
            }
        }
    }

    /// Whatever the stick does, every foot stays where it came down, and nothing of the body jumps when the recording goes on somewhere else.
    func testNoFootSlidesAndNoSeamShows() throws {
        for man in HeroWalkTests.men {
            for (name, stick) in [("anda", { _ in (0, 0.8, false) }), ("muda", { t in (0, 0.72 + 0.28 * sin(t * 0.8), false) }), ("curvas", { t in (0.6 * sin(t * 0.7), 0.7, false) })] as [(String, (Double) -> (Double, Double, Bool))] {
                let film = try HeroFilmTests.film(man, seconds: 12, stick), joints = HeroFilmTests.watched
                var worst = 0.0, when = 0.0
                for i in 0..<2 {
                    let ankle = joints.firstIndex(of: ["Left", "Right"][i] + "Foot")!
                    var from: Triple?, low = 0.0
                    for (a, b) in zip(film, film.dropFirst()) where b.time > 0.5 {
                        guard a.stands[i], b.stands[i] else { from = nil; continue }
                        // The point of the sole under the ball, from where it lies still until the heel is up. Then the foot rolls on over its toes.
                        if from == nil, abs(b.balls[i].y - a.balls[i].y) < 0.0005 { (from, low) = (b.balls[i], b.at[ankle].y) }
                        guard let f = from, b.at[ankle].y < low + 0.045 else { continue }
                        let slid = hypot(b.balls[i].x - f.x, b.balls[i].z - f.z)
                        if slid > worst { (worst, when) = (slid, b.time) }
                    }
                }
                if numbers { print("NUMEROS \(man.0) \(name) desliza \(worst) em \(when)") }
                XCTAssertLessThan(worst, name == "curvas" ? 0.03 : 0.015, "\(man.0) \(name) desliza em \(when)")
                // How suddenly a joint changes its speed. A knee that folds under the lifted heel is quick, the body above it never is.
                var knees = (0.0, ""), body = (0.0, "")
                for (a, b, c) in zip(zip(film, film.dropFirst()), film.dropFirst(2)).map({ ($0.0, $0.1, $1) }) where b.time > 0.5 {
                    for (k, joint) in joints.enumerated() where !joint.contains("Foot") && !joint.contains("Toe") {
                        let u = HeroFilmTests.Look.local(b, b.at[k]) - HeroFilmTests.Look.local(a, a.at[k]), v = HeroFilmTests.Look.local(c, c.at[k]) - HeroFilmTests.Look.local(b, b.at[k]), jump = (v - u).length * 60
                        let isKnee = joint == "LeftLeg" || joint == "RightLeg", at = "\(joint) em \(String(format: "%.2f", b.time))"
                        if isKnee, jump > knees.0 { knees = (jump, at) }
                        if !isKnee, jump > body.0 { body = (jump, at) }
                    }
                }
                if numbers { print("NUMEROS \(man.0) \(name) joelho \(knees) corpo \(body)") }
                if numbers, let t = ProcessInfo.processInfo.environment["EM"].flatMap(Double.init), man.0 == ProcessInfo.processInfo.environment["QUEM"], name == ProcessInfo.processInfo.environment["COMO"] {
                    for m in film where abs(m.time - t) < 0.12 {
                        func p(_ j: String) -> String { let v = HeroFilmTests.Look.local(m, HeroFilmTests.Look.joint(m, j)); return String(format: "%5.1f %5.1f %5.1f", v.x * 100, v.y * 100, v.z * 100) }
                        print("NUMEROS z", String(format: "%.3f %.2f %.0f", m.time, m.speed, m.heading * 57.3), m.stands, "E", p("LeftLeg"), "/", p("LeftFoot"), "D", p("RightLeg"), "/", p("RightFoot"), "anca", p("Hips"), "mao", p("RightArm"), "/", p("RightForeArm"), "/", p("RightHand"), "/", p("RightHandIndex1"))
                    }
                }
                XCTAssertLessThan(knees.0, 4.5, "\(man.0) \(name): \(knees.1)")
                XCTAssertLessThan(body.0, 1.8, "\(man.0) \(name): \(body.1)")
            }
        }
    }

    /// Beside a corner of the hall a foot had two places along the way, and leapt from one to the other within one picture.
    func testNoRecordedFootLeaps() throws {
        let library = try XCTUnwrap(try Walks.library.get().motions)
        for name in ["largo", "firme", "calmo", "abatido", "recolhido", "curvado", "alegre", "ombros", "cesto"] {
            let take = library.takes[try XCTUnwrap(library.take(name))]
            var pose = WalkPose(), worst = 0.0
            for p in take.pieces {
                let q = library.pieces[p]
                var left: [Triple] = [], right: [Triple] = []
                for i in q.start..<q.start + q.count {
                    library.sample(Double(i), q, mirrored: false, into: &pose)
                    left.append(Triple(pose.left) * WalkPose.leg); right.append(Triple(pose.right) * WalkPose.leg)
                }
                for feet in [left, right] { for i in 1..<feet.count - 1 { worst = max(worst, (feet[i + 1] - feet[i] * 2 + feet[i - 1]).length) } }
            }
            if numbers { print(String(format: "NUMEROS salto \(name): %.2f cm", worst * 100)) }
            XCTAssertLessThan(worst, 0.04, "\(name): a foot leaps")
        }
    }

    /// The search has to be cheap: many walk at the same time.
    func testTheSearchIsCheap() throws {
        var w = try walk(), jumps = 0
        w.begin(left: true, done: 0, speed: 1.45, leg: 0.87)
        let before = DispatchTime.now().uptimeNanoseconds, frames = 6000
        for i in 0..<frames {
            let v = 1.45 + 0.4 * sin(Double(i) / 90)
            if w.seek(1 / 60, speed: v, turning: 0, leg: 0.87) { jumps += 1 }
            w.advance(1 / 60, speed: v, strideRate: MotionWalk.cadence(v, leg: 0.87), leg: 0.87)
        }
        let each = Double(DispatchTime.now().uptimeNanoseconds - before) / Double(frames) / 1e6
        if numbers { print("NUMEROS busca \(each) ms por quadro, \(jumps) emendas em 100 s") }
        XCTAssertGreaterThan(jumps, 20)
        #if !DEBUG
        XCTAssertLessThan(each, 0.05)
        #endif
    }

    /// Neither time nor length gives way by more than 15 percent.
    func testHowFarTheRecordingsAreBent() throws {
        for m in [Manner.upright, .heavy, .common, .hurried, .cheerful] {
            for v in [0.9, 1.2, 1.45, 1.7, 1.9] {
                var w = try walk(m.recordings), rate = 0.0, reach = 0.0
                w.begin(left: true, done: 0, speed: v, leg: 0.87)
                for i in 0..<900 {
                    _ = w.seek(1 / 60, speed: v, turning: 0, leg: 0.87)
                    w.advance(1 / 60, speed: v, strideRate: MotionWalk.cadence(v, leg: 0.87), leg: 0.87)
                    if i >= 300 { rate += w.rate / 600; reach += w.reach / 600 }
                }
                if numbers { print("NUMEROS \(m) \(v): tempo \(String(format: "%.2f", rate)) passo \(String(format: "%.2f", reach)) \(w.take)") }
                XCTAssertEqual(rate, 1, accuracy: 0.15, "\(m) a \(v): tempo")
                XCTAssertEqual(reach, 1, accuracy: 0.15, "\(m) a \(v): passo")
            }
        }
    }
}
