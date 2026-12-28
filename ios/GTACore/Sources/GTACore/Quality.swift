// Quality levels by GPU family. The numbers are starting points: only a physical iPhone can confirm them.
import Foundation

public enum QualityTier: Int, CaseIterable, Comparable, Sendable {
    /// A12 and A13 (Apple5, Apple6).
    case essencial
    /// A14, A15 and A16 (Apple7, Apple8).
    case alto
    /// A17 Pro and A18 (Apple9).
    case ultra
    /// A19 or later (Apple10).
    case maximo

    public static func < (a: QualityTier, b: QualityTier) -> Bool { a.rawValue < b.rawValue }

    /// `family` is the number in MTLGPUFamily.appleN.
    public init(appleFamily family: Int) {
        switch family {
        case ..<7: self = .essencial
        case 7...8: self = .alto
        case 9: self = .ultra
        default: self = .maximo
        }
    }

    public var lower: QualityTier { QualityTier(rawValue: rawValue - 1) ?? .essencial }
}

public struct QualitySettings: Equatable, Sendable {
    public var tier: QualityTier
    /// Fraction of the native width and height that is rendered before upscaling.
    public var renderScale: Double
    public var shadowMapSize: Int
    public var shadowSamples: Int
    public var textureSize: Int
    public var framesPerSecond: Int
    public var msaaSamples: Int
    /// Most pixels rendered per frame, whatever the screen.
    public var maxPixels: Double

    /// Multiplies every distance at which a piece of scenery appears or gains detail.
    public var detail: Double
    /// Metres around the hero with grass and herbs, and with stones, straw and leaves.
    public let plantRange, dryRange: Double
    /// Fraction of the rendered width and height for the reflection on the lake. Zero reflects only the sky.
    public let mirrorScale: Double
    /// Shade between things that stand close to each other, from the depth of the picture.
    public let contactShade: Bool
    /// For each pixel near him: looks for what casts the shadow, and samples of its edge, which widens with the way from there. Zero keeps one width
    /// everywhere. Four neighbours share what they see, so the edge has four times as many.
    public var edgeLooks, edgeSamples: Int
    /// Looks for the sun in the dust of the air on the way to each place, at half the width and height of the picture. Zero shows no shafts of light.
    public var airLooks: Int
    /// Prints of feet in the sand and dust near the eye, at most.
    public var footprints: Int
    /// The sun behind a cloth, a leaf or a hand shows through.
    public var lightThrough: Bool
    /// Clouds of dust from the steps near the eye, and motes in the shafts of light, at most.
    public var stepDust, motes: Int
    /// Looks along the way that a place went in the picture while the shutter was open, at most eight. Zero draws nothing out.
    public var blurSamples: Int
    /// Drops in the air around the eye in a downpour.
    public let raindrops: Int

    public init(_ tier: QualityTier) {
        self.tier = tier
        detail = [.essencial: 0.6, .alto: 0.8, .ultra: 1, .maximo: 1.25][tier]!
        plantRange = [.essencial: 8.5, .alto: 13.5, .ultra: 17, .maximo: 24][tier]!
        dryRange = [.essencial: 6.5, .alto: 10, .ultra: 12.5, .maximo: 18][tier]!
        mirrorScale = [.essencial: 0, .alto: 0.35, .ultra: 0.45, .maximo: 0.5][tier]!
        contactShade = tier > .essencial
        edgeLooks = [.essencial: 0, .alto: 6, .ultra: 8, .maximo: 12][tier]!
        edgeSamples = [.essencial: 0, .alto: 8, .ultra: 12, .maximo: 16][tier]!
        airLooks = [.essencial: 0, .alto: 10, .ultra: 14, .maximo: 20][tier]!
        footprints = [.essencial: 0, .alto: 96, .ultra: 160, .maximo: 240][tier]!
        lightThrough = tier > .essencial
        stepDust = [.essencial: 0, .alto: 30, .ultra: 48, .maximo: 64][tier]!
        motes = [.essencial: 0, .alto: 300, .ultra: 500, .maximo: 900][tier]!
        blurSamples = [.essencial: 0, .alto: 5, .ultra: 6, .maximo: 8][tier]!
        raindrops = [.essencial: 1100, .alto: 2200, .ultra: 3400, .maximo: 5200][tier]!
        switch tier {
        case .essencial:
            (renderScale, shadowMapSize, shadowSamples, textureSize, framesPerSecond, msaaSamples, maxPixels) = (0.6, 1024, 4, 512, 30, 4, 1.1e6)
        case .alto:
            (renderScale, shadowMapSize, shadowSamples, textureSize, framesPerSecond, msaaSamples, maxPixels) = (0.67, 2048, 9, 1024, 60, 4, 1.6e6)
        case .ultra:
            (renderScale, shadowMapSize, shadowSamples, textureSize, framesPerSecond, msaaSamples, maxPixels) = (0.77, 3072, 9, 1024, 60, 4, 2.3e6)
        case .maximo:
            (renderScale, shadowMapSize, shadowSamples, textureSize, framesPerSecond, msaaSamples, maxPixels) = (0.85, 4096, 16, 1024, 60, 4, 3.0e6)
        }
    }

