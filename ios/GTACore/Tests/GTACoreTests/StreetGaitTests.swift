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
        var strides = 0, twist = 0.0, shoulderRoll = 0.0, sway = 0.0, bob = 0.0, heel = 0.0, arm = 0.0, elbow = 0.0, lean = 0.0, differs = 0.0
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
            String(format: "%d passadas, torção %.1f, ombros %.1f, balanço %.1f, sobe %.1f, calcanhar %.1f, braço %.1f, cotovelo %.0f, inclina %.1f, difere %.2f", strides, twist, shoulderRoll, sway, bob, heel, arm, elbow, lean, differs)
        }
    }
    static let watched = [0, 7, 19, 12, 24, 13, 25, 14, 26, 4, 9, 21]

    func testEveryMannerInNumbers() throws {
        for far in [true, false] { for (n, m) in Manner.allCases.enumerated() {
            let v = min(0.95, m.fastest * 0.75)
            var w = try Walker(Self.specs[n % Self.specs.count], m, distance: far ? 14 : 6), slip = Slip(), frames: [[Triple]] = []
            for i in 0..<1200 {
                w.step(1 / 60, v * clamp(Double(i) / 30))
                guard i > 120 else { continue }
                slip.add(w.soles(w.actor.root, w.actor.joints), ground: 0, speed: v, dt: 1 / 60)
                frames.append(Self.watched.map { w.own($0) })
            }
            if numbers { print("NUMEROS \(far ? "longe" : "perto") \(m) \(w.spec.id) a \(String(format: "%.2f", v)): \(slip.text); \(Life(frames).text)") }
        } }
    }

    func testNumbersOfTheStreet() throws {
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let people = Townspeople(Street.complete, catalog: catalog, physics: Street.physics)
        var slips: [Int: Slip] = [:], soles: [Int: Soles] = [:], most = 0, sum = 0, frames = 0, spent = 0.0, manners: [Manner: Int] = [:], speeds: [Double] = [], loads = 0
        for here in [Vec2(-3.6, 77), Vec2(-3.6, 60)] {
            for i in 0..<2400 {
                let eye = Point3(Vec2(here.x, here.z + 4), y: 4), start = DispatchTime.now().uptimeNanoseconds
                people.update(player: here, feetY: Street.physics.supportAt(here.x, here.z, feetY: .infinity, grounded: false), dt: 1 / 60, eye: eye)
                spent += Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
                frames += 1
                let near = people.drawn.filter { hypot($0.position.x - here.x, $0.position.z - here.z) < 11 }
                most = max(most, near.count)
                sum += near.count
                for p in near {
                    let r = people.crowd.people[p.id]
                    guard r.speed > 0.35, i > 60 else { continue }
                    if i % 60 == 0 { manners[Manner.fitting(r), default: 0] += 1; speeds.append(r.speed); if cargo(for: r) != nil { loads += 1 } }
                    let s = soles[p.id] ?? Soles(catalog.people[p.figure]!)
                    soles[p.id] = s
                    // Those who are nearer to him than to the camera behind him may still walk by the harmonics.
                    let key = p.id * 2 + (people.isLed(p.id) ? 1 : 0)
                    slips[key, default: Slip()].add(s(p.root, people.joints(of: p.id)), ground: p.position.y, speed: r.speed, dt: 1 / 60)
                }
            }
        }
        speeds.sort()
        if numbers {
            for led in 0...1 {
                let some = slips.filter { $0.key % 2 == led }.values, steps = some.flatMap(\.steps).sorted(), t = some.flatMap(\.touching).sorted()
                if !steps.isEmpty { print(String(format: "NUMEROS rua \(led): %d passos, mediana %.2f, 9/10 %.2f, pior %.2f cm; tocando %.2f %.2f %.2f", steps.count, steps[steps.count / 2], steps[steps.count * 9 / 10], steps.last!, t[t.count / 2], t[t.count * 9 / 10], t.last!)) }
            }
            print("NUMEROS perto: média \(Double(sum) / Double(frames)), no máximo \(most); atualizar todos \(spent / Double(frames)) ms por quadro; jeitos \(manners), com cesto \(loads); velocidades \(speeds[speeds.count / 10]) \(speeds[speeds.count / 2]) \(speeds[speeds.count * 9 / 10])")
        }
    }
}
