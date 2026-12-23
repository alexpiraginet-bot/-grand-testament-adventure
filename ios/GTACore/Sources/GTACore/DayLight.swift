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

    public private(set) var direction, sun, zenith, bounce, haze: Float3
    /// Tint of the lake at the horizon, which the foam takes too.
    public private(set) var water: Float3
    public private(set) var power, ambient, environment: Float
    /// How much of the morning, sunset and night skies is in view.
    public private(set) var sky: Float3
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
        power += (h.power - power) * f
        ambient += (h.ambient - ambient) * f
        environment += (h.environment - environment) * f
    }

    /// Turns each photographed sky so that its bright spot stands where the light comes from.
    public static func phase(_ p: SunPeriod, asWeb: Bool = false) -> Double {
        let d = hour(p, asWeb: asWeb).toSun
        return (p == .sunset ? 0.607 : 0.6) - 0.5 + atan2(Double(d.z), Double(d.x)) / (2 * .pi)
    }
}
