import Foundation
import XCTest
@testable import GTACore

/// Plays the scripts of ios/tools/gerar-referencias-corpo.mjs, which ran the original layers on a made-up skeleton.
private struct BodyFile: Decodable {
    struct Figure: Decodable { let nodes: [[Value]]; let tracks: [[Value]]; let soles: [[Double]]; let standingOffset: Double }
    struct Row: Decodable { let f: Int; let turns, visual, walk, grip: [Double]; let places, stone, lever, root: [Double]? }
    struct Script: Decodable { let name, ground: String; let every, frames: Int; let starts: [[Value]]?; let tracks: [String: [Double?]]; let rows: [Row] }
    enum Value: Decodable {
        case text(String), number(Double), list([Double])
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) { self = .text(s) }
            else if let n = try? c.decode(Double.self) { self = .number(n) }
            else { self = .list(try c.decode([Double].self)) }
        }
        var text: String { if case .text(let s) = self { return s } else { return "" } }
        var number: Double { if case .number(let n) = self { return n } else { return .nan } }
        var list: [Double] { if case .list(let l) = self { return l } else { return [] } }
    }
    let figure: Figure?, tasks: [String: [Double]]?, scripts: [Script]
    static func load(_ name: String) throws -> BodyFile {
        try JSONDecoder().decode(BodyFile.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/\(name).json"))
    }
}

private extension BodyFile.Figure {
    func body(ground: String) throws -> HeroBody {
        let rig = Rig(nodes.map { n in
            let v = n.dropFirst().map(\.number)
            return Rig.Node(name: n[0].text, parent: Int(v[0]), position: SIMD3(v[1], v[2], v[3]),
                            turn: Rotation3(x: v[4], y: v[5], z: v[6], w: v[7]).normalized, scale: v[8])
        })
        let clip = WalkClip(tracks.map { t in
            let path = WalkClip.Path(rawValue: t[1].text)!, width = path == .turn ? 4 : 3, times = t[2].list, v = t[3].list
            return WalkClip.Track(joint: Int(t[0].number), path: path, times: times, values: times.indices.map { i in
                SIMD4(v[i * width], v[i * width + 1], v[i * width + 2], width == 4 ? v[i * width + 3] : 0)
            })
        })
        let points = soles.map { (s: [Double]) -> SoleVertex in
            var parts: [(joint: Joint, weight: Double, point: Triple)] = []
            for i in stride(from: 0, to: s.count, by: 5) {
                let at = Triple(s[i + 2], s[i + 3], s[i + 4])
                parts.append((rig.joints[Int(s[i])], s[i + 1], at))
            }
            return SoleVertex(parts: parts)
        }
        return try XCTUnwrap(HeroBody(rig, clip, soles: points, standingOffset: standingOffset, ground: Self.grounds[ground]!))
    }
    static let grounds: [String: (Double, Double) -> Double] = [
        "flat": { _, _ in 0 },
        "slope": { x, z in 0.21 * x - 0.13 * z },
        "stairs": { _, z in 0.15 * floor(clamp(-z / 0.34, 0, 9)) },
        "rough": { x, z in (floor(z / 0.19) + floor(x / 0.13)).truncatingRemainder(dividingBy: 2) == 0 ? 0 : 0.13 },
        "gap": { x, _ in x > 0.3 ? .nan : 0.02 * floor(x / 0.11) },
    ]
}

private extension BodyFile.Script {
    /// Straight lines between the keys; nil before the first one and after an empty one.
    func value(_ name: String, _ f: Int) -> Double? {
        guard let track = tracks[name] else { return nil }
        let t = Double(f)
        var i = 0
        while i + 2 < track.count && track[i + 2]! <= t { i += 2 }
        guard t >= track[0]!, let a = track[i + 1] else { return nil }
        guard i + 3 < track.count, let b = track[i + 3] else { return a }
        return a + (b - a) * (t - track[i]!) / (track[i + 2]! - track[i]!)
    }

