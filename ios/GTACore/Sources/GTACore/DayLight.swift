// Morning, sunset and night: port of src/village-light.ts. Colours are linear and everything slides for two seconds
// when somebody rests.
import Foundation

public struct DayLight: Sendable {
    private struct Hour { let toSun: Float3, sun: UInt32, power: Float, ambient, environment: Float, zenith, bounce, haze, water: UInt32 }
    /// The day of the reference film: the sun in the west, low and warm, so that whoever comes out of the lake has it in the face.
    private static let filmed = Hour(toSun: Float3(-0.760, 0.560, -0.204), sun: 0xffcf96, power: 5.7, ambient: 2.05, environment: 1.0, zenith: 0xdbe0f0,
                                     bounce: 0xbd9058, haze: 0xdcc8aa, water: 0x6d8b9c)
    /// A full moon, higher than in the original, by which one finds the way: there the streets were black.
    private static let moonlit = Hour(toSun: Float3(0.55, 0.47, 0.67), sun: 0xa9c4ff, power: 2.3, ambient: 1.3, environment: 0.44, zenith: 0x8ea8ea,
                                      bounce: 0x5a6387, haze: 0x263a5e, water: 0x2a4060)
    private static func hour(_ p: SunPeriod, asWeb: Bool) -> Hour {
        if !asWeb && p != .sunset { return p == .morning ? filmed : moonlit }
        switch p {
        case .morning: return Hour(toSun: Float3(0.68, 0.86, 0.45), sun: 0xffe8c7, power: 3.24, ambient: 1.36, environment: 0.74, zenith: 0xdce8ff, bounce: 0x968061, haze: 0xbbbdbe, water: 0x657f93)
        case .sunset: return Hour(toSun: Float3(-0.88, 0.231, 0.33), sun: 0xffbd82, power: 3.96, ambient: 1.07, environment: 0.48, zenith: 0xd1c8ef, bounce: 0xaf6d4c, haze: 0xe69d79, water: 0x9a8071)
        case .night: return Hour(toSun: Float3(0.58, 0.234, 0.71), sun: 0xadc9ff, power: 0.62, ambient: 0.52, environment: 0.171, zenith: 0x9fb8ff, bounce: 0x6b658a, haze: 0x1b2d50, water: 0x203147)
        }
    }

    public internal(set) var direction, sun, zenith, bounce, haze: Float3
    /// Tint of the lake at the horizon, which the foam takes too.
    public internal(set) var water: Float3
    public internal(set) var power, ambient, environment: Float
    /// How much of the morning, sunset and night skies is in view.
    public internal(set) var sky: Float3
    /// Where each photographed sky has its bright spot. Only a passing day moves them.
    public internal(set) var noon = normalized(Float3(-0.760, 0.560, -0.204)), dusk = normalized(Float3(-0.88, 0.231, 0.33)), moon = normalized(Float3(0.58, 0.234, 0.71))
    /// 1 while the low sun is that of the morning, whose sky is paler.
    public internal(set) var dawn: Float = 0
    private var period: SunPeriod
    private var left = 0.0
    /// The morning of src/village-light.ts instead of the day of the film.
    private let asWeb: Bool

    public init(_ period: SunPeriod = .morning, asWeb: Bool = false) {
        let h = Self.hour(period, asWeb: asWeb)
        self.asWeb = asWeb
        direction = normalized(h.toSun)
        (sun, zenith, bounce, haze) = (linearColor(h.sun), linearColor(h.zenith), linearColor(h.bounce), linearColor(h.haze))
        water = linearColor(h.water)
        (power, ambient, environment) = (h.power, h.ambient, h.environment)
        sky = Self.weights(period)
        self.period = period
    }

    private static func weights(_ p: SunPeriod) -> Float3 { Float3(p == .morning ? 1 : 0, p == .sunset ? 1 : 0, p == .night ? 1 : 0) }

