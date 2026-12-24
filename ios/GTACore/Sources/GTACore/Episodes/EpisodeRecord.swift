// What is kept of the missions beside the save: the one that is open, how far it is, and what the people of the streets remember.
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
}

final class EpisodeRecord {
    private struct Record: Codable { var v = 1; var aberta: EpisodeState?; var vividas: [String] = []; var ruas: [String: String] = [:] }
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

    var open: EpisodeState? { get { record.aberta } set { if record.aberta != newValue { record.aberta = newValue; write() } } }
    var lived: Set<String> { Set(record.vividas) }
    func live(_ id: String) { if !record.vividas.contains(id) { record.vividas.append(id); write() } }
    subscript(_ key: String) -> String? { get { record.ruas[key] } set { if record.ruas[key] != newValue { record.ruas[key] = newValue; write() } } }

    private func write() {
        guard let store, !isForeign, let data = try? JSONEncoder().encode(record), data.count <= Self.largest else { return }
        try? store.setItem(key, String(decoding: data, as: UTF8.self))
    }
}
