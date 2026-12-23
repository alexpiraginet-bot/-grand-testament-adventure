// The light of every hour: where the sun and the moon stand, their colour, and which of the three photographed skies is in view.
// The late afternoon is exactly that of the reference film, and the colours of sunset and moonlight are those of DayLight.
import Foundation

public enum DayCourse {
    /// Towards the sun, also when it is below the horizon: it rises in the east-north-east, stands high in the south at noon and
    /// goes down in the west-north-west, as in the summer of Galilee.
    public static func sun(_ hour: Double) -> Float3 {
        let t = (hour - 12) / 7, turn = (188 + 190.3 * t - 72.3 * t * t * t).radians
        return ray(turn, 58.4 * sin(.pi * (hour - DayClock.dawn) / 14))
    }

    /// Towards a full moon, which comes up in the east when the sun goes.
    public static func moon(_ hour: Double) -> Float3 {
        let t = (hour < 12 ? hour + 24 : hour) - DayClock.dusk
        return ray((95 + 16.5 * t).radians, 8 + 34 * sin(.pi * clamp(t / 10)))
    }

    /// `turn` clockwise from north, `up` in degrees.
    private static func ray(_ turn: Double, _ up: Double) -> Float3 {
        let c = cos(up.radians)
        return Float3(Float(sin(turn) * c), Float(sin(up.radians)), Float(-cos(turn) * c))
    }

    private struct Key {
        let hour: Double, sun: Float3, power, ambient, environment: Float, zenith, bounce, haze, water, sky: Float3
        init(_ hour: Double, sun: UInt32, _ power: Float, _ ambient: Float, _ environment: Float, zenith: UInt32, bounce: UInt32, haze: UInt32, water: UInt32, sky: Float3) {
            (self.hour, self.power, self.ambient, self.environment, self.sky) = (hour, power, ambient, environment, sky)
            (self.sun, self.zenith, self.bounce) = (linearColor(sun), linearColor(zenith), linearColor(bounce))
            (self.haze, self.water) = (linearColor(haze), linearColor(water))
        }
        init(_ hour: Double, _ d: DayLight) {
            (self.hour, power, ambient, environment, sky) = (hour, d.power, d.ambient, d.environment, d.sky)
            (sun, zenith, bounce, haze, water) = (d.sun, d.zenith, d.bounce, d.haze, d.water)
        }
    }

    private static let keys: [Key] = {
        let moonlit = DayLight(.night)
        return [
            Key(-3.8, moonlit), Key(4.0, moonlit),
            // Blue before the sun.
            Key(4.9, sun: 0xb9c6f2, 1.2, 1.12, 0.40, zenith: 0x9aa9e2, bounce: 0x676a86, haze: 0x56618c, water: 0x4b5c7c, sky: Float3(0, 0.38, 0.62)),
            Key(5.6, sun: 0xffb27e, 3.2, 1.15, 0.50, zenith: 0xc2c6ee, bounce: 0x9a705c, haze: 0xc99c94, water: 0x857f8c, sky: Float3(0.06, 0.94, 0)),
            Key(6.8, sun: 0xffd09a, 4.7, 1.62, 0.78, zenith: 0xd2dbf3, bounce: 0xae8a60, haze: 0xd0bda6, water: 0x758896, sky: Float3(0.78, 0.22, 0)),
            Key(8.4, sun: 0xffdfb4, 5.5, 1.96, 0.96, zenith: 0xd9e2f4, bounce: 0xb8915d, haze: 0xd0c8b8, water: 0x6d8b9f, sky: Float3(1, 0, 0)),
            Key(12, sun: 0xfff0d9, 6.1, 2.15, 1.0, zenith: 0xd8e4f7, bounce: 0xbf9d6c, haze: 0xcdcec6, water: 0x6a8ea5, sky: Float3(1, 0, 0)),
            Key(DayClock.filmed, DayLight(.morning)),
            Key(17.95, DayLight(.sunset)),
            Key(18.7, sun: 0xff935c, 3.0, 0.90, 0.40, zenith: 0xaaa5dc, bounce: 0x85605a, haze: 0xb67c74, water: 0x75687a, sky: Float3(0, 0.88, 0.12)),
            // Blue after it.
            Key(19.3, sun: 0xb9c6f2, 1.2, 1.05, 0.38, zenith: 0x929fdc, bounce: 0x64637f, haze: 0x525a86, water: 0x475372, sky: Float3(0, 0.40, 0.60)),
            Key(20.2, moonlit), Key(28.0, moonlit),
        ]
    }()

    /// Steps in which the light turns. Shadows whose map turned a little in every frame would crawl.
    static let step = 0.25

    public static func light(at hour: Double) -> DayLight {
        let at = keys.lastIndex { $0.hour <= hour } ?? 0, a = keys[at], b = keys[min(at + 1, keys.count - 1)]
        let f = Float(clamp((hour - a.hour) / max(1e-6, b.hour - a.hour)))
        func between(_ x: Float3, _ y: Float3) -> Float3 { x + (y - x) * f }
        var d = DayLight()
        (d.sun, d.zenith, d.bounce) = (between(a.sun, b.sun), between(a.zenith, b.zenith), between(a.bounce, b.bounce))
        (d.haze, d.water, d.sky) = (between(a.haze, b.haze), between(a.water, b.water), between(a.sky, b.sky))
        d.ambient = a.ambient + (b.ambient - a.ambient) * f
        d.environment = a.environment + (b.environment - a.environment) * f
        // One light goes before the other comes, so that no shadow ever jumps.
        let isDay = hour >= 4.93 && hour < 19.07, sun = sun(hour), moon = moon(hour)
        let up = asin(Double(isDay ? sun.y : moon.y)) * 180 / .pi
        let share = isDay ? smoothstep(up, -0.4, 4.5) : hour < 12 ? 1 - smoothstep(hour, 4.2, 4.9) : smoothstep(hour, 19.1, 20.1)
        d.power = (a.power + (b.power - a.power) * f) * Float(share)
        d.direction = stepped(isDay ? sun : moon)
        // By day the skies of the evening wait where they will be needed, and the other way round.
        d.dusk = sun
        d.noon = sun
        d.dawn = hour < 12 ? 1 : 0
        d.moon = moon
        return d
    }

    /// Never lower than seven degrees, where the shadows would leave their map.
    private static func stepped(_ v: Float3) -> Float3 {
        let up = max(7, asin(Double(v.y)) * 180 / .pi), turn = atan2(Double(v.x), Double(-v.z)) * 180 / .pi
        return ray(((turn / step).rounded() * step).radians, (up / step).rounded() * step)
    }
}
