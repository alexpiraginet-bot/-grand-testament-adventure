// Household, market and light of the day, step by step against what the original answered (gerar-referencias-vida.mjs).
import Foundation
import XCTest
@testable import GTACore

private struct LifeReference: Decodable {
    struct Step: Decodable {
        let at: [Double]
        let targets: [[Cell]]
        let use: String
        let ok: Bool
        let said: String
        let wait: Double
        let state: [Double]
        let bucket: Int
    }
    enum Cell: Decodable {
        case text(String), number(Double)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .text(try c.decode(String.self)) }
        }
        var text: String { if case .text(let v) = self { return v } else { return "" } }
        var number: Double { if case .number(let v) = self { return v } else { return .nan } }
    }
    let steps: [Step]
    let record: String
    let light: [[Cell]]
    static let shared = try! JSONDecoder().decode(LifeReference.self, from: Repo.data("ios/GTACore/Tests/GTACoreTests/Fixtures/life.json"))
}

private func id(_ a: GameSimulation.Action) -> String {
    switch a {
    case .openDoor(let h), .closeDoor(let h): return "door:\(h)"
    case .fixture(let kind, let h): return "\(kind.rawValue):\(h)"
    case .station(let s): return "station:\(s)"
    default: return ""
    }
}

final class VillageLifeTests: XCTestCase {
    private func village() -> (Household, MarketPlay) {
        let life = Household(VillagePhysics(Street.village.terrain, homes: Street.village.homes))
        return (life, MarketPlay(Street.complete.market, life))
    }

    func testEveryAnswerOfTheHousesAndTheStallsIsTheOriginalOne() throws {
        let (life, market) = village(), store = MemoryStore()
        life.bind("teste", store)
        for (i, step) in LifeReference.shared.steps.enumerated() {
            let p = Vec2(step.at[0], step.at[1]), found = life.targets(p) + market.targets(p)
            XCTAssertEqual(found.map { id($0.action) }, step.targets.map { $0[0].text }, "step \(i)")
            XCTAssertEqual(found.map(\.label), step.targets.map { $0[1].text }, "step \(i)")
            for (t, e) in zip(found, step.targets) {
                let sight = t.sight ?? t.anchor
                for (a, b) in zip([t.anchor.x, t.anchor.z, t.height, sight.x, sight.z], e[2...]) { near(a, b.number, 2e-6, "step \(i) \(t.label)") }
            }
            var ok = false
            if let chosen = found.first(where: { id($0.action) == step.use }) {
                switch chosen.action {
                case .openDoor(let h), .closeDoor(let h): ok = life.toggleDoor(h, p)
                case .fixture(let kind, let h): ok = life.use(kind, h)
                case .station(let s): ok = market.use(s)
                default: XCTFail("step \(i)")
                }
            }
            XCTAssertEqual(ok, step.ok, "step \(i) \(step.use)")
            XCTAssertEqual(life.notice, step.said, "step \(i) \(step.use)")
            life.tick(step.wait, p)
            market.tick(step.wait)
            let state = [life.bag.grain, life.bag.water, life.bag.flour, life.bag.bread, life.trade.coins, life.trade.figs, life.trade.delivered, life.trade.destination,
                         SunPeriod.allCases.firstIndex(of: life.period)!, life.lamps.count, life.physics.openDoors.count].map(Double.init)
            XCTAssertEqual(state, Array(step.state.dropLast()), "step \(i) \(step.use)")
            near(life.job?.remaining ?? 0, step.state.last!, 2e-6, "step \(i)")
            XCTAssertEqual(market.bucket ?? -1, step.bucket, "step \(i)")
            if state != Array(step.state.dropLast()) { return }
        }
        // The two versions read each other's record.
        let (other, _) = village(), web = MemoryStore()
        web.items["gta.village.r16.teste"] = LifeReference.shared.record
        other.bind("teste", web)
        XCTAssertTrue(other.isKept)
        let mine = try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(store.items["gta.village.r16.teste"]).utf8)) as? NSDictionary
        let same = try JSONSerialization.jsonObject(with: Data(other.text.utf8)) as? NSDictionary
        XCTAssertEqual(mine, same)
    }

    func testARecordItDoesNotUnderstandIsLeftAlone() {
        for bad in ["{", "{\"v\":2}", "{\"v\":1,\"trade\":null,\"open\":[99999],\"lamps\":[],\"bag\":{\"grain\":1,\"water\":1,\"flour\":0,\"bread\":0},\"period\":\"night\",\"job\":null}",
                    "{\"v\":1,\"open\":[],\"lamps\":[],\"bag\":{\"grain\":7,\"water\":1,\"flour\":0,\"bread\":0},\"period\":\"night\",\"job\":null}"] {
            let (life, _) = village(), store = MemoryStore()
            store.items["gta.village.r16.a"] = bad
            life.bind("a", store)
            XCTAssertFalse(life.isKept)
            life.use(.lamp, 4)
            XCTAssertEqual(store.items["gta.village.r16.a"], bad)
            XCTAssertEqual(life.bag, Satchel())
        }
        let (life, _) = village(), store = MemoryStore()
        life.bind("a", store)
        store.failWrites = true
        life.use(.lamp, 4)
        XCTAssertFalse(life.isKept)
    }

    func testTheLightOfTheDaySlidesAsInTheOriginal() {
        var light = DayLight(.morning, asWeb: true), frame = 0, last = ""
        for e in LifeReference.shared.light {
            let period = SunPeriod(rawValue: e[0].text)!
            if last != e[0].text { frame = -1; last = e[0].text }
            while frame < Int(e[1].number) { light.update(period, 1.0 / 60); frame += 1 }
            func list(_ v: Float3) -> [Float] { [v.x, v.y, v.z] }
            let mine = list(light.direction) + list(light.sun) + [light.power] + list(light.zenith) + list(light.bounce) + [light.ambient] + list(light.haze) + [light.environment]
            for (a, b) in zip(mine, e[2...]) { near(Double(a), b.number, 4e-5, "\(period) \(frame)") }
        }
        light.update(.night, 1)
        light.update(.night, 1.2)
        XCTAssertEqual([light.sky.x, light.sky.y, light.sky.z], [0, 0, 1])
        near(DayLight.phase(.morning, asWeb: true), 0.1933, 1e-3)
    }
}
