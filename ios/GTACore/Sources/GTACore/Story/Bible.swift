// The Bible of the game: the passage verse by verse, in its place in the reading order. Port of src/bible.ts and of
// src/teaching-bible.ts. Nothing is typed here: every verse and reference comes from the data.
import Foundation

public struct BibleData: Decodable, Sendable {
    public struct Passage: Decodable, Equatable, Sendable { public let evangelho: String; public let capitulo, de, ate: Int; public let ref: String }
    public struct Verse: Decodable, Equatable, Sendable { public let n: Int; public let texto: String }
    public struct Moment: Decodable, Equatable, Sendable {
        public let id, titulo, fase, lugar, ref: String
        public let versiculos: [Verse]
        public let passagens: [Passage]
        /// The same moment in the other gospels.
        public var others: [String] { passagens.map(\.ref).filter { $0 != ref } }
    }
    public struct Gospel: Decodable, Sendable { public let id, nome: String }
    public let evangelhos: [Gospel]
    public let momentos: [Moment]
}

public struct BibleReading: Sendable {
    public struct Step: Equatable, Sendable { public let isEpilogue: Bool; public let verses: [String]; public let ref, objective: String }
    public enum Entry: Equatable, Sendable { case moment(BibleData.Moment, before: Bool), episode(title: String, place: String, ref: String) }
    public enum VerseState: String, Sendable {
        case lived = "vivido", now = "agora", ahead = "a-seguir"
        public var label: String { self == .lived ? "Vivido" : self == .now ? "Agora" : "A seguir" }
    }
    private static let gospels = ["Matt": "mateus", "Mark": "marcos", "Luke": "lucas", "John": "joao"]

    public let steps: [Step]
    public let entries: [Entry]
    /// The verses of the passage, in the order of the text.
    public let verses: [(key: String, number: Int, text: String)]
    /// The moment that the passage follows and the gospel whose order says so.
    public let after: String?, gospel: String?
    /// The first step of the teaching, or the number of steps without one.
    let teachingIndex: Int

    init(_ ep: EpisodeData, goals: [Goal], home: String?, data: BibleData, teaching: TeachingData?) {
        var steps = Self.steps(ep, goals, FreeRoam.epilogue(ep) == nil ? nil : home.map { "Volte a \($0)" })
        teachingIndex = steps.count
        var texts = ep.versiculos, reference = ep.ref_pt
        if let t = teaching {
            steps.append(Step(isEpilogue: false, verses: Self.ordered(t.versiculos), ref: t.ref_pt, objective: "Vá ao pátio para começar a ensinar."))
            steps.append(Step(isEpilogue: false, verses: [t.depois.versiculo], ref: t.depois.ref_pt, objective: "Conheça o destino seguinte. Esta cena ainda está em preparação."))
            texts.merge(t.versiculos) { $1 }
            texts[t.depois.versiculo] = t.depois.texto
            reference = [ep.ref_pt, t.ref_pt, t.depois.ref_pt].joined(separator: "; ")
        }
        self.steps = steps
        let keys = Self.ordered(texts)
        verses = keys.map { ($0, VerseKey($0)!.verse, texts[$0]!) }
        // Right after the last moment that the same gospel tells before it.
        let first = keys.first.flatMap(VerseKey.init), id = first.flatMap { Self.gospels[$0.book] }
        var at = 0
        if let first, let id {
            for (i, m) in data.momentos.enumerated() where m.passagens.contains(where: { $0.evangelho == id && VerseKey(book: first.book, chapter: $0.capitulo, verse: $0.de) < first }) { at = i + 1 }
        }
        var entries = data.momentos.enumerated().map { Entry.moment($0.element, before: $0.offset < at) }
        let range = teaching != nil ? reference : keys.isEmpty ? reference : Self.range(ep.ref_pt, keys.first!, keys.last!) ?? ep.ref_pt
        entries.insert(.episode(title: ep.titulo, place: ep.lugar, ref: range), at: at)
        self.entries = entries
        after = at > 0 ? data.momentos[at - 1].titulo : nil
        gospel = data.evangelhos.first { $0.id == id }?.nome
    }

    static func ordered(_ texts: [String: String]) -> [String] {
        texts.keys.compactMap { k in VerseKey(k).map { (k, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private static func range(_ reference: String, _ first: String, _ last: String) -> String? {
        guard let a = VerseKey(first), let b = VerseKey(last), let ref = verseRef(reference, first), a.book == b.book, a.chapter == b.chapter, b.verse >= a.verse else { return nil }
        return a.verse == b.verse ? ref : "\(ref)–\(b.verse)"
    }

    /// A mission begins at the first verse that names who it calls or that its line quotes.
    private static func steps(_ ep: EpisodeData, _ goals: [Goal], _ epilogue: String?) -> [Step] {
        let all = ordered(ep.versiculos), epi = all.firstIndex(of: FreeRoam.verse), keys = epi.map { Array(all[..<$0]) } ?? all
        if keys.isEmpty { return [] }
        let byRef = Dictionary(keys.compactMap { k in verseRef(ep.ref_pt, k).map { ($0, k) } }, uniquingKeysWith: { $1 })
        var begins: [Int] = []
        for (i, m) in ep.missoes.enumerated() {
            var cited: [String] = []
            if goals.indices.contains(i), case .call(_, _, let npcs) = goals[i] { cited = npcs.compactMap { id in ep.personagens.first { $0.id == id }?.ref } }
            if let quoted = m.fala.flatMap({ byRef[$0.ref] }) { cited.append(quoted) }
            begins.append(max(cited.compactMap { keys.firstIndex(of: $0) }.min() ?? 0, begins.last ?? 0))
        }
        var out = ep.missoes.enumerated().map { i, m -> Step in
            let begin = begins[i], next = begins.indices.contains(i + 1) ? begins[i + 1] : nil
            let end = next.map { $0 > begin ? $0 - 1 : begin } ?? keys.count - 1
            return Step(isEpilogue: false, verses: Array(keys[begin...end]), ref: range(ep.ref_pt, keys[begin], keys[end]) ?? "", objective: m.objetivo)
        }
        if epi != nil, let epilogue { out.append(Step(isEpilogue: true, verses: [FreeRoam.verse], ref: verseRef(ep.ref_pt, FreeRoam.verse) ?? "", objective: epilogue)) }
        return out
    }

    /// The step being played; the number of steps when the whole passage was lived.
    func current(_ s: MissionState, _ roam: FreeRoam.Phase, _ teaching: Teaching.Phase?) -> Int {
        if roam == .free, let teaching { return teachingIndex + (teaching == .done ? 1 : 0) }
        if s.phase != .done { return min(max(0, s.mission), max(0, steps.count - 1)) }
        return roam == .free ? steps.count : steps.firstIndex(where: \.isEpilogue) ?? steps.count
    }

    public func states(_ current: Int) -> [String: VerseState] {
        var out: [String: VerseState] = [:]
        for (i, s) in steps.enumerated() {
            let now: VerseState = i == current ? .now : i < current ? .lived : .ahead
            for k in s.verses {
                let was = out[k]
                out[k] = was == .now || now == .now ? .now : was == .ahead || now == .ahead ? .ahead : .lived
            }
        }
        return out
    }
}
