// The fishermen of the boats and the lost basket against the original (gerar-referencias-pescadores.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct LakePeopleReference: Decodable {
    struct Meeting: Decodable { let boat: Int, frames: [Frame], said: [Said] }
    struct Frame: Decodable { let t: Double, p: [Double], call, errand: Int, crew: [Sailor]? }
    struct Sailor: Decodable { let id: Int, fade: Double, level: Int, root: [Double], joints: [[Double]], line: [Double], thick: Double }
    struct Said: Decodable {
        let frame: Int, line: String?, heard: Int?
        init(from d: Decoder) throws {
            var c = try d.unkeyedContainer()
            frame = try c.decode(Int.self)
            line = try? c.decode(String.self)
            heard = line == nil ? try c.decode(Int.self) : nil
        }
    }
    struct Push: Decodable { let ids: [Int], scales: [Double], log: [[Double]] }
    struct Carry: Decodable { let post: [Double], log: [Step] }
    struct Step: Decodable {
        let t, dt: Double, p, hips, neck: [Double], stage: String, helm: [Double], swims, narrow, place, moving, straps: Int, at, turn, cord: [Double]
    }
    let joints: [Int], crews: [Meeting], pushes: [Push], carried: [Carry], offers: [[Double]], words, goals: [[String]], stern: [Double]
    static let shared = try! JSONDecoder().decode(LakePeopleReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/fishermen.json"))
}

private func sample(_ x: Double, _ z: Double, _ t: Double) -> Double { 0.072 * sin(0.54 * x + 0.76 * z + 1.82 * t) }
private func rows(_ m: Mat4) -> [Double] {
    [m.c0, m.c1, m.c2, m.c3].map { [$0.x, $0.y, $0.z] }.reduce(into: [[Double]](repeating: [], count: 3)) { out, c in for i in 0..<3 { out[i].append(Double(c[i])) } }.flatMap { $0 }
}

final class LakePeopleTests: XCTestCase {
    func testTheFishermenWorkLookAndAnswerLikeTheOriginal() throws {
        let catalog = try PersonCatalog(json: Repo.data("src/data/portraits.json")), reference = LakePeopleReference.shared
        for m in reference.crews {
            let crew = FishingCrew(catalog)
            crew.portraits = ["pescador", "oleiro"]
            // The frames that are not recorded move him too, so the clock and the place are rebuilt exactly.
            var frames = m.frames[...], said = m.said[...], t = 0.0, i = 0, compared = 0
            while !frames.isEmpty {
                t = round((t + (i % 5 == 3 ? 0.025 : 0.01667)) * 1e5) / 1e5
                let time = t, poses = Fleet.plans.enumerated().map { BoatPose.moored($1, $0, time: time) { sample($0, $1, time) } }
                let p = Self.path(m.boat, t, poses[m.boat])
                crew.update(t, p, poses)
                if let s = said.first, s.frame == i {
                    said = said.dropFirst()
                    if let heard = s.heard { XCTAssertEqual(crew.acknowledge(m.boat, p, time: t), heard == 1, "\(m.boat) \(i)") }
                    else { XCTAssertEqual(crew.greet(m.boat, p, time: t) ?? "", s.line, "\(m.boat) \(i)") }
                }
                i += 1
                guard let f = frames.first, abs(f.t - t) < 1e-6 else { continue }
                frames = frames.dropFirst()
                near(p.x, f.p[0], 2e-5); near(p.z, f.p[1], 2e-5)
                XCTAssertEqual(crew.target(p, time: t)?.boat ?? -1, f.call, "\(m.boat) \(i)")
                XCTAssertEqual(crew.target(p, time: t, errand: m.boat) != nil, f.errand == 1, "\(m.boat) \(i)")
                guard let expected = f.crew else { continue }
                XCTAssertEqual(Set(crew.drawn.filter { $0.fade > 0.001 }.map { -$0.id }), Set(expected.map(\.id)), "\(m.boat) \(i)")
                for e in expected {
                    guard let d = crew.drawn.first(where: { $0.id == -e.id }) else { continue }
                    let who = "boat \(e.id) frame \(i)"
                    near(Double(d.fade), e.fade, 2e-5, who)
                    XCTAssertEqual(d.level, e.level, who)
                    for (a, b) in zip(rows(d.root), e.root) { near(a, b, 2e-4, who) }
                    let skin = crew.joints(of: d.id)
                    for (j, values) in zip(reference.joints, e.joints) { for (a, b) in zip(rows(skin[j]), values) { near(a, b, 6e-4, who + " joint \(j)"); compared += 1 } }
                }
                // The line runs through both palms.
                let lines = expected.filter { !$0.line.isEmpty }
                XCTAssertEqual(crew.lines.count, lines.count * 18, "\(m.boat) \(i)")
                for (n, e) in lines.enumerated() where crew.lines.count == lines.count * 18 {
                    let part = crew.lines[(n * 18)..<(n * 18 + 18)], own = [part.first!, part.dropFirst(6).first!, part.dropFirst(12).first!, part.last!]
                    for (k, c) in own.enumerated() {
                        let q = k == 3 ? [c.bx, c.by, c.bz] : [c.ax, c.ay, c.az]
                        for (a, b) in zip(q, e.line[(k * 3)..<(k * 3 + 3)]) { near(Double(a), b, 6e-4, "line \(e.id) \(i)") }
                    }
                    near(Double(own[0].radius), e.thick * Fleet.plans[e.id].scale, 2e-5)
                }
            }
            XCTAssertTrue(said.isEmpty)
            XCTAssertGreaterThan(compared, 3000)
        }
    }

