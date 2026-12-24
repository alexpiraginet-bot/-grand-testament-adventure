import XCTest
@testable import GTACore

/// The people of the street on recorded walks, as the painter gets them: feet that stay on the ground, no jump, and hands that still do their work.
final class StreetWalkTests: XCTestCase {
    /// The ten of the web version and the later ones.
    private static let specs: [PersonSpec] = {
        let first = try! PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values.map { $0 }
        return (first + ((try? JSONDecoder().decode([PersonSpec].self, from: Repo.data("ios/Dados/pessoas.json"))) ?? [])).sorted { $0.id < $1.id }
    }()

    private struct Walker {
        let actor: PersonActor, manner: Manner, scale: Double
        var state: FigureState
        init(_ spec: PersonSpec, _ m: Manner) throws {
            actor = PersonActor(PersonFigure(spec, walks: try Walks.library.get()))
            manner = m
            scale = 1.7 / spec.rig.height
            state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0.6, phase: 1.3, isNear: true, manner: m)
        }
        mutating func step(_ dt: Double, _ speed: Double, turning: Double = 0) {
            state.heading += turning * dt
            state.at.x += sin(state.heading) * speed * dt
            state.at.z -= cos(state.heading) * speed * dt
            state.speed = speed
            state.time += dt
            actor.update(state, dt: dt, distance: 6, portrait: false)
        }
    }

    func testFeetStayOnTheGroundAndNothingJumps() throws {
        for (n, spec) in Self.specs.enumerated() {
            // Every manner is walked by several figures, and every figure walks in several manners.
            for (k, m) in Manner.allCases.enumerated() where (k + n) % 3 == 0 {
                var w = try Walker(spec, m), last: [Point3]?, slides: [Double] = [], lowest = Double.infinity, fastest = 0.0
                let v = min(1.05, m.fastest * 0.9)
                for i in 0..<300 {
                    // From standing to walking, a bend, and to standing again.
                    let speed = v * clamp(Double(i - 30) / 25) * clamp(Double(255 - i) / 18)
                    w.step(1 / 60, speed, turning: i > 120 && i < 170 ? 0.7 : 0)
                    let at = [10, 22, 14, 26, 5, 9, 21].map { w.actor.joint($0) }
                    lowest = min(lowest, at[5].y, at[6].y)
                    if let last {
                        for (a, b) in zip(at, last) { fastest = max(fastest, ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() * 60) }
                        if i > 70 && i < 230 {
                            // The ball of the slower of the two feet stands.
                            slides.append(min(hypot(at[0].x - last[0].x, at[0].z - last[0].z), hypot(at[1].x - last[1].x, at[1].z - last[1].z)) * 60)
                        }
                    }
                    last = at
                }
                slides.sort()
                let rest = spec.rig.joints[9].pivot[1] * w.scale
                XCTAssertLessThan(slides[slides.count / 2], 0.02, "\(spec.id), \(m): the standing foot slides \(slides[slides.count / 2]) m/s")
                XCTAssertLessThan(slides[slides.count * 9 / 10], 0.3, "\(spec.id), \(m): between two steps it slides \(slides[slides.count * 9 / 10]) m/s")
                XCTAssertGreaterThan(lowest, rest - 0.022, "\(spec.id), \(m): a foot sinks")
                XCTAssertLessThan(lowest, rest + 0.012, "\(spec.id), \(m): he floats")
                XCTAssertLessThan(fastest, 5.2 * v + 0.9, "\(spec.id), \(m): something jumps at \(fastest) m/s")
            }
        }
    }

    func testGesturesArriveWhereTheyDidBefore() throws {
        // At rest and at work the hands come to the counter, the basket and the greeting as the formulas had them.
        for spec in Self.specs.prefix(10) {
            for gesture in [Gesture.work, .carry, .greet] {
                var w = try Walker(spec, .common)
                let plain = PersonActor(PersonFigure(spec))
                w.state.gesture = gesture
                w.state.attention = 3
                w.state.load = gesture == .carry
                for _ in 0..<150 {
                    w.step(1 / 60, 0)
                    plain.update(w.state, dt: 1 / 60, distance: 6, portrait: false)
                }
                for j in [14, 26] {
                    let a = w.actor.joint(j), b = plain.joint(j), d = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot()
                    XCTAssertLessThan(d, gesture == .greet ? 0.2 : 0.09, "\(spec.id), \(gesture): hand \(j) is \(d) m away")
                }
            }
        }
    }

    func testStreetsAreWalkedInManyManners() throws {
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let people = Townspeople(Street.complete, catalog: catalog, physics: Street.physics), walkers = people.crowd.people.filter { $0.walks }
        let kinds = Dictionary(grouping: walkers, by: Manner.fitting).mapValues(\.count)
        XCTAssertGreaterThan(kinds.count, 6)
        XCTAssertLessThan(Double(kinds.values.max()!) / Double(walkers.count), 0.45)
        for r in walkers where !r.loop { XCTAssertLessThanOrEqual(r.pace, Manner.fitting(r).fastest) }
        XCTAssertNil(kinds[.lame], "nobody limps without a reason")
    }

    func testNobodyStartsOrStandsWithinOneFrame() throws {
        var catalog = People.catalog
        catalog.walks = try Walks.library.get()
        let people = Townspeople(Street.complete, catalog: catalog, physics: Street.physics), here = Vec2(-3.6, 77), space = StreetSpace(Street.complete)
        var speeds: [Int: Double] = [:], sudden = 0, stops = 0
        for i in 0..<1800 {
            people.update(player: here, feetY: Street.physics.supportAt(here.x, here.z, feetY: .infinity, grounded: false), dt: 1 / 60, eye: Point3(here, y: 4))
            for r in people.crowd.near where !r.loop && !r.deck {
                if let v = speeds[r.id], i > 60 {
                    if v > 0.12 && r.speed == 0 { sudden += 1 }
                    if v > 0 && v <= 0.12 && r.speed == 0 { stops += 1 }
                    XCTAssertLessThan(r.speed - v, 0.04, "\(r.id) starts like a machine")
                }
                speeds[r.id] = r.speed
                XCTAssertFalse(r.walks && r.speed > 0 && space.blocked(r.pos, r.pos, vendor: true), "\(r.id) walks into a wall")
            }
        }
        XCTAssertGreaterThan(stops, 10)
        // Only somebody in the way, or a wall, stops a person at once.
        XCTAssertLessThan(Double(sudden), Double(stops) * 0.8, "\(sudden) sudden stops and \(stops) soft ones")
    }

    func testSomebodyHealedOnTheWayWalksAnotherWayWithoutAJump() throws {
        let spec = Self.specs[3]
        for (before, after) in [(Manner.lame, Manner.common), (.bent, .cheerful), (.groping, .common)] {
            for speed in [0.0, 0.5] {
                var w = try Walker(spec, before), last: [Point3]?, fastest = 0.0, heights: [Double] = []
                for i in 0..<360 {
                    if i == 180 { w.state.manner = after }
                    w.step(1 / 60, speed)
                    let at = [10, 22, 14, 26, 5].map { w.actor.joint($0) }
                    if let last, i > 60 {
                        for (a, b) in zip(at, last) { fastest = max(fastest, ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot() * 60) }
                    }
                    last = at
                    heights.append(at[4].y)
                }
                XCTAssertLessThan(fastest, 5.2 * speed + 1.1, "\(before) to \(after): something jumps at \(fastest) m/s")
                // In the end he is as if he had always walked so.
                var always = try Walker(spec, after)
                var others: [Double] = []
                for _ in 0..<360 {
                    always.step(1 / 60, speed)
                    others.append(always.actor.joint(5).y)
                }
                let a = heights.suffix(90).reduce(0, +) / 90, b = others.suffix(90).reduce(0, +) / 90
                XCTAssertEqual(a, b, accuracy: 0.012)
            }
        }
    }

    func testWhoStopsOrTurnsOnTheSpotStepsInsteadOfSliding() throws {
        for (n, spec) in Self.specs.enumerated() {
            for turning in [0.0, 1.3] {
                var w = try Walker(spec, [Manner.common, .old, .broad][n % 3]), feet: [[Point3]] = []
                for i in 0..<420 {
                    // He walks, stops with his mass and waits; or he waits and turns by a good quarter.
                    let speed = turning > 0 ? 0 : 0.95 * clamp(Double(150 - i) / 22)
                    w.step(1 / 60, speed, turning: turning > 0 && i > 200 && i < 275 ? turning : 0)
                    feet.append([10, 22].map { w.actor.joint($0) })
                }
                var slides = 0, hangs = 0, steps = 0, count = 0
                for i in (turning > 0 ? 201 : 152)..<330 {
                    for k in 0...1 {
                        let at = feet[i][k], v = hypot(at.x - feet[i - 1][k].x, at.z - feet[i - 1][k].z) * 60, up = at.y - feet[419][k].y
                        count += 1
                        if v > 0.12 { steps += 1 }
                        if v > 0.12 && up < 0.004 { slides += 1 }
                        if v < 0.02 && up > 0.009 { hangs += 1 }
                    }
                }
                XCTAssertLessThan(Double(slides) / Double(count), 0.03, "\(spec.id), turning \(turning): feet slide in \(slides) of \(count) moments")
                XCTAssertLessThan(Double(hangs) / Double(count), 0.04, "\(spec.id), turning \(turning): a resting foot hangs in \(hangs) of \(count) moments")
                if turning > 0 { XCTAssertGreaterThan(steps, 12, "\(spec.id) turns like a top") }
                let end = feet[419]
                XCTAssertLessThan(abs(end[0].y - end[1].y), 0.012, "\(spec.id): one foot hangs in the end")
            }
        }
    }
}
