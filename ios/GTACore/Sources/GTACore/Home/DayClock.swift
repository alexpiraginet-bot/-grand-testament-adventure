// The hour of the village. A day passes while he plays: slowly while there is light, faster in the dark. Resting and sleeping
// let it run, and a mission can hold it.
import Foundation

public struct DayClock: Equatable, Sendable {
    /// When a new day begins, when the sun goes down, and when he gets up after a night.
    public static let dawn = 5.0, dusk = 19.0, rising = 5.7, lampless = 6.6
    /// The last hour before the sky turns blue.
    static let dark = 4.0
    /// The hour of the reference film. A passage that names no hour is lived at latest in this light.
    public static let filmed = 16.12
    /// Where a village without a clock begins, and where a rest leads to.
    static func hour(of p: SunPeriod) -> Double { p == .morning ? 7.5 : p == .sunset ? 17.9 : 21 }
    /// Seconds of play in one hour of the day and of the night.
    public static let slow = 90.0, quick = 45.0

    /// Hours since the first midnight.
    private var total: Double
    private var rush: (from: Double, to: Double, seconds: Double, age: Double)?

    public init(day: Int = 1, hour: Double = 7.5) { total = Self.total(day, hour) }

    private static func total(_ day: Int, _ hour: Double) -> Double { Double(day - 1) * 24 + hour + (hour < dawn ? 24 : 0) }

    /// From 0 to 24.
    public var hour: Double { total.truncatingRemainder(dividingBy: 24) }
    /// Mornings that he has seen here, from 1.
    public var day: Int { Int(((total - Self.dawn) / 24).rounded(.down)) + 1 }
    /// Somebody rests and the hours fly.
    public var isRunning: Bool { rush != nil }
    /// How much of the way of the running hours is behind, from 0 to 1.
    public var progress: Double { rush.map { clamp($0.age / $0.seconds) } ?? 1 }

    public static func == (a: DayClock, b: DayClock) -> Bool { a.total == b.total && a.isRunning == b.isRunning }

    /// What the houses, the stalls and the people go by.
    public var period: SunPeriod { Self.period(hour) }
    public static func period(_ hour: Double) -> SunPeriod { hour < 4.8 || hour >= 19.2 ? .night : hour < 17.2 ? .morning : .sunset }
    /// The light is that of this time of day, and not already on its way to the next: a scene of the morning is not lived at five in the afternoon.
    static func suits(_ hour: Double, _ p: SunPeriod) -> Bool { p == .morning ? hour >= 6.8 && hour < 16.4 : p == .sunset ? hour >= 17.2 && hour < 19 : hour >= 19.7 || hour < 4.4 }

    public var label: String {
        switch hour {
        case ..<4.8: return "Madrugada"
        case ..<6.8: return "Amanhecer"
        case ..<11.5: return "Manhã"
        case ..<13: return "Meio-dia"
        case ..<17.2: return "Tarde"
        case ..<19.2: return "Entardecer"
        default: return "Noite"
        }
    }

    /// The hours up to the next time that it is `hour` pass in `seconds`, without a jerk at either end.
    public mutating func run(to hour: Double, in seconds: Double) {
        let ahead = (hour - self.hour + 24).truncatingRemainder(dividingBy: 24)
        rush = (total, total + ahead, max(0.1, seconds), 0)
    }

    /// Time stops running and stays where it is.
    public mutating func stop() { rush = nil }

    /// At once at the next time that it is `hour`.
    mutating func skip(to hour: Double) { (total, rush) = (total + (hour - self.hour + 24).truncatingRemainder(dividingBy: 24), nil) }

    func hours(since old: DayClock) -> Double { total - old.total }

    /// `hold`: the hours in which a mission wants to be lived. Inside them time goes on as far as their end and waits there.
    public mutating func tick(_ dt: Double, hold: ClosedRange<Double>? = nil) {
        guard dt > 0, dt.isFinite else { return }
        if var r = rush {
            r.age += dt
            let t = clamp(r.age / r.seconds)
            total = r.from + (r.to - r.from) * t * t * (3 - 2 * t)
            rush = t < 1 ? r : nil
            return
        }
        let now = hour, isDay = now >= Self.dawn && now < Self.dusk, step = min(dt, 60) / (isDay ? Self.slow : Self.quick)
        if let hold, hold.contains(now) { total += min(step, hold.upperBound - now) } else { total += step }
    }
}
