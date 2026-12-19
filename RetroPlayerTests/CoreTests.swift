import Vision
import XCTest
import CoreImage
@testable import RetroPlayer

final class CoreTests: XCTestCase {
    func testWheelAccumulatesFastStepsAndCrossesZeroInBothDirections() {
        var wheel = WheelSteps()
        XCTAssertEqual(wheel.update(350), 0)
        XCTAssertEqual(wheel.update(4), 0)
        XCTAssertEqual(wheel.update(18), 1)
        XCTAssertEqual(wheel.remainder, 5.5, accuracy: 0.001)
        XCTAssertEqual(wheel.update(350), -1)
        XCTAssertEqual(wheel.update(270), -3)
        wheel.reset()
        XCTAssertEqual(wheel.update(-350), 0)
        XCTAssertEqual(wheel.update(350), 0)
        XCTAssertEqual(wheel.update(-20), -1)
        wheel.reset()
        XCTAssertEqual(wheel.update(.nan), 0)
        XCTAssertEqual(wheel.update(1), 0)
        XCTAssertEqual(wheel.update(73), 3)
    }

    func testPaidVersionKeepsLegacyAppearanceFeedbackAndQueue() throws {
        let queue = QueueSnapshot(ids: ["sample:window"], currentID: "sample:window", position: 12)
        var original = PlayerPreferences()
        original.appearance = Appearance(skin: .cassette, trim: .mint)
        original.click = false
        original.haptic = true
        original.savedQueue = queue
        original.recent = queue.ids

        let encoded = try JSONEncoder().encode(original)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy["firstPaywallSeen"] = true
        legacy["previews"] = ["used": ["cassette", "click"]]
        let restored = try JSONDecoder().decode(PlayerPreferences.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertEqual(restored.appearance, original.appearance)
        XCTAssertFalse(restored.click)
        XCTAssertTrue(restored.haptic)
        XCTAssertEqual(restored.savedQueue, queue)
        XCTAssertEqual(restored.recent, queue.ids)
        XCTAssertTrue(PlayerPreferences().click)
        XCTAssertTrue(PlayerPreferences().haptic)
    }

    func testSkinCodeAllowsOnlyWhitelistedVersionSkinAndTrim() {
        let look = Appearance(skin: .mint, trim: .mustard)
        XCTAssertEqual(SkinCode.decode(" " + SkinCode.encode(look) + "\n"), look)
        XCTAssertEqual(SkinCode.decode(SkinCode.encode(Appearance())), Appearance())
        func code(_ json: String) -> String { "RP1:" + Data(json.utf8).base64EncodedString() }
        let rejected = [
            "RP2:eyJ2IjoxfQ==", "RP1:@invalid", "RP1:" + String(repeating: "a", count: 300),
            code(#"{"v":2,"skin":"mint","trim":"mustard"}"#),
            code(#"{"v":1,"skin":"silver","trim":"original"}"#),
            code(##"{"v":1,"skin":"coral","trim":"#FF00FF"}"##),
            code(#"{"v":1,"skin":"coral","trim":255}"#),
            code(#"{"v":1,"skin":"coral","trim":"mint","unlock":true}"#),
            code(#"{"v":1,"skin":"coral"}"#),
            code(#"{"v":true,"skin":"coral","trim":"original"}"#)
        ]
        for invalid in rejected { XCTAssertNil(SkinCode.decode(invalid), invalid) }
    }

    func testEachMilestoneFiresOnceAtItsOwnThreshold() {
        var progress = ListeningProgress()
        XCTAssertEqual(progress.record(seconds: 29.999, day: "one"), [])
        XCTAssertEqual(progress.count, 0)
        XCTAssertEqual(progress.days.count, 0)
        for day in 1...6 { XCTAssertEqual(progress.record(seconds: 30, day: "\(day)"), []) }
        XCTAssertEqual(progress.record(seconds: 30, day: "7"), [.days])
        progress.dismiss(.days)
        for _ in 8...99 { XCTAssertEqual(progress.record(seconds: 45, day: "7"), []) }
        XCTAssertEqual(progress.count, 99)
        XCTAssertEqual(progress.record(seconds: 30, day: "7"), [.tracks])
        XCTAssertEqual(progress.pending, [.tracks])
        progress.dismiss(.tracks)
        XCTAssertEqual(progress.record(seconds: 30, day: "8"), [])
        XCTAssertTrue(progress.pending.isEmpty)
        XCTAssertEqual(progress.earned, [.days, .tracks])
    }

    func testListeningMeterDiscardsSeekAndRatingIsLimitedToOnePerVersion() {
        var meter = PlaybackMeter()
        XCTAssertFalse(meter.observe(advance: 35, elapsed: 0.4))
        XCTAssertFalse(meter.observe(advance: 19, elapsed: 19.1))
        XCTAssertFalse(meter.observe(advance: -12, elapsed: 1))
        XCTAssertTrue(meter.observe(advance: 11, elapsed: 11.2))
        XCTAssertFalse(meter.observe(advance: 1, elapsed: 1))

        var progress = ListeningProgress()
        for _ in 0..<9 { progress.record(seconds: 31, day: "1") }
        progress.record(seconds: 30, day: "2")
        XCTAssertFalse(progress.canRequestReview(version: "1.0"))
        progress.record(seconds: 30, day: "3")
        XCTAssertTrue(progress.canRequestReview(version: "1.0"))
        progress.markReviewRequested(version: "1.0")
        XCTAssertFalse(progress.canRequestReview(version: "1.0"))
        XCTAssertTrue(progress.canRequestReview(version: "1.1"))
    }

    func testQueueRestoreKeepsOrderRemovesInvalidAndRepairsMissingSelection() {
        let queue = QueueSnapshot(ids: ["library:1", "library:2", "library:3", "library:3"],
                                  currentID: "library:2", position: 27)
        let survivors: Set<String> = ["library:1", "library:3"]
        XCTAssertEqual(queue.restored(valid: survivors),
                       QueueSnapshot(ids: ["library:1", "library:3"], currentID: "library:3", position: 0))
        XCTAssertEqual(queue.restored(valid: ["library:2"]),
                       QueueSnapshot(ids: ["library:2"], currentID: "library:2", position: 27))
        XCTAssertNil(queue.restored(valid: ["sample:midnight"]))
        let damaged = QueueSnapshot(ids: ["library:1"], currentID: "library:1", position: .infinity)
        XCTAssertEqual(damaged.restored(valid: survivors)?.position, 0)
    }

    @MainActor
    func testShareCardRendersAtRequiredPixelsAndQRContainsConfiguredURL() async throws {
        XCTAssertNil(StoreLink.url(for: "__APP_STORE_ID__"))
        let url = try XCTUnwrap(StoreLink.url(for: "1234567890"))
        let card = ShareCard(appearance: Appearance(), milestone: nil, track: nil, qrURL: url)
        let image = try XCTUnwrap(card.image()?.cgImage)
        XCTAssertEqual(image.width, 1080)
        XCTAssertEqual(image.height, 1350)
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let messages = detector.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertTrue(messages.contains(url.absoluteString), "Decoded: \(messages)")
    }
}

extension CoreTests {
    func testTapeSideShareFollowsWholeSideNotSingleTrack() {
        let durations: [TimeInterval] = [210, 240, 228, 250, 230, 260, 240, 222]
        let share = TapeSide.playedShare(durations: durations, index: 2, position: 76)
        XCTAssertEqual(share, 526.0 / 1880.0, accuracy: 0.0001)
        XCTAssertEqual(TapeSide.playedShare(durations: [], index: 0, position: 10), 0)
        XCTAssertEqual(TapeSide.playedShare(durations: [100], index: 0, position: 500), 1)
        XCTAssertEqual(TapeSide.playedShare(durations: [100, .nan], index: 1, position: 5), 1)
    }

    func testTapeReelsFitSEStandardAndProMaxWidths() {
        for (screen, height) in [(CGFloat(375), CGFloat(230)), (393, 260), (440, 300)] {
            let width = screen - 2 * 17 - 2 * 14 - 2 * 12 - 2 * 20
            let k = TapeSide.scale(areaWidth: width, areaHeight: height)
            let big = TapeSide.diameter(share: 1, scale: k)
            let both = TapeSide.diameter(share: 0.3, scale: k) + TapeSide.diameter(share: 0.7, scale: k)
            XCTAssertLessThanOrEqual(big, height * 0.94, "screen \(screen)")
            XCTAssertLessThanOrEqual(both, width * 1.06, "screen \(screen)")
            XCTAssertGreaterThanOrEqual(TapeSide.diameter(share: 0, scale: k), 36, "reel too small on \(screen)")
        }
        XCTAssertEqual(TapeSide.scale(areaWidth: 267, areaHeight: 260), 1.405, accuracy: 0.01)
        XCTAssertEqual(TapeSide.scale(areaWidth: 0, areaHeight: 100), 0.6)
        XCTAssertEqual(TapeSide.diameter(share: .nan, scale: 1), 60)
    }

    func testStageLayoutByWidth() {
        XCTAssertEqual(StageLayout.decide(width: 599, unfolded: true, arrangementAvailable: true, splitPreview: false), .single)
        XCTAssertEqual(StageLayout.decide(width: 600, unfolded: true, arrangementAvailable: true, splitPreview: false), .arrangement)
        XCTAssertEqual(StageLayout.decide(width: 600, unfolded: false, arrangementAvailable: true, splitPreview: false), .sideBySide)
        XCTAssertEqual(StageLayout.decide(width: 600, unfolded: true, arrangementAvailable: false, splitPreview: false), .sideBySide)
        XCTAssertEqual(StageLayout.decide(width: 440, unfolded: false, arrangementAvailable: true, splitPreview: true), .stacked)
        XCTAssertEqual(StageLayout.decide(width: 440, unfolded: false, arrangementAvailable: true, splitPreview: false), .single)
        XCTAssertEqual(StageLayout.decide(width: 440, unfolded: true, arrangementAvailable: true, splitPreview: false), .single)
    }
}
