import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    private func launch(_ language: String = "en", extra: [String] = []) {
        app = XCUIApplication()
        let locales = ["en": "en_US", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "ja": "ja_JP"]
        app.launchArguments = ["-seed", "-AppleLanguages", "(\(language))", "-AppleLocale", locales[language] ?? "en_US"] + extra
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, scroll: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(id)
        if scroll {
            _ = target.waitForExistence(timeout: 2)
            for _ in 0..<5 {
                if target.exists && target.isHittable { break }
                app.swipeUp()
            }
        }
        let predicate = NSPredicate { _, _ in target.exists && target.isHittable }
        let hittable = XCTNSPredicateExpectation(predicate: predicate, object: target)
        guard XCTWaiter.wait(for: [hittable], timeout: 7) == .completed else {
            if target.exists, !target.frame.isEmpty, app.frame.contains(target.frame) {
                target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                return
            }
            let state = target.exists ? "exists but is not hittable, frame \(target.frame)" : "does not exist"
            XCTFail("\(id) \(state)", file: file, line: line)
            return
        }
        target.tap()
    }

    private func expectText(_ id: String, contains text: String) {
        let match = app.descendants(matching: .any)
            .matching(identifier: id)
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 6), "\(id) should show \(text)")
    }

    private func turnWheel() {
        let wheel = element("play.wheel")
        XCTAssertTrue(wheel.waitForExistence(timeout: 6))
        let start = wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.69, dy: 0.17))
        let end = wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.31))
        start.press(forDuration: 0.06, thenDragTo: end)
    }

    private func advanceLCD(_ steps: Int) {
        for _ in 0..<steps { tap("play.next") }
    }

    private func shot(_ name: String, screen: XCUIScreenshot? = nil) throws {
        let screenshot = screen ?? app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let path = ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? ProcessInfo.processInfo.environment["TEST_RUNNER_SHOTS_DIR"] {
            do {
                let root = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                try screenshot.pngRepresentation.write(to: root.appendingPathComponent(name + ".png"))
            } catch {
                add(XCTAttachment(string: "Use xcresult attachment: \(error)"))
            }
        }
    }

    func testReviewDemo() throws {
        launch()
        expectText("play.track-title", contains: "Tidal Reply")
        try shot("review-01-ready")

        turnWheel()
        expectText("play.status", contains: "Selected")
        expectText("play.track-title", contains: "Before the Last Train")
        try shot("review-02-selected")

        tap("play.center")
        expectText("play.status", contains: "Playing")
        try shot("review-03-lit")

        tap("play.wheel-menu")
        turnWheel()
        expectText("lcd.position", contains: "2 /")
        tap("play.center")
        advanceLCD(2)
        expectText("lcd.position", contains: "3 / 4")
        tap("skins.swatch.mint")
        expectText("play.skin", contains: "Mint")
        expectText("play.track-title", contains: "Before the Last Train")
        expectText("play.status", contains: "Playing")
        try shot("review-04-skin")
    }

    func testLibrarySettingsAndSharingFlow() throws {
        let skinCode = "RP1:" + Data(#"{"v":1,"skin":"cassette","trim":"blue"}"#.utf8).base64EncodedString()
        launch(extra: ["-skin-code", skinCode])

        tap("play.wheel-menu")
        tap("play.center")
        turnWheel()
        expectText("lcd.position", contains: "2 / 3")
        tap("play.center")
        expectText("play.track-title", contains: "Before the Last Train")

        tap("play.wheel-menu")
        tap("menu.library")
        tap("lcd.library-tools")
        tap("library.search")
        element("library.search").typeText("Blue Window\n")
        XCTAssertTrue(element("library.track.sample:window").waitForExistence(timeout: 7))
        XCTAssertFalse(element("library.track.sample:coastline").exists)
        try shot("flow-library-search")
        tap("library.track.sample:window")
        expectText("play.track-title", contains: "Blue Window")

        tap("play.settings")
        let click = element("feedback.click")
        XCTAssertEqual(click.value as? String, "1")
        click.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(click.value as? String, "0")
        XCTAssertTrue(element("feedback.haptic").exists)
        XCTAssertTrue(element("settings.restore").exists)
        try shot("flow-settings")
        tap("skins.import")
        tap("code.preview")
        expectText("code.preview-skin", contains: "Clear Cassette")
        try shot("flow-skin-code")
        tap("code.apply", scroll: true)
        expectText("play.skin", contains: "Clear Cassette")
        expectText("play.track-title", contains: "Blue Window")
        expectText("play.status", contains: "Playing")

        tap("play.share")
        XCTAssertTrue(element("share.preview").waitForExistence(timeout: 7))
        let privacy = element("share.include-track")
        XCTAssertEqual(privacy.value as? String, "0")
        privacy.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(privacy.value as? String, "1")
        XCTAssertTrue(element("share.send").exists)
        try shot("flow-share")
        tap("share.close")

        tap("play.wheel-menu")
        tap("menu.recent")
        tap("lcd.recent.sample:coastline")
        expectText("play.track-title", contains: "Before the Last Train")
        tap("play.wheel-menu")
        advanceLCD(3)
        tap("play.queue")
        XCTAssertTrue(element("queue.track.sample:coastline").waitForExistence(timeout: 6))
        try shot("flow-queue")
        tap("queue.close")
        advanceLCD(1)
        tap("play.display")
        XCTAssertTrue(element("display.no-lyrics").waitForExistence(timeout: 6))
        try shot("flow-display")
    }

    func testStoreScreenshots() throws {
        let playingLabels = ["en": "Playing", "zh-Hans": "播放中", "zh-Hant": "播放中", "ja": "再生中"]
        for language in ["en", "zh-Hans", "zh-Hant", "ja"] {
            launch(language, extra: ["-store-shots", "-capture-skin-flip"])
            tap("play.center")
            expectText("play.status", contains: try XCTUnwrap(playingLabels[language]))
            try shot("store-\(language)-" + "01-device-playing")

            tap("play.wheel-menu")
            tap("play.center")
            XCTAssertTrue(element("lcd.track.sample:midnight").waitForExistence(timeout: 6))
            turnWheel()
            expectText("lcd.position", contains: "2 / 3")
            try shot("store-\(language)-" + "02-wheel-library")

            tap("play.wheel-menu")
            tap("menu.skins")
            advanceLCD(2)
            tap("skins.swatch.mint")
            XCTAssertTrue(element("play.flip-back").waitForExistence(timeout: 6))
            try shot("store-\(language)-" + "03-skin-flip")
            app.terminate()
        }
    }
}