    public mutating func update(_ next: SunPeriod, _ dt: Double) {
        if next != period { left = 2.1 } else if left == 0 { return }
        period = next
        left = max(0, left - dt)
        let f = Float(left > 0 ? 1 - exp(-dt * 3.15) : 1), h = Self.hour(next, asWeb: asWeb)
        func to(_ a: Float3, _ b: Float3) -> Float3 { a + (b - a) * f }
        direction = normalized(to(direction, normalized(h.toSun)))
        sun = to(sun, linearColor(h.sun))
        zenith = to(zenith, linearColor(h.zenith))
        bounce = to(bounce, linearColor(h.bounce))
        haze = to(haze, linearColor(h.haze))
        water = to(water, linearColor(h.water))
        sky = to(sky, Self.weights(next))
        let still = DayLight()
        (noon, dusk, moon) = (normalized(to(noon, still.noon)), normalized(to(dusk, still.dusk)), normalized(to(moon, still.moon)))
        dawn += (0 - dawn) * f
        power += (h.power - power) * f
        ambient += (h.ambient - ambient) * f
        environment += (h.environment - environment) * f
    }

    /// From whatever light there is now to that of its hour.
    mutating func ease() { left = 2.1 }

    /// The same hour under these clouds: the sun goes, the sky lights everything from all sides, and the colours lose their warmth.
    public func under(_ air: Air) -> DayLight {
        let c = Float(air.cloud), r = Float(air.rain), flash = Float(air.flash)
        if c <= 0 && r <= 0 && flash <= 0 { return self }
        var d = self
        func grey(_ v: Float3, _ tint: Float3, _ part: Float) -> Float3 {
            let l = 0.2126 * v.x + 0.7152 * v.y + 0.0722 * v.z
            return v + (tint * l - v) * part
        }
        let cool = Float3(0.95, 1.0, 1.07)
        d.power *= 1 - 0.93 * c
        // By night the clouds also take the moon. The eye gets used to it, or the street could not be seen on a phone.
        d.ambient *= (1 + (0.62 + 0.75 * sky.z) * c - 0.26 * r) * (1 + 1.1 * flash)
        d.environment *= 1 - 0.1 * c
        d.zenith = grey(zenith, cool, 0.75 * c)
        d.bounce = grey(bounce, Float3(1.0, 0.98, 0.95), 0.6 * c)
        d.haze = grey(haze, cool, 0.9 * c) * ((1 - 0.2 * c - 0.2 * r) * (1 + 0.8 * flash))
        d.water = grey(water, Float3(0.9, 1.02, 1.05), 0.6 * c) * (1 - 0.3 * c)
        return d
    }

    /// How much the sun shows in the dust of the air, for its height over the horizon: most in the morning and near sunset, when its way through the dust
    /// is long and houses cut it into shafts, and hardly any at noon. On the horizon the eye has opened for the dusk, and the same dust would be a red fog.
    public static func dust(sunAt height: Float) -> Float {
        let up = Double(height)
        return Float(mix(1, 0.1, smoothstep(up, 0.2, 0.95)) * mix(0.1, 1, smoothstep(up, 0.02, 0.32)))
    }

    /// The same for this hour and weather. The moon is too weak for it, clouds take the sun away, and rain washes the air: the dust rises again only
    /// as the ground dries.
    public func dust(_ air: Air) -> Float {
        let clear = (1 - clamp(air.cloud)) * (1 - clamp(air.rain * 4)) * (1 - 0.8 * clamp(air.wet))
        return Self.dust(sunAt: direction.y) * (1 - min(1, sky.z)) * Float(clear)
    }

    /// Turns each photographed sky so that its bright spot stands where the light comes from.
    public static func phase(_ p: SunPeriod, asWeb: Bool = false) -> Double {
        let d = hour(p, asWeb: asWeb).toSun
        return (p == .sunset ? 0.607 : 0.6) - 0.5 + atan2(Double(d.z), Double(d.x)) / (2 * .pi)
    }
}
