// The Temple phase against the original (gerar-referencias-templo.mjs).
import Foundation
import XCTest
@testable import GTACore

struct TempleReference: Decodable {
    struct Court: Decodable { let furniture, goods, people: [[Cell]], columns: [[Double]] }
    struct Pose: Decodable { let edge: String, t, crouch, lift, drop: Double, turns: [Double] }
    struct Bones: Decodable { let bones: [[String]], rest: [Double], poses: [Pose] }
    struct Fall: Decodable { let id: String, along, across, tilt: Double, shift: [Double], landed, loudest, noise, quiet: Double, coins: [Double] }
    struct Seated: Decodable { let id: String, k: Double, places: [[Double]] }
    let court: Court, ground, views, gallery: [[Double]], heave: Bones, rest: [[Double]], falls: [Fall], leaves, coins: [[Double]], seated: [Seated]
    static let shared = try! JSONDecoder().decode(TempleReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/temple.json"))
}

private struct VisitReference: Decodable {
    struct Step: Decodable {
        let s, x, y, lx, ly: Double?, to: [Double]?, run, act, begin, menu, stay, face: Int?, until: String?
        let people: [[Double]], cues: [String], tilts: [Double], end: Int
    }
    struct Row: Decodable { let f: Int, n: [Int], h, c: [Double], g: Double }
    struct Visit: Decodable { let steps: [Step], texts: [String], log: [[Cell]], rows: [Row], saved: [[Int]]
        var events: [(frame: Int, event: String)] {
            log.map { row in
                var subject = row[2].text
                if case .number(let k) = row[2] { subject = String(Int(k)) }
                return (Int(row[0].number), row[1].text + " " + subject)
            }
        }
    }
    let stroll, passage: Visit
    static let shared = try! JSONDecoder().decode(VisitReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/temple-visit.json"))
}

private let phone = 390.0 / 844

final class TempleTests: XCTestCase {
    static let data = try! JSONDecoder().decode(TempleData.self, from: Repo.data("src/data/templo.json"))
    static let court = TempleCourt(data.nivel)
    private static func physics() -> TemplePhysics { TemplePhysics(court, coinsPerTable: data.nivel.moedas_por_mesa) }

    // MARK: The court

    func testTheCourtIsTheOneOfTheOriginal() {
        let c = Self.court, e = TempleReference.shared.court
        func same(_ a: [Double], _ b: ArraySlice<Cell>, _ what: String) {
            XCTAssertEqual(a.count, b.count, what)
            for (x, y) in zip(a, b) { near(x, y.number, 2e-5, what) }
        }
        XCTAssertEqual((c.tables + c.chairs).map(\.id), e.furniture.map { $0[0].text })
        for (f, r) in zip(c.tables + c.chairs, e.furniture) { same([f.at.x, f.at.z, f.yaw], r[1...], f.id) }
        XCTAssertEqual((c.stools + c.cages).map(\.id), e.goods.map { $0[0].text })
        for (g, r) in zip(c.stools + c.cages, e.goods) {
            XCTAssertEqual(g.owner, r[1].text)
            same([g.at.x, g.at.z, g.yaw], r[2...], g.id)
        }
        XCTAssertEqual(c.people.map(\.id), e.people.map { $0[0].text })
        for (p, r) in zip(c.people, e.people) {
            XCTAssertEqual([p.role.rawValue, p.anchor ?? ""], [r[1].text, r[2].text], p.id)
            same([p.at.x, p.at.z, p.heading, p.seated ? 1 : 0, Double(p.model), Double(p.palette), p.height, p.build, p.stroll?.x ?? 99, p.stroll?.z ?? 99], r[3...], p.id)
        }
        XCTAssertEqual(c.columns.count, e.columns.count)
        for (a, b) in zip(c.columns, e.columns) { near(a.at, Vec2(b[0], b[1]), 1e-9); near(a.radius, b[2]) }
    }