    func state(_ f: Int) -> HeroPoseState {
        func v(_ name: String) -> Double? { value(name, f) }
        func n(_ name: String) -> Double { v(name) ?? 0 }
        func yes(_ name: String) -> Bool { n(name) > 0.5 }
        func at(_ name: String) -> Point3 { Point3(x: n(name + "x"), y: n(name + "y"), z: n(name + "z")) }
        var s = HeroPoseState()
        s.position = Point3(x: n("x"), y: n("y"), z: n("z"))
        s.heading = n("heading")
        s.isClimbing = yes("climbing")
        s.isInviting = yes("inviting")
        if let phase = v("boardPhase") {
            let way: [[Double]] = [[-3.1, 0.9, 0], [-2.2, 0.92, 0.1], [-1.3, 0.95, 0.1], [-0.4, 0.97, 0], [0.5, 0.72, 0], [1.05, 0.42, 0.05], [1.62, 0.31, 0.1], [2.1, 0.31, -0.05]]
            s.boarding = BoardingSteps(phase: phase, settle: n("boardSettle"), isBackwards: yes("backwards"), points: (yes("backwards") ? way.reversed() : way).map { Point3(x: $0[0], y: $0[1], z: $0[2]) },
                                       yaw: 0.12, roll: 0.03, pitch: -0.02)
        }
        s.held = v("held").map { WorkKind.allCases[Int($0)] }
        s.heldRadius = v("radius")
        s.release = v("release")
        if let reach = v("reach") {
            s.gesture = HandGesture(reach: reach, lift: n("lift"), oars: v("oarLx") == nil ? nil : [at("oarL"), at("oarR")])
        }
        s.skipping = v("skipping")
        s.courtesy = v("courtesy").map { Courtesy(kind: .allCases[Int($0)], t: n("courtesyT"), turn: n("courtesyTurn"), strength: n("courtesyStrength")) }
        s.job = v("mill").map { HouseholdJob(house: 7, kind: .mill, remaining: $0) }
        s.isBusy = yes("busy")
        var m = HeroMotion()
        m.speed = n("speed"); m.isLoaded = yes("loaded")
        m.swim = n("swim"); m.stroke = n("stroke"); m.depth = n("depth")
        m.air = n("air"); m.vy = n("vy"); m.land = n("land"); m.stumble = n("stumble"); m.bump = n("bump")
        m.dive = v("diveBlend").map { .init(blend: $0, pitch: n("divePitch")) }
        m.anchor = v("anchorW").map { (Point3(x: n("anchorX"), y: n("anchorY"), z: n("anchorZ")), $0) }
        m.clearance = v("clearance")
        m.impact = v("impactAge").map { .init(age: $0, power: n("impactPower")) }
        m.vault = v("vaultPhase").map {
            .init(phase: $0, weight: n("vaultWeight"), side: n("vaultSide"), point: Point3(x: n("vaultX"), y: n("vaultY"), z: n("vaultZ")), hip: n("vaultHip"), offset: n("vaultOffset"))
        }
        func contact(_ name: String) -> HeroMotion.Roof.Contact { .init(at(name), weight: n(name + "w"), hold: n(name + "h"), bar: n(name + "b"), post: n(name + "p")) }
        m.roof = v("roofBlend").map {
            .init(y: n("roofY"), handL: contact("handL"), handR: contact("handR"), footL: contact("footL"), footR: contact("footR"), blend: $0, lean: n("roofLean"), sway: n("roofSway"))
        }
        m.seat = v("seatWeight").map { .init(weight: $0, surface: n("seatSurface"), inset: n("seatInset"), isPadded: yes("seatPadded")) }
        m.isAtPier = yes("pier")
        m.climb = n("climb"); m.ledgeY = v("ledgeY"); m.ledgeZ = v("ledgeZ"); m.stone = n("stone")
        s.motion = m
        if n("mount") > 0 {
            let turn = Rotation3(x: n("rideQx"), y: n("rideQy"), z: n("rideQz"), w: n("rideQw")).normalized, seat = n("seatY"), rope = n("ropeY")
            s.rider = RiderState(position: Point3(x: n("rideX"), y: n("rideY"), z: n("rideZ")), turn: turn, scale: n("rideScale"), seat: Point3(x: 0, y: seat, z: 0.1),
                                 hands: [-0.105, 0.105].map { Point3(x: $0, y: rope, z: -0.31) }, knees: [-0.308, 0.308].map { Point3(x: $0, y: seat - 0.2, z: -0.06) }, mount: n("mount"))
            s.rider?.phase = n("ridePhase"); s.rider?.speed = n("rideSpeed"); s.rider?.rein = n("rideTurn"); s.rider?.trot = n("rideTrot")
            s.rider?.street = v("streetX").map { Point3(x: $0, y: n("streetY"), z: n("streetZ")) }
        }
        if let side = v("wellSide") {
            let spot = WellSpot(center: Point3(x: n("stationX"), y: n("stationY"), z: n("stationZ")), turn: n("stationTurn"), side: side)
            s.well = v("wellT").map {
                WellHold(spot: spot, t: $0, floor: n("wellFloor"), jar: at("welljar"), left: at("wellleft"), right: at("wellright"), mouth: at("wellmouth"),
                         leftGrip: n("wellLeftGrip"), rightGrip: n("wellRightGrip"), jarTilt: n("wellTilt"), weight: n("wellScale"), isWalking: yes("wellWalk"))
            }
            s.kerb = v("kerb").map { _ in WellGuard(spot: spot, floor: n("wellFloor"), isWalking: yes("kerbWalk")) }
        }
        s.petting = v("petT").map {
            PettingHand(side: n("petSide"), t: $0, point: Point3(x: n("petX"), y: n("petY"), z: n("petZ")), normal: at("petN"), scale: v("petScale") ?? 1)
        }
        return s
    }
}

