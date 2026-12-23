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
    /// Drops in the air around the eye in a downpour.
    public let raindrops: Int

    public init(_ tier: QualityTier) {
        self.tier = tier
        detail = [.essencial: 0.6, .alto: 0.8, .ultra: 1, .maximo: 1.25][tier]!
        plantRange = [.essencial: 8.5, .alto: 13.5, .ultra: 17, .maximo: 24][tier]!
        dryRange = [.essencial: 6.5, .alto: 10, .ultra: 12.5, .maximo: 18][tier]!
        mirrorScale = [.essencial: 0, .alto: 0.35, .ultra: 0.45, .maximo: 0.5][tier]!
        contactShade = tier > .essencial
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
