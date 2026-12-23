// Short sounds computed in ios/tools/oficina/sons: several takes of each, so that no step, creak or knock is heard twice in a row.
import Foundation

public final class WorkshopTakes {
    struct List: Decodable {
        struct Material: Decodable { let takes: [[Int]], recorded: Bool }
        let rate: Double
        let materiais: [String: Material]
    }
    private let list: List
    private let samples: SoundSamples
    private var last: [String: Int] = [:]
    private var seed: UInt32 = 77

    /// Nil when the list and the wave do not belong together.
    public init?(_ json: Data, _ wave: SoundSamples) {
        guard let list = try? JSONDecoder().decode(List.self, from: json), list.rate == wave.rate else { return nil }
        for m in list.materiais.values where m.takes.isEmpty || m.takes.contains(where: { $0.count != 2 || $0[0] < 0 || $0[1] < 1 || $0[0] + $0[1] > wave.data.count }) { return nil }
        self.list = list
        samples = wave
    }

    /// Another take than the last one. Nil where there is none, or when it is the turn of the recording of the village.
    public func next(for kind: Foley, onGrass: Bool = false) -> (samples: SoundSamples, from: Double, lasting: Double)? {
        let name = kind == .dirt && onGrass ? "relva" : kind.rawValue
        guard let m = list.materiais[name] else { return nil }
        let count = m.takes.count + (m.recorded ? 1 : 0)
        seed = 1664525 &* seed &+ 1013904223
        var k = Int(seed >> 16) % max(1, count - (last[name] == nil ? 0 : 1))
        if let before = last[name], k >= before, count > 1 { k += 1 }
        last[name] = k
        guard k < m.takes.count else { return nil }
        return (samples, Double(m.takes[k][0]) / list.rate, Double(m.takes[k][1]) / list.rate)
    }
}
