// What was lived with other people, kept apart from the save: port of the parts of src/world-state.ts that the phone needs.
// Only facts are kept: an encounter and the stage it reached. Stages never go back.
import Foundation

public final class WorldRecord {
    public enum Stage: String, Sendable {
        case accepted, returned, completed
        var order: Int { self == .accepted ? 0 : self == .returned ? 1 : 2 }
    }
    private struct Encounter: Codable { let stage: String; let at: Double }
    private struct Record: Codable { let v: Int; let saveId, contentRevision: String; var encounters: [String: Encounter] }
    private static let largest = 65536, most = 500

    private let store: KeyValueStore?
    private let id: String
    private var record: Record
    /// A record written by a newer version, or one that cannot be read, stays as it is and what happens now is only for this visit.
    private let isForeign: Bool

    init(_ store: KeyValueStore?, save id: String) {
        (self.store, self.id) = (store, id)
        let text = store.flatMap { try? $0.getItem("gta:world-state:v1:" + id) }, old = text.flatMap { Self.read($0, id) }
        record = old ?? Record(v: 1, saveId: id, contentRevision: "cafarnaum-r15", encounters: [:])
        isForeign = text?.isEmpty == false && old == nil
    }

    private static func read(_ text: String, _ id: String) -> Record? {
        guard text.utf8.count <= largest, let r = try? JSONDecoder().decode(Record.self, from: Data(text.utf8)), r.v == 1, r.saveId == id,
              r.encounters.count <= most, r.encounters.values.allSatisfy({ Stage(rawValue: $0.stage) != nil && $0.at.isFinite }) else { return nil }
        return r
    }

    public func stage(_ encounter: String) -> Stage? { record.encounters[encounter].flatMap { Stage(rawValue: $0.stage) } }

    /// False when it could not be written, so that it counts only for this visit.
    @discardableResult
    func reach(_ encounter: String, _ stage: Stage, now: Double) -> Bool {
        if let was = self.stage(encounter), was.order >= stage.order { return true }
        record.encounters[encounter] = Encounter(stage: stage.rawValue, at: now)
        guard let store, !isForeign, let data = try? JSONEncoder().encode(record), data.count <= Self.largest else { return false }
        return (try? store.setItem("gta:world-state:v1:" + id, String(decoding: data, as: UTF8.self))) != nil
    }
}
