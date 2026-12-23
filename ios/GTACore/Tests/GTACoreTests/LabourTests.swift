import XCTest
@testable import GTACore

/// GTACore/Fair/Labours.swift: people at work away from the counters.
final class LabourTests: XCTestCase {
    func testEveryPlaceOfWorkHasItsPeople() throws {
        let game = try GameVillageTests.game(region: true), crowd = try XCTUnwrap(game.people?.crowd), dressing = game.world.dressing
        let hands = crowd.people.filter { $0.purpose == .labour }
        XCTAssertGreaterThan(hands.count, 70)
        XCTAssertGreaterThan(hands.filter(\.isLow).count, 40)
        for kind in [Monument.Kind.garden, .vineyard, .works, .vats, .racks] {
            let all = dressing.monuments.filter { $0.kind == kind }
            let kept = all.filter { m in hands.contains { distance($0.pos, Vec2(m.frame.x, m.frame.z)) < 7 } }
            XCTAssertGreaterThan(Double(kept.count), 0.6 * Double(all.count), "\(kind)")
        }
        // On the quay they stand on its slabs, and nowhere on the lake.
        let quay = try XCTUnwrap(dressing.floors.first)
        let there = crowd.people.filter { distance($0.pos, Vec2(quay.x, quay.z)) < quay.hx && $0.y == quay.top }
        XCTAssertGreaterThan(there.count, 6)
        XCTAssertTrue(there.contains { cargo(for: $0) != nil })
    }

    /// From the first bend to the walk to the next plants, and back up when the hero greets.
    func testTheyBendMoveOnAndRiseToAnswer() throws {
        let game = try GameVillageTests.game(region: true), crowd = try XCTUnwrap(game.people?.crowd)
        let r = try XCTUnwrap(crowd.people.first { $0.isLow && $0.route.count == 4 }), by = Vec2(r.pos.x + 7, r.pos.z)
        var seen = Set<Gesture>(), stops = Set<Int>()
        for _ in 0..<60 * 40 {
            crowd.update(player: by, dt: 1.0 / 60)
            seen.insert(r.gesture)
            if r.speed == 0 { stops.insert(r.next) }
            XCTAssertTrue(r.speed == 0 || r.gesture != .tend)
        }
        XCTAssertTrue(seen.contains(.tend) && seen.contains(.idle))
        XCTAssertGreaterThan(stops.count, 1)
        crowd.update(player: Vec2(r.pos.x + 1, r.pos.z), dt: 1.0 / 60)
        XCTAssertNotNil(crowd.greet(r.id))
        crowd.update(player: Vec2(r.pos.x + 1, r.pos.z), dt: 1.0 / 60)
        XCTAssertEqual(r.gesture, .greet)
    }