    func testWallsColumnsAndGatesStopHimInTheSamePlaces() {
        for e in TempleReference.shared.ground { XCTAssertEqual(Self.court.canStand(Vec2(e[0], e[1])), e[2] == 1, "\(e)") }
    }

    func testTheCameraStaysOnHisSideOfTheStone() {
        for e in TempleReference.shared.views {
            let p = Vec2(e[0], e[1])
            near(Self.court.boom(p, dx: -sin(e[2]), dz: cos(e[2]), length: 4.5), e[5], 2e-5, "\(e)")
            let o = Self.court.orbit(p, yaw: e[2], pitch: e[3], distance: 4.5, last: e[4], dt: 1 / 60)
            for (a, b) in zip([o.eye.x, o.eye.y, o.eye.z, o.reach], e[6...]) { near(a, b, 2e-5, "\(e)") }
            XCTAssertEqual(o.showsHero, e[10] == 1, "\(e)")
        }
    }

    func testPilgrimsOfTheGalleries() {
        for e in TempleReference.shared.gallery {
            let p = GalleryPilgrim(GalleryPilgrim.Side.allCases[Int(e[0])], Int(e[1]), time: e[2])
            for (a, b) in zip([p.pos.x, p.pos.z, sin(p.heading), cos(p.heading), p.height, p.build, p.speed, p.stride, p.look], e[3...]) { near(a, b, 2e-5, "\(e)") }
        }
    }

    // MARK: The heave

    func testTheBodyHeavesAsInTheOriginal() {
        let reference = TempleReference.shared.heave, names = reference.bones.map { $0[0] }
        let parents = reference.bones.map { bone in names.firstIndex(of: bone[1]) }
        func read(_ v: [Double]) -> [Rotation3] { stride(from: 0, to: v.count, by: 4).map { Rotation3(x: v[$0], y: v[$0 + 1], z: v[$0 + 2], w: v[$0 + 3]) } }
        XCTAssert(Set(Heave.joints).isSubset(of: names))
        for pose in reference.poses {
            var turns = read(reference.rest)
            func around(_ i: Int) -> Rotation3 { parents[i].map { around($0) * turns[$0] } ?? Rotation3() }
            let heave = Heave(TempleGrip(rawValue: pose.edge)!, after: pose.t)
            for (a, b) in zip([heave.crouch, heave.lift, heave.drop], [pose.crouch, pose.lift, pose.drop]) { near(a, b, 2e-5, "\(pose.edge) \(pose.t)") }
            heave.apply(local: { turns[names.firstIndex(of: $0)!] }, around: { around(names.firstIndex(of: $0)!) }, set: { turns[names.firstIndex(of: $0)!] = $1 })
            for (i, (a, b)) in zip(turns, read(pose.turns)).enumerated() {
                // Both signs are the same turn.
                let sign = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w < 0 ? -1.0 : 1
                for (u, v) in zip([a.x, a.y, a.z, a.w], [b.x, b.y, b.z, b.w]) { near(u * sign, v, 2e-5, "\(pose.edge) \(pose.t) \(names[i])") }
            }
        }
    }

    // MARK: Falls. Rapier there and Jolt here: the tolerances say how far apart they are.

    func testEverythingRestsBeforeAnyoneArrives() {
        let physics = Self.physics(), reference = TempleReference.shared.rest, count = physics.coins.count
        XCTAssertEqual(count + physics.pieces.count, reference.count)
        var slid = 0.0, high = 0.0, weight = 0.0
        for (p, e) in zip(physics.coins.map(\.position) + physics.pieces.map(\.position), reference) {
            slid = max(slid, hypot(p.x - e[0], p.z - e[2]))
            high = max(high, abs(p.y - e[1]))
        }
        for (p, e) in zip(physics.pieces, reference[count...]) { weight = max(weight, abs(physics.balance(p.id) - e[3])) }
        XCTAssertEqual(physics.awake, 0)
        XCTAssertLessThan(slid, 0.008)
        // Rapier presses the lower coins of a stack into each other.
        XCTAssertLessThan(high, 0.012)
        XCTAssertLessThan(weight, 0.001)
    }

