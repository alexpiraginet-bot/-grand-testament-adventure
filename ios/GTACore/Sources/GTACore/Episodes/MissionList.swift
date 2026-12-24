// What the page of the missions, the map and the page at the end of one need to know. The first passage and the Temple, which have
// code of their own, stand in the same list.
import Foundation

public struct MissionCard: Equatable, Identifiable, Sendable {
    public enum Kind: Sendable { case first, episode, temple }
    public let id: String
    public let kind: Kind
    public let title, place, reference, summary: String
    public let isLived: Bool
    /// The step of one that he left in the middle, and how many it has. 0 when it is not open.
    public let step, steps: Int
    public var isOpen: Bool { step > 0 }
}

/// The page at the end of a mission.
public struct EpisodeEnding: Equatable, Sendable {
    public let id, title, reference, text: String
    public let verse: Fala?
    /// The next in the list that he has not lived yet, or one before it that he has passed over. nil when all are lived.
    public let next: MissionCard?
}

extension GameSimulation {
    static let templeEpisode = "mt-templo"

    /// Every passage that can be played, in the order of the Gospel. None is locked.
    public func missionCards(temple: TempleData?) -> [MissionCard] {
        let first = world.episode, done = shelved ?? missions, isLived = save.progress(first.id).completions > 0 || done.phase == .done
        let isOpen = !isLived && done.phase != .intro
        var list = [MissionCard(id: first.id, kind: .first, title: first.titulo, place: first.lugar, reference: first.ref_pt,
                                summary: "Jesus anda pela praia e chama Simão, André, Tiago e João.", isLived: isLived, step: isOpen ? done.mission + 1 : 0, steps: first.missoes.count)]
        for e in episodes?.book ?? [] {
            let open = episodes?.open.flatMap { $0.id == e.id ? $0 : nil }
            list.append(MissionCard(id: e.id, kind: .episode, title: e.title, place: e.place, reference: e.reference, summary: e.script.resumo, isLived: episodes?.isLived(e.id) == true,
                                    step: open?.step ?? 0, steps: e.script.passos.count))
        }
        if let temple {
            list.append(MissionCard(id: Self.templeEpisode, kind: .temple, title: temple.titulo, place: "Jerusalém", reference: temple.ref_pt,
                                    summary: "No pátio do Templo, entre bancas e cambistas.", isLived: save.progress(Self.templeEpisode).completions > 0, step: 0, steps: 0))
        }
        return list
    }

    /// Shown once a mission is lived, until he goes on.
    public func ending(temple: TempleData?) -> EpisodeEnding? {
        guard let play = episodes?.play, play.phase == .done else { return nil }
        let e = play.episode, end = e.script.fim, list = missionCards(temple: temple), i = list.firstIndex { $0.id == e.id } ?? 0
        return EpisodeEnding(id: e.id, title: e.title, reference: e.reference, text: end.texto, verse: end.versiculo.flatMap { try? e.passage.line($0, part: end.trecho) },
                             next: (list[(i + 1)...] + list[..<i]).first { !$0.isLived })
    }

    /// Where the missions of the open world begin, and who needs him in the streets.
    public var missionMarks: [LakeMark] {
        (episodes?.starts ?? []).map { LakeMark(kind: .mission, pin: MapPin(at: $0.episode.script.inicio.at, label: $0.episode.title), note: "\($0.episode.reference)\($0.isLived ? " · vivida" : ""). Vá até lá e comece, ou escolha em Missões.") }
            + (episodes?.streetPins ?? []).map { LakeMark(kind: .need, pin: $0, note: "Alguém precisa de cuidado ali.") }
    }
}