final class HeroBodyTests: XCTestCase {
    /// Every joint within a thousandth of a radian and every place within a millimetre.
    private func play(_ script: BodyFile.Script, _ figure: BodyFile.Figure, _ tasks: [String: [Double]] = [:]) throws {
        let body = try figure.body(ground: script.ground), leaf = Obstacle(x: 0, z: 0, hx: 0.45, hz: 0.04, rot: 0)
        var expected = [Rotation3?](repeating: nil, count: body.rig.joints.count), rows = script.rows[...]
        for f in 0...script.frames {
            let state = script.state(f)
            if let turn = script.value("leafRot", f) { (leaf.x, leaf.z, leaf.rot) = (script.value("leafX", f)!, script.value("leafZ", f)!, turn) }
            for start in script.starts ?? [] where Int(start[0].number) == f {
                body.stand(state)
                let at = tasks[start[1].text] ?? [leaf.x, 0.05, leaf.z, leaf.rot]
                body.begin(HomeTask(house: 7, fixture: Fixture.Kind(rawValue: start[1].text), place: Point3(x: at[0], y: at[1], z: at[2]), turn: at[3], leaf: leaf))
            }
            body.update(script.value("dt", f)!, state)
            guard let row = rows.first, row.f == f else { continue }
            rows.removeFirst()
            for i in stride(from: 0, to: row.turns.count, by: 5) {
                let t = row.turns
                expected[Int(t[i])] = Rotation3(x: t[i + 1], y: t[i + 2], z: t[i + 3], w: t[i + 4]).normalized
            }
            var line: [(Double, String)] = []
            for (joint, q) in zip(body.rig.joints, expected) {
                guard let q else { continue }
                let d = joint.turn.inverse * q, angle = 2 * asin(min(1, Triple(d.x, d.y, d.z).length))
                line.append((angle.isNaN ? 9 : angle, joint.name))
            }
            var places: [(Double, String)] = []
            func compare(_ name: String, _ p: Point3?, _ v: ArraySlice<Double>) {
                guard let p else { return places.append((9, name)) }
                let q = Array(v)
                places.append((Triple(p.x - q[0], p.y - q[1], p.z - q[2]).length, name))
            }
            compare("visual", Point3(body.rig.visual.position), row.visual[...])
            if let grip = body.points.grip { compare("grip", grip, row.grip[...]) }
            if let root = row.root {
                compare("root", Point3(body.rig.root.position), root[..<3])
                let q = root[3...].map { $0 }
                line.append((2 * asin(min(1, { Triple($0.x, $0.y, $0.z).length }(body.rig.root.turn.inverse * Rotation3(x: q[0], y: q[1], z: q[2], w: q[3]).normalized))), "root"))
            }
            if let stone = row.stone { compare("stone", body.points.stone, stone[...]) }
            if let lever = row.lever { compare("lever", body.millLever?.axis, lever[...]) }
            XCTAssertEqual(row.lever == nil, body.millLever == nil, "\(script.name), frame \(f)")
            if let at = row.places {
                let p = body.points
                for (i, (name, point)) in [("ankle", p.ankles[0]), ("ball", p.balls[1]), ("wrist", p.wrists[1]), ("knuckle", p.knuckles[0]), ("head", p.head)].enumerated() {
                    compare(name, point, at[(3 * i)..<(3 * i + 3)])
                }
            }
            places.append((abs(body.walkTime - row.walk[0]) + abs(body.walkWeight - row.walk[1]), "walk"))
            let a = line.max { $0.0 < $1.0 }!, p = places.max { $0.0 < $1.0 }!
            if a.0 > 1e-3 || p.0 > 1e-3 { return XCTFail("\(script.name), frame \(f): \(a.1) \(a.0) rad, \(p.1) \(p.0) m") }
            // Asking for the hand at some moment of the throw leaves nothing behind in the next frame.
            if let t = state.skipping, let stone = body.points.stone {
                let asked = try XCTUnwrap(body.stoneHand(at: t))
                XCTAssertLessThan(Triple(asked).distance(to: Triple(stone)), 1e-6, "\(script.name), frame \(f)")
                XCTAssertNotNil(body.stoneHand(at: 0.48))
            }
        }
        XCTAssert(rows.isEmpty)
    }