    func testPiecesFallAsInTheOriginal() {
        var worst: [String: Double] = [:]
        for e in TempleReference.shared.falls {
            let physics = Self.physics(), f = (Self.court.tables + Self.court.chairs).first { $0.id == e.id }!, what = "\(e.id) \(e.along) \(e.across)"
            let table = f.kind == .table, first = (Self.court.tables.firstIndex { $0.id == e.id } ?? 0) * 40
            var landed = 0.0, loudest = 0.0, noise = 0.0
            physics.flip(e.id, from: f.point(e.along, e.across))
            for i in 0..<120 * 12 {
                physics.update(TemplePhysics.step)
                for t in physics.thuds where t.kind == (table ? .table : .chair) {
                    if landed == 0 { landed = Double(i) / 120 }
                    loudest = max(loudest, t.strength)
                }
                physics.thuds.removeAll()
                noise = max(noise, physics.coinNoise)
            }
            func close(_ name: String, _ a: Double, _ b: Double, _ limit: Double) {
                worst[name] = max(worst[name] ?? 0, abs(a - b))
                near(a, b, limit, "\(what) \(name)")
            }
            let p = physics.piece(e.id).position, dx = p.x - f.at.x, dz = p.z - f.at.z
            // On its side it is the same side; upside down it may lean on a stool or on coins.
            close(e.tilt > 170 ? "tilt upside down" : "tilt", physics.tilt(e.id), e.tilt, e.tilt > 170 ? 10 : 0.5)
            close("along", dx * cos(f.yaw) + dz * sin(f.yaw), e.shift[0], 0.1)
            close("across", -dx * sin(f.yaw) + dz * cos(f.yaw), e.shift[1], 0.25)
            close("landing", landed, e.landed, 0.12)
            close("strength", loudest, e.loudest, 0.25)
            close("noise", noise, e.noise, 0.05)
            XCTAssertEqual(physics.awake, 0, what)
            let far = table ? physics.coins[first..<first + 40].map { distance(Vec2($0.position.x, $0.position.z), f.at) }.sorted() : []
            for (i, d) in zip([4, 20, 35], e.coins) { close("coins", far[i], d, 0.6) }
            for c in physics.coins where c.position.y < 0.5 { XCTAssert(c.position.y > -0.005 && c.position.y < 0.2, "\(what) coin at \(c.position)") }
            for (i, c) in physics.coins.enumerated() where table && !(first..<first + 40).contains(i) { XCTAssertGreaterThan(c.position.y, 0.78, "\(what) moved another table") }
        }
    }

    /// Hands never see the table come back over them, and the same lift always gives the same fall.
    func testATableGoesOverOnceAndAlwaysTheSameWay() {
        let table = Self.court.tables[0]
        func fall() -> [Double] {
            let physics = Self.physics()
            var top = 0.0
            physics.flip(table.id, from: table.point(0.2, 1.2))
            for _ in 0..<600 {
                physics.update(TemplePhysics.step)
                top = max(top, physics.balance(table.id))
            }
            let p = physics.piece(table.id).position
            XCTAssertGreaterThan(top, 0.62)
            XCTAssertLessThan(top, 0.95)
            XCTAssertGreaterThan(distance(Vec2(p.x, p.z), table.point(0.2, 1.2)), distance(table.at, table.point(0.2, 1.2)))
            return [p.x, p.y, p.z, physics.tilt(table.id)] + physics.coins.map(\.position.x)
        }
        XCTAssertEqual(fall(), fall())
    }

