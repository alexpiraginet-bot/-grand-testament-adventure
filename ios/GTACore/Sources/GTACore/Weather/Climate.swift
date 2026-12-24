// The weather of the lake in spring: long fair hours, wind in the afternoon, and now and then a squall that falls from the hills.
import Foundation

public enum Weather: String, CaseIterable, Sendable {
    case fair, windy, overcast, rain, squall

    public var label: String {
        switch self {
        case .fair: return "Tempo bom"
        case .windy: return "Vento"
        case .overcast: return "Nublado"
        case .rain: return "Chuva"
        case .squall: return "Temporal"
        }
    }

    struct Sky { let wind, cloud, rain: Double }
    var sky: Sky {
        switch self {
        case .fair: return Sky(wind: Air.breeze, cloud: 0, rain: 0)
        case .windy: return Sky(wind: 8.5, cloud: 0.22, rain: 0)
        case .overcast: return Sky(wind: 5, cloud: 0.86, rain: 0)
        case .rain: return Sky(wind: 6, cloud: 1, rain: 0.55)
        case .squall: return Sky(wind: 14, cloud: 1, rain: 1)
        }
    }

    /// Seconds that it lasts, least and most.
    var length: (Double, Double) {
        switch self {
        case .fair: return (260, 430)
        case .windy: return (120, 210)
        case .overcast: return (70, 130)
        case .rain: return (100, 170)
        case .squall: return (70, 115)
        }
    }

    /// What can follow, with its share.
    var next: [(Weather, Double)] {
        switch self {
        case .fair: return [(.windy, 0.6), (.overcast, 0.4)]
        case .windy: return [(.fair, 0.55), (.overcast, 0.25), (.squall, 0.2)]
        case .overcast: return [(.rain, 0.55), (.fair, 0.3), (.windy, 0.15)]
        case .rain: return [(.overcast, 0.3), (.squall, 0.25), (.fair, 0.45)]
        case .squall: return [(.rain, 0.45), (.fair, 0.55)]
        }
    }
}

public struct Climate {
    public private(set) var air = Air()
    public private(set) var weather = Weather.fair
    /// Chosen by the player: it stays until he lets it go.
    public var held: Weather? { didSet { if let held { weather = held } else { left = 60 } } }
    /// Waves of a scene, 1 as the wind makes them.
    public var swell: Double { get { air.swell } set { air.swell = newValue } }
    /// Thunder that is on its way: seconds until it is heard, and how near it was, from 0 to 1.
    public private(set) var thunder: (delay: Double, power: Double)?

    private var left: Double, toFlash = 9.0, random: SeededRandom

    /// The first minutes are always fair.
    public init(seed: UInt32 = 41, first: Double = 300) {
        random = SeededRandom(seed)
        left = first
    }

    private static func near(_ a: Double, _ b: Double, _ seconds: Double, _ dt: Double) -> Double { b + (a - b) * exp(-dt / seconds) }

    /// `mayTurn` is false while somebody speaks or a scene goes on: what there is stays.
    public mutating func update(_ dt: Double, mayTurn: Bool = true) {
        guard dt > 0, dt.isFinite else { return }
        if held == nil {
            left -= dt
            if left <= 0 && mayTurn { turn() }
        }
        let goal = weather.sky
        air.wind = Self.near(air.wind, goal.wind, goal.wind > air.wind ? 9 : 14, dt)
        // No rain falls from an open sky: the clouds close before it and part after it.
        air.cloud = Self.near(air.cloud, air.rain > 0.04 ? max(goal.cloud, 0.9) : goal.cloud, 13, dt)
        air.rain = Self.near(air.rain, goal.rain * smoothstep(air.cloud, 0.62, 0.95), 6, dt)
        if air.rain < 0.002 && goal.rain == 0 { air.rain = 0 }
        if air.cloud < 0.002 && goal.cloud == 0 { air.cloud = 0 }
        if abs(air.wind - goal.wind) < 0.002 { air.wind = goal.wind }
        air.wet = clamp(air.wet + (air.rain > 0.03 ? air.rain / 24 : -(1.2 - air.cloud) / 170) * dt)
        air.clock += dt * air.pace
        strike(dt)
    }

    /// The weather at once, as if it had been like this for a while.
    public mutating func jump(to w: Weather) {
        weather = w
        (air.wind, air.cloud, air.rain) = (w.sky.wind, w.sky.cloud, w.sky.rain)
        air.wet = w.sky.rain > 0 ? 1 : 0
        left = w.length.1
    }

    /// It will change within these seconds.
    mutating func hasten(_ seconds: Double) { left = min(left, seconds) }

    private mutating func turn() {
        var share = random.next()
        let list = weather.next
        weather = list.first { share -= $0.1; return share < 0 }?.0 ?? list[0].0
        left = mix(weather.length.0, weather.length.1, random.next())
    }

    /// A single soft light inside the clouds, never two together, and its thunder at the speed of sound.
    private mutating func strike(_ dt: Double) {
        air.flash = air.flash < 0.004 ? 0 : air.flash * exp(-dt * 4.2)
        if let t = thunder { thunder = t.delay > dt ? (t.delay - dt, t.power) : nil }
        guard weather == .squall, air.rain > 0.5 else { toFlash = max(toFlash, 6); return }
        toFlash -= dt
        if toFlash > 0 { return }
        toFlash = mix(16, 38, random.next())
        let power = random.next()
        air.flash = 0.45 + 0.4 * power
        thunder = (mix(6, 1.4, power), power)
    }
}
