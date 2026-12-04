import Foundation

struct PlayerPreferences: Codable {
    var version = 1
    var appearance = Appearance()
    var click = true
    var haptic = true
    var downloadedOnly = false
    var listening = ListeningProgress()
    var savedQueue: QueueSnapshot?
    var recent: [String] = []
}

struct LocalStore {
    let defaults: UserDefaults
    let testing: Bool
    private let key = "retroplayer.preferences.v1"

    func load() -> PlayerPreferences {
        guard !testing, let data = defaults.data(forKey: key),
              let state = try? JSONDecoder().decode(PlayerPreferences.self, from: data),
              state.version == 1 else { return PlayerPreferences() }
        return state
    }

    func save(_ state: PlayerPreferences) {
        guard !testing, let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: key)
    }
}