    /// As in the original a coin wakes and rattles under the feet, and hardly leaves its place.
    func testMoneyOnTheGroundWakesUnderHisFeet() throws {
        let physics = Self.physics(), table = Self.court.tables[1]
        physics.flip(table.id, from: table.point(0, 1.2))
        for _ in 0..<1200 { physics.update(TemplePhysics.step) }
        func away(_ i: Int) -> Double { distance(Vec2(physics.coins[i].position.x, physics.coins[i].position.z), table.at) }
        let coin = try XCTUnwrap((40..<80).max { away($0) < away($1) })
        XCTAssertFalse(physics.coins[coin].isAwake)
        let at = physics.coins[coin].position
        var woke = false
        for i in 0..<90 {
            physics.setHero(Vec2(at.x - 0.6 + Double(i) * 0.015, at.z))
            physics.update(1.0 / 60)
            woke = woke || physics.coins[coin].isAwake
        }
        XCTAssert(woke)
        XCTAssertLessThan(hypot(physics.coins[coin].position.x - at.x, physics.coins[coin].position.z - at.z), 0.01)
    }

    // MARK: The whole phase

    /// Plays the steps of a visit. `each` gets every frame the generator wrote down, `after` the end of every step.
    private func play(_ visit: VisitReference.Visit, _ each: (VisitReference.Row, TempleSimulation) -> Void,
                      after: (Int, VisitReference.Step, TempleSimulation, Set<String>) -> Void) -> (game: TempleSimulation, log: [(frame: Int, event: String)]) {
        let game = TempleSimulation(Self.data, save: Save(now: 0, id: "teste"))
        var frame = 0, log: [(frame: Int, event: String)] = [], heard: Set<String> = [], rows = visit.rows[...], reference = 0
        func write(_ events: [TempleEvent]) {
            for e in events {
                switch e {
                case .missionStart(let k): log.append((frame, "mission-start \(k)"))
                case .windup(let id, _): log.append((frame, "windup \(id)"))
                case .flip(let id, _, _): log.append((frame, "flip \(id)"))
                case .line(let l): log.append((frame, "line \(l.ref)"))
                case .missionDone(let k): log.append((frame, "mission-done \(k)"))
                case .episodeDone: log.append((frame, "episode-done "))
                }
            }
        }
        for (i, s) in visit.steps.enumerated() {
            if s.begin != nil { write(game.begin()) }
            if s.menu != nil { game.askToLeave() }
            if s.stay != nil { game.stay() }
            if s.face != nil { game.faceGuide() }
            var action = s.act != nil
            for _ in 0..<Int(((s.s ?? 14) * 64).rounded()) {
                let p = game.hero.pos, dx = s.to.map { $0[0] - p.x } ?? 0, dz = s.to.map { $0[1] - p.z } ?? 0, d = hypot(dx, dz)
                if s.to != nil && d < 0.12 { break }
                if let until = s.until, until == "open" ? game.journey != nil : game.state.phase.rawValue == until { break }
                var input = GameInput()
                let c = cos(game.yaw), k = sin(game.yaw)
                input.moveX = s.to == nil ? s.x ?? 0 : (dx * c + dz * k) / d
                input.moveY = s.to == nil ? s.y ?? 0 : (dx * k - dz * c) / d
                input.run = s.run != nil
                input.action = action
                input.lookX = s.lx ?? 0
                input.lookY = s.ly ?? 0
                action = false
                frame += 1
                reference += 1
                write(game.update(1.0 / 64, input, now: 7))
                heard.formUnion(game.cues.map { "\($0.tone)" })
                if rows.first?.f == reference { each(rows.removeFirst(), game) }
            }
            // The frames of a walk may differ after a fall: the rows of the next step start together again.
            reference = s.end
            while let r = rows.first, r.f <= s.end { rows.removeFirst() }
            after(i, s, game, heard.subtracting(["air", "coin"]))
            heard = []
        }
        return (game, log)
    }

    private func screen(_ g: TempleSimulation) -> [String] {
        let line: String = g.state.line.map { "\($0.texto)|\($0.citation)" } ?? ""
        return [g.mission.objetivo, g.counter ?? "", g.actionLabel ?? "", g.guide?.text ?? "", line]
    }

    // MARK: In the app