    /// Render size for a drawable, never larger than it.
    public func renderSize(width: Int, height: Int) -> (width: Int, height: Int) {
        let pixels = Double(max(1, width)) * Double(max(1, height))
        let scale = min(1, renderScale, (maxPixels / pixels).squareRoot())
        return (max(16, Int(Double(width) * scale)), max(16, Int(Double(height) * scale)))
    }
}

/// What the phone allows at this moment: the chosen level, or less while it is hot, saves its battery or does not keep the pace.
public struct QualityPace: Sendable {
    /// In the order of `ProcessInfo.ThermalState`.
    public enum Heat: Int, Sendable { case cool, warm, hot, critical }
    public var heat = Heat.cool, savesPower = false
    /// The level that the player wants now. Textures, maps of shadows and MSAA stay those of `loaded`.
    public var chosen: QualityTier { didSet { if chosen != oldValue { (share, slow, steady, patience, tried) = (1, 0, 0, 20, 0) } } }
    private let loaded: QualitySettings
    /// Fraction of the width and height that the GPU can draw in time, and the least of it.
    private var share = 1.0
    private static let least = 0.7
    /// Seconds in a row that missed the pace, seconds that kept it, how many of these it takes to try a larger picture, and for how long
    /// such a try may still fail.
    private var slow = 0, steady = 0, patience = 20, tried = 0

    public init(_ tier: QualityTier) { (chosen, loaded) = (tier, QualitySettings(tier)) }

    public var settings: QualitySettings {
        let eased = heat.rawValue >= Heat.hot.rawValue || savesPower
        var now = QualitySettings(eased ? chosen.lower : chosen)
        // Below the lowest level there is only a smaller picture with fewer things in it.
        if eased && chosen == .essencial { (now.renderScale, now.maxPixels, now.detail) = (0.5, 0.75e6, 0.48) }
        let part = heat == .warm ? share * 0.92 : share
        var s = loaded
        (s.tier, s.renderScale, s.maxPixels) = (now.tier, now.renderScale * part, now.maxPixels * part * part)
        s.framesPerSecond = heat == .critical || savesPower ? 30 : now.framesPerSecond
        s.detail = min(loaded.detail, now.detail)
        // What each pixel costs gives way at once, and never goes beyond what was loaded.
        (s.edgeLooks, s.edgeSamples) = (min(loaded.edgeLooks, now.edgeLooks), min(loaded.edgeSamples, now.edgeSamples))
        s.airLooks = min(loaded.airLooks, now.airLooks)
        s.footprints = min(loaded.footprints, now.footprints)
        s.lightThrough = loaded.lightThrough && now.lightThrough
        s.stepDust = min(loaded.stepDust, now.stepDust)
        s.motes = min(loaded.motes, now.motes)
        s.blurSamples = min(loaded.blurSamples, now.blurSamples)
        return s
    }

    /// Once a second, with the mean time of the GPU and the pictures that came. True when the size of the picture changes.
    public mutating func measured(gpu milliseconds: Double, fps: Double) -> Bool {
        let goal = Double(settings.framesPerSecond)
        tried = max(0, tried - 1)
        // A GPU with time to spare lowers its own clock, so its milliseconds alone prove nothing: pictures have to be missing as well.
        if fps < goal * 0.93 && milliseconds > 930 / goal {
            slow += 1
            guard slow >= 3, share > Self.least else { return false }
            // Where the larger picture just failed, the next try waits longer.
            patience = tried > 0 ? min(320, patience * 2) : 20
            (share, slow, steady) = (max(Self.least, share * 0.9), 0, 0)
            return true
        }
        slow = 0
        if fps >= goal * 0.97 { steady += 1 }
        guard steady >= patience, share < 1 else { return false }
        (share, steady, tried) = (min(1, share / 0.9), 0, 30)
        return true
    }
}
