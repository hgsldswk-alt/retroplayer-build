import AVFoundation
import Combine
import Foundation
import MediaPlayer
import UIKit

enum MachineScreen: Equatable {
    case play, menu, library, recent, skins
}

enum Panel: Equatable {
    case library, settings, queue, display, share, importCode, help, milestone(Milestone)
}

enum RepeatSetting: CaseIterable {
    case off, all, one

    var title: String {
        switch self {
        case .off: return L.t("repeat.off")
        case .all: return L.t("repeat.all")
        case .one: return L.t("repeat.one")
        }
    }

    var mediaValue: MPMusicRepeatMode {
        switch self {
        case .off: return .none
        case .all: return .all
        case .one: return .one
        }
    }
}

@MainActor
final class PlaybackClock: ObservableObject {
    @Published fileprivate(set) var position: TimeInterval = 0
}

@MainActor
final class PlayerModel: ObservableObject {
    @Published private(set) var machineScreen: MachineScreen = .play
    @Published var panel: Panel?
    @Published private(set) var libraryState: LibraryState = .loading
    @Published private(set) var library = LibraryContent()
    @Published private(set) var demo = Launch.seed
    @Published private(set) var preferences: PlayerPreferences
    @Published private(set) var current: Track?
    @Published private(set) var highlighted: Track?
    let clock = PlaybackClock()
    private var position: TimeInterval {
        get { clock.position }
        set { if clock.position != newValue { clock.position = newValue } }
    }
    @Published private(set) var isPlaying = false
    @Published private(set) var isStarting = false
    @Published private(set) var queue: [Track] = [] {
        didSet { queueIDs = Set(queue.map(\.id)) }
    }
    @Published private(set) var externalQueue = false
    @Published private(set) var shuffle = false
    @Published private(set) var repeatSetting: RepeatSetting = .off
    @Published private(set) var message: String?
    @Published private(set) var feedbackMessage: String?
    @Published private(set) var libraryNeedsPermission = false
    @Published private(set) var screenActive = true

    private let store = LocalStore(defaults: .standard, testing: Launch.seed)
    private let samples = LibraryContent.samples()
    private let sampleAudio = SampleAudio()
    private let feedback = WheelFeedback()
    private lazy var system = MPMusicPlayerController.systemMusicPlayer
    private var observingSystem = false
    private var sampleSession = false
    private var managedSystemQueue = false
    private var pendingSystemStart: String?
    private var preparingSystem = false
    private var failedStartID: String?
    private var queueIDs: Set<String> = []
    private var playRequest = UUID()
    private var startCheck: Task<Void, Never>?
    private var libraryLoad: Task<Void, Never>?
    private var refreshAgain = false
    private var bag: Set<AnyCancellable> = []
    private var wheelChoices: [Track] = []
    private var highlightIndex: Int?
    private var meter = PlaybackMeter()
    private var measuredPosition: TimeInterval?
    private var measuredUptime: TimeInterval?
    private var lastSaved = -10.0
    private var sampleOrder: [String] = []

    init() {
        preferences = store.load()
        sampleAudio.finished = { [weak self] success in self?.finishSample(success: success) }
    }

    var appearance: Appearance { preferences.appearance }

    var visibleLibrary: LibraryContent { demo ? samples : library }

    var recentTracks: [Track] {
        preferences.recent.compactMap { visibleLibrary.byID[$0] }
    }

