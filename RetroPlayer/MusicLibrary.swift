import Foundation
import MediaPlayer

enum DownloadState: Equatable {
    case local, cloud, unknown

    var label: String {
        switch self {
        case .local: return L.t("status.downloaded")
        case .cloud: return L.t("status.cloud")
        case .unknown: return L.t("status.unknown")
        }
    }

    var symbol: String {
        switch self {
        case .local: return "arrow.down.circle.fill"
        case .cloud: return "icloud"
        case .unknown: return "questionmark.circle"
        }
    }
}

struct Track: Identifiable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let download: DownloadState
    let item: MPMediaItem?
    let sample: String?
    let sampleLyrics: String?

    var lyrics: String? {
        let text = (item?.lyrics ?? sampleLyrics)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    init(_ item: MPMediaItem) {
        id = "library:\(item.persistentID)"
        title = item.title ?? L.t("track.untitled")
        artist = item.artist ?? L.t("track.unknown-artist")
        album = item.albumTitle ?? L.t("track.unknown-album")
        duration = item.playbackDuration.isFinite ? max(0, item.playbackDuration) : 0
        if item.isCloudItem { download = .cloud }
        else if item.assetURL != nil || item.value(forProperty: MPMediaItemPropertyIsCloudItem) is NSNumber {
            download = .local
        } else { download = .unknown }
        self.item = item
        sample = nil
        sampleLyrics = nil
    }

    init(sample: String, title: String, album: String, lyrics: String? = nil) {
        self.sample = sample
        id = "sample:\(sample)"
        self.title = title
        self.album = album
        artist = L.t("sample.artist")
        duration = 36
        download = .local
        item = nil
        sampleLyrics = lyrics
    }
}

struct MusicGroup: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let tracks: [Track]
}

enum LibraryState: Equatable {
    case unasked, denied, restricted, loading, empty, ready, unavailable
}

struct LibraryContent: @unchecked Sendable {
    var tracks: [Track] = []
    var albums: [MusicGroup] = []
    var playlists: [MusicGroup] = []
    var byID: [String: Track] = [:]

    static func read() -> LibraryContent? {
        guard let items = MPMediaQuery.songs().items else { return nil }
        var content = LibraryContent()
        content.tracks = items.map(Track.init)
        content.index()
        let albumCollections = MPMediaQuery.albums().collections ?? []
        content.albums = albumCollections.enumerated().compactMap { index, collection in
            guard let item = collection.representativeItem else { return nil }
            let albumID = item.albumPersistentID == 0 ? "anonymous:\(index)" : String(item.albumPersistentID)
            return MusicGroup(id: "album:\(albumID)",
                              title: item.albumTitle ?? L.t("track.unknown-album"),
                              subtitle: item.albumArtist ?? item.artist ?? L.t("track.unknown-artist"),
                              tracks: tracks(for: collection, byID: content.byID))
        }
        content.playlists = (MPMediaQuery.playlists().collections ?? []).compactMap { collection in
            guard let list = collection as? MPMediaPlaylist else { return nil }
            return MusicGroup(id: "playlist:\(list.persistentID)", title: list.name ?? L.t("library.playlists"),
                              subtitle: "", tracks: tracks(for: list, byID: content.byID))
        }
        return content
    }

    static func samples() -> LibraryContent {
        let harbor = L.t("sample.harbor-album")
        let road = L.t("sample.road-album")
        let window = L.t("sample.window-album")
        let tracks = [
            Track(sample: "midnight", title: L.t("sample.midnight"), album: harbor, lyrics: L.t("sample.lyrics")),
            Track(sample: "coastline", title: L.t("sample.coastline"), album: road),
            Track(sample: "window", title: L.t("sample.window"), album: window)
        ]
        var content = LibraryContent(tracks: tracks)
        content.index()
        content.albums = tracks.map {
            MusicGroup(id: $0.id, title: $0.album, subtitle: $0.artist, tracks: [$0])
        }
        content.playlists = [MusicGroup(id: "sample:playlist", title: L.t("library.samples"),
                                        subtitle: L.t("sample.artist"), tracks: tracks)]
        return content
    }

    private mutating func index() {
        byID = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen: Set<String> = []
        tracks = tracks.filter { seen.insert($0.id).inserted }
    }

    private static func tracks(for collection: MPMediaItemCollection, byID: [String: Track]) -> [Track] {
        var seen: Set<String> = []
        return collection.items.compactMap { item in
            let id = "library:\(item.persistentID)"
            guard seen.insert(id).inserted else { return nil }
            return byID[id]
        }
    }
}
