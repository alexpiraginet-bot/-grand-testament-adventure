import XCTest

/// The real app in the simulator, driven by touch. It runs without the private hero and says so on screen.
final class ToqueTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func distance(_ app: XCUIApplication) -> Int? {
        let text = app.staticTexts["distancia"]
        return text.exists ? Int(text.label.prefix { $0.isNumber }) : nil
    }

    @MainActor func testStickWalksTowardsTheBeach() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostico-sem-heroi"]
        app.launch()
        XCTAssert(app.staticTexts["distancia"].waitForExistence(timeout: 120), "the world did not load")
        XCTAssert(app.buttons["pular"].exists)
        let before = try XCTUnwrap(distance(app))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.86))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -70)), withVelocity: .default, thenHoldForDuration: 8)
        let after = try XCTUnwrap(distance(app))
        XCTAssertLessThan(after, before - 4, "from \(before) m to \(after) m")
        app.buttons["pular"].tap()
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor func testMenuOpensEveryPageAndTheMapMarksAPlace() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostico-sem-heroi", "-qualidade", "0"]
        app.launch()
        XCTAssert(app.buttons["menu"].waitForExistence(timeout: 120), "the world did not load")
        app.buttons["menu"].tap()
        for page in ["Jornada", "Missões", "Bíblia", "Ofícios", "Ajustes", "Mapa"] {
            let tab = app.buttons["aba-\(page)"]
            XCTAssert(tab.waitForExistence(timeout: 10), page)
            tab.tap()
            XCTAssert(tab.isSelected, page)
            // What the game keeps about the player can be read inside it.
            if page == "Ajustes" { XCTAssert(app.staticTexts["privacidade"].waitForExistence(timeout: 5)) }
            if page == "Ajustes" { XCTAssert(app.descendants(matching: .any)["contato"].firstMatch.exists, "nobody to write to") }
        }
        app.buttons["Onde estou"].tap()
        app.descendants(matching: .any)["mapa"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssert(app.buttons["Remover marca"].waitForExistence(timeout: 10))
        app.buttons["fechar"].tap()
        XCTAssert(app.buttons["pular"].waitForExistence(timeout: 10))
    }

    /// Any mission can be opened from its page, and left again.
    @MainActor func testAMissionOpensFromItsPageAndCanBeLeft() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostico-sem-heroi", "-qualidade", "0"]
        app.launch()
        XCTAssert(app.buttons["menu"].waitForExistence(timeout: 120), "the world did not load")
        app.buttons["menu"].tap()
        app.buttons["aba-Missões"].tap()
        let play = app.buttons["jogar-mc-sogra"]
        XCTAssert(play.waitForExistence(timeout: 10))
        play.tap()
        XCTAssert(app.descendants(matching: .any)["Vá com Simão até a casa dele"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["menu"].tap()
        app.buttons["aba-Missões"].tap()
        let leave = app.buttons["deixar-missao"]
        XCTAssert(leave.waitForExistence(timeout: 10))
        leave.tap()
        XCTAssertFalse(leave.waitForExistence(timeout: 2))
    }

    /// A new story opens with the film and the way down from the clouds, both can be left, and then he walks.
    @MainActor func testTheOpeningCanBeLeftAndTheGameBegins() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostico-sem-heroi", "-diagnostico-abertura", "-qualidade", "0"]
        app.launch()
        let leave = app.buttons["saltar-abertura"], menu = app.buttons["menu"]
        XCTAssert(leave.waitForExistence(timeout: 120), "no opening")
        XCTAssertFalse(menu.exists, "the game shows its buttons over the opening")
        // The film is private: without it the camera comes down at once.
        if app.descendants(matching: .any)["abertura"].firstMatch.exists {
            let verse = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Bíblia Livre ·")).firstMatch
            XCTAssert(verse.waitForExistence(timeout: 10), "no passage appeared")
            leave.tap()
            XCTAssert(app.buttons["Pular a chegada"].waitForExistence(timeout: 6))
        }
        if leave.exists { leave.tap() }
        XCTAssert(menu.waitForExistence(timeout: 15), "the game did not begin")
        XCTAssert(leave.waitForNonExistence(timeout: 3))
    }

    @MainActor func testMissingHeroIsAnErrorWithRetryAndNoSubstitute() throws {
        let app = XCUIApplication()
        app.launch()
        // With a saved game the first page says something else.
        let retry = app.buttons["Tentar novamente"], start = app.buttons.matching(NSPredicate(format: "label IN %@", ["Começar", "Continuar", "Explorar a região"])).firstMatch
        let found = retry.waitForExistence(timeout: 90) || start.exists
        XCTAssert(found)
        try XCTSkipIf(start.exists, "this machine has the private hero")
        retry.tap()
        XCTAssert(retry.waitForExistence(timeout: 90))
        XCTAssertFalse(app.buttons["pular"].exists)
    }
}
