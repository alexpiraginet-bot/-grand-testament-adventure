// The days that he lives in Capernaum: the hour, the mornings that he has seen and the oil of his own lamp. They have a record of
// their own beside that of the village, so that a save from before knows nothing of it and still loads.
import Foundation

public final class HomeLife {
    private struct Record: Codable {
        var v = 1
        var day: Int
        var hour: Double
        var oil: Double?
        /// He was told that nobody knows which house it was.
        var told: Bool?
        var isValid: Bool { v == 1 && (1..<100_000).contains(day) && (0..<24).contains(hour) && (0...1).contains(oil ?? 1) }
    }

    /// Nil in a world without the baked village.
    public let house: Dwelling?
    public internal(set) var clock = DayClock()
    /// The light of before: morning, sunset and night, and only a rest leads from one to the next.
    public var isFixed = false
    /// The hours in which a mission wants to be lived. If it is another time, the hours go by until then, and the last of them waits.
    /// Nil gives the day back.
    public var hours: ClosedRange<Double>?
    /// What is left in his lamp, from 0 to 1. It burns through one night, and every morning it is filled.
    public internal(set) var oil = 1.0
    static let burning = 11.0
    public internal(set) var wasTold = false
    /// What lies on the counters of the market, once somebody has looked.
    var goods: StallGoods?
    /// Seconds that the words about the house still stand on the screen.
    var taleLeft = 0.0
    /// What the village showed at the end of the last frame. Something else means that he rested.
    var known = SunPeriod.morning
    /// The last morning that the village has greeted (NewDay.swift).
    var greeted = 1
    var wasFixed = false
    private var store: KeyValueStore?, key = ""

    init(_ house: Dwelling?) { self.house = house }

    /// `period` is that of the village, for a save that has no hour yet.
    func bind(_ save: String, _ store: KeyValueStore?, period: SunPeriod) {
        (self.store, key, known) = (store, "gta.casa.i1." + save, period)
        (clock, oil, wasTold) = (DayClock(hour: DayClock.hour(of: period)), 1, false)
        defer { greeted = clock.day }
        guard let raw = try? store?.getItem(key), raw.utf8.count < 1000, let r = try? JSONDecoder().decode(Record.self, from: Data(raw.utf8)), r.isValid else { return }
        clock = DayClock(day: r.day, hour: r.hour)
        (oil, wasTold) = (r.oil ?? 1, r.told ?? false)
        known = clock.period
    }

    func persist() {
        let r = Record(day: clock.day, hour: (clock.hour * 1000).rounded(.down) / 1000, oil: (oil * 1000).rounded() / 1000, told: wasTold)
        guard let store, let data = try? JSONEncoder().encode(r) else { return }
        try? store.setItem(key, String(decoding: data, as: UTF8.self))
    }

    /// Another hour at once, for photographs and tests.
    public func set(_ hour: Double) { clock = DayClock(day: clock.day, hour: clamp(hour, 0, 23.999)) }
}
