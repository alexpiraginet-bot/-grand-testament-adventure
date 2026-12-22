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

    @MainActor func testMissingHeroIsAnErrorWithRetryAndNoSubstitute() throws {
        let app = XCUIApplication()
        app.launch()
        let retry = app.buttons["Tentar novamente"], start = app.buttons["Começar"]
        let found = retry.waitForExistence(timeout: 90) || start.exists
        XCTAssert(found)
        try XCTSkipIf(start.exists, "this machine has the private hero")
        retry.tap()
        XCTAssert(retry.waitForExistence(timeout: 90))
        XCTAssertFalse(app.buttons["pular"].exists)
    }
}