    /// The same walk around the boat as in the generator.
    private static func path(_ boat: Int, _ t: Double, _ pose: BoatPose) -> Vec2 {
        let (gap, turn): (Double, Double)
        if boat == 5 {
            (gap, turn) = t < 6 ? (44 - 6.6 * t, 0.4) : t < 9 ? (4.4, 0.4 + 0.2 * (t - 6)) : t < 15 ? (4.4 - 0.35 * (t - 9), 1 + 0.55 * (t - 9)) : (2.3 + 2.4 * (t - 15), 4.3)
        } else {
            (gap, turn) = t < 4 ? (120 - 26 * t, 2.2) : (16 - 1.25 * min(t - 4, 9), 2.2 - 0.16 * t)
        }
        func short(_ v: Double) -> Double { (v * 1e5).rounded() / 1e5 }
        return Vec2(short(pose.x + gap * cos(turn)), short(pose.z + gap * sin(turn)))
    }

    func testTheBoatsPushTheBasketLikeTheOriginal() {
        for (n, e) in LakePeopleReference.shared.pushes.enumerated() {
            var drift = BasketDrift(zip(e.ids, e.scales).map { .init(id: $0, scale: $1) }), moved = 0.0
            for (i, r) in e.log.enumerated() {
                drift.step(r[0], r[1]) { id in
                    let k = 2 + 3 * e.ids.firstIndex(of: id)!
                    return r[k] > 1e5 ? nil : (r[k], r[k + 1], r[k + 2])
                }
                let o = r.count - 3
                near(drift.point.x, r[o], 1e-3, "push \(n) frame \(i)"); near(drift.point.z, r[o + 1], 1e-3, "push \(n) frame \(i)")
                near(drift.torque, r[o + 2], 1e-3, "push \(n) frame \(i)")
                moved = max(moved, distance(drift.point, BasketDrift.mooring))
                XCTAssertLessThan(moved, 11.001)
            }
            XCTAssertGreaterThan(moved, 2.4, "push \(n)")
        }
    }

    func testTheBasketChangesHandsLikeTheOriginal() {
        let names: [Creel.Place] = [.lake, .back, .tow, .deck, .stern]
        for (n, e) in LakePeopleReference.shared.carried.enumerated() {
            let creel = Creel()
            var seen: Set<Int> = []
            for (i, r) in e.log.enumerated() {
                let wave: BoatPose.Wave = { sample($0, $1, r.t) }, stage = WorldRecord.Stage(rawValue: r.stage)
                func point(_ v: [Double]) -> Point3? { v.isEmpty ? nil : Point3(x: v[0], y: v[1], z: v[2]) }
                if stage == .accepted { creel.float(r.t, r.dt, { _ in nil }, wave) }
                let owner = BoatPose.moored(Fleet.plans[5], 5, time: r.t, wave)
                let helm = r.helm.isEmpty ? nil : (pose: BoatPose(x: r.helm[0], y: r.helm[1], z: r.helm[2], yaw: r.helm[3], pitch: r.helm[4], roll: r.helm[5]), scale: Fleet.plans[Fleet.skiff].scale)
                creel.carry(r.t, r.dt, stage, .init(at: Point3(x: r.p[0], y: r.p[1], z: r.p[2]), heading: r.p[3], hips: point(r.hips), neck: point(r.neck)), helm: helm,
                            owner: owner, wave: wave, clear: r.swims == 0 ? nil : { r.narrow == 0 && hypot($0 - e.post[0], $1 - e.post[1]) > e.post[2] })
                if r.place == -2 { continue }
                let who = "carry \(n) frame \(i)"
                XCTAssertEqual(creel.place.flatMap(names.firstIndex(of:)) ?? -1, r.place, who)
                XCTAssertEqual(creel.isMoving, r.moving == 1, who)
                XCTAssertEqual(creel.hasStraps, r.straps == 1, who)
                XCTAssertEqual(creel.cord == nil, r.cord.isEmpty, who)
                seen.insert(r.place)
                guard !r.at.isEmpty else { continue }
                for (a, b) in zip([creel.at.x, creel.at.y, creel.at.z], r.at) { near(a, b, 5e-4, who) }
                let q = creel.turn, same = abs(q.x * r.turn[0] + q.y * r.turn[1] + q.z * r.turn[2] + q.w * r.turn[3])
                near(same, 1, 2e-5, who)
                if let c = creel.cord { for (a, b) in zip([c.from.x, c.from.y, c.from.z, c.to.x, c.to.y, c.to.z], r.cord) { near(a, b, 6e-4, who) } }
            }
            XCTAssertEqual(seen, [-1, 0, 1, 2, 3, 4])
        }
    }

