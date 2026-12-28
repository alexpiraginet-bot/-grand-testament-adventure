// No text of the app promises what is not there yet.
import Foundation
import XCTest
@testable import GTACore

final class PlayerTextTests: XCTestCase {
    func testNothingOnTheScreenIsProvisional() throws {
        let decoder = JSONDecoder(), lesson = try decoder.decode(TeachingData.self, from: Repo.data("src/data/mc-ensino.json"))
        let bible = try decoder.decode(BibleData.self, from: Repo.data("src/data/biblia-cronologica.json")), episode = Shared.episode
        let book = BibleReading(episode, goals: Street.village.goals, home: "Cafarnaum", data: bible, teaching: lesson)
        // The originals of the port say it, so the test would notice if they changed their words.
        XCTAssertTrue(book.steps.contains { $0.objective.contains("em preparação") })
        var shown = book.steps.map { $0.objective } + [Journey.developmentNotice, "A continuação da história ainda está em preparação.",
            "Esta é a casa que o jogo escolheu para o versículo. A cena ainda está em preparação.",
            "O radar aponta a casa que o jogo escolheu para o versículo. A cena de lá ainda está em preparação.",
            "O que ainda se passa na sinagoga (Marcos 1:23–28) não é encenado nesta versão."]
        shown = shown.map(PlayerText.settled)
        for text in shown {
            XCTAssertFalse(text.isEmpty)
            for word in ["em preparação", "em desenvolvimento", "em breve", "provisóri", "nesta versão"] { XCTAssertFalse(text.lowercased().contains(word), text) }
        }
        XCTAssertEqual(PlayerText.settled("Siga a trilha até a margem do lago."), "Siga a trilha até a margem do lago.")
        // The mission that it names is there, under that name.
        let door = PlayerText.settled("Esta é a casa que o jogo escolheu para o versículo. A cena ainda está em preparação.")
        XCTAssertTrue(door.contains("“\(try XCTUnwrap(MissionPlayer.book().first { $0.id == "mc-sogra" }).title)”"), door)
        let hall = PlayerText.settled("O que ainda se passa na sinagoga (Marcos 1:23–28) não é encenado nesta versão.")
        XCTAssertTrue(hall.contains("“\(try XCTUnwrap(MissionPlayer.book().first { $0.id == "mc-sinagoga" }).title)”"), hall)
        // Nobody is sent to a court where the synagogue stands.
        for file in ["teaching-journey.ts", "teaching-bible.ts"] {
            let source = String(decoding: try Repo.data("src/" + file), as: UTF8.self)
            for part in source.split(whereSeparator: { "\"'".contains($0) }) where part.contains("pátio") && part.hasSuffix(".") {
                XCTAssertFalse(PlayerText.settled(String(part)).contains("pátio"), String(part))
            }
        }
        // The sentences of the original source are all covered.
        for file in ["teaching-journey.ts", "teaching-bible.ts", "journey.ts"] {
            let source = String(decoding: try Repo.data("src/" + file), as: UTF8.self)
            for line in source.split(separator: "\n") where line.contains("em preparação") || line.contains("em desenvolvimento") {
                for part in line.split(whereSeparator: { "\"'".contains($0) }) where part.contains("em preparação") {
                    XCTAssertFalse(PlayerText.settled(String(part)).contains("em preparação"), String(part))
                }
            }
        }
    }

    /// On the Mac, in large letters, "Bíblia Livre · Marcos" stood on one line and "5:7" on the next.
    func testAReferenceIsNotBrokenAtTheEndOfALine() {
        XCTAssertEqual("Marcos 5:7".unbroken, "Marcos\u{00A0}5:7")
        XCTAssertFalse("MATEUS 21:12–13".unbroken.contains(" "))
    }
}
