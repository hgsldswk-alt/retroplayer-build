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
        let locales = ["en": "en_US", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "ja": "ja_JP", "de": "de_DE", "nl": "nl_NL"]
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
        if !match.waitForExistence(timeout: 6) {
            let got = app.descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex
                .map { "label=\($0.label) value=\(String(describing: $0.value))" }.joined(separator: " | ")
            XCTFail("\(id) should show \(text); got: \(got.isEmpty ? "no element" : got)")
        }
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

    func testDuoInnerDisplaySplit() throws {
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(device.contains("Duo"), "not an iPhone Duo simulator")
        launch()
        XCTAssertTrue(element("play.wheel").waitForExistence(timeout: 10))
        let state = element("duo.state").label
        if state.contains("hinge=closed") {
            XCTAssertFalse(element("duo.library").exists, "folded Duo outer screen shows the player alone; state: \(state)")
            let folded = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            folded.name = "duo-folded"; folded.lifetime = .keepAlways; add(folded)
            throw XCTSkip("Duo simulator is folded (\(state)); inner-display split cannot be verified in the cloud")
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "duo-inner-split"; shot.lifetime = .keepAlways; add(shot)
        if !element("library.title").waitForExistence(timeout: 5) {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "duo-tree"; tree.lifetime = .keepAlways; add(tree)
            XCTFail("unfolded Duo should show the library beside the player; state: \(element("duo.state").label); tree: \(app.debugDescription.split(separator: "\n").filter { $0.contains("identifier") }.map { String($0.trimmingCharacters(in: .whitespaces).prefix(140)) }.suffix(40).joined(separator: " ¦ "))")
        }
    }
    func testSplitPreviewShowsPlayerAndLibrary() throws {
        launch(extra: ["-split-preview"])
        let wheel = element("play.wheel")
        let title = element("library.title")
        XCTAssertTrue(wheel.waitForExistence(timeout: 10))
        if !title.waitForExistence(timeout: 10) {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "split-tree"; tree.lifetime = .keepAlways; add(tree)
            XCTFail("library.title missing in split preview (tree attached)")
            return
        }
        XCTAssertFalse(element("library.close").exists, "embedded library has no close button")
        let library = element("duo.library").frame, window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(wheel.frame.minY, library.minY, "player above the library")
        XCTAssertTrue(window.intersects(library) && window.contains(CGPoint(x: wheel.frame.midX, y: wheel.frame.midY)),
                      "both visible; wheel=\(wheel.frame) library=\(library) window=\(window)")
        XCTAssertLessThan(title.frame.minY, window.maxY, "player above the library; wheel=\(wheel.frame) title=\(title.frame) library=\(element("duo.library").frame) window=\(app.windows.firstMatch.frame) state=\(element("duo.state").label)")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "duo-split"; shot.lifetime = .keepAlways; add(shot)
    }
    func testRegularPhoneShowsPlayerOnly() throws {
        launch()
        XCTAssertTrue(element("play.wheel").waitForExistence(timeout: 10))
        XCTAssertFalse(element("duo.library").exists)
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
        expectText("lcd.position", contains: "3 / 5")  // 12-07 磁带机皮肤 deck 加进皮肤列表：4 → 5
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
        let playingLabels = ["en": "Playing", "zh-Hans": "播放中", "zh-Hant": "播放中", "ja": "再生中", "de": "Läuft", "nl": "Speelt nu"]
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "de", "nl"] {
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
            XCTAssertTrue(element("skins.swatch.mint").waitForExistence(timeout: 6))
            try shot("store-\(language)-" + "03-skin-flip")
            app.terminate()
        }
    }
}

extension FlowUITests {
    func testTapeDeckSkinKeysAndMenu() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(el("play.wheel-menu").waitForExistence(timeout: 10))
        el("play.wheel-menu").tap()
        XCTAssertTrue(el("menu.skins").waitForExistence(timeout: 6)); el("menu.skins").tap()
        XCTAssertTrue(el("skins.swatch.deck").waitForExistence(timeout: 6)); el("skins.swatch.deck").tap()
        XCTAssertTrue(el("deck.play").waitForExistence(timeout: 8), "tape deck keys should replace the click wheel")
        XCTAssertFalse(el("play.wheel-menu").exists)
        XCTAssertTrue(el("deck.sideProgress").exists, "side progress line (whole album) is shown")
        el("deck.play").tap()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "deck-play"; shot.lifetime = .keepAlways; add(shot)
        el("deck.menu").tap()
        XCTAssertTrue(el("deck.up").waitForExistence(timeout: 5), "MENU turns keys into up/down/ok/back")
        let menuShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        menuShot.name = "deck-menu"; menuShot.lifetime = .keepAlways; add(menuShot)
        el("deck.back").tap()
        XCTAssertTrue(el("deck.play").waitForExistence(timeout: 5))
        XCTAssertTrue(el("deck.queue").isHittable)
    }
}
