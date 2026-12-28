import XCTest
@testable import GTACore

/// The people of the street near him walk from recordings that go on and on: no foot slides, no step repeats the last one, nobody walks in step with his neighbour,
/// and whoever comes nearer is never seen to change from the even stride of those farther away.
final class StreetGaitTests: XCTestCase {
    private let numbers = ProcessInfo.processInfo.environment["NUMEROS"] != nil
    static let specs: [PersonSpec] = {
        let first = try! PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values.map { $0 }
        return (first + ((try? JSONDecoder().decode([PersonSpec].self, from: Repo.data("ios/Dados/pessoas.json"))) ?? [])).sorted { $0.id < $1.id }
    }()

    /// The soles of somebody as they are drawn: heel, ball and tip of each foot in the world. The skin under the ball goes with the foot and with the toes.
    struct Soles {
        private let points: [[(joint: Int, at: Float3)]]
        init(_ spec: PersonSpec) {
            let j = spec.rig.joints, k = spec.rig.height / 1.7
            points = [9, 21].map { a in
                let ankle = j[a].pivot, ball = j[a + 1].pivot
                return [(a, Float3(Float(ankle[0]), 0, Float(ankle[2] - 0.05 * k))), (a, Float3(Float(ball[0]), 0, Float(ball[2]))), (a + 1, Float3(Float(ball[0]), 0, Float(ball[2]))), (a + 1, Float3(Float(ball[0]), 0, Float(ball[2] + 0.06 * k)))]
            }
        }
        func callAsFunction(_ root: Mat4, _ joints: [Mat4]) -> [[Float3]] { points.map { $0.map { root.point(joints[$0.joint].point($0.at)) } } }
    }

    /// Centimetres that a foot creeps in each step, from the strike of the heel until the tip leaves: the way of whichever point of the sole is lowest.
    struct Slip {
        private var last: [[Float3]]?, open = [0.0, 0.0], firm = [0.0, 0.0], frames = [0, 0], pause = [0, 0]
        private(set) var steps: [Double] = []
        /// The same, only while the sole touches the ground within four millimetres.
        private(set) var touching: [Double] = []
        mutating func add(_ soles: [[Float3]], ground: Double, speed: Double, dt: Double) {
            defer { last = soles }
            guard let last else { return }
            for f in 0..<2 {
                let low = soles[f].indices.min { soles[f][$0].y < soles[f][$1].y }!, a = last[f][low], b = soles[f][low], way = Double(hypot(b.x - a.x, b.z - a.z))
                // A foot that goes ahead is faster than the body.
                if Double(b.y) - ground < 0.013, way / dt < 0.62 * speed {
                    (open[f], frames[f], pause[f]) = (open[f] + way * 100, frames[f] + 1, 0)
                    if max(Double(a.y), Double(b.y)) - ground < 0.004 { firm[f] += way * 100 }
                } else {
                    pause[f] += 1
                    if pause[f] == 5 {
                        if Double(frames[f]) * dt > 0.2 { steps.append(open[f]); touching.append(firm[f]) }
                        (open[f], firm[f], frames[f]) = (0, 0, 0)
                    }
                }
            }
        }
        var text: String {
            let s = steps.sorted(), t = touching.sorted()
            return s.isEmpty ? "nenhum passo" : String(format: "%d passos, mediana %.2f, 9 de 10 abaixo de %.2f, pior %.2f cm; tocando %.2f, %.2f, %.2f", s.count, s[s.count / 2], s[s.count * 9 / 10], s.last!, t[t.count / 2], t[t.count * 9 / 10], t.last!)
        }
    }

