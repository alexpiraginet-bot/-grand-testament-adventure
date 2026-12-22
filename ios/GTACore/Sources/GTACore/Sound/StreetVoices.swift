// One voice of the street at a time: port of src/street-voice.ts. The lines are "Narrativa do jogo", never quotations.
import Foundation

public final class StreetVoices {
    public enum Event: Equatable, Sendable {
        case start(offset: Double, duration: Double, gain: Double, pan: Double)
        case move(gain: Double, pan: Double)
        case fade
    }
    private struct Line {
        let key: String
        /// Nil is the hero.
        let who: Int?
        let priority: Int
        let due, until, offset, duration, level: Double
    }
    private var now = 0.0
    private var waiting: [Line] = []
    private var live: (line: Line, end: Double, fading: Bool)?

    public init() {}

    public var speaking: Bool { live.map { !$0.fading && now < $0.end } ?? false }
    /// The line being heard, for tests.
    public var current: String? { speaking ? live?.line.key : nil }

    public func clear() { waiting.removeAll(); live = nil }

    @discardableResult
    public func say(_ key: String, _ who: Int?, priority: Int = 0, after: Double = 0, ttl: Double = 0.85) -> Bool {
        guard let clip = SoundTables.voices[key] else { return false }
        let due = now + after, until = due + ttl, current = speaking ? live?.line : nil, first = waiting.first
        if let current, current.priority > priority { return false }
        if let first, first.priority > priority { return false }
        let duplicate: (Line) -> Bool = { $0.key == key && $0.who == who && $0.priority == priority }
        if current.map(duplicate) == true || waiting.contains(where: duplicate) { return false }
        let keeps = current == nil && first.map { $0.priority == priority && $0.due < due } == true
        waiting = keeps ? [first!] : []
        waiting.append(Line(key: key, who: who, priority: priority, due: due, until: until, offset: clip[0], duration: clip[1], level: min(1, clip[2])))
        return true
    }

    /// `place` answers where somebody is now; nil when they are gone.
    public func update(_ dt: Double, ear: Vec2, yaw: Double, place: (Int?) -> Vec2?) -> [Event] {
        guard dt > 0, dt.isFinite else { return [] }
        now += dt
        var events: [Event] = []
        if let v = live, now >= v.end { live = nil }
        if let v = live, !v.fading {
            if let m = mix(v.line, ear, yaw, place) { events.append(.move(gain: m.gain, pan: m.pan)) } else { fade(&events) }
        }
        while let first = waiting.first, now > first.until { waiting.removeFirst() }
        guard let next = waiting.first, next.due <= now else { return events }
        guard let m = mix(next, ear, yaw, place) else { waiting.removeFirst(); return events }
        if let v = live {
            if next.priority > v.line.priority && v.end - now > 0.18 { fade(&events) }
            return events
        }
        waiting.removeFirst()
        live = (next, now + next.duration, false)
        events.append(.start(offset: next.offset, duration: next.duration, gain: m.gain, pan: m.pan))
        return events
    }

    private func fade(_ events: inout [Event]) {
        guard let v = live, !v.fading else { return }
        live = (v.line, min(v.end, now + 0.036), true)
        events.append(.fade)
    }

    private func mix(_ line: Line, _ ear: Vec2, _ yaw: Double, _ place: (Int?) -> Vec2?) -> (gain: Double, pan: Double)? {
        guard let p = place(line.who) else { return nil }
        let x = p.x - ear.x, z = p.z - ear.z, d = hypot(x, z)
        if !(d < 12) { return nil }
        let far = clamp((d - 6) / 6, 0, 1), body = hypot(1, max(0, d - 1.4) * 0.36)
        return (line.level * (1 - far * far * (3 - 2 * far)) / body, clamp((x * cos(yaw) + z * sin(yaw)) / max(1, d), -0.84, 0.84))
    }
}
