// Birds, the lake and the animals, each at its place: port of src/fauna-audio.ts.
import Foundation

public enum NatureKind: String, CaseIterable, Sendable {
    case chicken, donkey, sheep, goat, birds, lake
    var cooldown: Double {
        switch self {
        case .chicken: return 14
        case .donkey: return 55
        case .sheep: return 32
        case .goat: return 34
        case .birds: return 36
        case .lake: return 3
        }
    }
}

struct NatureClip: Sendable {
    let kind: NatureKind
    let gain, radius: Double
    /// Least time between two starts of the same recording.
    var interval: Double?
    /// Start and length in seconds of each call.
    var takes: [[Double]] = []
}

public struct NatureEmitter: Sendable {
    public let id: String
    public let kind: NatureKind
    public var x, y, z: Double
    public var radius: Double?
    /// A mouth that is busy does not call.
    public var eating = false
    public init(id: String, kind: NatureKind, x: Double, y: Double, z: Double, radius: Double? = nil, eating: Bool = false) {
        self.id = id; self.kind = kind; self.x = x; self.y = y; self.z = z; self.radius = radius; self.eating = eating
    }
}

/// Seconds until the next call. It depends only on who calls and on how many times it has.
func natureDelay(_ id: String, _ kind: NatureKind, _ event: Int) -> Double {
    var hash: UInt32 = 2166136261
    for c in "\(id):\(kind.rawValue):\(event)".utf16 { hash = (hash ^ UInt32(c)) &* 16777619 }
    let random = Double(hash) / 4294967296
    return event == 0 ? 2 + random * 5 : kind.cooldown * (0.8 + random * 0.7)
}

public final class NatureSound {
    public enum Event: Equatable, Sendable {
        case start(id: String, kind: NatureKind, offset: Double, duration: Double, gain: Double, pan: Double)
        case move(id: String, gain: Double, pan: Double)
        case stop(id: String)
    }
    private struct Schedule { var due: Double; var event = 0; var lastSeen: Double }
    private struct Voice { let id: String; let clip: NatureClip; let until: Double }

    private var time = 0.0
    private var voices: [Voice] = []
    private var schedules: [String: Schedule] = [:]
    private var lastStart: [NatureKind: Double] = [:]

    public init() {}

    public func stop() { voices.removeAll() }

    /// `lengths` has the seconds of the recordings that are ready.
    public func update(_ dt: Double, ear: Point3, yaw: Double, _ emitters: [NatureEmitter], lengths: [NatureKind: Double]) -> [Event] {
        guard dt > 0, dt.isFinite else { return [] }
        time += min(dt, 0.25)
        var events: [Event] = []
        let byId = Dictionary(emitters.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        voices.removeAll { v in
            guard let e = byId[v.id], time < v.until, level(e, v.clip, ear) > 0.00001 else {
                events.append(.stop(id: v.id))
                return true
            }
            events.append(.move(id: v.id, gain: level(e, v.clip, ear), pan: pan(e, ear, yaw)))
            return false
        }
        for id in byId.keys { schedules[id]?.lastSeen = time }
        if schedules.count > 256 { schedules = schedules.filter { time - $0.value.lastSeen < 120 } }
        let away: [(e: NatureEmitter, d: Double)] = emitters.map { e in (e: e, d: hypot(e.x - ear.x, e.z - ear.z)) }
        let near = away.sorted { a, b in a.d == b.d ? a.e.id < b.e.id : a.d < b.d }
        for (e, _) in near {
            guard let clip = SoundTables.nature.first(where: { $0.kind == e.kind }) else { continue }
            var s = schedules[e.id] ?? Schedule(due: time + natureDelay(e.id, e.kind, 0), lastSeen: time)
            defer { schedules[e.id] = s }
            if e.eating || s.due > time || voices.count >= 3 { continue }
            if let interval = clip.interval, time - (lastStart[e.kind] ?? -.infinity) < interval { continue }
            let gain = level(e, clip, ear)
            if gain <= 0.00001 || voices.contains(where: { $0.id == e.id || (clip.interval != nil && $0.clip.kind == e.kind) }) { continue }
            guard let length = lengths[e.kind] else { continue }
            var offset = 0.0, duration = length
            if !clip.takes.isEmpty {
                let t = clip.takes[s.event % clip.takes.count]
                if t[0] >= 0 && t[0] < length && t[1] > 0 { offset = t[0]; duration = min(length - t[0], t[1]) }
            }
            voices.append(Voice(id: e.id, clip: clip, until: time + duration))
            events.append(.start(id: e.id, kind: e.kind, offset: offset, duration: duration, gain: gain, pan: pan(e, ear, yaw)))
            lastStart[e.kind] = time
            s.event += 1
            s.due = time + duration + natureDelay(e.id, e.kind, s.event)
        }
        return events
    }

    private func level(_ e: NatureEmitter, _ clip: NatureClip, _ ear: Point3) -> Double {
        let radius = e.radius ?? clip.radius, dx = e.x - ear.x, dy = e.y - ear.y, dz = e.z - ear.z
        let near = 1 - clamp((dx * dx + dy * dy + dz * dz).squareRoot() / radius, 0, 1)
        return clamp(clip.gain, 0, 0.25) * (e.eating ? 0.055 : 1) * near * near
    }
    /// The angle around the head, as the equal power panner of the browser folds it.
    private func pan(_ e: NatureEmitter, _ ear: Point3, _ yaw: Double) -> Double {
        let x = e.x - ear.x, z = e.z - ear.z
        if hypot(x, z) < 1e-6 { return 0 }
        var a = atan2(x, -z) - yaw
        a = atan2(sin(a), cos(a))
        if a > .pi / 2 { a = .pi - a } else if a < -.pi / 2 { a = -.pi - a }
        return a / (.pi / 2)
    }
}