    /// Somebody who walks straight ahead, before a camera that is always as far from him.
    struct Walker {
        let actor: PersonActor, soles: Soles, spec: PersonSpec
        var state: FigureState, distance: Double
        init(_ spec: PersonSpec, _ m: Manner, phase: Double = 1.3, distance: Double = 6, load: Bool = false, id: Int = 0) throws {
            (actor, soles, self.spec, self.distance) = (PersonActor(PersonFigure(spec, walks: try Walks.library.get())), Soles(spec), spec, distance)
            state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0.6, phase: phase, isNear: distance < 10, load: load, manner: m)
        }
        mutating func step(_ dt: Double, _ speed: Double, turning: Double = 0) {
            state.heading += turning * dt
            state.at.x += sin(state.heading) * speed * dt
            state.at.z -= cos(state.heading) * speed * dt
            state.speed = speed
            state.time += dt
            actor.update(state, dt: dt, distance: distance, portrait: false)
        }
        /// In his own axes: x to his right, z ahead, metres from the ground under him.
        func own(_ j: Int) -> Triple {
            let p = actor.joint(j), x = p.x - state.at.x, z = p.z - state.at.z, s = sin(state.heading), c = cos(state.heading)
            return Triple(c * x + s * z, p.y - state.at.y, s * x - c * z)
        }
    }

    /// What an eye sees, in degrees and centimetres: each the range within a stride, the median of all strides.
    struct Life {
        var strides = 0, twist = 0.0, shoulderRoll = 0.0, sway = 0.0, bob = 0.0, heel = 0.0, arm = 0.0, elbow = 0.0, lean = 0.0, differs = 0.0, raised = 0.0
        init(_ frames: [[Triple]]) {
            func degrees(_ a: Double, _ b: Double) -> Double { atan2(a, b) * 180 / .pi }
            // 0 hips, 1 2 thighs, 3 4 arms, 5 6 fore, 7 8 hands, 9 neck, 10 11 ankles
            func yaw(_ f: [Triple], _ a: Int) -> Double { let d = f[a + 1] - f[a]; return degrees(d.z, d.x) }
            func roll(_ f: [Triple], _ a: Int) -> Double { let d = f[a + 1] - f[a]; return degrees(d.y, hypot(d.x, d.z)) }
            func swing(_ f: [Triple], _ i: Int) -> Double { let d = f[5 + i] - f[3 + i]; return degrees(d.z, -d.y) }
            func bend(_ f: [Triple], _ i: Int) -> Double { let u = (f[5 + i] - f[3 + i]).unit, v = (f[7 + i] - f[5 + i]).unit; return acos(clamp((u * v).sum(), -1, 1)) * 180 / .pi }
            let turns: [[Double]] = [frames.map { yaw($0, 1) }, frames.map { yaw($0, 3) }, frames.map { roll($0, 1) }, frames.map { roll($0, 3) }, frames.map { swing($0, 0) }, frames.map { swing($0, 1) },
                                     frames.map { bend($0, 0) }, frames.map { bend($0, 1) }]
            // A stride begins when the left ankle passes the right one on its way ahead.
            var begins: [Int] = []
            for i in frames.indices.dropFirst() where frames[i][10].z > frames[i][11].z && frames[i - 1][10].z <= frames[i - 1][11].z && i - (begins.last ?? -99) > 24 { begins.append(i) }
            let whole = zip(begins, begins.dropFirst()).map { $0.0..<$0.1 }
            strides = whole.count
            guard whole.count > 2 else { return }
            func range(_ x: [Double]) -> Double { let r = whole.map { x[$0].max()! - x[$0].min()! }.sorted(); return r[r.count / 2] }
            twist = range(zip(turns[0], turns[1]).map { $0.0 - $0.1 })
            shoulderRoll = range(turns[3])
            sway = range(frames.map { ($0[1].x + $0[2].x) * 50 })
            bob = range(frames.map { $0[0].y * 100 })
            heel = range(frames.map { $0[10].y * 100 })
            arm = (range(turns[4]) + range(turns[5])) / 2
            elbow = (turns[6] + turns[7]).reduce(0, +) / Double(2 * frames.count)
            lean = frames.reduce(0) { let d = $1[9] - $1[0]; return $0 + degrees(d.z, d.y) } / Double(frames.count)
            // How far a forearm ever goes up before him.
            raised = frames.map { f in (0..<2).map { let d = f[7 + $0] - f[5 + $0]; return degrees(d.z, -d.y) }.max()! }.max()!
            var sum = 0.0, count = 0.0
            for (a, b) in zip(whole, whole.dropFirst()) {
                for k in 0..<40 {
                    let i = a.lowerBound + k * a.count / 40, j = b.lowerBound + k * b.count / 40
                    for t in turns { sum += (t[i] - t[j]) * (t[i] - t[j]); count += 1 }
                }
            }
            differs = (sum / count).squareRoot()
        }
        var text: String {
            String(format: "%d passadas, torção %.1f, ombros %.1f, balanço %.1f, sobe %.1f, calcanhar %.1f, braço %.1f, cotovelo %.0f, inclina %.1f, difere %.2f, ergue %.0f", strides, twist, shoulderRoll, sway, bob, heel, arm, elbow, lean, differs, raised)
        }
    }
    static let watched = [0, 7, 19, 12, 24, 13, 25, 14, 26, 4, 9, 21]

    /// Straight ahead for so many seconds, after the first two.
    private func walk(_ m: Manner, _ n: Int, _ v: Double, distance: Double, seconds: Double = 18, load: Bool = false) throws -> (slip: Slip, life: Life, spec: PersonSpec, isLed: Bool) {
        var w = try Walker(Self.specs[n % Self.specs.count], m, distance: distance, load: load), slip = Slip(), frames: [[Triple]] = []
        for i in 0..<Int(120 + seconds * 60) {
            w.step(1 / 60, v * clamp(Double(i) / 30))
            guard i > 120 else { continue }
            slip.add(w.soles(w.actor.root, w.actor.joints), ground: 0, speed: v, dt: 1 / 60)
            frames.append(Self.watched.map { w.own($0) })
        }
        return (slip, Life(frames), w.spec, w.actor.isLed)
    }
    private func middle(_ x: [Double]) -> Double { x.sorted()[x.count / 2] }

    func testNearHimNoFootSlidesAndNoStrideIsLikeTheLast() throws {
        for (n, m) in Manner.allCases.enumerated() {
            let v = min(0.95, m.fastest * 0.75), near = try walk(m, n, v, distance: 6)
            if numbers {
                let far = try walk(m, n, v, distance: 14)
                print("NUMEROS longe \(m) \(far.spec.id) a \(String(format: "%.2f", v)): \(far.slip.text); \(far.life.text)")
                print("NUMEROS perto \(m) \(near.spec.id) a \(String(format: "%.2f", v)): \(near.slip.text); \(near.life.text)")
            }
            // The lame, the blind and who leans on a staff keep the walk that was made for them.
            XCTAssertEqual(near.isLed, m.steps(isLoaded: false) != nil, "\(m)")
            guard near.isLed else { continue }
            XCTAssertGreaterThan(near.slip.steps.count, 20, "\(m)")
            XCTAssertLessThan(middle(near.slip.touching), 1.7, "\(m): the sole creeps over the ground")
            XCTAssertLessThan(middle(near.slip.steps), 3, "\(m): the foot slides")
            XCTAssertLessThan(near.slip.steps.max()!, 5.5, "\(m): a foot slides")
            XCTAssertGreaterThan(near.life.differs, 1.5, "\(m): every stride is the same")
            XCTAssertGreaterThan(near.life.twist, 14, "\(m): a stiff trunk")
            XCTAssertGreaterThan(near.life.heel, 9.5, "\(m): he does not lift his heels")
            XCTAssert(2.5...13 ~= near.life.sway, "\(m) sways by \(near.life.sway) cm")
            XCTAssertLessThan(near.life.raised, 72, "\(m) throws a hand up before him")
            // With empty hands he lets his arms hang.
            XCTAssert(10...25 ~= near.life.elbow, "\(m) bends his elbows by \(near.life.elbow) degrees")
        }
    }

    /// Both arms hold the basket: the shoulders may turn with it, but it stays before him.
    func testWhoCarriesABasketHoldsItStill() throws {
        // Only the figures that baskets are given to have hands that fit one.
        for (id, m) in [("hortela", Manner.common), ("tecela", .quiet), ("anciao", .heavy), ("feirante", .bent)] {
            let w = try walk(m, Self.specs.firstIndex { $0.id == id }!, 0.9, distance: 6, seconds: 10, load: true)
            if numbers { print("NUMEROS cesto \(m) \(id): \(w.slip.text); \(w.life.text)") }
            XCTAssert(w.isLed)
            XCTAssertLessThan(w.life.arm, 9, "\(m) swings the basket")
            // His shoulders go with what he holds, and not against his hips.
            if m == .common || m == .quiet { XCTAssertLessThan(w.life.twist, 19, "\(m) turns against the basket") }
            XCTAssertLessThan(middle(w.slip.touching), 1.7, "\(m)")
        }
    }

    /// He comes from afar, passes the camera and goes away: nothing in him jumps where the recordings take over and where they leave him.
    func testWhoComesNearIsNotSeenToChange() throws {
        for (n, m) in Manner.allCases.enumerated() where m.steps(isLoaded: false) != nil {
            let v = min(0.95, m.fastest * 0.75)
            var w = try Walker(Self.specs[(n + 3) % Self.specs.count], m, distance: 14), last: [Triple]?, before: [Triple]?, steady = [0.0, 0.0], change = (0.0, 0), changes: [Int] = []
            for i in 0..<1500 {
                w.distance = i < 700 ? 14 - 0.95 * Double(max(0, i - 300)) / 60 : 7.7 + 0.95 * Double(i - 700) / 60
                let was = w.actor.isLed
                w.step(1 / 60, v * clamp(Double(i) / 30))
                if was != w.actor.isLed { changes.append(i) }
                let now = Self.watched.map { w.own($0) }
                if let last, let before, i > 150 {
                    // The jerk of every joint, half a second long after each change, and all the rest of the time.
                    let jerk = zip(zip(now, last), before).map { ($0.0 - $0.1 * 2 + $1).length * 3600 }.max()!
                    if let at = changes.last, i - at < 30 { if jerk > change.0 { change = (jerk, i) } } else { steady[w.actor.isLed ? 1 : 0] = max(steady[w.actor.isLed ? 1 : 0], jerk) }
                }
                (before, last) = (last, now)
            }
            if numbers { print(String(format: "NUMEROS limite \(m): %.0f m/s² na troca (%d), %.0f longe, %.0f perto, trocas \(changes)", change.0, change.1, steady[0], steady[1])) }
            XCTAssertEqual(changes.count, 2, "\(m)")
            XCTAssertLessThan(change.0, 1.15 * max(steady[1], 90), "\(m): something jumps")
        }
    }

    /// The whole street for a while, with him in the middle of it.
    private func street(_ seconds: Double, at places: [Vec2] = [Vec2(-3.6, 77), Vec2(-3.6, 60)], _ look: (Townspeople, Vec2, Int) -> Void) throws {
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let people = Townspeople(Street.complete, catalog: catalog, physics: Street.physics)
        for here in places {
            let y = Street.physics.supportAt(here.x, here.z, feetY: .infinity, grounded: false)
            for i in 0..<Int(seconds * 60) {
                people.update(player: here, feetY: y, dt: 1 / 60, eye: Point3(Vec2(here.x, here.z + 4), y: 4))
                look(people, here, i)
            }
        }
    }

    func testNobodySlidesInTheStreet() throws {
        var slips: [Int: Slip] = [:], soles: [Int: Soles] = [:], most = 0, sum = 0, frames = 0, manners: [Manner: Int] = [:], speeds: [Double] = [], loads = 0
        try street(40) { people, here, i in
            frames += 1
            let near = people.drawn.filter { hypot($0.position.x - here.x, $0.position.z - here.z) < 11 }
            most = max(most, near.count)
            sum += near.count
            for p in near {
                let r = people.crowd.people[p.id]
                guard r.speed > 0.35, i > 60 else { continue }
                if i % 60 == 0 { manners[Manner.fitting(r), default: 0] += 1; speeds.append(r.speed); if cargo(for: r) != nil { loads += 1 } }
                let s = soles[p.id] ?? Soles(people.catalog.people[p.figure]!)
                soles[p.id] = s
                // Those who are nearer to him than to the camera behind him may still walk by the harmonics.
                slips[p.id * 2 + (people.isLed(p.id) ? 1 : 0), default: Slip()].add(s(p.root, people.joints(of: p.id)), ground: p.position.y, speed: r.speed, dt: 1 / 60)
            }
        }
        speeds.sort()
        for led in 0...1 {
            let some = slips.filter { $0.key % 2 == led }.values, steps = some.flatMap(\.steps).sorted(), t = some.flatMap(\.touching).sorted()
            if numbers, !steps.isEmpty { print(String(format: "NUMEROS rua \(led): %d passos, mediana %.2f, 9/10 %.2f, pior %.2f cm; tocando %.2f %.2f %.2f", steps.count, steps[steps.count / 2], steps[steps.count * 9 / 10], steps.last!, t[t.count / 2], t[t.count * 9 / 10], t.last!)) }
            guard led == 1 else { continue }
            XCTAssertGreaterThan(steps.count, 300)
            XCTAssertLessThan(steps[steps.count / 2], 2)
            XCTAssertLessThan(steps[steps.count * 9 / 10], 4)
            XCTAssertLessThan(t[t.count / 2], 1.3)
        }
        if numbers { print("NUMEROS perto: média \(Double(sum) / Double(frames)), no máximo \(most); jeitos \(manners), com cesto \(loads); velocidades \(speeds[speeds.count / 10]) \(speeds[speeds.count / 2]) \(speeds[speeds.count * 9 / 10])") }
    }

    /// Of two who walk near each other for a while the steps fall one after the other. By chance a quarter of the time they would fall together.
    func testNobodyWalksInStepWithHisNeighbour() throws {
        var since: [Int: Int] = [:], together = 0, all = 0, longest = 0
        try street(40, at: [Vec2(-3.6, 77), Vec2(-3.6, 60), Vec2(-3.6, 40)]) { people, here, _ in
            let near = people.drawn.compactMap { p in people.beat(p.id).map { (p.id, Vec2(p.position.x, p.position.z), $0) } }
            var seen: Set<Int> = []
            for i in near.indices {
                for k in near.indices.dropFirst(i + 1) where hypot(near[i].1.x - near[k].1.x, near[i].1.z - near[k].1.z) < 4 {
                    let pair = near[i].0 * 10_000 + near[k].0, apart = near[i].2 - near[k].2
                    seen.insert(pair)
                    since[pair, default: 0] += 1
                    longest = max(longest, since[pair]!)
                    // It takes them some steps to fall out of step.
                    if since[pair]! > 90 { all += 1; if abs(apart - apart.rounded()) < 0.125 { together += 1 } }
                }
            }
            since = since.filter { seen.contains($0.key) }
        }
        if numbers { print("NUMEROS em compasso: \(together) de \(all) momentos, o par mais longo \(longest) quadros") }
        XCTAssertGreaterThan(all, 600)
        XCTAssertLessThan(Double(together) / Double(all), 0.14)
    }

    /// What all this costs, in the time of this thread alone: others may use the machine.
    func testTheStreetIsCheap() throws {
        func now() -> Double { var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); return Double(t.tv_sec) * 1000 + Double(t.tv_nsec) / 1e6 }
        var costs: [Double] = [], begin = now()
        try street(20) { _, _, i in
            let end = now()
            if i > 30 { costs.append(end - begin) }
            begin = now()
        }
        costs.sort()
        if numbers { print(String(format: "NUMEROS custo da rua inteira: %.3f ms por quadro na média, mediana %.3f, 99 de 100 abaixo de %.3f, pior %.3f", costs.reduce(0, +) / Double(costs.count), costs[costs.count / 2], costs[costs.count * 99 / 100], costs.last!)) }
        #if !DEBUG
        XCTAssertLessThan(costs[costs.count / 2], 1.5)
        #endif
    }
}
