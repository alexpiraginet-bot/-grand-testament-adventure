// The engine of the missions: every kind of step, what is kept, what is refused, and the list of the missions. The scripts here are
// written for the test, on the lane before the house of Simão, and are not missions of the game.
import Foundation
import XCTest
@testable import GTACore

final class EpisodeTests: XCTestCase {
    private static let verses = #"{"id":"teste","ref_pt":"Marcos 1:29-31","versiculos":{"Mark.1.29":"Logo depois de saírem da sinagoga, vieram à casa de Simão e de André, com Tiago e João.","Mark.1.31":"Então ele aproximou-se dela, tomou-a pela mão, e a levantou; logo a febre a deixou, e ela começou a servi-los."}}"#
    private static let places = #""a":[-9,239],"b":[-9,234],"c":[-7,241.5],"d":[-10.5,236.5],"longe":[-5.3,214]"#

    private func script(_ steps: String, stays: String = "", more: String = "", places: String = "") -> String {
        #"{"id":"teste","titulo":"Um teste","ref":"Marcos 1:29-31","lugar":"Cafarnaum","resumo":"Para a prova.","ordem":1,"inicio":{"x":-9,"z":239,"rumo":0}"# + more + #","lugares":{"#
            + Self.places + places + #"},"passos":["# + steps + #"],"fim":{"texto":"Acabou."},"permanece":["# + stays + "]}"
    }
    private func episode(_ script: String) throws -> Episode { try Episode(script: Data(script.utf8), text: Data(Self.verses.utf8)) }
    private func player(_ steps: String, stays: String = "", more: String = "", places: String = "", memory: PhoneMemory = PhoneMemory(), resumes: Bool = false) throws -> MissionPlayer {
        try MissionPlayer(book: [episode(script(steps, stays: stays, more: more, places: places))], "teste", memory: memory, resumes: resumes)
    }
    private static let end = #"{"id":"fim","tipo":"cena","objetivo":"Fique aqui"}"#

    // MARK: Steps

