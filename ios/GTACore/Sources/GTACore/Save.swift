// Port of src/save.ts. Same JSON as the web version, so a cloud copy can be merged later.
import Foundation

public let saveVersion = 1
public let saveKey = "gta:save"
let previousSaveKey = "gta:save:prev"

public struct EpisodeProgress: Equatable, Encodable, Sendable {
    public var missionsDone = 0
    public var completions = 0
    public var firstCompletedAt: Double?
    public var lastCompletedAt: Double?
    public init(missionsDone: Int = 0, completions: Int = 0, firstCompletedAt: Double? = nil, lastCompletedAt: Double? = nil) {
        self.missionsDone = missionsDone
        self.completions = completions
        self.firstCompletedAt = firstCompletedAt
        self.lastCompletedAt = lastCompletedAt
    }
    enum Key: String, CodingKey { case missionsDone, completions, firstCompletedAt, lastCompletedAt }
    /// The web reader rejects missing keys, so absent dates are written as null.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(missionsDone, forKey: .missionsDone)
        try c.encode(completions, forKey: .completions)
        try c.encode(firstCompletedAt, forKey: .firstCompletedAt)
        try c.encode(lastCompletedAt, forKey: .lastCompletedAt)
    }
}

public struct SavedPlace: Equatable, Encodable, Sendable {
    public var episode: String
    public var mission: Int
    public var pos: Vec2
    public var heading: Double
    public init(episode: String, mission: Int, pos: Vec2, heading: Double) {
        self.episode = episode
        self.mission = mission
        self.pos = pos
        self.heading = heading
    }
}

public struct Save: Equatable, Encodable, Sendable {
    public var id: String
    /// Milliseconds since 1970, as Date.now().
    public var createdAt: Double
    public var updatedAt: Double
    public var playSeconds = 0.0
    public var episodes: [String: EpisodeProgress] = [:]
    public var current: SavedPlace?

    public init(now: Double, id: String = UUID().uuidString.lowercased()) {
        self.id = id
        createdAt = now
        updatedAt = now
    }

    enum Key: String, CodingKey { case v, id, createdAt, updatedAt, playSeconds, episodes, current }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(saveVersion, forKey: .v)
        try c.encode(id, forKey: .id)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(playSeconds, forKey: .playSeconds)
        try c.encode(episodes, forKey: .episodes)
        try c.encode(current, forKey: .current)
    }

    public func text() throws -> String { String(decoding: try JSONEncoder().encode(self), as: UTF8.self) }

    public func progress(_ episode: String) -> EpisodeProgress { episodes[episode] ?? EpisodeProgress() }

    public func recording(_ episode: String, mission: Int, total: Int, now: Double) -> Save {
        var e = progress(episode)
        e.missionsDone = max(e.missionsDone, mission + 1)
        if mission == total - 1 {
            e.completions += 1
            e.firstCompletedAt = e.firstCompletedAt ?? now
            e.lastCompletedAt = now
        }
        var s = self
        s.episodes[episode] = e
        s.updatedAt = now
        return s
    }

    /// Missions start over; completions and dates stay.
    public func restarting(_ episode: String, now: Double) -> Save {
        var s = self
        var e = progress(episode)
        e.missionsDone = 0
        s.episodes[episode] = e
        s.current = nil
        s.updatedAt = now
        return s
    }

    /// Nothing finished is ever lost. The place comes from the most recently updated copy.
    public static func merge(_ a: Save, _ b: Save) -> Save {
        var out = b.updatedAt > a.updatedAt ? b : a
        out.episodes = a.episodes.merging(b.episodes) { x, y in
            EpisodeProgress(missionsDone: max(x.missionsDone, y.missionsDone),
                            completions: max(x.completions, y.completions),
                            firstCompletedAt: [x.firstCompletedAt, y.firstCompletedAt].compactMap { $0 }.min(),
                            lastCompletedAt: [x.lastCompletedAt, y.lastCompletedAt].compactMap { $0 }.max())
        }
        out.id = a.id
        out.createdAt = min(a.createdAt, b.createdAt)
        out.updatedAt = max(a.updatedAt, b.updatedAt)
        out.playSeconds = max(a.playSeconds, b.playSeconds)
        return out
    }
}

public enum SaveRead: Equatable {
    case empty
    case ok(Save)
    /// Written by a newer build: keep it, do not overwrite.
    case newer(Int)
    case corrupt(String)
}