    func testEveryJointFollowsTheOriginalLayers() throws {
        let file = try BodyFile.load("body")
        for script in file.scripts { try play(script, file.figure!) }
    }
    func testHandsAtTheThingsOfAHouseAndInTheStreet() throws {
        let file = try BodyFile.load("body-deeds"), figure = try BodyFile.load("body").figure!
        for script in file.scripts { try play(script, figure, file.tasks!) }
    }
    func testHandsAtTheWellAndOnAnimals() throws {
        let file = try BodyFile.load("body-company"), figure = try BodyFile.load("body").figure!
        for script in file.scripts { try play(script, figure) }
    }

    /// Turns a table and then a seat over, on one of two bodies that do everything else alike.
    private func heaves(_ holding: HeroBody, _ idle: HeroBody, each: (Heave) -> Void) {
        for grip in [TempleGrip.table, .seat] {
            for f in 0...150 {
                var s = HeroPoseState()
                s.heading = 0.7
                _ = idle.pose(1 / 60, s)
                let heave = Heave(grip, after: Double(f) / 60 - 0.2)
                s.heave = heave
                _ = holding.pose(1 / 60, s)
                each(heave)
            }
        }
    }

    func testTheHeaveIsTheLastLayerAndLeavesNothingBehind() throws {
        let figure = try BodyFile.load("body").figure!, holding = try figure.body(ground: "flat"), idle = try figure.body(ground: "flat")
        var deepest = 0.0, resting = 0, most = 0
        heaves(holding, idle) { heave in
            // How far each joint turns is compared with the original in TempleTests.
            let moved = Heave.joints.filter { name in
                let a = holding.rig[name]!.turn, b = idle.rig[name]!.turn
                return abs(a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w) < 1 - 1e-7
            }
            if heave.isHolding { most = max(most, moved.count) } else { XCTAssertEqual(moved, []) }
            // The knees bend and the feet stay where they were.
            let floor = [holding, idle].map { body in ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"].map { body.rig[$0]!.livePosition.y }.min()! }
            near(floor[0], floor[1], 1e-9)
            XCTAssertLessThan(abs(idle.rig.root.position.y - holding.rig.root.position.y - (heave.isHolding ? heave.drop : 0)), 0.07)
            deepest = max(deepest, heave.drop)
            if !heave.isHolding { resting += 1 }
        }
        XCTAssertGreaterThan(deepest, 0.1)
        XCTAssertGreaterThan(resting, 20)
        XCTAssertGreaterThan(most, 8)
        for (a, b) in zip(holding.rig.joints, idle.rig.joints) { XCTAssertLessThan(a.position.distance(to: b.position), 1e-9, a.name) }
    }

    /// The same scripts on the hero of the game, whose mesh is private and may not be here.
    private func realHero() throws -> SkinnedModel {
        let url = Repo.root.appendingPathComponent("ios/oficina-privada/molde/heroi.glb")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("private mesh not imported") }
        return try SkinnedModel(glb: data)
    }