    /// The feet stay where they stood, the hands come near the ground and the head stays over the knees.
    func testABentBackKeepsItsFeetOnTheGround() throws {
        for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
            let figure = PersonFigure(spec), upright = PersonActor(figure), bent = PersonActor(figure)
            var state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0)
            upright.update(state, dt: 0.1, distance: 3, portrait: false)
            state.gesture = .tend
            for i in 0..<120 {
                state.time = Double(i) / 30
                bent.update(state, dt: 1.0 / 30, distance: 3, portrait: false)
                for ankle in [9, 21] { XCTAssertEqual(bent.joint(ankle).y, upright.joint(ankle).y, accuracy: 0.02, spec.id) }
            }
            XCTAssertLessThan(min(bent.joint(14).y, bent.joint(26).y), 0.52, spec.id)
            XCTAssertLessThan(bent.joint(5).y, upright.joint(5).y - 0.3, spec.id)
        }
    }

    /// A tool stays in the fist through the whole stroke, does not go into the ground, and nobody waves with it.
    func testAToolStaysInTheHandThroughTheStroke() throws {
        for tool in Tool.allCases {
            let mesh = ToolMesh(tool)
            XCTAssertEqual(mesh.positions.count, mesh.normals.count)
            XCTAssertLessThan(mesh.indices.count / 3, 220)
            XCTAssertTrue(mesh.normals.allSatisfy { abs(dot($0, $0) - 1) < 0.01 })
            for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
                let actor = PersonActor(PersonFigure(spec))
                var state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0), lowest = Float(9), highest = Float(-9)
                state.tool = tool
                state.gesture = tool == .mallet ? .work : .tend
                for i in 0..<90 {
                    state.time = Double(i) / 30
                    actor.update(state, dt: 1.0 / 30, distance: 3, portrait: false)
                    let frame = actor.root * (try XCTUnwrap(actor.tool)), fist = frame.point(Float3(0, 0, 0)), wrist = actor.joint(26)
                    let gap = Point3(x: Double(fist.x) - wrist.x, y: Double(fist.y) - wrist.y, z: Double(fist.z) - wrist.z)
                    XCTAssertLessThan((gap.x * gap.x + gap.y * gap.y + gap.z * gap.z).squareRoot(), 0.13, spec.id)
                    if i < 40 { continue }
                    for p in mesh.positions { lowest = min(lowest, frame.point(p).y); highest = max(highest, fist.y) }
                }
                XCTAssertGreaterThan(lowest, -0.06, "\(spec.id) \(tool)")
                XCTAssertLessThan(highest, 1.75, "\(spec.id) \(tool)")
            }
        }
        // Over a block of 55 cm that begins 42 cm before him, the mallet comes down on the stone.
        for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
            let actor = PersonActor(PersonFigure(spec))
            var state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0), low = Float3(0, 9, 0)
            (state.tool, state.gesture) = (.mallet, .tend)
            for i in 0..<120 {
                state.time = Double(i) / 30
                actor.update(state, dt: 1.0 / 30, distance: 3, portrait: false)
                let head = (actor.root * (try XCTUnwrap(actor.tool))).point(Float3(0, -0.06, 0.196))
                if i > 60 && head.y < low.y { low = head }
            }
            if ProcessInfo.processInfo.environment["RASTRO"] != nil { print("RASTRO", spec.id, low) }
            XCTAssertTrue(low.y > 0.45 && low.y < 0.8 && low.z < -0.4 && low.z > -0.95, "\(spec.id) \(low)")
        }
        let people = try XCTUnwrap(GameVillageTests.game(region: true).people).crowd.people.filter { $0.tool != nil }
        XCTAssertGreaterThan(people.count, 25)
        XCTAssertTrue(people.allSatisfy { $0.tool != .mallet || !Wardrobe.all[$0.model].female })
        XCTAssertTrue(people.allSatisfy { cargo(for: $0) == nil })
    }

    /// Each stroke is heard once, as the hand comes down, softer from afar and from the side where the builder is.
    func testAStrokeIsHeardWhenItLands() {
        for tool in Tool.allCases {
            var before = tool.landed(0), blows = 0
            for i in 1...600 {
                let t = Double(i) / 60, now = tool.landed(t)
                if now != before { blows += 1; XCTAssertLessThan(tool.stroke(t), tool == .sickle ? 1.01 : 0.12, "\(tool)") }
                before = now
            }
            XCTAssertTrue(blows > 3 && blows < 10, "\(tool): \(blows)")
        }
        func heard(_ away: Double, _ tool: Tool) -> [SoundCue] {
            let town = TownSound()
            var mix = TownMix(), all: [SoundCue] = []
            for i in 0..<300 {
                var p = TownMix.Passer(id: 3, pos: Vec2(away, 0), speed: 0, stride: 0, stall: nil)
                (p.tool, p.strokes) = (tool, tool.landed(Double(i) / 60))
                mix.people = [p]
                town.begin(1.0 / 60)
                town.world(1.0 / 60, mix)
                all += town.cues
            }
            return all
        }
        let near = heard(4, .mallet), far = heard(15, .mallet)
        XCTAssertTrue((3...5).contains(near.count))
        XCTAssertEqual(near.count, far.count)
        XCTAssertTrue(near.allSatisfy { $0.kind == .wood && ($0.pan ?? 0) > 0.5 })
        XCTAssertGreaterThan(near[0].gain, 2 * far[0].gain)
        XCTAssertTrue(heard(30, .mallet).isEmpty && heard(15, .sickle).isEmpty)
    }

    /// No finger sticks out of the fist: in each of the ten figures the skin of the fingers stays around the handle.
    func testTheFistCloses() throws {
        for spec in try PersonCatalog(json: Repo.data("src/data/portraits.json")).people.values {
            let actor = PersonActor(PersonFigure(spec)), mesh = try PersonMesh(file: Repo.data("public/" + spec.street.url), spec: spec, detail: .street)
            var state = FigureState(at: Point3(x: 0, y: 0, z: 0), height: 1.7, build: 1, heading: 0)
            (state.tool, state.gesture) = (.hoe, .work)
            for _ in 0..<40 { actor.update(state, dt: 1.0 / 30, distance: 3, portrait: false) }
            let hand = try XCTUnwrap(actor.tool), middle = hand.point(Float3(0, 0, 0)), along = hand.point(Float3(0, 0, 1)) - middle
            var far: Float = 0
            for v in mesh.levels[0].body.vertices {
                let w = [v.weights.x, v.weights.y, v.weights.z, v.weights.w], k = [v.joints.x, v.joints.y, v.joints.z, v.joints.w]
                let part = zip(w, k).reduce(Float(0)) { $0 + ($1.1 == 27 || $1.1 == 28 ? $1.0 : 0) }
                guard part > 0.9 else { continue }
                var p = Float3(0, 0, 0)
                for (a, j) in zip(w, k) where a > 0 { p += actor.joints[Int(j)].point(Float3(v.px, v.py, v.pz)) * a }
                let off = p - middle, side = off - along * dot(off, along)
                far = max(far, dot(side, side).squareRoot())
            }
            XCTAssertLessThan(far, 0.095, "\(spec.id) \(far)")
        }
    }
}
