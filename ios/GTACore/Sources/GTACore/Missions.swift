// Port of src/missions.ts and the goals of src/episode.ts. No rendering, no clock of its own.
import Foundation

public struct Fala: Decodable, Equatable, Sendable {
    public let texto: String
    public let ref: String
    public init(texto: String, ref: String) { self.texto = texto; self.ref = ref }
}

public struct EpisodeData: Decodable, Sendable {
    public struct Prova: Decodable, Sendable { public let ref: String; public let nome: String }
    public struct Contador: Decodable, Sendable { public let rotulo: String; public let prova: [Prova] }
    public struct Missao: Decodable, Sendable {
        public let objetivo: String
        public let acao: String?
        public let fala: Fala?
        public let conta: Int
    }
    public struct Personagem: Decodable, Sendable { public let id: String; public let ref: String; public let nome: String }
    public let id: String
    public let titulo: String
    public let ref_pt: String
    public let lugar: String
    public let contador: Contador
    public let personagens: [Personagem]
    public let missoes: [Missao]
    public let versiculos: [String: String]
    /// How many names the passage gives, never a typed number.
    public var counterTotal: Int { contador.prova.count }
}

public enum Goal: Equatable, Sendable {
    case reach(at: Vec2, radius: Double, below: Double?)
    case call(at: Vec2, radius: Double, npcs: [String])
    public var at: Vec2 {
        switch self {
        case .reach(let at, _, _), .call(let at, _, _): return at
        }
    }
}

public enum Phase: String, Sendable { case intro, play, line, done }

public enum MissionEvent: Equatable, Sendable {
    case missionStart(Int)
    case line(Fala)
    case follow([String])
    case missionDone(Int)
    case episodeDone
}

/// Seconds a line stays on screen. UTF-16 length, as JavaScript's String.length.
public func readingTime(_ text: String) -> Double { 2.4 + 0.055 * Double(text.utf16.count) }

public struct MissionState: Equatable, Sendable {
    public var phase = Phase.intro
    public var mission = 0
    public var filled = 0
    public var followers: [String] = []
    public var line: Fala?
    public var lineLeft = 0.0
    public var promptVisible = false
    public var completedAt: [Double] = []
    public var time = 0.0
    public init() {}

    /// Resumed after `missionsDone` ticked missions.
    public init(restoring ep: EpisodeData, goals: [Goal], missionsDone: Int) {
        let k = max(0, min(missionsDone, ep.missoes.count - 1))
        phase = .play
        mission = k
        filled = k > 0 ? ep.missoes[k - 1].conta : 0
        for i in 0..<k {
            completedAt.append(0)
            if case .call(_, _, let npcs) = goals[i] { followers.append(contentsOf: npcs) }
        }
    }

    /// Somebody who finished before comes back to walk: every mission done and everyone called.
    init(finished ep: EpisodeData, goals: [Goal]) {
        phase = .done
        mission = max(0, ep.missoes.count - 1)
        filled = ep.missoes.last?.conta ?? 0
        completedAt = ep.missoes.map { _ in 0 }
        for case .call(_, _, let npcs) in goals { followers.append(contentsOf: npcs) }
    }

    public mutating func start() -> [MissionEvent] {
        guard phase == .intro else { return [] }
        phase = .play
        return [.missionStart(0)]
    }

    public func distanceToGoal(_ goals: [Goal], _ pos: Vec2) -> Double? {
        guard phase == .play || phase == .line else { return nil }
        return distance(pos, goals[mission].at)
    }

    public mutating func step(_ ep: EpisodeData, _ goals: [Goal], pos: Vec2, groundHeight: Double,
                              action: Bool, dt: Double) -> [MissionEvent] {
        var events: [MissionEvent] = []
        time += dt
        if phase == .intro || phase == .done { return events }
        let m = ep.missoes[mission]
        if phase == .line {
            lineLeft -= dt
            if lineLeft <= 0 { line = nil; finish(ep, &events) }
            return events
        }
        switch goals[mission] {
        case .reach(let at, let radius, let below):
            promptVisible = false
            let low = below.map { groundHeight <= $0 } ?? false
            if distance(pos, at) <= radius || low { finish(ep, &events) }
        case .call(let at, let radius, let npcs):
            promptVisible = distance(pos, at) <= radius
            guard promptVisible && action else { return events }
            promptVisible = false
            if let fala = m.fala {
                line = fala
                lineLeft = readingTime(fala.texto)
                phase = .line
                events.append(.line(fala))
            }
            followers.append(contentsOf: npcs)
            events.append(.follow(npcs))
            if m.fala == nil { finish(ep, &events) }
        }
        return events
    }

    private mutating func finish(_ ep: EpisodeData, _ events: inout [MissionEvent]) {
        filled = ep.missoes[mission].conta
        completedAt.append(time)
        events.append(.missionDone(mission))
        if mission == ep.missoes.count - 1 {
            phase = .done
            events.append(.episodeDone)
        } else {
            mission += 1
            phase = .play
            events.append(.missionStart(mission))
        }
    }
}

/// Radians, 0 = north, clockwise.
public func heading(from a: Vec2, to b: Vec2) -> Double { atan2(b.x - a.x, -(b.z - a.z)) }

public func episodeGoals(_ meta: WorldMeta) -> [Goal] {
    let p = meta.points
    return [
        .reach(at: WorldMeta.point(p.beach), radius: 18, below: 0.6),
        .call(at: WorldMeta.point(p.simao), radius: 7, npcs: ["simao", "andre"]),
        .call(at: WorldMeta.point(p.barco_margem), radius: 13, npcs: ["tiago", "joao"]),
    ]
}
