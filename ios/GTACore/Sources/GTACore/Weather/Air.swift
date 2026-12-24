// The air of a moment. One value moves the trees, the cloth, the lake, the loose things and the sound, so that they agree.
import Foundation

public struct Air: Equatable, Sendable {
    /// Metres per second at the height of a person, without the gusts.
    public var wind = Air.breeze
    /// From a clear sky, 0, to a covered one, 1.
    public var cloud = 0.0
    /// From dry air, 0, to a downpour, 1.
    public var rain = 0.0
    /// How wet the ground is. It dries slowly.
    public var wet = 0.0
    /// Light of a distant flash inside the clouds.
    public var flash = 0.0
    /// Seconds as the wind counts them. In a gale they pass faster, so that what sways never jumps when the weather turns.
    public var clock = 0.0
    /// How much higher the waves are than the wind alone makes them: a scene on the open lake raises them, or lays them down.
    public var swell = 1.0

    public init() {}

    /// The wind for which every loop and every shader was made.
    public static let breeze = 3.5
    /// Where it blows to: it comes over the hills from the sea, as on most afternoons there, and goes down to the lake.
    public static let heading = Vec2(0.894427191, 0.447213595)

    /// How far plants and cloth bend, 1 in the breeze. They give way less and less.
    public var sway: Double { min(2.8, pow(max(0, wind) / Self.breeze, 0.72)) }
    /// Height of the waves of the lake, 1 in the breeze.
    public var chop: Double { clamp(wind / Self.breeze, 0.35, 4.2) * swell }
    /// What the sails get of it, 1 in the breeze. In a gale they are reefed.
    var onSails: Double { min(1.4, sqrt(max(0.7, wind / Self.breeze))) }
    /// How fast the clock of the wind runs.
    var pace: Double { clamp(0.55 + 0.45 * wind / Self.breeze, 0.6, 1.9) }

    /// Gusts are waves that cross the country with the wind. Between 0.64 and 1.36.
    public func gust(at p: Vec2) -> Double {
        let far = p.x * 0.27 + p.z * 0.31
        return 1 + 0.18 * sin(far * 0.2 - clock * 0.41) + 0.12 * sin(far * 0.5 - clock * 0.97 + 1.3) + 0.06 * sin(far - clock * 1.34)
    }

    /// What reaches the robes of who stands among the houses: it comes and goes.
    func onCloth(_ t: Double, _ p: Vec2) -> Point3 {
        let k = 0.55 + 0.35 * sin(t * 0.71 + p.x * 0.05) + 0.2 * sin(t * 1.93 + p.z * 0.07), speed = 1.055 * k * wind / Self.breeze
        return Point3(x: speed * Self.heading.x, y: 0, z: speed * Self.heading.z)
    }

    /// Velocity of the air at a place, at this height over the ground. Near the ground it is slower.
    public func velocity(at p: Vec2, height: Double = 2) -> Vec2 {
        let speed = wind * gust(at: p) * (0.5 + 0.25 * clamp(height, 0, 2)), veer = 0.2 * sin(clock * 0.23 + p.x * 0.031) + 0.09 * sin(clock * 0.71 + p.z * 0.05)
        let c = cos(veer), s = sin(veer), h = Self.heading
        return Vec2(speed * (h.x * c - h.z * s), speed * (h.z * c + h.x * s))
    }
}
