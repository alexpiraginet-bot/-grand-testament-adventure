// What the player has to do in the court (Matthew 21:12–13): port of src/templo/missions.ts. No physics and no drawing.
import Foundation

/// src/data/templo.json. The lines and the verses are literal, "Bíblia Livre"; the rest is text of the game.
public struct TempleData: Decodable, Sendable {
    public struct Line: Decodable, Equatable, Sendable {
        public let texto, ref, versiculo: String
        /// As it is shown under the text.
        public var citation: String { "Bíblia Livre · \(ref)" }
    }
    public enum Task: String, Decodable, Sendable {
        case enter = "entrar", tables = "mesas", chairs = "cadeiras", word = "palavra"
        var kind: TempleCourt.Kind? { self == .tables ? .table : self == .chairs ? .chair : nil }
    }
    public struct Mission: Decodable, Sendable {
        public let id: Task
        public let objetivo: String
        public let acao: String?
        public let fala: Line
    }
    public struct Level: Decodable, Sendable { public let mesas, cadeiras, moedas_por_mesa: Int; public let nota: String }
    public let id, titulo, ref_pt, lugar, fonte_texto: String
    public let missoes: [Mission]
    public let nivel: Level
    public let paralelos: [String]
    public let versiculos: [String: String]
}

public enum TempleEvent: Equatable, Sendable {
    case missionStart(Int)
    /// Hands on the piece: the people at it step away.
    case windup(String, TempleCourt.Kind)
    /// The piece goes over, away from where he stands.
    case flip(String, TempleCourt.Kind, from: Vec2)
    case line(TempleData.Line)
    case missionDone(Int)
    case episodeDone
}

/// A table or a seat as he finds it now.
struct TempleTarget {
    let id: String
    let kind: TempleCourt.Kind
    let at: Vec2
    /// False while somebody is still sitting on it.
    let isReady: Bool
    var reach: Double { kind == .table ? TempleCourt.Table.reach : TempleCourt.Chair.reach }
}

public struct TempleState: Sendable {
    public enum Phase: String, Sendable { case intro, play, windup, line, done }
    /// From the hands taking hold to the piece going over: time for the body to bend and heave.
    static let windup = 0.62

    public internal(set) var phase = Phase.intro
    public internal(set) var mission = 0
    /// What was turned over, in order.
    public internal(set) var turned: [String] = []
    /// What the button points at, or what is being turned over.
    public internal(set) var target: String?
    public internal(set) var windLeft = 0.0
    public internal(set) var line: TempleData.Line?
    private var lineLeft = 0.0
    public internal(set) var canAct = false

    mutating func start() -> [TempleEvent] {
        guard phase == .intro else { return [] }
        phase = .play
        return [.missionStart(0)]
    }

    /// The nearest piece of this mission that still stands within reach.
    private func nearest(_ kind: TempleCourt.Kind, _ p: Vec2, _ targets: [TempleTarget]) -> TempleTarget? {
        var best: TempleTarget?, least = Double.infinity
        for t in targets where t.kind == kind && !turned.contains(t.id) {
            let d = distance(p, t.at)
            if d <= t.reach && d < least { (best, least) = (t, d) }
        }
        return best
    }

    mutating func step(_ data: TempleData, at p: Vec2, inside: Bool, action: Bool, _ targets: [TempleTarget], _ dt: Double) -> [TempleEvent] {
        let mission = data.missoes[mission]
        switch phase {
        case .intro, .done: return []
        case .line:
            lineLeft -= dt
            guard lineLeft <= 0 else { return [] }
            line = nil
            let done = TempleEvent.missionDone(self.mission)
            if self.mission == data.missoes.count - 1 {
                phase = .done
                return [done, .episodeDone]
            }
            self.mission += 1
            phase = .play
            return [done, .missionStart(self.mission)]
        case .windup:
            windLeft -= dt
            guard windLeft <= 0, let t = targets.first(where: { $0.id == target }) else { return [] }
            turned.append(t.id)
            (target, phase) = (nil, .play)
            let left = targets.contains { $0.kind == t.kind && !turned.contains($0.id) }
            return [.flip(t.id, t.kind, from: p)] + (left ? [] : [say(mission.fala)])
        case .play:
            guard let kind = mission.id.kind else {
                // He enters without a button. The word is said before everyone, anywhere in the court.
                canAct = mission.id == .word && inside
                return inside && (mission.id == .enter || action) ? [say(mission.fala)] : []
            }
            let t = nearest(kind, p, targets)
            target = t?.id
            canAct = t?.isReady == true
            guard canAct, action, let t else { return [] }
            (canAct, phase, windLeft) = (false, .windup, Self.windup)
            return [.windup(t.id, t.kind)]
        }
    }

    private mutating func say(_ text: TempleData.Line) -> TempleEvent {
        (canAct, target, line, lineLeft, phase) = (false, nil, text, readingTime(text.texto), .line)
        return .line(text)
    }
}
