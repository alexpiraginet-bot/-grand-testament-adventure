// What the picture gives up when the phone is hot, saves its battery or does not keep the pace, and how it comes back.
import XCTest
@testable import GTACore

final class QualityPaceTests: XCTestCase {
    /// Whole seconds until the size of the picture changes, or nil.
    private func seconds(_ p: inout QualityPace, gpu: Double, fps: Double, most: Int = 1000) -> Int? { (1...most).first { _ in p.measured(gpu: gpu, fps: fps) } }

    func testNothingChangesWhileThePhoneIsWell() {
        for tier in QualityTier.allCases {
            var p = QualityPace(tier)
            XCTAssertEqual(p.settings, QualitySettings(tier))
            XCTAssertNil(seconds(&p, gpu: 8, fps: Double(p.settings.framesPerSecond)))
            XCTAssertEqual(p.settings, QualitySettings(tier))
        }
    }

    func testEveryLevelGivesSomethingUpInTheHeat() {
        for tier in QualityTier.allCases {
            var p = QualityPace(tier), pixels = [Int](), rates = [Int]()
            for heat in [QualityPace.Heat.cool, .warm, .hot, .critical] {
                p.heat = heat
                let size = p.settings.renderSize(width: 1206, height: 2622)
                pixels.append(size.width * size.height)
                rates.append(p.settings.framesPerSecond)
            }
            // The first step comes before the heat is serious, and is small.
            XCTAssertLessThan(pixels[1], pixels[0], "\(tier)")
            XCTAssertGreaterThan(Double(pixels[1]), Double(pixels[0]) * 0.8, "\(tier)")
            XCTAssertLessThan(pixels[2], pixels[1], "\(tier)")
            XCTAssertLessThanOrEqual(pixels[3], pixels[2], "\(tier)")
            XCTAssertEqual(rates[3], 30)
            // Textures, maps of shadows and MSAA are those that were loaded. What each pixel costs gives way.
            var s = p.settings
            let own = QualitySettings(tier), lower = QualitySettings(tier.lower)
            XCTAssertLessThan(s.detail, own.detail, "\(tier)")
            XCTAssertEqual([s.edgeLooks, s.edgeSamples, s.airLooks, s.footprints, s.stepDust, s.motes, s.blurSamples],
                           [lower.edgeLooks, lower.edgeSamples, lower.airLooks, lower.footprints, lower.stepDust, lower.motes, lower.blurSamples], "\(tier)")
            (s.edgeLooks, s.edgeSamples, s.airLooks, s.footprints, s.stepDust, s.motes, s.blurSamples) = (own.edgeLooks, own.edgeSamples, own.airLooks, own.footprints, own.stepDust, own.motes, own.blurSamples)
            XCTAssertEqual(s.lightThrough, lower.lightThrough, "\(tier)")
            s.lightThrough = own.lightThrough
            (s.tier, s.renderScale, s.maxPixels, s.framesPerSecond, s.detail) = (own.tier, own.renderScale, own.maxPixels, own.framesPerSecond, own.detail)
            XCTAssertEqual(s, own)
            p.heat = .cool
            XCTAssertEqual(p.settings, own)
        }
    }

    /// The softer edge of a shadow is paid for in each pixel: the weakest level has none of it, and no level more than the one above it.
    func testTheEdgeOfAShadowIsPaidForByLevel() {
        let all = QualityTier.allCases.map { QualitySettings($0) }
        XCTAssertEqual(all[0].edgeLooks, 0)
        XCTAssertEqual(all[0].edgeSamples, 0)
        for (less, more) in zip(all.dropFirst(), all.dropFirst(2)) {
            XCTAssertLessThan(less.edgeLooks, more.edgeLooks)
            XCTAssertLessThan(less.edgeSamples, more.edgeSamples)
        }
        for s in all.dropFirst() {
            // Four neighbours share them: with fewer than 32 between them the wide edge shows steps.
            XCTAssertGreaterThanOrEqual(s.edgeSamples * 4, 32, "\(s.tier)")
            XCTAssertLessThanOrEqual(s.edgeLooks + s.edgeSamples, 28, "\(s.tier)")
        }
    }

    func testTheWeakestLevelHasNoShaftsOfLight() {
        let looks = QualityTier.allCases.map { QualitySettings($0).airLooks }
        XCTAssertEqual(looks[0], 0)
        XCTAssertEqual(looks, looks.sorted())
        XCTAssertGreaterThan(looks[1], 0)
        // They are read at a quarter of the pixels, from the depth that the contact shade needs as well.
        for tier in QualityTier.allCases { XCTAssertTrue(QualitySettings(tier).contactShade || QualitySettings(tier).airLooks == 0, "\(tier)") }
    }

    func testTheWeakestLevelKeepsNoPrints() {
        let most = QualityTier.allCases.map { QualitySettings($0).footprints }
        XCTAssertEqual(most[0], 0)
        XCTAssertEqual(most, Array(Set(most)).sorted())
        XCTAssertLessThanOrEqual(most.last!, PrintField.most)
    }

