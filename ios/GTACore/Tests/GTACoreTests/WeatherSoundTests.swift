// Wind, rain and thunder by their samples: loops without a click, levels that follow the air, and a village that is still heard.
import Foundation
import XCTest
@testable import GTACore

final class WeatherSoundTests: XCTestCase {
    private static let tones = Dictionary(uniqueKeysWithValues: WeatherTone.allCases.map { ($0, $0.samples) })

    private func loudness(_ x: ArraySlice<Float>) -> Double { sqrt(x.reduce(0) { $0 + Double($1) * Double($1) } / Double(x.count)) }

    func testLoopsEndWhereTheyBegin() throws {
        for tone in [WeatherTone.wind, .rain, .roof] {
            let x = try XCTUnwrap(Self.tones[tone]).data
            XCTAssertEqual(x.count, 216000)
            XCTAssertLessThanOrEqual(x.map(abs).max()!, 0.801)
            let steps = zip(x, x.dropFirst()).map { abs($1 - $0) }.sorted()
            XCTAssertLessThanOrEqual(abs(x[0] - x[x.count - 1]), steps[steps.count - 1], "\(tone) clicks")
            // No part of it stands out, or the ear would find where it starts again.
            let parts = stride(from: 0, to: x.count, by: 24000).map { loudness(x[$0..<$0 + 24000]) }
            XCTAssertLessThan(parts.max()! / parts.min()!, tone == .wind ? 3.2 : 1.6, "\(tone)")
        }
        let thunder = try XCTUnwrap(Self.tones[.thunder]).data
        XCTAssertLessThan(abs(thunder[thunder.count - 1]), 0.001)
        XCTAssertGreaterThan(loudness(thunder[..<48000]), 3 * loudness(thunder[120000...]))
    }

    func testLevelsFollowTheAir() {
        var climate = Climate()
        func level(_ tone: WeatherTone, _ w: Weather, indoors: Bool = false) -> Double {
            climate.jump(to: w)
            return WeatherSound.levels(climate.air, at: Vec2(0, 60), indoors: indoors).first { $0.tone == tone }!.gain
        }
        XCTAssertLessThan(level(.wind, .fair), level(.wind, .windy))
        XCTAssertLessThan(level(.wind, .windy), level(.wind, .squall))
        XCTAssertEqual(level(.rain, .windy), 0)
        XCTAssertGreaterThan(level(.rain, .squall), level(.rain, .rain))
        XCTAssertLessThan(level(.rain, .squall, indoors: true), 0.25 * level(.rain, .squall))
        XCTAssertGreaterThan(level(.roof, .squall, indoors: true), 0.1)
        XCTAssertEqual(level(.roof, .squall), 0)
    }

    /// A whole squall in the village: rain is heard all the time, thunder comes after its light, and nothing is cut off at the top.
    func testASquallIsHeard() throws {
        let game = try GameVillageTests.game(), sound = Soundscape(rate: 24000, habitats: [])
        sound.weather = Self.tones
        game.climate.held = .squall
        game.climate.jump(to: .squall)
        var l = [Float](repeating: 0, count: 800), r = l, peak: Float = 0, quiet = 0, lights: [Int] = [], thunders: [Int] = [], before = 0.0
        for i in 0..<1500 {
            let events = game.update(1.0 / 30, GameInput(), now: 0), started = sound.started
            sound.update(1.0 / 30, game, events)
            sound.mixer.render(&l, &r, 800)
            peak = max(peak, l.map(abs).max()!)
            if i > 60 && loudness(l[...]) < 0.004 { quiet += 1 }
            let flash = game.climate.air.flash
            if flash > before + 0.2 { lights.append(i) }
            before = flash
            if game.climate.thunder == nil && lights.count > thunders.count && sound.started > started { thunders.append(i) }
        }
        XCTAssertEqual(quiet, 0)
        XCTAssertLessThan(peak, 1)
        XCTAssertGreaterThanOrEqual(lights.count, 1)
        XCTAssertGreaterThanOrEqual(thunders.count, 1)
        for (light, thunder) in zip(lights, thunders) { XCTAssertGreaterThan(thunder - light, 36) }
        sound.pause(true)
        for _ in 0..<20 { sound.mixer.render(&l, &r, 800) }
        XCTAssertLessThan(l.map(abs).max()!, 1e-3)
        // Fair again: the rain ends and only the breeze is left.
        sound.pause(false)
        game.climate.jump(to: .fair)
        for _ in 0..<90 { sound.update(1.0 / 30, game, game.update(1.0 / 30, GameInput(), now: 0)); sound.mixer.render(&l, &r, 800) }
        XCTAssertLessThan(loudness(l[...]), 0.06)
    }
}
