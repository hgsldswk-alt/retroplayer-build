import Foundation

struct WheelSteps {
    static let degreesPerStep = 22.5
    private(set) var lastAngle: Double?
    private(set) var remainder: Double = 0

    mutating func update(_ angle: Double) -> Int {
        guard angle.isFinite else { return 0 }
        let remainder = angle.truncatingRemainder(dividingBy: 360)
        let normalized = remainder < 0 ? remainder + 360 : remainder
        defer { lastAngle = normalized }
        guard let lastAngle else { return 0 }
        var delta = normalized - lastAngle
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        self.remainder += delta
        let steps = Int(self.remainder / Self.degreesPerStep)
        self.remainder -= Double(steps) * Self.degreesPerStep
        return steps
    }

    mutating func reset() { self = WheelSteps() }
}

enum Skin: String, CaseIterable, Codable, Identifiable {
    case coral, cassette, mint, mist

    var id: String { rawValue }
    var name: String {
        switch self {
        case .coral: return L.t("skin.coral")
        case .cassette: return L.t("skin.cassette")
        case .mint: return L.t("skin.mint")
        case .mist: return L.t("skin.mist")
        }
    }
}

enum FeedbackOption: String, CaseIterable {
    case click, haptic
}

enum Trim: String, CaseIterable, Codable {
    case original, cream, mustard, mint, blue
}

struct Appearance: Equatable, Codable {
    var skin: Skin = .coral
    var trim: Trim = .original
}

enum SkinCode {
    static let prefix = "RP1:"

    private struct Payload: Codable {
        let v: Int
        let skin: Skin
        let trim: Trim
    }

    static func encode(_ value: Appearance) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Payload(v: 1, skin: value.skin, trim: value.trim)) else { return "" }
        return prefix + data.base64EncodedString()
    }

    static func decode(_ input: String) -> Appearance? {
        guard input.utf8.count <= 256 else { return nil }
        let code = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard code.hasPrefix(prefix),
              let data = Data(base64Encoded: String(code.dropFirst(prefix.count))),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Set(object.keys) == ["v", "skin", "trim"],
              let value = try? JSONDecoder().decode(Payload.self, from: data), value.v == 1 else { return nil }
        return Appearance(skin: value.skin, trim: value.trim)
    }
}

enum Milestone: String, CaseIterable, Codable, Identifiable {
    case tracks, days
    var id: String { rawValue }
    var title: String { self == .tracks ? L.t("milestone.tracks") : L.t("milestone.days") }
}

struct ListeningProgress: Codable {
    static let minimumSeconds: TimeInterval = 30
    private(set) var count = 0
    private(set) var days: Set<String> = []
    private(set) var earned: Set<Milestone> = []
    private(set) var pending: [Milestone] = []
    private(set) var reviewVersions: Set<String> = []

    @discardableResult
    mutating func record(seconds: TimeInterval, day: String) -> [Milestone] {
        guard seconds.isFinite, seconds >= Self.minimumSeconds else { return [] }
        count += 1
        days.insert(day)
        let unlocked = Milestone.allCases.filter {
            !earned.contains($0) && ($0 == .tracks ? count >= 100 : days.count >= 7)
        }
        earned.formUnion(unlocked)
        pending.append(contentsOf: unlocked)
        return unlocked
    }

    mutating func dismiss(_ milestone: Milestone) { pending.removeAll { $0 == milestone } }

    func canRequestReview(version: String) -> Bool {
        count >= 10 && days.count >= 3 && !reviewVersions.contains(version)
    }

    mutating func markReviewRequested(version: String) { reviewVersions.insert(version) }
}

struct PlaybackMeter {
    private(set) var listened: TimeInterval = 0
    private(set) var recorded = false

    mutating func observe(advance: TimeInterval, elapsed: TimeInterval) -> Bool {
        guard !recorded, advance.isFinite, elapsed.isFinite, elapsed > 0,
              advance > 0, advance <= elapsed + 0.8 else { return false }
        listened += min(advance, elapsed)
        guard listened >= ListeningProgress.minimumSeconds else { return false }
        recorded = true
        return true
    }
}

struct QueueSnapshot: Codable, Equatable {
    var ids: [String]
    var currentID: String
    var position: TimeInterval

    func restored(valid: Set<String>) -> QueueSnapshot? {
        var seen: Set<String> = []
        let survivors = ids.filter { valid.contains($0) && seen.insert($0).inserted }
        guard let first = survivors.first else { return nil }
        let original = ids.firstIndex(of: currentID)
        let following = original.flatMap { ids.dropFirst($0 + 1).first(where: valid.contains) }
        let current = survivors.contains(currentID) ? currentID : following ?? first
        let safePosition = current == currentID && position.isFinite ? max(0, position) : 0
        return QueueSnapshot(ids: survivors, currentID: current, position: safePosition)
    }
}