enum JSONValue: Decodable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    var number: Double? { if case .number(let v) = self, v.isFinite { return v } else { return nil } }
    var string: String? { if case .string(let v) = self { return v } else { return nil } }
    var object: [String: JSONValue]? { if case .object(let v) = self { return v } else { return nil } }
    var isNull: Bool { if case .null = self { return true } else { return false } }
    func integer(atLeast lo: Int = 0) -> Int? {
        guard let v = number, let i = Int(exactly: v), i >= lo else { return nil }
        return i
    }
}

public func parseSave(_ text: String?) -> SaveRead {
    guard let text, !text.isEmpty else { return .empty }
    guard let root = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) else { return .corrupt("not JSON") }
    guard let raw = root.object, let v = raw["v"]?.integer(atLeast: 1) else { return .corrupt("no version") }
    if v > saveVersion { return .newer(v) }
    guard let id = raw["id"]?.string, !id.isEmpty else { return .corrupt("id") }
    guard let created = raw["createdAt"]?.number, let updated = raw["updatedAt"]?.number,
          let played = raw["playSeconds"]?.number, played >= 0 else { return .corrupt("times") }
    guard let episodes = raw["episodes"]?.object else { return .corrupt("episodes") }

    var save = Save(now: created, id: id)
    save.updatedAt = updated
    save.playSeconds = played
    for (k, value) in episodes {
        guard let e = value.object, let done = e["missionsDone"]?.integer(), let times = e["completions"]?.integer(),
              let first = e["firstCompletedAt"], let last = e["lastCompletedAt"],
              first.isNull || first.number != nil, last.isNull || last.number != nil else { return .corrupt("episode \(k)") }
        save.episodes[k] = EpisodeProgress(missionsDone: done, completions: times,
                                           firstCompletedAt: first.number, lastCompletedAt: last.number)
    }
    guard let current = raw["current"] else { return .corrupt("current") }
    if !current.isNull {
        guard let c = current.object, let episode = c["episode"]?.string, let mission = c["mission"]?.integer(),
              let heading = c["heading"]?.number, let pos = c["pos"]?.object,
              let x = pos["x"]?.number, let z = pos["z"]?.number else { return .corrupt("current") }
        save.current = SavedPlace(episode: episode, mission: mission, pos: Vec2(x: x, z: z), heading: heading)
    }
    return .ok(save)
}

/// Where the text lives. The app uses UserDefaults; tests use memory.
public protocol KeyValueStore: AnyObject {
    func getItem(_ key: String) throws -> String?
    func setItem(_ key: String, _ value: String) throws
    func removeItem(_ key: String) throws
}

public final class LocalSaveStore {
    public enum Status { case ok, unavailable, newer }
    public private(set) var status = Status.ok
    private let kv: KeyValueStore?
    private var preservedText: String?
    /// What lies in the storage could not even be read, so nothing is written over it.
    private var isUnread = false

    public init(_ kv: KeyValueStore?) {
        self.kv = kv
        if kv == nil { status = .unavailable }
    }

    /// A corrupt save is kept aside under another key, never deleted.
    public func load(now: Double) -> Save {
        guard let kv else { return Save(now: now) }
        let text: String?
        do { text = try kv.getItem(saveKey) } catch { (status, isUnread) = (.unavailable, true); return Save(now: now) }
        switch parseSave(text) {
        case .ok(let s): return s
        case .newer: status = .newer
        case .empty: break
        case .corrupt:
            do {
                try kv.setItem("\(saveKey):corrupt:\(Int(now))", text ?? "")
                preservedText = text
            } catch { /* nothing more to do */ }
            if let previous = try? kv.getItem(previousSaveKey), case .ok(let s) = parseSave(previous) { return s }
        }
        return Save(now: now)
    }

    /// Never overwrites a newer schema, another profile or an unpreserved damaged save.
    public func ensureProfile(_ s: Save) -> Bool {
        guard let kv, status == .ok else { return false }
        do {
            let raw = try kv.getItem(saveKey)
            switch parseSave(raw) {
            case .ok(let stored): return stored.id == s.id
            case .newer: status = .newer; return false
            case .corrupt where preservedText != raw:
                try kv.setItem("\(saveKey):corrupt:\(Int(Date().timeIntervalSince1970 * 1000))", raw ?? "")
            default: break
            }
            return write(s)
        } catch { status = .unavailable; return false }
    }

    /// Keeps the last good copy aside. A write that failed may be tried again.
    @discardableResult
    public func write(_ s: Save) -> Bool {
        guard let kv, status != .newer, !isUnread else { return false }
        do {
            if let old = try kv.getItem(saveKey), case .ok = parseSave(old) { try kv.setItem(previousSaveKey, old) }
            try kv.setItem(saveKey, try s.text())
            status = .ok
            return true
        } catch { status = .unavailable; return false }
    }
}
