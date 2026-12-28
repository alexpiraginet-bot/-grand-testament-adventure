import XCTest

/// Looks for what a person with other eyes, other hands or another iPhone would stumble over, with the audit that Xcode brings along, on every page
/// and in the game, upright and on its side, in the usual size of text and in the largest. And somebody plays who presses whatever is there.
/// `TEST_RUNNER_MINUTOS=10 xcodebuild test …` lets him play longer, `TEST_RUNNER_SEMENTE=7` makes him another one.
final class AuditoriaTests: XCTestCase {
    private static let giant = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private var found: [String] = []

    override func setUp() { continueAfterFailure = true; found = [] }

    @MainActor private func open(_ more: [String] = []) throws -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-diagnostico-sem-heroi", "-qualidade", "0"] + more
        app.launch()
        XCTAssert(app.buttons["menu"].waitForExistence(timeout: 120), "the world did not load")
        return app
    }

    /// Writes down what the audit finds and goes on, so that one run shows everything.
    @MainActor private func audit(_ app: XCUIApplication, _ page: String, _ kinds: XCUIAccessibilityAuditType) throws {
        var count = 0
        // Until the page has come to rest, and the chosen name its ground, words are not where and how the picture shows them. Then one picture serves all.
        Thread.sleep(forTimeInterval: 1.5)
        let picture = kinds.contains(.contrast) ? Picture(app.screenshot()) : nil, scroll = app.scrollViews.firstMatch
        let shown = scroll.exists ? scroll.frame : app.windows.firstMatch.frame
        var pale: [(XCUIElement, String, String)] = []
        /// Words that the edge of the page cuts, or that lie beyond it, are read after the next stroke of the finger.
        @MainActor func isBeyond(_ e: XCUIElement, _ f: CGRect) -> Bool {
            if shown.contains(f) { return false }
            let part = f.intersection(shown)
            return part.isNull ? !e.isHittable : part.height < 0.7 * f.height
        }
        try app.performAccessibilityAudit(for: kinds) { issue in
            let e = issue.element, f = e?.frame ?? .zero
            // The world behind the buttons is a picture that moves.
            if e?.identifier == "mundo" { return true }
            // Without an element and a place nobody can look at it: it is told and not counted.
            if e == nil { print("AUDITORIA | \(page) | \(issue.compactDescription) | sem elemento nem lugar"); return true }
            // On 27/12/2026 the audit complained of words of 15 to 1. What counts is what the eye gets, so it is measured in the picture.
            if issue.auditType == .contrast, let e {
                if isBeyond(e, f) || picture?.contrast(in: f) ?? 0 >= 4.5 { return true }
                pale.append((e, String(e.label.prefix(60)), issue.compactDescription))
                return true
            }
            count += 1
            self.found.append("AUDITORIA | \(page) | \(issue.compactDescription) | \(e?.identifier ?? "-") | \(e?.label.prefix(60) ?? "-") | \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))")
            return true
        }
        // Whatever looked pale is measured when the audit is over and the page stands still, up to three times. On 28/12/2026 a dark red word on ivory
        // still came out as 1.0 to 1 on GitHub's Mac, the ground alone, where the same button drawn by hand has 11 to 1. Nobody sees that screen, so
        // the test tells what is on it: the colours of the box, and the whole screen in letters, the darker the heavier.
        for (e, label, what) in pale {
            var best: Double?, place = CGRect.zero, isAway = false, last: Picture?
            for _ in 0..<3 where best ?? 0 < 4.5 && !isAway {
                Thread.sleep(forTimeInterval: 0.7)
                guard e.exists else { continue }
                let before = e.frame, now = Picture(app.screenshot())
                guard e.exists, e.frame == before else { continue }
                last = now
                (place, isAway) = (before, isBeyond(e, before) || before.intersection(app.windows.firstMatch.frame).isNull)
                if !isAway, let ratio = now?.contrast(in: before) { best = max(best ?? 0, ratio) }
            }
            if isAway || best ?? 0 >= 4.5 { continue }
            count += 1
            let seen = best.map { String(format: "%.1f:1", $0) } ?? "sem medida"
            found.append("AUDITORIA | \(page) | \(what) \(seen) | \(label) | \(Int(place.minX)),\(Int(place.minY)) \(Int(place.width))x\(Int(place.height))"
                         + " | cores \(last?.colours(in: place) ?? "-") | tela \(last?.sketch() ?? "-")")
        }
        // Two buttons on top of each other, or one that leaves the screen.
        let window = app.windows.firstMatch.frame, buttons = app.buttons.allElementsBoundByIndex.filter(\.isHittable).map { ($0.identifier.isEmpty ? $0.label : $0.identifier, $0.frame) }
        for (i, a) in buttons.enumerated() {
            if a.1.minX < window.minX - 1 || a.1.maxX > window.maxX + 1 { count += 1; found.append("AUDITORIA | \(page) | botão fora da tela | \(a.0) | \(a.1)") }
            for b in buttons[(i + 1)...] {
                // What scrolls goes under the row of pages and the head of the page.
                if [a.0, b.0].contains(where: { $0.hasPrefix("aba-") || $0 == "fechar" }) { continue }
                let both = a.1.intersection(b.1)
                if !both.isNull, both.width > 4, both.height > 4, !a.1.contains(b.1), !b.1.contains(a.1) { count += 1; found.append("AUDITORIA | \(page) | botões um sobre o outro | \(a.0) e \(b.0) | \(both)") }
            }
        }
        if count > 0 {
            let picture = XCTAttachment(screenshot: app.screenshot())
            (picture.name, picture.lifetime) = ("auditoria-\(page)", .keepAlways)
            add(picture)
        }
    }

    private func report() {
        for line in found { print(line) }
        XCTAssert(found.isEmpty, "\(found.count) findings: " + found.joined(separator: " ;; "))
    }

    @MainActor private func everyPage(_ app: XCUIApplication, _ name: String) throws {
        let pages: XCUIAccessibilityAuditType = [.contrast, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
        try audit(app, name + " jogo", [.hitRegion, .sufficientElementDescription, .textClipped, .trait])
        app.buttons["menu"].tap()
        for page in ["Mapa", "Jornada", "Missões", "Bíblia", "Ofícios", "Ajustes"] {
            let tab = app.buttons["aba-\(page)"]
            guard tab.waitForExistence(timeout: 10), tab.isHittable else { found.append("AUDITORIA | \(name) | a aba \(page) não pode ser tocada"); continue }
            tab.tap()
            try audit(app, "\(name) \(page)", pages)
            app.swipeUp()
            try audit(app, "\(name) \(page) mais abaixo", pages)
        }
        let close = app.buttons["fechar"]
        if close.isHittable { close.tap() } else { found.append("AUDITORIA | \(name) | o botão de fechar não pode ser tocado") }
        if !app.buttons["pular"].waitForExistence(timeout: 10) { found.append("AUDITORIA | \(name) | não se volta ao jogo") }
    }

    @MainActor func testEveryPageInTheUsualText() throws {
        let app = try open()
        try everyPage(app, "normal em pé")
        XCUIDevice.shared.orientation = .landscapeLeft
        try everyPage(app, "normal deitado")
        report()
    }

    @MainActor func testEveryPageInTheLargestText() throws {
        let app = try open(Self.giant)
        try everyPage(app, "gigante em pé")
        XCUIDevice.shared.orientation = .landscapeLeft
        try everyPage(app, "gigante deitado")
        report()
    }

    /// He holds the stick this way and that, turns the picture, jumps, and presses whatever the game offers him: greeting, helping, riding, sitting.
    /// Nothing is right or wrong for him. The app must still be there at the end, and he must have come away from where he began.
    @MainActor func testSomebodyPressesWhateverIsThere() throws {
        let words = ProcessInfo.processInfo.environment, minutes = Double(words["MINUTOS"] ?? "") ?? 2
        var seed = UInt64(words["SEMENTE"] ?? "") ?? 1
        func dice(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        XCUIDevice.shared.orientation = .portrait
        // The real hero where this machine has him.
        let app = XCUIApplication()
        // His story opens with a film of a minute, and here the minutes belong to the play.
        app.launchArguments = ["-diagnostico-sem-abertura"]
        app.launch()
        let start = app.buttons.matching(NSPredicate(format: "label IN %@", ["Começar", "Continuar", "Explorar a região"])).firstMatch
        try XCTSkipUnless(start.waitForExistence(timeout: 120), "this machine has no private hero")
        start.tap()
        XCTAssert(app.buttons["pular"].waitForExistence(timeout: 30))
        let quiet: Set = ["menu", "pular", "ritmo", "radar", "trocar", "gestos"], end = Date().addingTimeInterval(minutes * 60)
        var pressed: [String: Int] = [:], steps: [String] = []
        while Date() < end {
            guard app.state == .runningForeground else { break }
            let stick = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.86))
            switch dice(10) {
            case 0...4:
                // Mostly ahead, hard enough to run.
                let a = dice(3) == 0 ? Double(dice(628)) / 100 : Double(dice(120) - 60) / 100
                steps.append(String(format: "anda %.1f", a))
                stick.press(forDuration: 0.05, thenDragTo: stick.withOffset(CGVector(dx: 62 * sin(a), dy: -62 * cos(a))), withVelocity: .fast, thenHoldForDuration: Double(1 + dice(4)))
            case 5, 6:
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.45))
                steps.append("vira")
                from.press(forDuration: 0.02, thenDragTo: from.withOffset(CGVector(dx: CGFloat(dice(260) - 130), dy: CGFloat(dice(60) - 30))))
            case 7: if app.buttons["pular"].isHittable { steps.append("pula"); app.buttons["pular"].tap() }
            default:
                // Whatever stands there now: "Falar", "Ajudar", "Montar", "Sentar", "Começar: …".
                // They come and go while he looks, so he reads the screen once and presses the place that he saw, as a finger does.
                guard let seen = try? app.snapshot() else { continue }
                let offers = Self.buttons(seen).filter { !quiet.contains($0.identifier) && $0.isEnabled && seen.frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
                guard !offers.isEmpty else { continue }
                let b = offers[dice(offers.count)], name = b.label
                let spot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.0)).withOffset(CGVector(dx: b.frame.midX - seen.frame.minX, dy: b.frame.midY - seen.frame.minY))
                steps.append("aperta \(name)")
                pressed[name, default: 0] += 1
                if dice(3) == 0 { spot.press(forDuration: 1.6) } else { spot.tap() }
            }
        }
        print("JOGADOR | \(steps.count) gestos | " + pressed.sorted { $0.key < $1.key }.map { "\($0.key) ×\($0.value)" }.joined(separator: " · "))
        XCTAssertEqual(app.state, .runningForeground, "the app is gone after: " + steps.suffix(12).joined(separator: ", "))
        let picture = XCTAttachment(screenshot: app.screenshot())
        (picture.name, picture.lifetime) = ("jogador-no-fim", .keepAlways)
        add(picture)
    }

    @MainActor private static func buttons(_ e: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        (e.elementType == .button ? [e] : []) + e.children.flatMap { buttons($0) }
    }
}