    func testTheRealHeroHoldsRopesAndAnimals() throws {
        let model = try realHero()
        for script in try BodyFile.load("body-company").scripts {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, ground: { _, _ in 0 })), standing = body.rig.joints.map(\.position)
            var rope = 0.0, neck = 0.0, reins = 0.0
            for f in 0...script.frames {
                let s = script.state(f), skin = body.pose(script.value("dt", f)!, s), palms = body.points.knuckles.map { Triple($0) }
                XCTAssert(skin.allSatisfy { m in [m.c0, m.c1, m.c2, m.c3].allSatisfy { ($0.x + $0.y + $0.z + $0.w).isFinite } }, "\(script.name), frame \(f)")
                for (joint, home) in zip(body.rig.joints, standing) where !joint.name.hasSuffix("Hips") { XCTAssertEqual(joint.position, home) }
                if let w = s.well, w.weight == 1, w.rightGrip == 1, (0.7...5.1).contains(w.t) {
                    let turn = Rotation3(yaw: w.spot.turn + (w.spot.side > 0 ? 0 : .pi))
                    rope = max(rope, palms[1].distance(to: turn.turning(Triple(w.right)) + Triple(w.spot.center)))
                }
                if let p = s.petting, p.scale == 1, (0.8...2.8).contains(p.t) {
                    let i = p.side > 0 ? 1 : 0
                    neck = max(neck, palms[i].mixed(with: Triple(body.points.wrists[i]), 0.5).distance(to: Triple(p.point)))
                }
                if let r = s.rider, r.street == nil {
                    let animal = Placement(position: Triple(r.position), turn: r.turn, scale: r.scale)
                    for (palm, goal) in zip(palms, r.hands) { reins = max(reins, palm.distance(to: animal.point(Triple(goal)))) }
                }
            }
            // The knuckles go around the rope, and the middle of the hand lies on the coat; the lowest neck is as far as he reaches.
            XCTAssertLessThan(rope, 0.045, script.name)
            XCTAssertLessThan(neck, 0.06, script.name)
            XCTAssertLessThan(reins, 0.045, script.name)
        }
    }

    func testTheRealHeroTurnsATableWithHisFeetOnTheFloor() throws {
        let model = try realHero(), flat: (Double, Double) -> Double = { _, _ in 0 }
        let holding = try XCTUnwrap(HeroBody(model, bearing: .command, ground: flat)), idle = try XCTUnwrap(HeroBody(model, bearing: .command, ground: flat))
        let soles = model.soles(holding.rig)
        var low = 0.0, high = 0.0, reach = 0.0
        heaves(holding, idle) { _ in
            let gap = soles.map { $0.place.y }.min()!
            (low, high) = (min(low, gap), max(high, gap))
            for wrist in holding.points.wrists { reach = max(reach, distance(Vec2(wrist.x, wrist.z), Vec2(0, 0))) }
        }
        XCTAssertGreaterThan(low, -0.03)
        XCTAssertLessThan(high, 0.045)
        XCTAssertGreaterThan(reach, 0.35)
    }

    /// Jesus carries himself upright whatever he does on foot: long back, open chest, head over the shoulders, straight leg.
    func testHeStandsAndWalksInCommand() throws {
        let model = try realHero()
        for speed in [0, 1.4, 2.4, 4.6] {
            let body = try XCTUnwrap(HeroBody(model, bearing: .command, ground: { _, _ in 0 })), rig = body.rig, soles = model.soles(rig)
            var s = HeroPoseState(), back = 0.0, chest = 0.0, neck = 0.0, gaze = 0.0, knee = 0.0, gap = 0.0
            s.motion.speed = speed
            for k in 0..<240 {
                s.position.z -= speed / 60
                body.update(1 / 60, s)
                guard k >= 120 else { continue }
                func at(_ name: String) -> Triple { rig[name]!.world.position }
                /// Degrees forward of the vertical; he looks along -Z.
                func lean(_ a: String, _ b: String) -> Double { let d = at(b) - at(a); return atan2(-d.z, d.y) * 180 / .pi }
                func bend(_ side: String) -> Double {
                    let a = (at(side + "UpLeg") - at(side + "Leg")).unit, b = (at(side + "Foot") - at(side + "Leg")).unit
                    return acos(clamp(a.dot(b), -1, 1)) * 180 / .pi
                }
                back += lean("Hips", "Neck") / 120
                chest += lean("Spine2", "Neck") / 120
                neck += lean("Neck", "Head") / 120
                gaze += lean("Head", "HeadTop_End") / 120
                knee += max(bend("Left"), bend("Right")) / 120
                gap = max(gap, abs(soles.map { $0.place.y }.min()!))
            }
            let runs = speed > 4, note = "\(speed) m/s: back \(back), chest \(chest), neck \(neck), gaze \(gaze), knee \(knee), sole \(gap)"
            XCTAssertLessThan(abs(back), runs ? 5 : 2, note)
            XCTAssertLessThan(chest, runs ? 2 : -3, note)
            XCTAssertLessThan(neck, runs ? 9 : 7, note)
            XCTAssertLessThan(abs(gaze), 3, note)
            XCTAssertGreaterThan(knee, runs ? 148 : 163, note)
            if !runs { XCTAssertLessThan(gap, 0.035, note) }
        }
    }

    func testTheRealHeroKeepsHisShape() throws {
        let model = try realHero()
        for script in try BodyFile.load("body").scripts {
            let ground = BodyFile.Figure.grounds[script.ground]!, body = try XCTUnwrap(HeroBody(model, bearing: .command, ground: ground))
            let soles = model.soles(body.rig), standing = body.rig.joints.map(\.position)
            var oars = 0.0, vessel = 0.0, rung = 0.0
            for f in 0...script.frames {
                let s = script.state(f), m = s.motion, skin = body.pose(script.value("dt", f)!, s)
                XCTAssert(skin.allSatisfy { m in [m.c0, m.c1, m.c2, m.c3].allSatisfy { ($0.x + $0.y + $0.z + $0.w).isFinite } }, "\(script.name), frame \(f)")
                // Only the hips may move against their parent.
                for (joint, home) in zip(body.rig.joints, standing) where !joint.name.hasSuffix("Hips") { XCTAssertEqual(joint.position, home) }
                let isOnFoot = m.air == 0 && m.climb == 0 && m.roof == nil && m.vault == nil && m.impact == nil && m.stumble == 0 && s.boarding == nil
                // A hole and rubble are deeper than a leg may reach; in water and on a ledge this ground is not his.
                if isOnFoot, script.tracks["swim"] == nil, !["gap", "rough"].contains(script.ground), f > 5, abs(s.position.y - ground(s.position.x, s.position.z)) < 0.02 {
                    let gap = soles.map { v -> Double in let p = v.place; return p.y - ground(p.x, p.z) }.min()!
                    XCTAssertGreaterThan(gap, -0.004, "\(script.name), frame \(f)")
                    if m.speed < 2.6 { XCTAssertLessThan(gap, 0.035, "\(script.name), frame \(f)") }
                }
                let away = body.rig.root.world.inverse
                if let goals = s.gesture?.oars, (40...58).contains(f) {
                    for (wrist, goal) in zip(body.points.wrists, goals) { oars = max(oars, away.point(Triple(wrist)).distance(to: Triple(goal))) }
                }
                if s.held != nil, let middle = body.points.grip, (30...58).contains(f) {
                    let palms = body.points.knuckles
                    vessel = max(vessel, (Triple(palms[0]) + Triple(palms[1])).distance(to: Triple(middle) * 2) / 2)
                }
                if let roof = m.roof, roof.blend == 1 {
                    for (palm, goal) in zip(body.points.knuckles, [roof.handL, roof.handR]) where goal.hold == 1 { rung = max(rung, Triple(palm).distance(to: Triple(goal.point))) }
                }
            }
            // The wrists hold the oars, the palms close around the vessel and lie on the rungs.
            XCTAssertLessThan(oars, 0.001, script.name)
            XCTAssertLessThan(vessel, 0.035, script.name)
            XCTAssertLessThan(rung, 0.1, script.name)
        }
    }
}
