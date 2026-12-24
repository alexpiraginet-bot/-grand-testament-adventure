import XCTest
@testable import GTACore

/// The scene the owner measures the game by, 11 to 14.5 s of his film: two fishermen bent over their net, who burst out of the water and slow down on the sand.
final class WadingTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil

    struct Look {
        var time = 0.0, speed = 0.0, depth = 0.0
        /// Degrees that the line from the hips to the neck leans ahead, and metres of the hips over the soles.
        var lean = 0.0, hips = 0.0
        /// Metres: each knee over the ground and each hand out from the shoulder, left and right, and each ankle over the bed.
        var knees = [0.0, 0.0], hands = [0.0, 0.0], ankles = [0.0, 0.0]
        var isDown = [true, true]

        init(_ d: Disciple, _ time: Double) {
            let rig = d.body.rig, away = Rotation3(yaw: d.heading), floor = Triple(d.place)
            func at(_ name: String) -> Triple { away.turning(rig[name]!.world.position - floor) }
            let hip = at("Hips"), neck = at("Neck")
            (self.time, speed, depth) = (time, d.speed, d.water)
            (lean, hips) = (atan2(hip.z - neck.z, neck.y - hip.y) * 180 / .pi, hip.y)
            for (i, (side, sign)) in [("Left", -1.0), ("Right", 1)].enumerated() {
                knees[i] = at(side + "Leg").y
                hands[i] = (at(side + "Hand").x - at(side + "Arm").x) * sign
                ankles[i] = at(side + "Foot").y
                isDown[i] = d.body.feet!.legs[i].isStance
            }
        }
    }

    /// Everything that both do from the word until they stand before him, `after` seconds of work at the net.
    static func called(after: Double) throws -> (work: [Look], coming: [[Look]], game: GameSimulation) {
        let g = try DiscipleTests.game(mission: 1, at: Vec2(-204.5, 433.8), looking: 1.67, walks: try Walks.library.get()), calling = try XCTUnwrap(g.calling)
        let two = [try XCTUnwrap(calling[.simao]), try XCTUnwrap(calling[.andre])]
        var work: [Look] = [], coming: [[Look]] = [[], []]
        for f in 0..<Int(after * 60) { _ = g.update(1.0 / 60, GameInput(), now: 1); work.append(Look(two[f % 2], Double(f) / 60)) }
        var press = GameInput()
        press.action = true
        _ = g.update(1.0 / 60, press, now: 1)
        for f in 0..<300 {
            _ = g.update(1.0 / 60, GameInput(), now: 1)
            for i in 0..<2 { coming[i].append(Look(two[i], Double(f) / 60)) }
        }
        return (work, coming, g)
    }

    func testTheyBurstOutOfTheirWork() throws {
        let (work, coming, _) = try Self.called(after: 9)
        // At the net one of them is always deep over it; to throw it he stands up.
        XCTAssertGreaterThan(work.map(\.lean).max()!, 24)
        XCTAssertLessThan(work.map(\.lean).min()!, 9)
        var falls = 0.0
        for (name, way) in zip(["simao", "andre"], coming) {
            if numbers {
                for m in way where Int((m.time * 60).rounded()) % 6 == 0 {
                    print("NUMEROS \(name)", ([m.time, m.speed, m.depth, m.lean, m.hips] + m.knees + m.hands + m.ankles).map { String(format: "%.2f", $0) }.joined(separator: " "), m.isDown)
                }
            }
            func mean(_ part: [Look], _ value: (Look) -> Double) -> Double { part.map(value).reduce(0, +) / Double(max(1, part.count)) }
            let start = try XCTUnwrap(way.first { $0.speed > 1.2 }?.time, name), last = way.last!
            let burst = way.filter { $0.time >= start && $0.time < start + 0.9 }, wet = way.filter { $0.speed > 2.5 && $0.depth > 0.05 }
            let later = way.filter { $0.speed > 1.7 && $0.time > start + 1.15 }, walk = way.filter { $0.speed > 0.8 && $0.speed < 1.7 && $0.time > start + 1 }
            XCTAssertGreaterThan(start, 0.5, "\(name): he hears it first")
            XCTAssertLessThan(start, 1.6, name)
            if numbers { print("NUMEROS", name, String(format: "parte %.2f inclina %.1f %.1f %.1f", start, mean(burst, \.lean), mean(later, \.lean), mean(walk, \.lean))) }
            // The first strides fall ahead, and he comes up as the water gets shallow.
            falls += mean(burst, \.lean) / 2
            XCTAssertEqual(mean(burst, \.lean), 19, accuracy: 4, name)
            XCTAssertGreaterThan(later.count, 12, name)
            XCTAssertLessThan(mean(later, \.lean), mean(burst, \.lean) - 5, name)
            XCTAssertLessThan(mean(walk, \.lean), 9, name)
            XCTAssertLessThan(burst.map(\.hips).min()!, last.hips - 0.08, "\(name): he drops into it")
            // Knees over the water and arms out for his balance.
            XCTAssertGreaterThan(wet.flatMap(\.knees).max()!, last.knees.max()! + 0.11, name)
            XCTAssertGreaterThan(mean(wet) { ($0.hands[0] + $0.hands[1]) / 2 }, mean(walk) { ($0.hands[0] + $0.hands[1]) / 2 } + 0.06, name)
            // A walk of some steps before he stands.
            XCTAssertGreaterThan(walk.count, 25, name)
            XCTAssertLessThan(last.speed, 0.1, name)
            XCTAssertLessThan(abs(last.lean), 6, name)
        }
        // The recorded start alone gives 16.
        XCTAssertGreaterThan(falls, 18)
        XCTAssertLessThan(falls, 21)
    }

    /// Spray over every foot that goes in and foam where it was, for a second or two, and nothing on the sand.
    func testTheirFeetThrowUpTheWater() throws {
        let g = try DiscipleTests.game(mission: 1, at: Vec2(-204.5, 433.8), looking: 1.67, walks: try Walks.library.get()), d = try XCTUnwrap(g.calling?[.simao])
        for _ in 0..<540 { _ = g.update(1.0 / 60, GameInput(), now: 1) }
        var press = GameInput(), most = 0, foam = 0, high = 0.0, left = 0.0, wide = 0.0
        press.action = true
        _ = g.update(1.0 / 60, press, now: 1)
        let before = d.wake.splashed
        for f in 0..<540 {
            _ = g.update(1.0 / 60, GameInput(), now: 1)
            (most, foam) = (max(most, d.wake.spray.count), max(foam, d.wake.lace.count))
            for s in d.wake.spray { high = max(high, Double(s.place.y)); wide = max(wide, Double(hypot(s.place.x - Float(d.pos.x), s.place.z - Float(d.pos.z)))) }
            if !d.wake.lace.isEmpty { left = Double(f) / 60 }
            if f > 0, d.speed > 0.5, d.water <= 0 { XCTAssertTrue(d.wake.spray.allSatisfy { $0.place.y < 1.2 }) }
        }
        if numbers { print("NUMEROS agua", most, foam / FootSplash.laceVertices, String(format: "alto %.2f largo %.2f ate %.2f", high, wide, left), d.wake.splashed - before) }
        XCTAssertGreaterThan(d.wake.splashed - before, 5)
        XCTAssertGreaterThan(most, 25)
        XCTAssertLessThanOrEqual(most, FootSplash.mostSpray)
        XCTAssertGreaterThan(foam, 4 * FootSplash.laceVertices)
        XCTAssertLessThanOrEqual(foam, FootSplash.mostVertices)
        XCTAssertGreaterThan(high, 0.3)
        XCTAssertLessThan(high, 1.3)
        XCTAssertTrue(d.wake.lace.isEmpty && d.wake.spray.isEmpty, "the lake is still again")
        let picture = try XCTUnwrap(g.calling).picture(eye: g.hero.pos, fine: true)
        XCTAssertTrue(picture.lace.isEmpty && picture.spray.isEmpty)
    }

    /// The faster a foot comes down, the more it throws and the higher; the frame rate makes no difference, and dry ground gives nothing.
    func testAFasterFootThrowsMore() {
        func run(_ speed: Double, rate: Double, deep: Double = 0.12) -> (most: Double, high: Double, laces: Int) {
            var s = FootSplash(), sum = 0.0, high = 0.0, laces = 0, t = 0.0
            // Two strides of a foot that comes down ahead of him, while he goes north.
            while t < 2.6 {
                let step = speed * 0.7, z = -speed * t
                let balls = [0.0, 0.5].enumerated().map { i, late -> Point3 in
                    let k = (t / 0.7 + late).truncatingRemainder(dividingBy: 1), swing = max(0, k - 0.5) * 2
                    return Point3(x: i == 0 ? -0.1 : 0.1, y: -deep + 0.01 + sin(.pi * swing) * (0.09 + 0.07 * speed), z: z + (k < 0.5 ? (k - 0.25) * step : (0.75 - k) * step))
                }
                s.update(1 / rate, balls: balls, heading: 0, speed: speed, depth: deep, isWet: true, wave: { _, _ in 0 }, bed: { _, _ in -deep })
                t += 1 / rate
                // Not the water that he throws up when he sets off.
                guard t > 1.1 else { continue }
                sum += Double(s.spray.count) / rate
                for p in s.spray { high = max(high, Double(p.place.y)) }
                laces = max(laces, s.foam.count / FootSplash.laceVertices)
            }
            return (sum, high, laces)
        }
        let walk = run(1.2, rate: 60), fast = run(4, rate: 60), slow = run(4, rate: 30), dry = run(4, rate: 60, deep: 0)
        if numbers {
            print("NUMEROS pe", walk, fast, slow, dry)
            let from = Date()
            for _ in 0..<50 { _ = run(4, rate: 60) }
            print("NUMEROS custo", String(format: "%.4f ms por quadro", Date().timeIntervalSince(from) * 1000 / (50 * 2.6 * 60)))
        }
        XCTAssertGreaterThan(fast.most, 1.5 * walk.most)
        XCTAssertGreaterThan(fast.high, walk.high)
        XCTAssertEqual(slow.most, fast.most, accuracy: 0.35 * fast.most)
        XCTAssertGreaterThan(fast.laces, 3)
        XCTAssertEqual(dry.most, 0)
        XCTAssertEqual(dry.laces, 0)
    }

    /// Jesus runs through the same water: it splashes as much, but he stays upright and his arms stay near him.
    func testJesusStaysUprightInTheWater() throws {
        let g = try DiscipleTests.game(mission: 1, at: Vec2(-206.5, 433), looking: 1.57, walks: try Walks.library.get())
        guard let glb = try? Repo.data("ios/PrivateAssets/jesus.glb") else { throw XCTSkip("sem o corpo privado") }
        XCTAssertTrue(g.wear(try SkinnedModel(glb: glb), walks: try Walks.library.get()))
        let body = try XCTUnwrap(g.body)
        var run = GameInput(), lean: [Double] = [], most = 0, laces = 0
        run.moveY = 1
        run.run = true
        for f in 0..<150 {
            _ = g.update(1.0 / 60, run, now: 1)
            guard f > 20 else { continue }
            let away = Rotation3(yaw: g.hero.heading), hip = away.turning(body.rig["Hips"]!.world.position), neck = away.turning(body.rig["Neck"]!.world.position)
            let now = atan2(hip.z - neck.z, neck.y - hip.y) * 180 / .pi
            if numbers, f % 4 == 0 { print("NUMEROS j", f, String(format: "%.2f %.2f %.1f floor %.2f", g.pace, g.motion.depth, now, g.world.floor(g.hero.pos.x, g.hero.pos.z))) }
            guard g.motion.depth > 0.02 else { continue }
            lean.append(now)
            (most, laces) = (max(most, g.shore.spray.count), max(laces, g.shore.lace.count / FootSplash.laceVertices))
        }
        if numbers { print("NUMEROS jesus", lean.count, lean.min() ?? 0, lean.max() ?? 0, most, laces) }
        XCTAssertGreaterThan(lean.count, 40)
        XCTAssertLessThan(lean.reduce(0, +) / Double(max(1, lean.count)), 8)
        XCTAssertLessThan(lean.max() ?? 90, 12)
        XCTAssertGreaterThan(most, 25)
        XCTAssertGreaterThan(laces, 2)
    }

    /// Simon's boat lies in the water beside them: solid, clear of the net and of the way that they come.
    func testTheirBoatLiesBesideThem() throws {
        let g = try DiscipleTests.game(mission: 1, at: Vec2(-204.5, 433.8), looking: 1.67, walks: try Walks.library.get()), calling = try XCTUnwrap(g.calling), boat = calling.own
        XCTAssertLessThan(distance(Vec2(boat.pose.x, boat.pose.z), calling[.andre]!.pos), 12)
        XCTAssertTrue(boat.holds(boat.pose.x, boat.pose.z))
        XCTAssertFalse(g.canStand(Vec2(boat.pose.x, boat.pose.z)))
        XCTAssertEqual(calling.picture(eye: g.hero.pos, fine: true).boats.count, 2)
        for name in [Disciple.Name.simao, .andre] {
            let d = calling[name]!
            for k in 0...20 {
                let p = Vec2(d.pos.x + (g.hero.pos.x - d.pos.x) * Double(k) / 20, d.pos.z + (g.hero.pos.z - d.pos.z) * Double(k) / 20)
                XCTAssertFalse(boat.holds(p.x, p.z, pad: 0.4), "\(name) \(k)")
            }
        }
        for a in stride(from: 0.0, to: 2 * .pi, by: 0.2) {
            let c = calling.target, p = Vec2(c.x + cos(a) * 2.15, c.z + sin(a) * 2.15)
            XCTAssertFalse(boat.holds(p.x, p.z), "the net lies on it")
        }
    }
}