    var displayTrack: Track? { highlighted ?? current }
    var canOpenDisplay: Bool { current != nil || highlighted != nil }
    var canSeek: Bool { current != nil && !isStarting }
    func start() {
        if demo {
            libraryState = .ready
            if Launch.screenshots { preferences.recent = samples.tracks.map(\.id) }
            let seedPosition = Launch.screenshots ? 12.0 : 0
            setSample(samples.tracks[0], order: samples.tracks, position: seedPosition, play: false)
            return
        }
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                let raw = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
                if raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    self?.pauseForRouteChange()
                }
            }.store(in: &bag)
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                let raw = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
                if raw == AVAudioSession.InterruptionType.began.rawValue, self?.sampleSession == true {
                    self?.pauseForRouteChange()
                }
            }.store(in: &bag)
        refreshLibrary()
        if libraryState != .loading && libraryState != .ready,
           preferences.savedQueue?.ids.first?.hasPrefix("sample:") == true {
            useSamples()
        }
    }

    func show(_ screen: MachineScreen) {
        cancelHighlight()
        machineScreen = screen
    }

    func openLibraryTools() {
        panel = .library
        if !demo && libraryState == .unasked { requestLibrary() }
    }

    func requestLibrary() {
        guard !demo, MPMediaLibrary.authorizationStatus() == .notDetermined else { refreshLibrary(); return }
        guard !libraryNeedsPermission else { return }
        libraryNeedsPermission = true
        MPMediaLibrary.requestAuthorization { [weak self] _ in
            Task { @MainActor in
                self?.libraryNeedsPermission = false
                self?.refreshLibrary()
            }
        }
    }

    func refreshLibrary() {
        guard !Launch.seed else { return }
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized:
            guard libraryLoad == nil else { refreshAgain = true; return }
            beginMusicObservation()
            if !sampleSession { syncSystem() }
            if libraryState != .ready { libraryState = .loading }
            libraryLoad = Task { [weak self] in
                let snapshot = await Task.detached(priority: .userInitiated) { LibraryContent.read() }.value
                guard !Task.isCancelled, let self else { return }
                self.libraryLoad = nil
                guard MPMediaLibrary.authorizationStatus() == .authorized else {
                    self.refreshLibrary()
                    return
                }
                if let snapshot {
                    self.library = snapshot
                    self.libraryState = snapshot.tracks.isEmpty ? .empty : .ready
                    if !self.sampleSession {
                        self.syncSystem()
                        if self.current == nil { self.restoreQueue(from: snapshot) }
                        else { self.removeUnavailableFromQueue(in: snapshot) }
                    }
                } else { self.libraryState = .unavailable }
                if self.refreshAgain {
                    self.refreshAgain = false
                    self.refreshLibrary()
                }
            }
        case .notDetermined: forgetLibrary(state: .unasked)
        case .denied: forgetLibrary(state: .denied)
        case .restricted: forgetLibrary(state: .restricted)
        @unknown default: forgetLibrary(state: .unavailable)
        }
    }

    func useSamples() {
        demo = true
        show(.play)
        if panel == .library { panel = nil }
        if !sampleSession {
            let saved = preferences.savedQueue.flatMap { $0.restored(valid: Set(samples.byID.keys)) }
            let tracks = saved?.ids.compactMap { samples.byID[$0] } ?? samples.tracks
            guard let track = saved.flatMap({ samples.byID[$0.currentID] }) ?? tracks.first else { return }
            setSample(track, order: tracks, position: saved?.position ?? 0, play: false)
        }
    }

    func leaveSamples() {
        guard !Launch.seed else { return }
        if sampleSession {
            sampleAudio.stop()
            sampleSession = false
            isPlaying = false
            queue = []
            updateCurrent(nil, position: 0)
        }
        demo = false
        if preferences.savedQueue?.ids.first?.hasPrefix("sample:") == true {
            preferences.savedQueue = nil
            persist()
        }
        show(.library)
        refreshLibrary()
        if libraryState == .unasked { requestLibrary() }
    }

    func setDownloaded(_ enabled: Bool) {
        preferences.downloadedOnly = enabled
        cancelHighlight()
        persist()
    }

    func moveWheel(_ steps: Int) {
        guard steps != 0 else { return }
        for _ in 0..<abs(steps) { tickFeedback() }
        if highlightIndex == nil {
            let base = queue.isEmpty ? visibleLibrary.tracks : queue
            wheelChoices = preferences.downloadedOnly ? base.filter { $0.download == .local } : base
        }
        guard !wheelChoices.isEmpty else { return }
        let count = wheelChoices.count
        var index = highlightIndex ?? (current.flatMap { track in
            wheelChoices.firstIndex { $0.id == track.id }
        } ?? (steps > 0 ? -1 : 0))
        index = (index + steps % count + count) % count
        highlightIndex = index
        highlighted = wheelChoices[index]
    }

    func cancelHighlight() {
        highlighted = nil
        highlightIndex = nil
        wheelChoices = []
    }

    func center() {
        message = nil
        if let highlighted {
            startTrack(highlighted, in: wheelChoices)
        } else if let current {
            if isStarting { return }
            if isPlaying {
                if sampleSession { sampleAudio.pause() } else { system.pause() }
                isPlaying = false
                resetObservation()
                saveQueue()
            } else if sampleSession {
                isPlaying = playSample()
                if !isPlaying { message = L.t("play.failed") }
                else { markRecent(current) }
            } else if failedStartID == current.id || !managedSystemQueue && !externalQueue {
                startTrack(current, in: queue, resumeAt: position)
            } else {
                system.play()
                checkSystemStart(expected: current, resumeAt: 0)
            }
        } else if let track = visibleLibrary.tracks.first(where: { !preferences.downloadedOnly || $0.download == .local }) {
            let tracks = visibleLibrary.tracks.filter { !preferences.downloadedOnly || $0.download == .local }
            startTrack(track, in: tracks)
        } else {
            show(.library)
        }
    }

    func startTrack(_ track: Track, in tracks: [Track], resumeAt: TimeInterval = 0) {
        show(.play)
        if panel == .library { panel = nil }
        message = nil
        if track.sample != nil {
            setSample(track, order: tracks, position: resumeAt, play: true)
            return
        }
        guard let item = track.item, MPMediaLibrary.authorizationStatus() == .authorized else {
            show(.library)
            return
        }
        sampleAudio.stop()
        sampleSession = false
        failedStartID = nil
        let candidates = tracks.filter { $0.item != nil }
        var seen: Set<String> = []
        let unique = candidates.filter { seen.insert($0.id).inserted }
        queue = unique.contains(where: { $0.id == track.id }) ? unique : [track]
        externalQueue = false
        managedSystemQueue = true
        let descriptor = MPMusicPlayerMediaItemQueueDescriptor(itemCollection: MPMediaItemCollection(items: queue.compactMap(\.item)))
        descriptor.startItem = item
        beginMusicObservation()
        system.setQueue(with: descriptor)
        system.shuffleMode = shuffle ? .songs : .off
        system.repeatMode = repeatSetting.mediaValue
        updateCurrent(track, position: resumeAt)
        isPlaying = false
        pendingSystemStart = track.id
        preparingSystem = true
        isStarting = true
        let token = UUID()
        playRequest = token
        startCheck?.cancel()
        system.prepareToPlay { [weak self] issue in
            Task { @MainActor in
                guard let self, self.playRequest == token else { return }
                if issue != nil {
                    self.failSystemStart(expected: track)
                    return
                }
                self.preparingSystem = false
                if resumeAt > 0 && self.system.nowPlayingItem?.persistentID == item.persistentID {
                    self.system.currentPlaybackTime = self.clamped(resumeAt, for: track)
                }
                self.system.play()
                self.checkSystemStart(expected: track, resumeAt: resumeAt)
            }
        }
        schedulePlaybackCheck(expected: track, token: token)
        saveQueue()
    }

    func skip(_ direction: Int) {
        cancelHighlight()
        message = nil
        if sampleSession {
            advanceSample(direction, natural: false)
        } else if observingSystem, managedSystemQueue || externalQueue {
            if isStarting, !queue.isEmpty, let current,
               let index = queue.firstIndex(where: { $0.id == current.id }) {
                let next = (index + direction + queue.count) % queue.count
                startTrack(queue[next], in: queue)
                return
            }
            if direction > 0 { system.skipToNextItem() } else { system.skipToPreviousItem() }
            resetObservation()
            syncSystem()
        } else if !queue.isEmpty, let current, let index = queue.firstIndex(where: { $0.id == current.id }) {
            let next = (index + direction + queue.count) % queue.count
            startTrack(queue[next], in: queue)
        }
    }

    func stopToTrackStart() {
        if isPlaying { center() }
        seek(0)
    }

    @discardableResult
    func flipSide() -> Bool {
        let albums = library.albums.filter { !$0.tracks.isEmpty }
        guard !albums.isEmpty else { return false }
        let at = current.flatMap { track in albums.firstIndex { $0.tracks.contains { $0.id == track.id } } } ?? -1
        let next = albums[(at + 1) % albums.count]
        guard let first = next.tracks.first, next.tracks.first?.id != current?.id || albums.count > 1 else { return false }
        startTrack(first, in: next.tracks)
        return true
    }

    func seek(_ seconds: TimeInterval) {
        guard let current, canSeek else { return }
        let value = clamped(seconds, for: current)
        if sampleSession { sampleAudio.seek(value) }
        else if observingSystem, managedSystemQueue || externalQueue { system.currentPlaybackTime = value }
        position = value
        resetObservation()
        saveQueue()
    }

    func toggleShuffle() {
        shuffle.toggle()
        if sampleSession { rebuildSampleOrder(current: current?.id) }
        else if observingSystem { system.shuffleMode = shuffle ? .songs : .off }
    }

    func cycleRepeat() {
        let values = RepeatSetting.allCases
        if let index = values.firstIndex(of: repeatSetting) {
            repeatSetting = values[(index + 1) % values.count]
        }
        if observingSystem && !sampleSession { system.repeatMode = repeatSetting.mediaValue }
    }

    func foreground() {
        screenActive = true
        if !Launch.seed { refreshLibrary() }
        poll()
    }

    func background() {
        screenActive = false
        poll()
        if sampleSession, isPlaying {
            sampleAudio.pause()
            isPlaying = false
            resetObservation()
        }
        feedback.suspend()
        saveQueue()
    }

    func poll() {
        if sampleSession {
            if sampleAudio.isPlaying || abs(sampleAudio.position - position) < 2 {
                observePosition(sampleAudio.position, playing: sampleAudio.isPlaying)
            }
            isPlaying = sampleAudio.isPlaying
        } else if observingSystem {
            syncSystem()
        }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastSaved >= 8 {
            saveQueue()
            lastSaved = now
        }
    }

    func selectSkin(_ value: Appearance) {
        show(.play)
        panel = nil
        guard preferences.appearance != value else { return }
        preferences.appearance = value
        persist()
    }

    func feedbackEnabled(_ option: FeedbackOption) -> Bool {
        option == .click ? preferences.click : preferences.haptic
    }

    func setFeedback(_ option: FeedbackOption, enabled: Bool) {
        feedbackMessage = nil
        if option == .click { preferences.click = enabled } else { preferences.haptic = enabled }
        persist()
        if enabled && !performFeedback(option) { feedbackMessage = L.t("feedback.unavailable") }
    }

    func openDisplay() {
        guard canOpenDisplay else { return }
        panel = .display
    }

    func dismissPanel() {
        if case .milestone(let milestone) = panel {
            preferences.listening.dismiss(milestone)
            persist()
        }
        panel = nil
    }

    @discardableResult
    func presentMilestoneIfIdle() -> Bool {
        guard idle, let next = preferences.listening.pending.first else { return false }
        panel = .milestone(next)
        return true
    }

    var idle: Bool {
        screenActive && panel == nil && !isStarting && message == nil &&
        !libraryNeedsPermission && highlighted == nil && machineScreen == .play
    }

    func markReview(version: String) -> Bool {
        guard idle, reviewEligible(version: version) else { return false }
        preferences.listening.markReviewRequested(version: version)
        persist()
        return true
    }

    func reviewEligible(version: String) -> Bool {
        !Launch.seed && preferences.listening.canRequestReview(version: version)
    }

    func tickFeedback() {
        for option in FeedbackOption.allCases where feedbackEnabled(option) {
            _ = performFeedback(option)
        }
    }

    private func performFeedback(_ option: FeedbackOption) -> Bool {
        option == .click ? feedback.sound() : feedback.vibration()
    }

    private func forgetLibrary(state: LibraryState) {
        libraryLoad?.cancel()
        libraryLoad = nil
        refreshAgain = false
        if libraryState != state { libraryState = state }
        if !library.tracks.isEmpty { library = LibraryContent() }
        if !sampleSession, current?.item != nil {
            cancelStart()
            queue = []
            managedSystemQueue = false
            externalQueue = false
            failedStartID = nil
            isPlaying = false
            updateCurrent(nil, position: 0)
            cancelHighlight()
        }
    }

    private func beginMusicObservation() {
        guard !observingSystem else { return }
        observingSystem = true
        system.beginGeneratingPlaybackNotifications()
        for name in [Notification.Name.MPMusicPlayerControllerNowPlayingItemDidChange, .MPMusicPlayerControllerPlaybackStateDidChange] {
            NotificationCenter.default.publisher(for: name, object: system)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard self?.sampleSession == false else { return }
                    self?.syncSystem()
                }.store(in: &bag)
        }
        MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
        NotificationCenter.default.publisher(for: .MPMediaLibraryDidChange)
            .receive(on: DispatchQueue.main)
            .debounce(for: .milliseconds(400), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshLibrary() }
            .store(in: &bag)
    }

    private func syncSystem() {
        guard MPMediaLibrary.authorizationStatus() == .authorized, !sampleSession, !preparingSystem else { return }
        let state = system.playbackState
        let active = state == .playing
        guard let item = system.nowPlayingItem else {
            if !isStarting {
                if isPlaying {
                    isPlaying = false
                    meter = PlaybackMeter()
                }
                resetObservation()
            }
            if externalQueue {
                externalQueue = false
                updateCurrent(nil, position: 0)
            }
            return
        }
        let id = "library:\(item.persistentID)"
        if let pendingSystemStart, pendingSystemStart != id { return }
        if let failedStartID {
            if !active { return }
            self.failedStartID = nil
            if failedStartID != id { message = nil }
        }
        let track = library.byID[id] ?? (current?.id == id ? current : nil) ?? Track(item)
        let systemShuffle = system.shuffleMode == .songs || system.shuffleMode == .albums
        if !isStarting && shuffle != systemShuffle { shuffle = systemShuffle }
        if let mode = RepeatSetting.allCases.first(where: { $0.mediaValue == system.repeatMode }),
           repeatSetting != mode { repeatSetting = mode }
        let index = system.indexOfNowPlayingItem
        if managedSystemQueue && !isStarting &&
            (!queueIDs.contains(id) ||
             (!shuffle && queue.indices.contains(index) && queue[index].id != id)) {
            queue = []
            managedSystemQueue = false
        }
        if externalQueue == managedSystemQueue { externalQueue = !managedSystemQueue }
        let nextPosition = clamped(system.currentPlaybackTime, for: track)
        let previousID = current?.id
        if previousID != id {
            if let previous = current, isPlaying, active, let prior = measuredPosition, let time = measuredUptime {
                let elapsed = ProcessInfo.processInfo.systemUptime - time
                let tail = previous.duration - prior
                if tail > 0 && tail + nextPosition <= elapsed + 0.8 {
                    observePosition(previous.duration, playing: true)
                }
            }
            updateCurrent(track, position: nextPosition)
            if active { observePosition(nextPosition, playing: true) }
        }
        else if active || !isStarting { observePosition(nextPosition, playing: active) }
        if state == .stopped, isPlaying, !isStarting {
            meter = PlaybackMeter()
            resetObservation()
        }
        if active {
            let began = isStarting || !isPlaying || previousID != id
            if isStarting { cancelStart() }
            if began { markRecent(track) }
            if message != nil { message = nil }
        }
        if isPlaying != active { isPlaying = active }
    }

    private func checkSystemStart(expected: Track, resumeAt: TimeInterval) {
        pendingSystemStart = expected.id
        isStarting = true
        let token = UUID()
        playRequest = token
        if resumeAt > 0 { position = clamped(resumeAt, for: expected) }
        syncSystem()
        if isStarting { schedulePlaybackCheck(expected: expected, token: token) }
    }

    private func schedulePlaybackCheck(expected: Track, token: UUID) {
        startCheck?.cancel()
        startCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(expected.download == .local ? 5 : 10))
            guard !Task.isCancelled, let self, self.playRequest == token else { return }
            self.syncSystem()
            if self.isStarting { self.failSystemStart(expected: expected) }
        }
    }

    private func failSystemStart(expected: Track) {
        cancelStart()
        failedStartID = expected.id
        isPlaying = false
        message = L.t(expected.download == .cloud ? "play.cloud-failed" : "play.failed")
        saveQueue()
    }

    private func cancelStart() {
        playRequest = UUID()
        startCheck?.cancel()
        isStarting = false
        pendingSystemStart = nil
        preparingSystem = false
    }

    private func pauseForRouteChange() {
        guard isPlaying || isStarting else { return }
        if sampleSession { sampleAudio.pause() }
        else if observingSystem { system.pause() }
        cancelStart()
        isPlaying = false
        resetObservation()
        saveQueue()
    }

    private func setSample(_ track: Track, order: [Track], position: TimeInterval, play: Bool) {
        guard let file = track.sample, sampleAudio.prepare(file, position: position) else {
            message = L.t("play.failed")
            return
        }
        cancelStart()
        failedStartID = nil
        sampleSession = true
        externalQueue = false
        managedSystemQueue = false
        let candidates = order.filter { $0.sample != nil }
        queue = candidates.contains(where: { $0.id == track.id }) ? candidates : [track]
        rebuildSampleOrder(current: track.id)
        updateCurrent(track, position: sampleAudio.position)
        isPlaying = play && playSample()
        if isPlaying {
            observePosition(sampleAudio.position, playing: true)
            markRecent(track)
        }
        else if play { message = L.t("play.failed") }
        saveQueue()
    }

    private func playSample() -> Bool {
        guard sampleAudio.play() else { return false }
        if observingSystem, MPMediaLibrary.authorizationStatus() == .authorized, system.playbackState == .playing {
            system.pause()
        }
        return true
    }

    private func rebuildSampleOrder(current: String?) {
        let ids = queue.map(\.id)
        if shuffle, let current { sampleOrder = [current] + ids.filter { $0 != current }.shuffled() }
        else { sampleOrder = ids }
    }

    private func advanceSample(_ direction: Int, natural: Bool) {
        guard let current, let index = sampleOrder.firstIndex(of: current.id) else { return }
        if natural && repeatSetting == .one {
            let order = sampleOrder
            setSample(current, order: queue, position: 0, play: true)
            sampleOrder = order
            return
        }
        let next = index + direction
        if natural && next >= sampleOrder.count && repeatSetting == .off {
            isPlaying = false
            sampleAudio.seek(0)
            position = 0
            saveQueue()
            return
        }
        let slot = (next + sampleOrder.count) % sampleOrder.count
        guard let track = samples.byID[sampleOrder[slot]] else { return }
        let order = sampleOrder
        setSample(track, order: queue, position: 0, play: natural || isPlaying)
        sampleOrder = order
    }

    private func finishSample(success: Bool) {
        guard success else {
            isPlaying = false
            message = L.t("play.failed")
            resetObservation()
            return
        }
        if let current { observePosition(current.duration, playing: true) }
        meter = PlaybackMeter()
        resetObservation()
        advanceSample(1, natural: true)
    }

    private func updateCurrent(_ next: Track?, position: TimeInterval) {
        if current?.id != next?.id {
            meter = PlaybackMeter()
            resetObservation()
        }
        current = next
        self.position = position
    }

    private func resetObservation() {
        measuredPosition = nil
        measuredUptime = nil
    }

    private func observePosition(_ seconds: TimeInterval, playing: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if let prior = measuredPosition, let time = measuredUptime {
            let delta = seconds - prior
            if playing && seconds < 1.5 && prior > 4 {
                meter = PlaybackMeter()
            } else if delta >= 0 && meter.observe(advance: delta, elapsed: now - time) {
                preferences.listening.record(seconds: meter.listened, day: Self.dayKey())
                persist()
            }
        }
        if abs(seconds - position) > 0.05 { position = seconds }
        measuredPosition = playing ? seconds : nil
        measuredUptime = playing ? now : nil
    }

    private func markRecent(_ track: Track) {
        var recent = preferences.recent.filter { $0 != track.id }
        recent.insert(track.id, at: 0)
        preferences.recent = Array(recent.prefix(30))
        persist()
    }

    private func saveQueue() {
        guard (sampleSession || managedSystemQueue || !externalQueue), !queue.isEmpty, let current,
              queueIDs.contains(current.id) else { return }
        let snapshot = QueueSnapshot(ids: queue.map(\.id), currentID: current.id, position: position)
        guard preferences.savedQueue != snapshot else { return }
        preferences.savedQueue = snapshot
        persist()
    }

    private func removeUnavailableFromQueue(in content: LibraryContent) {
        guard !queue.isEmpty else { return }
        let valid = Set(content.byID.keys)
        guard !queueIDs.isSubset(of: valid) else { return }
        cancelHighlight()
        if managedSystemQueue {
            managedSystemQueue = false
            externalQueue = system.nowPlayingItem != nil
        }
        queue = []
        if !externalQueue {
            updateCurrent(nil, position: 0)
            restoreQueue(from: content)
        } else if let saved = preferences.savedQueue {
            preferences.savedQueue = saved.restored(valid: valid)
            persist()
        }
    }

    private func restoreQueue(from content: LibraryContent) {
        guard let saved = preferences.savedQueue else { return }
        if saved.ids.first?.hasPrefix("sample:") == true, content.tracks.isEmpty {
            useSamples()
            return
        }
        guard saved.ids.first?.hasPrefix("library:") == true else { return }
        let snapshot = saved.restored(valid: Set(content.byID.keys))
        preferences.savedQueue = snapshot
        guard let snapshot, let track = content.byID[snapshot.currentID] else { persist(); return }
        queue = snapshot.ids.compactMap { content.byID[$0] }
        updateCurrent(track, position: clamped(snapshot.position, for: track))
        persist()
    }

    private func clamped(_ seconds: TimeInterval, for track: Track) -> TimeInterval {
        seconds.isFinite ? min(max(0, seconds), track.duration > 0 ? track.duration : seconds.magnitude) : 0
    }

    private func persist() { store.save(preferences) }

    private static func dayKey() -> String {
        let pieces = Calendar(identifier: .gregorian).dateComponents(in: .current, from: Date())
        return "\(pieces.year ?? 0)-\(pieces.month ?? 0)-\(pieces.day ?? 0)"
    }
}
