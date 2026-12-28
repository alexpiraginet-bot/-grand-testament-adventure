// The last place on foot in the free exploration of a map: port of src/visit-checkpoint.ts. Each map and each save has its own.
import Foundation

public struct VisitPoint: Equatable, Sendable {
    public var pos: Vec2
    public var heading, yaw, pitch: Double
    /// The place marked on the map.
    public var mark: MapPin?
    /// The pier where his boat lies.
    public var port: String?
    public init(pos: Vec2, heading: Double, yaw: Double, pitch: Double, mark: MapPin? = nil, port: String? = nil) {
        (self.pos, self.heading, self.yaw, self.pitch, self.mark, self.port) = (pos, heading, yaw, pitch, mark, port)
    }
}

public final class VisitCheckpoint {
    private struct Record: Encodable {
        struct Mark: Encodable { let x, z: Double, label: String }
        let v = 1, pos: Vec2, heading, yaw, pitch: Double, port: String?, mark: Mark?
    }

    private let extent, limit: Double
    private var store: KeyValueStore?
    private var key = "", written = ""
    public private(set) var current: VisitPoint?

    /// `extent` is the side of the map (`Terrain.extent`), `margin` the strip at its edge where nobody walks. An endless world has no strip, only its last number.
    public init(extent: Double, margin: Double, isEndless: Bool = false) {
        self.extent = extent
        limit = isEndless ? Terrain.farthest : extent / 2 - margin
    }

    private func within(_ p: Vec2) -> Bool { p.isFinite && max(abs(p.x), abs(p.z)) <= limit }

    private func clean(_ p: VisitPoint) -> VisitPoint? {
        guard within(p.pos), p.heading.isFinite, p.yaw.isFinite, p.pitch.isFinite else { return nil }
        var q = p
        let turn = 2 * Double.pi
        q.heading = p.heading.truncatingRemainder(dividingBy: turn)
        q.yaw = p.yaw.truncatingRemainder(dividingBy: turn)
        q.pitch = max(-0.4, min(1.12, p.pitch))
        q.port = PortSite.all.first { $0.id == p.port && within($0.at) }?.id
        q.mark = p.mark.flatMap { m in
            let bad = m.label.unicodeScalars.contains { $0 == "<" || $0 == ">" || $0.value < 32 || $0.value == 127 }
            return within(m.at) && m.label.utf16.count <= 120 && !m.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !bad ? m : nil
        }
        return q
    }

    public func bind(_ save: String, _ store: KeyValueStore?) {
        self.store = store
        key = "gta.visit.\(Int(extent))." + save
        (current, written) = (nil, "")
        guard let raw = try? store?.getItem(key), !raw.isEmpty, raw.utf16.count <= 2048,
              let data = try? JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8)).object else { return }
        guard let v = data["v"]?.number, v == 1 else {
            // Of a newer version: play without writing over it.
            if let v = data["v"]?.number, v > 1 { self.store = nil }
            return
        }
        guard let pos = Self.point(data["pos"]), let heading = data["heading"]?.number, let yaw = data["yaw"]?.number, let pitch = data["pitch"]?.number else { return }
        var mark: MapPin?
        if let at = Self.point(data["mark"]), let label = data["mark"]?.object?["label"]?.string { mark = MapPin(at: at, label: label) }
        current = clean(VisitPoint(pos: pos, heading: heading, yaw: yaw, pitch: pitch, mark: mark, port: data["port"]?.string))
        if current != nil { written = raw }
    }

    private static func point(_ v: JSONValue?) -> Vec2? {
        guard let p = v?.object, let x = p["x"]?.number, let z = p["z"]?.number else { return nil }
        return Vec2(x, z)
    }

    /// True when the place is kept. While he sails nothing is written: the crossing is not finished.
    @discardableResult
    public func save(_ p: VisitPoint, aboard: Bool) -> Bool {
        guard !aboard, let safe = clean(p) else { return false }
        current = safe
        guard let store else { return false }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let mark = safe.mark.map { Record.Mark(x: $0.at.x, z: $0.at.z, label: $0.label) }
        let record = Record(pos: safe.pos, heading: safe.heading, yaw: safe.yaw, pitch: safe.pitch, port: safe.port, mark: mark)
        guard let raw = (try? encoder.encode(record)).map({ String(decoding: $0, as: UTF8.self) }) else { return false }
        if raw == written { return true }
        do { try store.setItem(key, raw) } catch { return false }
        written = raw
        return true
    }

    /// A pushed jar or a closed door may stand on the place now: looks around it, on the same side of the walls.
    public func resolve(valid: (Vec2) -> Bool, clear: (Vec2, Vec2) -> Bool) -> VisitPoint? {
        guard var c = current else { return nil }
        if valid(c.pos) { return c }
        let from = c.pos
        for step in 1...10 {
            for i in 0..<16 {
                let angle = 2 * Double.pi * Double(i) / 16, r = Double(step) * 0.24
                c.pos = Vec2(from.x + cos(angle) * r, from.z + sin(angle) * r)
                if within(c.pos) && valid(c.pos) && clear(from, c.pos) { return c }
            }
        }
        return nil
    }
}
