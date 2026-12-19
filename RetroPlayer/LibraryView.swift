import SwiftUI
import UIKit

struct LibraryView: View {
    @ObservedObject var model: PlayerModel
    var embedded = false
    @Environment(\.openURL) private var openURL
    @State private var category: LibraryCategory = .albums
    @State private var search = ""
    @State private var settledSearch = ""
    @State private var group: MusicGroup?
    @State private var upperScroll: String?
    @State private var detailScroll: String?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: group?.title ?? L.t("tab.library"), id: "library.title") {
                if group != nil {
                    IconButton(symbol: "chevron.backward", title: L.t("common.back"), id: "library.back") {
                        detailScroll = nil
                        group = nil
                    }
                } else {
                    IconButton(symbol: "arrow.clockwise", title: L.t("library.refresh"), id: "library.refresh") {
                        model.requestLibrary()
                    }
                }
                if !embedded {
                    IconButton(symbol: "xmark", title: L.t("common.close"), id: "library.close") {
                        model.dismissPanel()
                    }
                }
            }
            if model.demo || model.libraryState == .ready {
                browsing
            } else {
                ScrollView {
                    emptyState.padding(.top, 14).padding(.bottom, 18).pageMargins()
                }
                .scrollIndicators(.hidden)
            }
        }
        .task(id: search) {
            if !search.isEmpty { try? await Task.sleep(for: .milliseconds(120)) }
            guard !Task.isCancelled else { return }
            settledSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .onChange(of: model.demo) { _, _ in
            group = nil
            upperScroll = nil
            detailScroll = nil
        }
        .onChange(of: model.libraryState) { _, state in
            if state != .ready && !model.demo { group = nil }
        }

    }

    private var browsing: some View {
        VStack(spacing: 10) {
            if group == nil {
                searchField.pageMargins()
                segments.pageMargins()
            }
            if let group {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 15) {
                        scopeHeader(L.t("library.songs")).id("detail")
                        let currentGroup = (model.visibleLibrary.albums + model.visibleLibrary.playlists)
                            .first { $0.id == group.id }
                        let tracks = eligible(currentGroup?.tracks ?? [])
                        if tracks.isEmpty { noResults }
                        else { trackRows(tracks, order: tracks) }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 9)
                    .pageMargins()
                }
                .scrollPosition(id: $detailScroll)
                .scrollIndicators(.hidden)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 15) {
                        scopeHeader(category.sectionTitle).id("browse")
                        upperResults
                        if model.demo, !Launch.seed {
                            ActionButton(title: L.t("library.exit-samples"), symbol: "music.note.house",
                                         id: "library.exit-samples", primary: false, action: model.leaveSamples)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 9)
                    .pageMargins()
                }
                .scrollPosition(id: $upperScroll)
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(L.t("library.search"), text: $search)
                .font(.subheadline)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit {
                    settledSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
                    searchFocused = false
                }
                .accessibilityIdentifier("library.search")
            if !search.isEmpty {
                Button {
                    search = ""
                    settledSearch = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.t("library.clear-search"))
                .accessibilityIdentifier("library.clear-search")
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 46)
        .foregroundStyle(Theme.muted)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.line).allowsHitTesting(false))
    }

    private var segments: some View {
        HStack(spacing: 2) {
            ForEach(LibraryCategory.allCases) { option in
                Button {
                    category = option
                    upperScroll = nil
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .foregroundStyle(option == category ? Theme.coralInk : Theme.ink)
                        .background(option == category ? Theme.card : .clear, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == category ? .isSelected : [])
                .accessibilityIdentifier("library.segment." + option.rawValue)
            }
        }
        .padding(3)
        .background(Color(rgb: 0xEAE5DB), in: RoundedRectangle(cornerRadius: 13))
    }

    @ViewBuilder private var upperResults: some View {
        let content = model.visibleLibrary
        if !settledSearch.isEmpty {
            searchResults(content)
        } else {
            switch category {
            case .albums:
                let groups = availableGroups(content.albums)
                if groups.isEmpty { noResults }
                else { albumGrid(Array(groups.prefix(4))) }
                let recent = eligible(model.recentTracks)
                if !recent.isEmpty {
                    Text(L.t("library.recent")).font(.headline)
                    trackRows(Array(recent.prefix(3)), order: recent)
                } else if model.demo, let list = content.playlists.first {
                    Text(list.title).font(.headline)
                    trackRows(Array(list.tracks.prefix(2)), order: list.tracks)
                }
                if groups.count > 4 {
                    Text(L.t("library.more-albums")).font(.headline)
                    albumGrid(Array(groups.dropFirst(4)))
                }
            case .playlists:
                let groups = availableGroups(content.playlists)
                if groups.isEmpty { noResults }
                else {
                    ForEach(groups) { item in groupRow(item, symbol: "music.note.list") }
                }
            case .songs:
                let matches = eligible(content.tracks)
                if matches.isEmpty { noResults }
                else { trackRows(matches, order: matches) }
            }
        }
    }

    @ViewBuilder private func searchResults(_ content: LibraryContent) -> some View {
        let tracks = eligible(content.tracks).filter { track in
            [track.title, track.artist, track.album].contains(where: matches)
        }
        let albums = availableGroups(content.albums).filter { matches($0.title) || matches($0.subtitle) }
        let playlists = availableGroups(content.playlists).filter { matches($0.title) }
        if tracks.isEmpty && albums.isEmpty && playlists.isEmpty { noResults }
        if !tracks.isEmpty {
            Text(L.t("library.songs")).font(.headline)
            trackRows(tracks, order: tracks)
        }
        if !albums.isEmpty {
            Text(L.t("library.albums")).font(.headline)
            albumGrid(albums)
        }
        if !playlists.isEmpty {
            Text(L.t("library.playlists")).font(.headline)
            ForEach(playlists) { item in groupRow(item, symbol: "music.note.list") }
        }
    }

    private func scopeHeader(_ title: String) -> some View {
        HStack {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)
            Button {
                model.setDownloaded(!model.preferences.downloadedOnly)
            } label: {
                StatusPill(title: L.t("library.local-only"),
                           symbol: model.preferences.downloadedOnly ? "checkmark.circle.fill" : "arrow.down.to.line",
                           tint: model.preferences.downloadedOnly ? Theme.mintTint : Theme.card)
                    .padding(.horizontal, 2)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.preferences.downloadedOnly ? .isSelected : [])
            .accessibilityIdentifier("library.downloaded-only")
        }
    }

    private func albumGrid(_ groups: [MusicGroup]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(groups) { item in
                Button { openGroup(item) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        ArtworkTile(track: item.tracks.first, size: 69)
                        Text(item.title).font(.subheadline.bold()).lineLimit(1)
                        Text(item.subtitle).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(7)
                    .contentShape(Rectangle())
                    .cardSurface()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("library.album." + item.id)
            }
        }
    }

    private func groupRow(_ item: MusicGroup, symbol: String) -> some View {
        Button { openGroup(item) } label: {
            HStack {
                IconRow(symbol: symbol, tint: Theme.lcd, title: item.title,
                        detail: L.f("queue.count", eligible(item.tracks).count))
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
            .cardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library.group." + item.id)
    }

    private func trackRows(_ tracks: [Track], order: [Track]) -> some View {
        ForEach(tracks) { track in
            Button {
                searchFocused = false
                model.startTrack(track, in: order)
            } label: {
                TrackRow(track: track, active: model.current?.id == track.id)
                    .padding(.horizontal, 9)
                    .contentShape(Rectangle())
                    .cardSurface(14)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library.track." + track.id)
            .id("track." + track.id)
        }
    }

    private var noResults: some View {
        Notice(title: L.t(model.preferences.downloadedOnly ? "library.no-downloads" : "library.no-results"),
               detail: L.t(model.preferences.downloadedOnly ? "library.no-downloads-detail" : "library.no-results-detail"),
               imageName: "emptyLibrarySearch")
            .accessibilityIdentifier("library.no-results")
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            let state = model.libraryState
            if state == .loading {
                ProgressView(L.t("library.loading")).padding(30)
            } else {
                Notice(title: state.title, detail: state.detail, imageName: state.illustrationName)
                    .accessibilityIdentifier("library.empty")
                switch state {
                case .denied, .restricted:
                    ActionButton(title: L.t("library.open-settings"), symbol: "gearshape",
                                 id: "library.settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                case .unasked:
                    ActionButton(title: L.t("library.allow"), symbol: "music.note.list",
                                 id: "library.allow", action: model.requestLibrary)
                        .disabled(model.libraryNeedsPermission)
                case .empty, .unavailable:
                    ActionButton(title: L.t("library.open-music"), symbol: "music.note",
                                 id: "library.open-music") {
                        if let url = URL(string: "music://") {
                            openURL(url) { success in
                                if !success { model.panel = .help }
                            }
                        }
                    }
                default: EmptyView()
                }
                ActionButton(title: L.t("library.samples"), symbol: "headphones",
                             id: "library.samples", primary: false, action: model.useSamples)
                ActionButton(title: L.t("library.sync-help"), symbol: "info.circle", id: "library.help", primary: false) {
                    model.panel = .help
                }
            }
        }
    }

    private func eligible(_ tracks: [Track]) -> [Track] {
        model.preferences.downloadedOnly ? tracks.filter { $0.download == .local } : tracks
    }

    private func availableGroups(_ groups: [MusicGroup]) -> [MusicGroup] {
        if !model.preferences.downloadedOnly { return groups }
        return groups.filter { $0.tracks.contains { $0.download == .local } }
    }

    private func matches(_ value: String) -> Bool { value.localizedStandardContains(settledSearch) }

    private func openGroup(_ item: MusicGroup) {
        searchFocused = false
        group = item
        detailScroll = nil
    }
}

struct TrackRow: View {
    let track: Track
    var active = false

    var body: some View {
        HStack(spacing: 8) {
            IconRow(symbol: active ? "waveform" : "music.note",
                    tint: track.download == .cloud ? Theme.goldTint : Theme.lcd,
                    title: track.title, detail: track.artist)
            StatusPill(title: track.download.label, tint: track.download == .local ? Theme.mintTint : Theme.lcd)
        }
    }
}

private enum LibraryCategory: String, CaseIterable, Identifiable {
    case albums, playlists, songs
    var id: String { rawValue }
    var title: String {
        switch self {
        case .albums: return L.t("library.albums")
        case .playlists: return L.t("library.playlists")
        case .songs: return L.t("library.songs")
        }
    }
    var sectionTitle: String { self == .albums ? L.t("library.album-grid") : title }
}

private extension LibraryState {
    var title: String {
        switch self {
        case .denied: return L.t("library.denied")
        case .restricted: return L.t("library.restricted")
        case .unavailable: return L.t("library.unavailable")
        case .empty: return L.t("library.empty")
        default: return L.t("library.permission")
        }
    }
    var detail: String {
        switch self {
        case .denied: return L.t("library.denied-detail")
        case .restricted: return L.t("library.restricted-detail")
        case .unavailable: return L.t("library.unavailable-detail")
        case .empty: return L.t("library.empty-detail")
        default: return L.t("library.permission-detail")
        }
    }
    var illustrationName: String {
        switch self {
        case .denied: return "emptyLibraryLock"
        case .restricted: return "emptyLibraryRestricted"
        case .unavailable: return "emptyLibraryRetry"
        case .empty: return "emptyOpticalDisc"
        default: return "emptyMusicHouse"
        }
    }
}
