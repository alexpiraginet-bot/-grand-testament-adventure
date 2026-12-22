// The workshop tables and the cast net against the original (gerar-referencias-oficios.mjs), and both inside the game.
import Foundation
import XCTest
@testable import GTACore

private struct CraftReference: Decodable {
    struct Step: Decodable {
        let at: [Double], use, note: String, ok: Bool, frames: Int, dt, walk: Double
        let targets: [[Cell]], hits: [Int], held, active: Int, broken, items, shards: [[Double]]
    }
    enum Cell: Decodable {
        case text(String), number(Double)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .text(try c.decode(String.self)) }
        }
        var text: String { if case .text(let s) = self { return s } else { return "" } }
        var number: Double { if case .number(let v) = self { return v } else { return .nan } }
    }
    struct Net: Decodable {
        let t: Double, at: [Double], use: Bool, message: String, coins: Int, label, phase: String, casts, fish: Int, elapsed: Double, gesture: [Double], cords: Int
        let threads, floats, rings: [[Double]], `catch`: [[Double]]
    }
    let tables: [[Double]], kits: [String: [[Double]]], steps: [Step], record: String, pier: SceneryFile.Quay.Pier, net: [Net]
    static let shared = try! JSONDecoder().decode(CraftReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/crafts.json"))
}

final class CraftTests: XCTestCase {
    private func workshop() -> Workshop {
        let shop = Workshop(Street.physics, Street.complete.worktops)
        shop.bystander = { x, z, r in sin(x * 1.7) * cos(z * 1.3) > 0.985 - r * 0.02 }
        return shop
    }

    func testTheTablesStandWhereTheOriginalPutsThem() {
        let tables = Street.complete.worktops
        XCTAssertEqual(tables.count, CraftReference.shared.tables.count)
        for (t, e) in zip(tables, CraftReference.shared.tables) { for (a, b) in zip([t.x, t.z, t.rot, t.y], e) { near(a, b, 2e-5, "table \(t.id)") } }
    }

    func testVesselsBreakAlongTheSameSeams() {
        for kind in ClayKind.allCases {
            let kit = Clay.kits[kind]!, expected = CraftReference.shared.kits[kind.rawValue]!
            XCTAssertEqual(kit.count, expected.count)
            for (n, (s, e)) in zip(kit, expected).enumerated() {
                XCTAssertEqual(Double(s.supports.count), e[6])
                let all = [s.x, s.y, s.z, s.yaw, s.tilt, s.radius] + s.supports.flatMap { [$0.x, $0.y, $0.z] }
                for (a, b) in zip(all, e[..<6] + e[7...]) { near(a, b, 2e-5, "\(kind) \(n)") }
            }
        }
    }

