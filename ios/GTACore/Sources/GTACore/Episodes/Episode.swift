// The missions of the open world, found by the names of their files: ios/Dados/missoes/<id>.json is the script and
// ios/Dados/missoes/textos/<id>.json its verses. Nothing else has to know that a mission exists.
import Foundation

public struct Episode: Sendable {
    public let script: EpisodeScript
    public let passage: Passage
    public var id: String { script.id }
    public var title: String { script.titulo }
    public var reference: String { script.ref }
    public var place: String { script.lugar }

    public enum Fault: Error, CustomStringConvertible {
        case wrong(String, String)
        public var description: String { if case .wrong(let id, let what) = self { return "\(id): \(what)" } else { return "" } }
    }

    public init(script: Data, text: Data) throws {
        let decoder = JSONDecoder()
        self.script = try decoder.decode(EpisodeScript.self, from: script)
        passage = try decoder.decode(Passage.self, from: text)
        try check()
    }

    /// Every mission of a folder, in the order of the Gospel. A file that breaks a rule stops the build of the tests, and in the app
    /// only that mission is missing.
    public static func all(in folder: URL, notify: (Error) -> Void = { _ in }) -> [Episode] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var found: [Episode] = []
        for f in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where f.pathExtension == "json" {
            do {
                let e = try Episode(script: Data(contentsOf: f), text: Data(contentsOf: folder.appendingPathComponent("textos").appendingPathComponent(f.lastPathComponent)))
                guard e.id == f.deletingPathExtension().lastPathComponent, e.passage.id == e.id else { throw Fault.wrong(f.lastPathComponent, "the id is not the name of the file") }
                found.append(e)
            } catch { notify(error) }
        }
        return found.sorted { ($0.script.ordem, $0.id) < ($1.script.ordem, $1.id) }
    }

    /// A place of the script. It may have a height, for a roof or a bed.
    public func at(_ name: String) -> Vec2? { script.lugares[name].flatMap { $0.count >= 2 ? Vec2($0[0], $0[1]) : nil } }
    func height(_ name: String) -> Double? { script.lugares[name].flatMap { $0.count >= 3 ? $0[2] : nil } }

    /// How the game calls one of the four.
    static let four = ["simao": "Simão", "andre": "André", "tiago": "Tiago", "joao": "João"]
    /// Nobody writes words for him, and a verse is not a voice.
    private static let silent = ["jesus", "ele", "cristo", "mestre", "senhor", "deus"]

    func words(_ line: EpisodeLine) throws -> SpokenWords {
        switch line {
        case .verse(let key, let part):
            let f = try passage.line(key, part: part)
            return SpokenWords(text: f.texto, ref: f.ref)
        case .told(let text, let voice):
            return SpokenWords(text: text, ref: nil, speaker: voice.map { v in Self.four[v] ?? label(v) }, voice: voice)
        }
    }
    /// The words after a colon are what somebody says, so a voice needs a name that can be read.
    private func label(_ name: String) -> String {
        // Somebody of a group speaks for it: “vizinhos#2”.
        let whole = name.split(separator: "#").first.map(String.init) ?? name
        for s in script.passos { for m in s.quadro where [m.nome, m.grupo, m.maca].contains(whole) { if let l = m.rotulo { return l } } }
        return name
    }

    /// The rules that no mission may break, checked before anybody plays it.
    private func check() throws {
        func wrong(_ what: String) -> Fault { .wrong(id, what) }
        func check(_ lines: [EpisodeLine]) throws {
            for l in lines {
                _ = try words(l)
                if case .told(_, let voice?) = l, Self.silent.contains(voice.lowercased()) || Self.silent.contains(label(voice).lowercased()) { throw wrong("invented words for \(voice)") }
            }
        }
        func place(_ name: String?) throws { if let name, at(name) == nil { throw wrong("no place “\(name)”") } }
        func mark(_ m: EpisodeMark, isNamed: Bool = false) throws {
            guard isNamed || [m.nome, m.grupo, m.maca, m.lampada].contains(where: { $0 != nil }) else { throw wrong("a mark without a name") }
            if let l = m.lampada, m.sai != true, m.em == nil { throw wrong("the lamp “\(l)” stands nowhere") }
            try place(m.em)
            try place(m.de)
            if let p = m.postura, m.poses == nil { throw wrong("no posture “\(p)”") }
            if let b = m.bracos, m.arms == nil { throw wrong("no arms “\(b)”") }
            if let o = m.ordem, !["roda", "segue", "livre", "fila"].contains(o) { throw wrong("no order “\(o)”") }
        }
        if script.passos.isEmpty { throw wrong("no steps") }
        if Set(script.passos.map(\.id)).count != script.passos.count { throw wrong("two steps with one id") }
        try check(script.abertura)
        if let key = script.fim.versiculo { _ = try passage.line(key, part: script.fim.trecho) }
        for m in script.permanece { try mark(m) }
        // Whom the steps know so far. A name that no mark brings into the world is a slip of the pen.
        var known = Set(Self.four.keys)
        func someone(_ name: String?) throws { if let name, !known.contains(name) { throw wrong("nobody brings “\(name)” before this step") } }
        if let t = script.tempo, Weather(rawValue: t) == nil { throw wrong("no weather “\(t)”") }
        for s in script.passos {
            try check(s.falas)
            try check(s.depois)
            try place(s.ate)
            try place(s.de)
            for m in s.quadro {
                try mark(m)
                known.formUnion([m.nome, m.grupo, m.maca].compactMap { $0 })
                try someone(m.doente)
            }
            try someone(s.quem)
            for t in s.alvos { try someone(t.quem) }
            if let m = s.fica { try mark(m, isNamed: true) }
            for t in s.alvos {
                try check(t.depois ?? [])
                if let m = t.fica { try mark(m, isNamed: true) }
                if let p = t.parte, StagedPerson.Part(named: p) == nil { throw wrong("no part “\(p)”") }
            }
            for o in s.opcoes { try check(o.falas ?? []) }
            if let p = s.parte, StagedPerson.Part(named: p) == nil { throw wrong("no part “\(p)”") }
            if let t = s.tempo, Weather(rawValue: t) == nil { throw wrong("no weather “\(t)”") }
            if let c = s.coisa, ObjectKind(named: c) == nil { throw wrong("no thing “\(c)”") }
            func needs(_ ok: Bool, _ what: String) throws { if !ok { throw wrong("step \(s.id) needs \(what)") } }
            switch s.tipo {
            case .ir, .navegar, .subir: try needs(s.ate != nil || s.quem != nil, "ate")
            case .acompanhar, .conduzir, .procurar, .abrir: try needs(s.ate != nil && s.quem != nil, "quem and ate")
            case .cuidar, .levantar: try needs(s.quem != nil, "quem")
            case .levar: try needs(s.coisa != nil && s.de != nil && (s.ate != nil || s.quem != nil), "coisa, de and ate")
            case .escolher: try needs(s.opcoes.contains { $0.segue != false }, "an option that goes on")
            case .cada: try needs(!s.alvos.isEmpty, "alvos")
            case .gesto, .escutar, .esperar, .cena: break
            }
        }
    }
}

extension ObjectKind {
    init?(named name: String) {
        let all: [String: ObjectKind] = ["cesto": .basket, "jarro": .pitcher, "pao": .bread, "peixe": .fish, "frutas": .fruit, "graos": .grain, "corda": .coil, "saco": .sack]
        guard let k = all[name] else { return nil }
        self = k
    }
}