/// The colours that are really on the screen.
private struct Picture {
    private let bytes: [UInt8], width: Int, height: Int
    /// Points to pixels.
    private static let scale = 2.0

    init?(_ shot: XCUIScreenshot) {
        let image = shot.image, format = UIGraphicsImageRendererFormat()
        format.scale = Self.scale
        // Drawn once more, because the picture of a phone on its side comes turned.
        guard let upright = UIGraphicsImageRenderer(size: image.size, format: format).image(actions: { _ in image.draw(at: .zero) }).cgImage else { return nil }
        (width, height) = (upright.width, upright.height)
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let (w, h) = (width, height)
        let isDrawn = data.withUnsafeMutableBytes { p in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(upright, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard isDrawn else { return nil }
        bytes = data
    }

    /// Between the most frequent colour, the ground, and the one that stands out most from it, the heart of the letters. Nothing for an empty box.
    func contrast(in box: CGRect) -> Double? {
        let x = max(0, Int(box.minX * Self.scale))..<max(0, min(width, Int(box.maxX * Self.scale))), y = max(0, Int(box.minY * Self.scale))..<max(0, min(height, Int(box.maxY * Self.scale)))
        guard x.count > 4, y.count > 4 else { return nil }
        var often: [Int: Int] = [:]
        for j in y { for i in x { let k = (j * width + i) * 4; often[Int(bytes[k] >> 3) << 10 | Int(bytes[k + 1] >> 3) << 5 | Int(bytes[k + 2] >> 3), default: 0] += 1 } }
        guard let ground = often.max(by: { $0.value < $1.value })?.key else { return nil }
        let least = max(4, x.count * y.count / 500), g = Self.light(ground)
        return often.filter { $0.value >= least }.map { (max(Self.light($0.key), g) + 0.05) / (min(Self.light($0.key), g) + 0.05) }.max()
    }

    /// The five most frequent colours of a box, each with its share of a hundred.
    func colours(in box: CGRect) -> String {
        let x = max(0, Int(box.minX * Self.scale))..<max(0, min(width, Int(box.maxX * Self.scale))), y = max(0, Int(box.minY * Self.scale))..<max(0, min(height, Int(box.maxY * Self.scale)))
        guard !x.isEmpty, !y.isEmpty else { return "fora da foto de \(width)x\(height)" }
        var often: [Int: Int] = [:]
        for j in y { for i in x { let k = (j * width + i) * 4; often[Int(bytes[k]) << 16 | Int(bytes[k + 1]) << 8 | Int(bytes[k + 2]), default: 0] += 1 } }
        let all = Double(x.count * y.count)
        return often.sorted { $0.value > $1.value }.prefix(5).map { String(format: "%06x %.2f", $0.key, 100 * Double($0.value) / all) }.joined(separator: ", ")
    }

    /// The screen in letters, one for every 10 by 20 points, by the darkest place in each: words, buttons and what covers them can be told apart.
    func sketch() -> String {
        let marks = Array(" .,-=+*#&@"), w = Int(10 * Self.scale), h = Int(20 * Self.scale)
        return stride(from: 0, to: height, by: h).map { top in
            String(stride(from: 0, to: width, by: w).map { left -> Character in
                var least = 255
                for j in top..<min(height, top + h) { for i in left..<min(width, left + w) { let k = (j * width + i) * 4; least = min(least, (Int(bytes[k]) * 2 + Int(bytes[k + 1]) * 7 + Int(bytes[k + 2])) / 10) } }
                return marks[min(marks.count - 1, (255 - least) * marks.count / 256)]
            })
        }.joined(separator: "/")
    }

    private static func light(_ key: Int) -> Double {
        zip([10, 5, 0], [0.2126, 0.7152, 0.0722]).reduce(0) { sum, part in
            let v = Double((key >> part.0 & 31) << 3 | 4) / 255
            return sum + part.1 * (v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4))
        }
    }
}