    func testTheWeakestLevelHasNoDustOfStepsAndNoMotes() {
        for most in [QualityTier.allCases.map { QualitySettings($0).stepDust }, QualityTier.allCases.map { QualitySettings($0).motes }] {
            XCTAssertEqual(most[0], 0)
            XCTAssertEqual(most, Array(Set(most)).sorted())
        }
    }

    func testTheWeakestLevelHasNoLightThroughThings() {
        XCTAssertEqual(QualityTier.allCases.map { QualitySettings($0).lightThrough }, [false, true, true, true])
    }

    func testTheWeakestLevelDrawsNothingOut() {
        let samples = QualityTier.allCases.map { QualitySettings($0).blurSamples }
        XCTAssertEqual(samples[0], 0)
        XCTAssertEqual(samples, Array(Set(samples)).sorted())
        XCTAssertLessThanOrEqual(samples.last!, 8)
        // How far away a place is comes from the depth that the contact shade keeps.
        for tier in QualityTier.allCases { XCTAssertTrue(QualitySettings(tier).contactShade || QualitySettings(tier).blurSamples == 0, "\(tier)") }
    }

    func testLowPowerIsOneLevelLessAtHalfThePace() {
        var p = QualityPace(.ultra)
        p.savesPower = true
        XCTAssertEqual(p.settings.tier, .alto)
        XCTAssertEqual(p.settings.framesPerSecond, 30)
        var least = QualityPace(.essencial)
        least.savesPower = true
        XCTAssertLessThan(least.settings.maxPixels, QualitySettings(.essencial).maxPixels)
    }

    func testThePictureShrinksWhenTheGPUMissesThePace() throws {
        var p = QualityPace(.alto)
        let whole = p.settings.renderSize(width: 1206, height: 2622)
        // Two bad seconds are a door that opened. Three are not.
        XCTAssertEqual(seconds(&p, gpu: 24, fps: 41), 3)
        let less = p.settings.renderSize(width: 1206, height: 2622)
        XCTAssertLessThan(less.width, whole.width)
        while seconds(&p, gpu: 24, fps: 41, most: 10) != nil {}
        // It has an end: a picture of a third of the pixels would be worse than the pace.
        let least = p.settings.renderSize(width: 1206, height: 2622)
        XCTAssertEqual(Double(least.width) / Double(whole.width), 0.7, accuracy: 0.01)
        XCTAssertEqual(Double(least.height) / Double(whole.height), 0.7, accuracy: 0.01)
    }

    func testABusyClockOrASlowProcessorDoesNotShrinkThePicture() {
        // A GPU with time to spare lowers its own clock, and its milliseconds grow without one picture missed.
        var p = QualityPace(.alto)
        XCTAssertNil(seconds(&p, gpu: 16.4, fps: 60))
        // Here the processor is late and the GPU waits. Fewer pixels would not help.
        XCTAssertNil(seconds(&p, gpu: 7, fps: 38))
        XCTAssertEqual(p.settings, QualitySettings(.alto))
    }

    func testThePictureComesBackSlowlyAndLearnsWhereItFails() throws {
        var p = QualityPace(.alto)
        XCTAssertEqual(seconds(&p, gpu: 20, fps: 48), 3)
        var waits: [Int] = []
        for _ in 0..<7 {
            waits.append(try XCTUnwrap(seconds(&p, gpu: 14, fps: 60)))
            XCTAssertEqual(p.settings, QualitySettings(.alto))
            // The whole picture is too much for this place every time.
            XCTAssertEqual(seconds(&p, gpu: 20, fps: 48), 3)
        }
        XCTAssertGreaterThanOrEqual(waits[0], 20)
        XCTAssertEqual(waits, waits.sorted())
        XCTAssertGreaterThan(waits[3], waits[0] * 4)
        XCTAssertLessThanOrEqual(waits[6], 600)
    }

    func testAChoiceCountsAtOnceWithTheTexturesThatAreThere() {
        var p = QualityPace(.ultra)
        _ = seconds(&p, gpu: 30, fps: 33)
        p.chosen = .essencial
        XCTAssertEqual(p.settings.framesPerSecond, 30)
        XCTAssertEqual(p.settings.renderScale, QualitySettings(.essencial).renderScale)
        XCTAssertEqual(p.settings.shadowMapSize, QualitySettings(.ultra).shadowMapSize)
        // Things stand no further than the lists of the loaded level reach.
        var up = QualityPace(.alto)
        up.chosen = .maximo
        XCTAssertEqual(up.settings.maxPixels, QualitySettings(.maximo).maxPixels)
        XCTAssertEqual(up.settings.detail, QualitySettings(.alto).detail)
        XCTAssertEqual(up.settings.framesPerSecond, 60)
    }
}