    func testAnAfternoonAtTheTablesEndsAsInTheOriginal() throws {
        let reference = CraftReference.shared, shop = workshop()
        var hits: [Int] = []
        shop.onImpact = { hits += [WorkKind.allCases.firstIndex(of: $0.kind)!, $0.broken ? 1 : 0] }
        let modes: [WorkPiece.Mode] = [.rest, .held, .moving, .broken]
        for (n, s) in reference.steps.enumerated() {
            var hero = Walker(pos: Vec2(s.at[0], s.at[1]), heading: s.at[2])
            let list = shop.targets(hero, speed: s.at[3])
            func id(_ t: ActionTarget) -> String { if case .work(let a) = t.action { return a.id } else { return "" } }
            XCTAssertEqual(list.map(id), s.targets.map { $0[0].text }, "step \(n)")
            for (t, e) in zip(list, s.targets) {
                XCTAssertEqual(t.label, e[1].text, "step \(n)")
                for (a, b) in zip([t.anchor.x, t.anchor.z, t.height], e[2...]) { near(a, b.number, 2e-4, "step \(n) \(t.label)") }
            }
            hits.removeAll()
            if let chosen = list.first(where: { id($0) == s.use }), case .work(let action) = chosen.action {
                let result = shop.use(action, hero, speed: s.at[3])
                XCTAssertEqual(result.ok, s.ok, "step \(n)")
                XCTAssertEqual(result.note, s.note, "step \(n)")
            }
            for _ in 0..<s.frames {
                hero.pos = Vec2(hero.pos.x + sin(hero.heading) * s.walk * s.dt, hero.pos.z - cos(hero.heading) * s.walk * s.dt)
                shop.advance(s.dt, hero.pos)
            }
            let kinds = stride(from: 0, to: s.hits.count, by: 2).flatMap { [WorkKind.allCases.firstIndex(of: shop.items[s.hits[$0]].kind)!, s.hits[$0 + 1]] }
            XCTAssertEqual(hits, kinds, "step \(n)")
            XCTAssertEqual([shop.held?.id ?? -1, shop.active], [s.held, s.active], "step \(n)")
            XCTAssertEqual(shop.broken.map { Double($0.id) }, s.broken.map { $0[0] }, "step \(n)")
            for (b, e) in zip(shop.broken, s.broken) { near(b.seconds, e[1], 1e-4) }
            for e in s.items {
                let v = shop.items[Int(e[0])], what = "step \(n) piece \(v.id)"
                XCTAssertEqual([modes.firstIndex(of: v.mode)!, v.table, v.slot], e[1..<4].map { Int($0) }, what)
                if v.mode == .held || v.mode == .broken { continue }
                for (a, b) in zip([v.x, v.y, v.z], e[4..<7]) { near(a, b, 5e-4, what) }
                for (a, b) in zip([v.yaw, v.roll, v.rollAxis, v.leanX, v.leanZ, v.normalX, v.normalZ], e[7...]) { near(sin(a - b), 0, 3e-3, what + " turn") }
            }
            XCTAssertEqual(shop.debris.breaks.count, s.shards.count, "step \(n)")
            for (b, e) in zip(shop.debris.breaks, s.shards) {
                XCTAssertEqual([b.id, b.rest ? 1 : 0], [Int(e[0]), Int(e[1])], "step \(n)")
                near(b.time, e[2], 1e-4)
                for (k, p) in stride(from: 0, to: b.parts.count, by: 5).map({ b.parts[$0] }).enumerated() {
                    let q = Array(e[(3 + k * 6)..<(9 + k * 6)])
                    for (a, c) in zip([p.x, p.y, p.z], q) { near(a, c, 1e-3, "step \(n) shard \(k)") }
                    near(sin(p.tilt - q[4]), 0, 5e-3, "step \(n) shard \(k) tilt")
                }
            }
        }
        // The record of the web version opens here, and the one of this version says the same.
        func parsed(_ s: String) throws -> [[Any]] { try XCTUnwrap((JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any])?["changes"] as? [[Any]]) }
        let mine = try parsed(shop.encode()), theirs = try parsed(reference.record)
        XCTAssertEqual(mine.map(\.count), theirs.map(\.count))
        for (a, b) in zip(mine, theirs) {
            XCTAssertEqual(a[1] as? String, b[1] as? String)
            for (x, y) in zip(a, b) { if let x = x as? NSNumber, let y = y as? NSNumber { near(x.doubleValue, y.doubleValue, 5e-4) } }
        }
        let again = workshop()
        XCTAssertTrue(again.restore(reference.record))
        XCTAssertEqual(again.held?.id, shop.held?.id)
        XCTAssertEqual(again.broken.map(\.id), shop.broken.map(\.id))
    }

    func testADamagedRecordChangesNothing() {
        let shop = workshop(), count = shop.items.count
        for bad in ["", "[]", #"{"version":2,"count":\#(count),"changes":[]}"#, #"{"version":1,"count":3,"changes":[]}"#, #"{"version":1,"count":\#(count),"changes":[[0,"h"],[1,"h"]]}"#,
                    #"{"version":1,"count":\#(count),"changes":[[0,"t",0,2]]}"#, #"{"version":1,"count":\#(count),"changes":[[1,"r",30]]}"#, #"{"version":1,"count":\#(count),"changes":[[0,"g",9e9,0,0,0,0]]}"#] {
            XCTAssertFalse(shop.restore(bad), bad)
        }
        XCTAssertTrue(shop.items.allSatisfy { $0.mode == .rest && $0.table >= 0 })
        XCTAssertFalse(shop.restore(#"{"version":1,"count":\#(count),"changes":[[0,"h"]]}"#, delivery: true))
        XCTAssertTrue(shop.restore(#"{"version":1,"count":\#(count),"changes":[[0,"h"]]}"#))
        XCTAssertEqual(shop.held?.id, 0)
    }

    func testTheNetIsCastAndHauledAsInTheOriginal() {
        let reference = CraftReference.shared, act = Fishing(reference.pier)
        for (i, e) in reference.net.enumerated() {
            let p = Vec2(e.at[0], e.at[1]), what = "frame \(i) \(e.phase)"
            if e.use {
                let answer = act.use(p)
                XCTAssertEqual(answer.message, e.message, what)
                XCTAssertEqual(answer.coins, e.coins, what)
            }
            act.update(e.t, p)
            XCTAssertEqual(act.phase.rawValue, e.phase, what)
            XCTAssertEqual([act.casts, act.fish], [e.casts, e.fish], what)
            XCTAssertEqual(act.targets(p).first?.label ?? "", e.label, what)
            near(act.elapsed, e.elapsed, 1e-4, what)
            for (a, b) in zip(act.gesture.map { [$0.reach, $0.lift] } ?? [], e.gesture) { near(a, b, 1e-4, what) }
            guard let net = NetPicture(act, hero: p, time: e.t, fine: true, wave: { 0.03 * sin($0 * 0.5 + $1 * 0.3 + e.t) }) else { XCTAssertEqual(e.cords, 0, what); continue }
            XCTAssertEqual(net.cords.count, e.cords, what)
            for t in e.threads {
                let c = net.cords[Int(t[0])]
                for (a, b) in zip([c.ax, c.ay, c.az, c.bx, c.by, c.bz, c.radius], t[1...]) { near(Double(a), b, 4e-4, what + " thread \(Int(t[0]))") }
            }
            for (k, m) in zip([0, 7, 23], e.floats) { compare(net.floats[k], m, what + " float \(k)") }
            XCTAssertEqual(net.fish.count, e.catch.count, what)
            for (f, m) in zip(net.fish, e.catch) { compare(f, m, what + " fish") }
            XCTAssertEqual(net.ripples.count, e.rings.count, what)
            for (r, q) in zip(net.ripples, e.rings) { for (a, b) in zip([r.x, r.y, r.z, r.radius, r.opacity], q) { near(Double(a), b, 3e-4, what + " ring") } }
        }
    }

    /// The instance of the GPU against the matrix of three.js.
    private func compare(_ i: SceneryInstance, _ m: [Double], _ what: String) {
        near(Double(i.x), m[12], 3e-4, what); near(Double(i.y), m[13], 3e-4, what); near(Double(i.z), m[14], 3e-4, what)
        let q = Rotation3(x: Double(i.rotation.x), y: Double(i.rotation.y), z: Double(i.rotation.z), w: Double(i.rotation.w)), length = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
        let turn = Rotation3(x: q.x / length, y: q.y / length, z: q.z / length, w: q.w / length)
        for (k, axis) in [Point3(x: 1, y: 0, z: 0), Point3(x: 0, y: 1, z: 0), Point3(x: 0, y: 0, z: 1)].enumerated() {
            let v = turn.turning(axis), size = (m[k * 4] * m[k * 4] + m[k * 4 + 1] * m[k * 4 + 1] + m[k * 4 + 2] * m[k * 4 + 2]).squareRoot()
            near(v.x, m[k * 4] / size, 4e-3, what + " axis \(k)"); near(v.y, m[k * 4 + 1] / size, 4e-3, what + " axis \(k)"); near(v.z, m[k * 4 + 2] / size, 4e-3, what + " axis \(k)")
        }
    }
}