    /// He finds one among others, and each of the others answers him.
    func testHeFindsSomebodyAmongOthers() throws {
        let p = try player(#"""
        {"id":"achar","tipo":"procurar","quem":"marta","ate":"b","raio":9,"objetivo":"Procure","botao":"Perguntar","alvos":[{"quem":"rute","depois":[{"narrativa":"Não sou eu.","voz":"rute"}]}],
         "quadro":[{"nome":"marta","rotulo":"Marta","figura":["tecela"],"em":"b"},{"nome":"rute","rotulo":"Rute","figura":["padeira"],"em":"d"}]},
        """# + Self.end)
        XCTAssertEqual(p.play.zone?.radius, 9)
        XCTAssertTrue(p.go(to: p.who("rute").pos, within: 1.4), p.where)
        p.press("Perguntar")
        XCTAssertTrue(p.run(8) { p.play.line?.speaker == "Rute" }, p.where)
        XCTAssertEqual(p.play.step.id, "achar")
        XCTAssertTrue(p.go(to: p.who("marta").pos, within: 1.4), p.where)
        p.press("Perguntar")
        XCTAssertTrue(p.reach("fim"), p.where)
    }

    /// Two answers are only heard, the third one goes on, and the choice is remembered.
    func testHeChooses() throws {
        let p = try player(#"""
        {"id":"escolha","tipo":"escolher","objetivo":"Escolha","opcoes":[{"id":"ouvir","botao":"Ouvir primeiro","segue":false,"falas":[{"narrativa":"Ele conta o que houve."}]},{"id":"ir","botao":"Ir com ele"}]},
        """# + Self.end)
        p.run(6)
        XCTAssertEqual(p.play.choices.map(\.id), ["ouvir", "ir"])
        p.g.choose("ouvir")
        XCTAssertEqual(p.play.choices.map(\.id), ["ir"])
        XCTAssertEqual(p.play.step.id, "escolha")
        p.g.choose("nada")
        p.g.choose("ir")
        XCTAssertTrue(p.reach("fim"), p.where)
        XCTAssertEqual(p.play.choice("escolha"), "ir")
    }

    /// A group goes after him and gathers where he brought it.
    func testAGroupFollowsHim() throws {
        let p = try player(#"""
        {"id":"levar","tipo":"conduzir","quem":"gente","ate":"longe","objetivo":"Leve","quadro":[{"grupo":"gente","quantos":7,"em":"c","ordem":"roda"}]},
        """# + Self.end)
        let group = try XCTUnwrap(p.play.group("gente"))
        XCTAssertEqual(group.members.count, 7)
        let before = group.members.map(\.pos)
        XCTAssertTrue(p.go(to: p.place("longe"), within: 1), p.where)
        XCTAssertTrue(p.reach("fim"), p.where)
        for (q, p0) in zip(group.members, before) { XCTAssertGreaterThan(distance(q.pos, p0), 8) }
        p.run(12)
        XCTAssertGreaterThanOrEqual(group.count(within: 5.5, of: p.place("longe")), 6)
        for a in group.members { for b in group.members where a !== b { XCTAssertGreaterThan(distance(a.pos, b.pos), 0.25) } }
    }

    /// Bread for somebody: it leaves his hands, and the other one holds it out in thanks.
    func testHeGivesSomething() throws {
        let p = try player(#"""
        {"id":"dar","tipo":"levar","coisa":"pao","de":"a","quem":"velho","objetivo":"Leve o pão","quadro":[{"nome":"velho","figura":["anciao"],"em":"b","postura":"sentado","bracos":"encolhido"}]},
        """# + Self.end)
        p.run(6)
        for _ in 0..<3 where p.g.objects?.hands.carried == nil { p.go(to: p.play.goal ?? p.place("a"), within: 0.9, seconds: 6); p.press("Pegar cesto de pães"); p.run(1.4) }
        XCTAssertNotNil(p.g.objects?.hands.carried)
        XCTAssertTrue(p.go(to: p.who("velho").pos, within: 1.5), p.where)
        p.press("Entregar")
        XCTAssertNil(p.g.objects?.hands.carried)
        XCTAssertTrue(p.reach("fim"), p.where)
        XCTAssertEqual(p.who("velho").bearings, .offer)
    }

    /// The time runs out, the game says so, and the same step begins again. Nobody is taken anywhere.
    func testATimeThatRunsOutBeginsAgain() throws {
        let p = try player(#"""
        {"id":"correr","tipo":"ir","ate":"longe","limite":8,"falhou":"Ainda dá tempo de tentar outra vez.","objetivo":"Chegue logo"},
        """# + Self.end)
        XCTAssertTrue(p.run(16) { p.heard.contains { $0.text.hasPrefix("Ainda dá") } }, p.where)
        XCTAssertEqual(p.play.step.id, "correr")
        XCTAssertLessThan(distance(p.g.hero.pos, p.place("a")), 1)
        XCTAssertGreaterThan(p.play.timeLeft ?? 0, 4)
        XCTAssertTrue(p.go(to: p.place("longe"), within: 2, seconds: 30, runs: true) { p.play.step.id == "fim" }, p.where)
        XCTAssertTrue(p.reach("fim"), p.where)
    }

    /// The gestures that need nobody, and the healing of somebody who stands: he stays upright under each of them.
    func testGesturesAndHealing() throws {
        let p = try player(#"""
        {"id":"orar","tipo":"gesto","gesto":"orar","segundos":1.5,"objetivo":"Ore"},
        {"id":"pao","tipo":"gesto","gesto":"partir","segundos":1.5,"objetivo":"Parta o pão"},
        {"id":"cego","tipo":"cuidar","quem":"cego","gesto":"mao","parte":"olhos","objetivo":"Toque os olhos","fica":{"bracos":"louvor"},
         "quadro":[{"nome":"cego","figura":["viajante"],"em":"b","postura":"de-joelhos","bracos":"suplica"}],"depois":[{"versiculo":"Mark.1.31"}]},
        """# + Self.end)
        p.press("Orar")
        XCTAssertTrue(p.reach("pao"), p.where)
        p.press("Partir o pão")
        XCTAssertTrue(p.reach("cego"), p.where)
        XCTAssertTrue(p.go(to: p.who("cego").pos, within: 1.5), p.where)
        p.press("Impor as mãos")
        XCTAssertTrue(p.run(10) { p.g.care.phase == .hold }, p.where)
        XCTAssertTrue(p.reach("fim"), p.where)
        XCTAssertEqual(p.who("cego").bearings, .praise)
        XCTAssertTrue(p.heard.contains { $0.ref == "Marcos 1:31" })
    }

    /// The scene code of a mission can do what no step says.
    func testSceneCodeHasTheLastWord() throws {
        final class Own: EpisodeScene {
            override func offers(_ step: EpisodeStep) -> [SceneOffer] { play.fact("batido") == nil ? [SceneOffer("bater", "Bater à porta", symbol: "hand.raised.fill")] : [] }
            override func took(_ offer: String, _ step: EpisodeStep) { play.set("batido", "sim"); play.say([.told("A porta se abre.", voice: nil)]) }
            override func isDone(_ step: EpisodeStep) -> Bool? { play.fact("batido") != nil && play.isQuiet }
            override func hint(_ step: EpisodeStep) -> String? { "Bata." }
        }
        let e = try episode(script(Self.end)), g = try GameVillageTests.game(missions: [e]), stage = try XCTUnwrap(g.stage)
        let play = EpisodePlay(g, e, stage, EpisodeState(id: "teste"), scene: Own.self)
        play.open(isNew: true, moves: false)
        XCTAssertEqual(play.hint, "Bata.")
        XCTAssertEqual(play.offers().map(\.label), ["Bater à porta"])
        play.use("bater")
        for _ in 0..<900 where play.phase != .after { play.update(1.0 / 30) }
        XCTAssertEqual(play.phase, .after)
    }

    // MARK: What is kept

    /// He closes the game after the second of three, and finds everything as it was.
    func testItGoesOnWhereHeLeftIt() throws {
        let steps = #"""
        {"id":"um","tipo":"ir","ate":"b","objetivo":"Vá","quadro":[{"nome":"mudo","figura":["pescador"],"em":"c","bracos":"cobre-rosto"}]},
        {"id":"tres","tipo":"cada","objetivo":"Cuide","gesto":"mao","parte":"ombro","botao":"Tocar",
         "quadro":[{"nome":"x","figura":["oleiro"],"em":"c","postura":"curvado"},{"nome":"y","figura":["cordoeiro"],"em":"d","postura":"sentado"}],
         "alvos":[{"quem":"x","fica":{"postura":"de-pe","bracos":"gratidao"}},{"quem":"y","fica":{"postura":"de-pe","bracos":"louvor"}}]},
        """# + Self.end
        let memory = PhoneMemory()
        var left = Vec2(0, 0)
        do {
            let p = try player(steps, memory: memory)
            XCTAssertTrue(p.go(to: p.place("b"), within: 1), p.where)
            XCTAssertTrue(p.reach("tres"), p.where)
            XCTAssertTrue(p.go(to: p.who("x").pos, within: 1.3), p.where)
            p.press("Tocar")
            XCTAssertTrue(p.run(9) { !p.g.care.isActive && p.play.state.done == ["x"] }, p.where)
            XCTAssertEqual(p.play.tally?.done, 1)
            p.g.leaveEpisode()
            XCTAssertNil(p.g.episodes?.play)
            XCTAssertEqual(p.g.stage?.people.count, 0)
            left = p.g.hero.pos
            XCTAssertEqual(p.g.missionCards(temple: nil).first { $0.id == "teste" }?.step, 2)
        }
        let p = try player(steps, memory: memory, resumes: true)
        XCTAssertEqual(p.play.step.id, "tres")
        XCTAssertEqual(p.play.state.done, ["x"])
        XCTAssertLessThan(distance(p.g.hero.pos, left), 0.6)
        XCTAssertEqual(p.who("x").posture, .standing)
        XCTAssertEqual(p.who("x").bearings, .thanks)
        XCTAssertEqual(p.who("y").posture, .sitting)
        XCTAssertEqual(p.who("mudo").bearings, .coverFace)
        XCTAssertTrue(p.go(to: p.who("y").pos, within: 1.3), p.where)
        p.press("Tocar")
        XCTAssertTrue(p.reach("fim"), p.where)
    }

    /// What a newer version wrote is not touched, and what is broken does not stop the game.
    func testForeignRecords() throws {
        for text in [#"{"v":9,"vividas":["x"],"ruas":{}}"#, "{", String(repeating: "a", count: 70000)] {
            let memory = PhoneMemory()
            let key = "gta:missoes:v1:prova"
            memory.items[key] = text
            let r = EpisodeRecord(memory, save: "prova")
            XCTAssertEqual(r.lived, [])
            r.live("mc-sogra")
            XCTAssertEqual(r.lived, ["mc-sogra"])
            XCTAssertEqual(memory.items[key], text)
        }
        let memory = PhoneMemory(), r = EpisodeRecord(memory, save: "prova")
        r["Ruas.cego"] = "curado"
        r.live("a")
        XCTAssertEqual(EpisodeRecord(memory, save: "prova")["Ruas.cego"], "curado")
        XCTAssertEqual(EpisodeRecord(memory, save: "outro").lived, [])
    }

    /// Whoever stays is there again when he comes back, and says what happened to him.
    func testThoseWhoStayAnswer() throws {
        let p = try player(#"{"id":"um","tipo":"ir","ate":"b","objetivo":"Vá"}"#, stays: #"{"nome":"ana","rotulo":"Ana","figura":["tecela"],"em":"b","fala":"Eu estive aqui."}"#)
        XCTAssertTrue(p.go(to: p.place("b"), within: 1), p.where)
        XCTAssertTrue(p.finish(), p.where)
        XCTAssertEqual(p.g.ending(temple: nil)?.text, "Acabou.")
        // All of the book is lived; what is left in the list is the first passage.
        XCTAssertEqual(p.g.ending(temple: nil)?.next?.kind, .first)
        p.g.episodes?.closeEnd()
        p.run(1)
        XCTAssertTrue(p.offers("Conversar"), p.where)
        p.press("Conversar")
        XCTAssertEqual(p.g.episodes?.said, SpokenLine(speaker: "Ana", text: "Eu estive aqui."))
        XCTAssertEqual(p.g.missionCards(temple: nil).first { $0.id == "teste" }?.isLived, true)
    }

    /// A lamp burns beside somebody, he goes around it, and it is gone with the scene.
    func testALampOfTheScene() throws {
        let p = try player(#"""
        {"id":"um","tipo":"ir","ate":"b","raio":1,"objetivo":"Vá","quadro":[{"lampada":"luz","em":"d"}]},
        """# + #"{"id":"fim","tipo":"cena","objetivo":"Fique aqui","quadro":[{"lampada":"luz","sai":true}]}"#)
        let at = p.place("d")
        XCTAssertEqual(p.g.stage?.picture.lamps.count ?? 0, 0)
        p.run(0.2)
        XCTAssertEqual(p.g.stage?.picture.lamps.count, 1)
        XCTAssertFalse(p.go(to: at, within: 0.3, seconds: 6), "he stands in the lamp")
        XCTAssertTrue(p.go(to: p.place("b"), within: 0.95), p.where)
        XCTAssertTrue(p.reach("fim"), p.where)
        p.run(0.2)
        XCTAssertEqual(p.g.stage?.picture.lamps.count, 0)
    }

    // MARK: What is refused

    func testScriptsThatBreakARuleAreRefused() throws {
        func fails(_ steps: String, _ why: String, more: String = "", line: UInt = #line) {
            XCTAssertThrowsError(try episode(script(steps, more: more)), line: line) { XCTAssertTrue("\($0)".contains(why), "\($0)", line: line) }
        }
        let step = #"{"id":"a","tipo":"ir","ate":"a","objetivo":"Vá""#
        fails(step + #","falas":[{"versiculo":"Mark.1.31","trecho":"Então ele a levantou"}]}"#, "is not in Mark.1.31")
        fails(step + #","falas":[{"versiculo":"Mark.9.9"}]}"#, "not in the passage")
        fails(step + #","falas":[{"narrativa":"Levanta-te.","voz":"Jesus"}]}"#, "invented words")
        fails(step + #","quadro":[{"nome":"h","rotulo":"Jesus","em":"a"}],"falas":[{"narrativa":"Levanta-te.","voz":"h"}]}"#, "invented words")
        fails(#"{"id":"a","tipo":"ir","ate":"nada","objetivo":"Vá"}"#, "no place")
        fails(#"{"id":"a","tipo":"cuidar","quem":"ninguem","objetivo":"Vá"}"#, "nobody brings")
        fails(step + #","quadro":[{"nome":"h","em":"a","postura":"voando"}]}"#, "no posture")
        fails(step + #","quadro":[{"nome":"h","em":"a","bracos":"seis"}]}"#, "no arms")
        fails(step + "}," + step + "}", "two steps")
        fails(#"{"id":"a","tipo":"acompanhar","ate":"a","objetivo":"Vá"}"#, "needs quem")
        fails(step + "}", "no weather", more: #","tempo":"neve""#)
    }
}

/// What every file of ios/Dados/missoes has to keep. Three hands write them at the same time, and this reads them all.
final class MissionBookTests: XCTestCase {
    private static let keys: [String: Set<String>] = [
        "script": ["id", "titulo", "ref", "lugar", "resumo", "ordem", "cura", "inicio", "hora", "tempo", "lugares", "abertura", "passos", "fim", "permanece"],
        "step": ["id", "tipo", "objetivo", "detalhe", "quem", "ate", "de", "coisa", "raio", "falas", "depois", "hora", "tempo", "botao", "gesto", "parte", "segundos", "limite", "passo", "falhou", "fica", "alvos", "opcoes", "quadro", "discipulos"],
        "mark": ["nome", "grupo", "maca", "lampada", "doente", "figura", "cor", "altura", "quantos", "elenco", "em", "de", "rumo", "olha", "postura", "bracos", "tremor", "cajado", "passo", "ordem", "raio", "aberto", "sai", "fala", "rotulo", "noite"],
        "target": ["quem", "botao", "gesto", "parte", "segundos", "fica", "depois"],
        "option": ["id", "botao", "falas", "segue"],
        "line": ["narrativa", "versiculo", "trecho", "voz"],
        "end": ["texto", "versiculo", "trecho"],
        "start": ["x", "z", "rumo"],
    ]
    private func check(_ o: Any?, _ kind: String, _ file: String) {
        guard let o else { return }
        if let list = o as? [Any] { for x in list { check(x, kind, file) }; return }
        guard let d = o as? [String: Any] else { XCTFail("\(file): \(kind) is not an object"); return }
        for k in d.keys where !Self.keys[kind]!.contains(k) { XCTFail("\(file): nobody reads “\(k)” in a \(kind)") }
        switch kind {
        case "script":
            check(d["abertura"], "line", file); check(d["passos"], "step", file); check(d["fim"], "end", file); check(d["permanece"], "mark", file); check(d["inicio"], "start", file)
        case "step":
            for k in ["falas", "depois"] { check(d[k], "line", file) }
            check(d["quadro"], "mark", file); check(d["fica"], "mark", file); check(d["alvos"], "target", file); check(d["opcoes"], "option", file)
        case "target": check(d["fica"], "mark", file); check(d["depois"], "line", file)
        case "option": check(d["falas"], "line", file)
        default: break
        }
    }

    func testEveryMissionIsWhole() throws {
        let book = try MissionPlayer.book()
        XCTAssertFalse(book.isEmpty)
        XCTAssertEqual(Set(book.map(\.script.ordem)).count, book.count, "two missions with one “ordem”")
        // With the land around the lake, where some of them are.
        let g = try GameVillageTests.game(region: true, missions: book), stage = try XCTUnwrap(g.stage), known = Set(EpisodeDirector.scenes.keys)
        XCTAssertTrue(known.isSubset(of: Set(book.map(\.id))), "scene code without a mission: \(known.subtracting(book.map(\.id)))")
        for e in book {
            let s = e.script, file = e.id
            check(try JSONSerialization.jsonObject(with: Data(contentsOf: MissionPlayer.folder.appendingPathComponent(e.id + ".json"))), "script", file)
            // He begins on his own feet, and every place to which he has to walk can be stood on.
            XCTAssertTrue(g.canStand(s.inicio.at), "\(file): início")
            for p in s.passos where [.ir, .acompanhar, .conduzir, .abrir, .escutar, .levar].contains(p.tipo) {
                if let name = p.ate, e.height(name) == nil, let at = e.at(name) { XCTAssertLessThan(distance(stage.ground.standing(near: at), at), 0.9, "\(file): \(name)"); XCTAssertTrue(stage.ground.isFree(stage.ground.standing(near: at)), "\(file): \(name)") }
            }
            // A lamp stands on the ground and not in a wall, where nobody would see it.
            for m in s.permanece + s.passos.flatMap(\.quadro) where m.lampada != nil {
                if let name = m.em, let at = e.at(name) { XCTAssertFalse(g.world.physics.blocked(at.x, at.z, radius: 0.16), "\(file): the lamp at \(name) stands in something") }
            }
            // A beginning, something to play in the middle, the passage itself, and something that stays.
            XCTAssertGreaterThanOrEqual(s.passos.count, 4, file)
            XCTAssertGreaterThanOrEqual(Set(s.passos.map(\.tipo)).count, 3, "\(file): only one kind of step")
            XCTAssertFalse(s.permanece.isEmpty, "\(file): nothing stays")
            var lines = s.abertura
            for p in s.passos {
                lines += p.falas
                lines += p.depois
                for a in p.alvos { lines += a.depois ?? [] }
                for o in p.opcoes { lines += o.falas ?? [] }
            }
            var verses = 0
            for l in lines {
                let w = try e.words(l)
                if w.ref != nil { verses += 1 }
                XCTAssertLessThan(w.text.count, 260, "\(file): too long for the screen: \(w.text)")
                XCTAssertFalse(w.text.contains("GTA"), file)
            }
            XCTAssertGreaterThan(verses, 0, "\(file): without its passage")
            // Nobody in the list of names by his key: the player reads the label.
            for l in lines { if case .told(_, let voice?) = l { XCTAssertNotEqual(try e.words(l).speaker, voice, "\(file): “\(voice)” has no rotulo") } }
        }
    }

    /// The first passage, every mission and the Temple are in one list, and none is locked.
    func testTheListHasEverything() throws {
        let book = try MissionPlayer.book(), g = try GameVillageTests.game(missions: book)
        let temple = try JSONDecoder().decode(TempleData.self, from: Repo.data("src/data/templo.json"))
        let cards = g.missionCards(temple: temple)
        XCTAssertEqual(cards.first?.kind, .first)
        XCTAssertEqual(cards.last?.kind, .temple)
        XCTAssertEqual(cards.dropFirst().dropLast().map(\.id), book.map(\.id))
        for c in cards { XCTAssertFalse(c.title.isEmpty || c.reference.isEmpty || c.summary.isEmpty, c.id) }
        // Any of them opens without the ones before it, from the middle of the first passage, which waits.
        let was = g.missions
        for e in book { XCTAssertTrue(g.playEpisode(e.id), e.id); XCTAssertEqual(g.episodes?.play?.episode.id, e.id) }
        g.returnToMissions(now: 1)
        XCTAssertEqual(g.missions.mission, was.mission)
        XCTAssertNil(g.episodes?.play)
        XCTAssertEqual(g.missionMarks.filter { $0.kind == .mission }.count, book.count)
    }
}
