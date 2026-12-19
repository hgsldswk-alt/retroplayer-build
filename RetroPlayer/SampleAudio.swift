import AVFoundation
import CoreHaptics
import UIKit

@MainActor
final class SampleAudio: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    var finished: ((Bool) -> Void)?
    var isPlaying: Bool { player?.isPlaying ?? false }
    var position: TimeInterval { player?.currentTime ?? 0 }

    static func prepareMixing() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.ambient, mode: .default)
        try session.setActive(true)
    }

    func prepare(_ file: String, position: TimeInterval) -> Bool {
        guard let url = Self.audioURL(file),
              let next = try? AVAudioPlayer(contentsOf: url) else { return false }
        do { try Self.prepareMixing() } catch { return false }
        next.delegate = self
        next.currentTime = min(max(0, position), max(0, next.duration - 0.05))
        guard next.prepareToPlay() else { return false }
        player?.stop()
        player = next
        return true
    }

    static func audioURL(_ file: String) -> URL? {
        Bundle.main.url(forResource: file, withExtension: "wav")
            ?? Bundle.main.url(forResource: file, withExtension: "wav", subdirectory: "Samples")
    }

    func play() -> Bool {
        do { try Self.prepareMixing() } catch { return false }
        return player?.play() ?? false
    }

    func pause() { player?.pause() }
    func stop() {
        player?.stop()
        player = nil
    }
    func seek(_ seconds: TimeInterval) { player?.currentTime = seconds }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self, weak player] in
            guard let self, let player, self.player === player else { return }
            self.finished?(flag)
        }
    }
}

@MainActor
final class WheelFeedback {
    private var clicks: [AVAudioPlayer] = []
    private var clickIndex = 0
    private var nextClickTime: TimeInterval = 0
    private var engine: CHHapticEngine?
    private var hapticPattern: CHHapticPattern?
    private var hapticsRunning = false
    private var nextHapticTime: TimeInterval = 0

    func sound() -> Bool {
        if clicks.isEmpty, let url = SampleAudio.audioURL("wheel-click") {
            do {
                try SampleAudio.prepareMixing()
                clicks = try (0..<10).map { _ in
                    let click = try AVAudioPlayer(contentsOf: url)
                    click.prepareToPlay()
                    return click
                }
            } catch { return false }
        }
        guard !clicks.isEmpty else { return false }
        let player = clicks[clickIndex]
        clickIndex = (clickIndex + 1) % clicks.count
        player.currentTime = 0
        let clock = player.deviceCurrentTime
        let time = max(clock + 0.006, min(nextClickTime, clock + 0.20))
        guard player.play(atTime: time) else { return false }
        nextClickTime = time + 0.025
        return true
    }

    func vibration() -> Bool {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return Launch.seed
        }
        do {
            if engine == nil {
                let newEngine = try CHHapticEngine()
                newEngine.playsHapticsOnly = true
                newEngine.isAutoShutdownEnabled = true
                let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.32),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55)
                ], relativeTime: 0)
                hapticPattern = try CHHapticPattern(events: [event], parameters: [])
                newEngine.resetHandler = { [weak self] in
                    Task { @MainActor in self?.hapticsRunning = false }
                }
                newEngine.stoppedHandler = { [weak self] _ in
                    Task { @MainActor in self?.hapticsRunning = false }
                }
                engine = newEngine
            }
            guard let engine, let hapticPattern else { return false }
            if !hapticsRunning {
                try engine.start()
                hapticsRunning = true
                nextHapticTime = 0
            }
            let clock = engine.currentTime
            let time = max(clock + 0.006, min(nextHapticTime, clock + 0.20))
            let player = try engine.makePlayer(with: hapticPattern)
            try player.start(atTime: time)
            nextHapticTime = time + 0.025
            return true
        } catch {
            engine = nil
            hapticPattern = nil
            hapticsRunning = false
            return false
        }
    }

    func suspend() {
        for click in clicks { click.stop() }
        clicks = []
        clickIndex = 0
        nextClickTime = 0
        engine?.stop(completionHandler: nil)
        hapticsRunning = false
    }
}
