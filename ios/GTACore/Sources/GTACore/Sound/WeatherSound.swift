// Wind, rain and thunder. They are computed, as the sounds of the yard: a hum and a hiss that turn round without a seam, whose level
// follows the same air that moves the trees and the lake.
import Foundation

public enum WeatherTone: CaseIterable, Sendable {
    case wind, rain, roof, thunder

    static let rate = 24000.0

    /// Loops end where they begin. The thunder is heard once.
    public var samples: SoundSamples {
        var random = SeededRandom(self == .wind ? 7 : self == .rain ? 19 : self == .roof ? 23 : 31)
        let rate = Self.rate, tau = 2 * Double.pi
        func noise() -> Double { random.next() * 2 - 1 }
        let seconds: Double = self == .thunder ? 7 : 9, lap: Double = self == .thunder ? 0 : 1.2
        let count = Int(seconds * rate), over = Int(lap * rate)
        var out = [Double](repeating: 0, count: count + over)
        var a = 0.0, b = 0.0, c = 0.0, d = 0.0, drop = 0.0, ring = 0.0, turn = 0.0
        for n in out.indices {
            let t = Double(n) / rate, w = noise()
            switch self {
            case .wind:
                // A band that wanders between 160 and 520 hertz, over a deep breath.
                let wander: Double = 0.5 + 0.3 * sin(tau * t * 2 / seconds) + 0.2 * sin(tau * t * 5 / seconds + 1.1)
                let k: Double = 1 - exp(-tau * (160 + 360 * wander) / rate)
                a += k * (w - a); b += k * (a - b); c += 0.012 * (b - c); d += 0.02 * (w - d)
                out[n] = (b - c) * (0.6 + 0.7 * wander) + 0.35 * (d - c)
            case .rain:
                // Many drops far away, and now and then one close by.
                a += 0.62 * (w - a); b += 0.09 * (a - b)
                if random.next() < 60 / rate { drop = 0.25 + 0.75 * random.next(); turn = 0; ring = 900 + 1900 * random.next() }
                drop *= 0.9935
                turn += tau * ring / rate
                out[n] = 0.5 * (a - b) + 0.16 * drop * drop * sin(turn)
            case .roof:
                // The same rain heard through a roof of earth and reeds.
                a += 0.13 * (w - a); b += 0.02 * (a - b)
                if random.next() < 34 / rate { drop = 0.3 + 0.7 * random.next(); turn = 0; ring = 150 + 190 * random.next() }
                drop *= 0.9968
                turn += tau * ring / rate
                out[n] = 0.9 * (a - b) + 0.2 * drop * drop * sin(turn)
            case .thunder:
                // It rolls: several waves of a deep noise, each one later and softer.
                a += 0.022 * (w - a); b += 0.016 * (a - b); c += 0.0012 * (b - c)
                var level = 0.0
                for (at, power, long) in [(0.05, 1.0, 0.8), (0.9, 0.62, 0.9), (1.9, 0.72, 1.2), (3.3, 0.34, 1.5)] where t > at {
                    let s = t - at
                    level += power * min(1, s / 0.12) * exp(-s / long)
                }
                out[n] = (b - c) * level * min(1, (seconds - t) / 1.2)
            }
        }
        // The tail goes over the beginning with equal power, since both are noise.
        for i in 0..<over {
            let k = Double(i) / Double(over)
            out[i] = out[i] * sin(k * .pi / 2) + out[count + i] * cos(k * .pi / 2)
        }
        out.removeLast(over)
        let peak = out.reduce(0) { max($0, abs($1)) }
        return SoundSamples(out.map { Float($0 / peak * 0.8) }, rate: rate)
    }
}

/// The level of each loop, and the thunder when it arrives.
public final class WeatherSound {
    public struct Level: Equatable, Sendable { public let tone: WeatherTone, gain, rate: Double }

    /// The thunder that is still on its way.
    private var coming: Double?

    /// Indoors the wind stays outside and the rain falls on the roof.
    public static func levels(_ air: Air, at p: Vec2, indoors: Bool) -> [Level] {
        let blow = air.wind * air.gust(at: p), wind = 0.34 * pow(clamp((blow - 1.5) / 15), 1.25)
        return [Level(tone: .wind, gain: wind * (indoors ? 0.3 : 1), rate: 0.82 + 0.3 * clamp(blow / 16)),
                Level(tone: .rain, gain: 0.3 * pow(air.rain, 0.7) * (indoors ? 0.16 : 1), rate: 1),
                Level(tone: .roof, gain: indoors ? 0.34 * pow(air.rain, 0.7) : 0, rate: 1)]
    }

    /// The power of a thunder that is heard in this frame.
    public func struck(_ climate: Climate) -> Double? {
        if let t = climate.thunder { coming = t.power; return nil }
        // The sky has let it go: now it arrives. A new game under a fair sky does not hear the old one.
        defer { coming = nil }
        return climate.air.rain > 0 ? coming : nil
    }
}