    func testTheLightOfTheCourtFallsFromItsSky() {
        func sky(_ color: (Int) -> [UInt8]) -> (above: Float3, below: Float3) {
            TempleLight.falling((0..<32).flatMap { row in (0..<64).flatMap { _ in color(row) + [255] } }, width: 64, height: 32)
        }
        let white = sky { _ in [255, 255, 255] }
        for c in [white.above, white.below] { for v in [c.x, c.y, c.z] { XCTAssertEqual(v, .pi, accuracy: 1e-4) } }
        // Blue above and brown earth below stay apart, and half the light of sRGB is not half its number.
        let day = sky { $0 < 16 ? [0, 0, 255] : [188, 0, 0] }
        XCTAssertEqual(day.above.z, .pi, accuracy: 1e-4)
        XCTAssertEqual(day.above.x, 0)
        XCTAssertEqual(day.below.x, linearColor(188).z * .pi, accuracy: 1e-4)
        XCTAssertEqual(day.below.z, 0)
        // What stands low in the sky adds little to a level floor.
        XCTAssertLessThan(sky { $0 == 15 ? [255, 255, 255] : [0, 0, 0] }.above.x, sky { $0 == 8 ? [255, 255, 255] : [0, 0, 0] }.above.x * 0.2)
        let light = TempleLight(around: [UInt8](repeating: 0, count: 64 * 32 * 4), width: 64, height: 32)
        XCTAssertEqual(light.sky.x, linearColor(0xcfe0f5).x * 1.15, accuracy: 1e-6)
    }

    func testThePassageIsSavedAndHisPlaceInGalileeStays() throws {
        let village = try GameVillageTests.game()
        _ = village.update(1 / 60, GameInput(), now: 1)
        let before = village.checkpoint(now: 2), temple = play(VisitReference.shared.passage, { _, _ in }, after: { _, _, _, _ in }).game
        XCTAssertNotNil(before.current)
        XCTAssertEqual(temple.save.progress("mt-templo").completions, 1)
        village.adopt("mt-templo", from: temple.save)
        XCTAssertEqual(village.save.progress("mt-templo"), temple.save.progress("mt-templo"))
        XCTAssertEqual(village.save.current, before.current)
        XCTAssertEqual(village.save.progress("mc-pescadores"), before.progress("mc-pescadores"))
    }

    func testTheCourtSoundsAndTheVillageIsSilentThere() {
        let scene = Soundscape(rate: 48000, habitats: [])
        let game = TempleSimulation(Self.data, save: Save(now: 0))
        func loudest() -> Float {
            var left = [Float](repeating: 0, count: 4800), right = left
            scene.mixer.render(&left, &right, 4800)
            return (left + right).map(abs).max()!
        }
        game.begin()
        for _ in 0..<30 { game.update(1 / 60, GameInput(), now: 0); scene.play(game.cues) }
        XCTAssertEqual(loudest(), 0)
        scene.enterCourt(Dictionary(uniqueKeysWithValues: TempleCue.Tone.allCases.map { ($0, $0.samples) }))
        var heard: Float = 0
        for _ in 0..<600 {
            game.update(1 / 60, GameInput(), now: 0)
            scene.play(game.cues)
            heard = max(heard, loudest())
        }
        XCTAssertGreaterThan(heard, 0.0005)
        scene.leaveCourt()
        _ = loudest()
        XCTAssertEqual(loudest(), 0)
    }

    func testAPhotographCanStartAnywhereInTheCourt() {
        let game = TempleSimulation(Self.data, save: Save(now: 0))
        game.begin()
        game.stand(at: Vec2(0, 6), heading: 0.4)
        near(game.hero.pos, Vec2(0, 6), 1e-9)
        XCTAssertEqual([game.yaw, game.facing], [0.4, 0.4])
        game.stand(at: Vec2(400, 6), heading: 1)
        near(game.hero.pos, Vec2(0, 6), 1e-9)
    }

