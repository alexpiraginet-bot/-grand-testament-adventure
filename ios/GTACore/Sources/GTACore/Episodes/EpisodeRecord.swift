// What is kept of the missions beside the save: those that he left in the middle, how far each of them is, and what the people of the streets remember.
// That a mission was lived to the end is also in the save itself, as in the web version.
import Foundation

/// How far he is in a mission. Everything that the scene shows follows from this alone, so that it can begin again in the middle.
public struct EpisodeState: Codable, Equatable, Sendable {
    public let id: String
    public internal(set) var step = 0
    /// The names of those who are done in this step.
    public internal(set) var done: [String] = []
    /// What he chose, and what the scene code wants to remember.
    public internal(set) var facts: [String: String] = [:]
    /// Where he stood: x, z, heading.
    public internal(set) var place: [Double] = []
    init(id: String) { self.id = id }
    var isBegun: Bool { step > 0 || !done.isEmpty }
}

final class EpisodeRecord {
    /// `aberta` is the one that he played last. Those that he left before it are in `abertas`, which older records do not have.
    private struct Record: Codable, Equatable { var v = 1; var aberta: EpisodeState?; var abertas: [String: EpisodeState]?; var vividas: [String] = []; var ruas: [String: String] = [:] }
    private static let largest = 65536
    private let store: KeyValueStore?, key: String
    private var record = Record()
    /// Written by a newer version, or unreadable: it stays as it is, and what happens now is only for this visit.
    private let isForeign: Bool

    init(_ store: KeyValueStore?, save id: String) {
        (self.store, key) = (store, "gta:missoes:v1:" + id)
        let text = store.flatMap { [key] in try? $0.getItem(key) }
        if let text, !text.isEmpty {
            let old = text.utf8.count <= Self.largest ? try? JSONDecoder().decode(Record.self, from: Data(text.utf8)) : nil
            isForeign = old?.v != 1
            if let old, old.v == 1 { record = old }
        } else { isForeign = false }
    }

    /// The one that he played last.
    var open: EpisodeState? { record.aberta }
    func open(_ id: String) -> EpisodeState? { record.aberta.flatMap { $0.id == id ? $0 : nil } ?? record.abertas?[id] }
    /// How far he is in this one. Another that he left in the middle stays there until he comes back to it.
    func keep(_ s: EpisodeState) {
        var r = record
        if let last = r.aberta, last.id != s.id, last.isBegun { r.abertas = (r.abertas ?? [:]).merging([last.id: last]) { $1 } }
        r.abertas?[s.id] = nil
        r.aberta = s
        change(r)
    }
    func close(_ id: String) {
        var r = record
        if r.aberta?.id == id { r.aberta = nil }
        r.abertas?[id] = nil
        change(r)
    }
    private func change(_ r: Record) { if r != record { record = r; write() } }
    var lived: Set<String> { Set(record.vividas) }
    func live(_ id: String) { if !record.vividas.contains(id) { record.vividas.append(id); write() } }
    subscript(_ key: String) -> String? { get { record.ruas[key] } set { if record.ruas[key] != newValue { record.ruas[key] = newValue; write() } } }

    private func write() {
        guard let store, !isForeign, let data = try? JSONEncoder().encode(record), data.count <= Self.largest else { return }
        try? store.setItem(key, String(decoding: data, as: UTF8.self))
    }
}