    func testTheFavourIsOfferedAndSpokenLikeTheOriginal() {
        let reference = LakePeopleReference.shared, stages: [WorldRecord.Stage?] = [nil, .accepted, .returned, .completed], steps: [CreelFavour.Step] = [.help, .pick, .give]
        for e in reference.offers {
            var c = CreelFavour.Context(pos: Vec2(e[1], e[2]), aboard: e[3] == 1)
            if e[7] > 0 { c.deck = .init(at: Vec2(e[4], e[5]), yaw: e[6], scale: e[7]) }
            if e[8] >= 0 { c.owner = .init(boat: Int(e[8]), at: Vec2(e[9], e[10]), height: 0.3) }
            if e[11] < 1e5 { c.basket = Vec2(e[11], e[12]) }
            XCTAssertEqual(CreelFavour.offer(stages[Int(e[0])], c).flatMap { steps.firstIndex(of: $0.step) } ?? -1, Int(e[13]), "\(e)")
        }
        let here = CreelFavour.Context(pos: Vec2(0, 0), owner: .init(boat: 5, at: Vec2(1, 0), height: 0), basket: Vec2(1, 0))
        for (i, e) in reference.words.enumerated() {
            let o = CreelFavour.offer(stages[i], here)!, r = CreelFavour.use(stages[i], steps[i], here)!
            XCTAssertEqual([o.label, r.stage.rawValue, r.line.speaker, r.line.text, String(r.seconds), CreelFavour.hint(o, isShown: false), CreelFavour.hint(o, isShown: true)], e)
        }
        let goals = [CreelFavour.lead, CreelFavour.goal(.accepted, basket: Vec2(3, 4))!, CreelFavour.goal(.returned, basket: Vec2(0, 0))!]
        XCTAssertEqual(goals.map { [$0.label, $0.objective, $0.guidance] }, reference.goals)
        XCTAssertEqual([goals[0].at.x, goals[0].at.z], reference.stern)
        XCTAssertNil(CreelFavour.goal(.completed, basket: Vec2(0, 0)))
    }
}

/// The favour played from the water with the button, in the whole village.
final class LakeFavourPlayTests: XCTestCase {
    private func put(_ g: GameSimulation, _ p: Vec2) {
        g.hero.pos = p
        g.motion.reset(p, floor: g.world.floor(p.x, p.z))
        for _ in 0..<40 { g.update(1.0 / 60, GameInput(), now: 0) }
    }
    private func press(_ g: GameSimulation, _ label: String) {
        for _ in 0..<12 where g.target?.label != label { g.switchTarget() }
        XCTAssertEqual(g.target?.label, label)
        var i = GameInput()
        i.action = true
        _ = g.update(1.0 / 60, i, now: 5)
    }

    func testHeSwimsForTheBasketAndBringsItBack() throws {
        let store = MemoryStore(), game = try GameVillageTests.game(village: store), neighbours = try XCTUnwrap(game.neighbours)
        XCTAssertEqual(game.favour, CreelFavour.lead)
        game.pin = game.favour?.pin
        let stern = CreelFavour.lead.at
        put(game, Vec2(stern.x - 2.2, stern.z + 1.6))
        XCTAssertTrue(game.motion.wet)
        XCTAssertFalse(neighbours.crew.drawn.isEmpty)
        for _ in 0..<60 { game.update(1.0 / 60, GameInput(), now: 0) }
        press(game, "Cumprimentar")
        XCTAssertEqual(game.spoken?.speaker, "Pescador")
        for _ in 0..<220 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertNil(game.spoken)
        press(game, "Ajudar o pescador")
        XCTAssertEqual(game.pin?.label, "Cesto de junco")
        for _ in 0..<290 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertEqual(game.boats.creel?.isHome, false)
        XCTAssertEqual(game.lakeHint?.title, "Recolha o cesto")
        put(game, Vec2(neighbours.creel.at.x + 0.8, neighbours.creel.at.z))
        XCTAssertTrue(game.motion.swimming)
        press(game, "Recolher cesto")
        XCTAssertEqual(game.deeds.map(\.id), ["basket:pick"])
        XCTAssertEqual(game.pin?.label, "Pescador")
        for _ in 0..<230 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertEqual(neighbours.creel.place, .tow)
        XCTAssertNotNil(neighbours.creel.cord)
        put(game, Vec2(stern.x - 1.6, stern.z + 1.4))
        press(game, "Devolver cesto")
        XCTAssertNil(game.pin)
        XCTAssertNil(game.favour)
        for _ in 0..<90 { game.update(1.0 / 60, GameInput(), now: 0) }
        XCTAssertEqual(neighbours.creel.place, .stern)
        XCTAssertEqual(game.boats.creel?.isHome, true)
        // It stays done in the next visit.
        XCTAssertNil(try GameVillageTests.game(village: store).favour)
    }
}