    func testAStrollIsTheSameInEveryFrame() {
        let visit = VisitReference.shared.stroll, phases: [TempleState.Phase] = [.intro, .play, .windup, .line, .done]
        var rows = 0
        let (game, log) = play(visit, { r, g in
            rows += 1
            let at = "frame \(r.f)", journey = g.journey == nil ? 0 : g.journey == .menu ? 1 : 2
            XCTAssertEqual([phases.firstIndex(of: g.state.phase)!, g.state.mission, journey, g.isOver ? 1 : 0, g.showsHero(aspect: phone) ? 1 : 0, g.isSpeaking ? 1 : 0], Array(r.n[..<6]), at)
            if g.state.phase != .intro { XCTAssertEqual(self.screen(g), r.n[6...].map { visit.texts[$0] }, at) }
            let c = g.camera(aspect: phone), p = g.hero.pos
            let body: [Double] = [p.x, p.z, sin(g.facing), cos(g.facing), g.speed, g.yaw, g.pitch, -g.heave.drop, g.door.open, g.panorama]
            let view: [Double] = [c.eye.x, c.eye.y, c.eye.z, c.target.x, c.target.y, c.target.z]
            for (a, b) in zip(body, r.h) { near(a, b, 2e-5, at) }
            for (a, b) in zip(view, r.c) { near(a, b, 2e-5, "\(at) camera") }
            if let guide = g.guide { near(sin(guide.bearing), sin(r.g), 2e-5, at); near(cos(guide.bearing), cos(r.g), 2e-5, at) }
        }, after: { i, s, g, heard in
            XCTAssertEqual(heard.sorted(), s.cues, "step \(i)")
            self.compare(g, s, "step \(i)", 2e-3)
        })
        XCTAssertEqual(rows, visit.rows.count)
        XCTAssertEqual(log.map { "\($0.frame) \($0.event)" }, visit.events.map { "\($0.frame) \($0.event)" })
        XCTAssertNil(game.save.episodes["mt-templo"])
    }

    private func compare(_ g: TempleSimulation, _ s: VisitReference.Step, _ what: String, _ limit: Double) {
        let modes: [TemplePerson.Mode] = [.home, .away, .watch, .leave, .gone]
        for (p, e) in zip(g.people.people, s.people) {
            XCTAssertEqual(modes.firstIndex(of: p.mode), Int(e[0]), "\(what) \(p.spot.id)")
            if p.mode == .gone { continue }
            let now: [Double] = [p.pos.x, p.pos.z, sin(p.heading), cos(p.heading), p.speed, p.stride, p.look, p.seated]
            for (a, b) in zip(now, e[1...]) { near(a, b, limit, "\(what) \(p.spot.id)") }
        }
    }

    /// Five tables, four seats, the word and the way out: the same events in the same order, though every fall is of another engine.
    func testTheWholePassageEndsAsInTheOriginal() {
        let visit = VisitReference.shared.passage
        var apart = 0.0
        let (game, log) = play(visit, { _, _ in }, after: { i, s, g, heard in
            XCTAssertEqual(heard.sorted(), s.cues, "step \(i)")
            for (f, e) in zip(Self.court.tables + Self.court.chairs, s.tilts) {
                // While it is falling the two may be some degrees apart; upside down, by what it leans on.
                near(g.physics.tilt(f.id), e, e > 170 ? 10 : 1.5, "step \(i) \(f.id)")
            }
            for (p, e) in zip(g.people.people, s.people) where p.mode != .gone && e[0] != 4 { apart = max(apart, hypot(p.pos.x - e[1], p.pos.z - e[2])) }
        })
        let late = zip(log, visit.events).map { abs($0.frame - $1.frame) }.max() ?? 0
        XCTAssertLessThan(late, 64)
        XCTAssertEqual(log.map(\.event), visit.events.map(\.event))
        XCTAssert(game.isOver)
        XCTAssertEqual(game.save.episodes["mt-templo"].map { [$0.missionsDone, $0.completions] }, visit.saved[0])
    }
}
