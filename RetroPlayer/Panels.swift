import SwiftUI
import UIKit

struct PanelHeader: View {
    let title: String
    let id: String
    var close: () -> Void

    var body: some View {
        PageHeader(title: title, id: id + ".title") {
            IconButton(symbol: "xmark", title: L.t("common.close"), id: id + ".close", action: close)
        }
    }
}

struct QueuePanel: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t("queue.title"), id: "queue", close: model.dismissPanel)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        IconTile(title: L.t(model.shuffle ? "queue.shuffle-on" : "queue.shuffle"),
                                 symbol: "shuffle", tint: model.shuffle ? Theme.mintTint : Theme.lcd,
                                 id: "queue.shuffle", action: model.toggleShuffle)
                            .accessibilityAddTraits(model.shuffle ? .isSelected : [])
                        IconTile(title: model.repeatSetting.title, symbol: model.repeatSetting == .one ? "repeat.1" : "repeat",
                                 tint: Theme.goldTint, id: "queue.repeat", action: model.cycleRepeat)
                    }
                    if model.externalQueue {
                        Notice(title: L.t("queue.external"),
                               detail: L.t("queue.external-detail"), imageName: "emptyMusicHouse")
                        if let track = model.current { TrackRow(track: track, active: model.isPlaying).padding(10).cardSurface() }
                    } else if model.queue.isEmpty {
                        Notice(title: L.t("queue.empty"),
                               detail: L.t("queue.empty-detail"), imageName: "emptyQueuePlaylist")
                        ActionButton(title: L.t("tab.library"), symbol: "books.vertical", id: "queue.library") {
                            model.dismissPanel()
                            model.show(.library)
                        }
                    } else {
                        if model.shuffle {
                            Text(L.t("queue.shuffle-detail")).font(.caption).foregroundStyle(Theme.muted)
                        }
                        ForEach(model.queue) { track in
                            Button {
                                model.dismissPanel()
                                model.startTrack(track, in: model.queue)
                            } label: {
                                TrackRow(track: track, active: model.current?.id == track.id)
                                    .padding(.horizontal, 9)
                                    .contentShape(Rectangle())
                                    .cardSurface(14)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("queue.track." + track.id)
                        }
                    }
                }
                .padding(.vertical, 10).pageMargins()
            }
        }
    }
}

struct DisplayPanel: View {
    @ObservedObject var model: PlayerModel
    @State private var lyricsMode = true

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t("display.title"), id: "display", close: model.dismissPanel)
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 21) {
                        let shown = model.displayTrack
                        if lyricsMode, let lyrics = shown?.lyrics {
                            Text(lyrics)
                                .font(.title3.weight(.semibold)).lineSpacing(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(24)
                                .background(Theme.lcd, in: RoundedRectangle(cornerRadius: 22))
                                .accessibilityIdentifier("display.lyrics")
                        } else {
                            let size = max(120, min(geometry.size.width - 58, 460))
                            ArtworkTile(track: shown, size: size)
                                .frame(width: size)
                                .padding(11)
                                .background {
                                    UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 17,
                                                          bottomTrailingRadius: 31, topTrailingRadius: 20)
                                        .fill(LinearGradient(colors: model.appearance.skin.shell, startPoint: .topLeading,
                                                             endPoint: .bottomTrailing))
                                }
                            if lyricsMode {
                                Text(L.t("display.no-lyrics")).font(.caption).foregroundStyle(Theme.muted)
                                    .accessibilityIdentifier("display.no-lyrics")
                            }
                        }
                        if let shown {
                            VStack(spacing: 4) {
                                Text(shown.title).font(.title2.bold())
                                Text(shown.artist).foregroundStyle(Theme.muted)
                            }
                            .multilineTextAlignment(.center)
                        }
                        if shown?.lyrics != nil {
                            ActionButton(title: L.t(lyricsMode ? "display.show-cover" : "display.show-lyrics"),
                                         symbol: lyricsMode ? "photo" : "mic", id: "display.mode", primary: false) {
                                lyricsMode.toggle()
                            }
                        }
                    }
                    .padding(.vertical, 16).pageMargins()
                }
            }
        }

    }
}

struct ImportPanel: View {
    @ObservedObject var model: PlayerModel
    @State private var code = Launch.seed ? Launch.value("-skin-code") ?? "" : ""
    @State private var preview: Appearance?
    @State private var invalid = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t("code.import"), id: "code", close: model.dismissPanel)
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    if let preview { previewCard(preview) }
                    else { entry }
                }
                .padding(.vertical, 13).pageMargins()
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var entry: some View {
        Group {
            Text(L.t("code.instructions")).font(.subheadline).foregroundStyle(Theme.muted)
            TextField("RP1:…", text: $code, axis: .vertical)
                .lineLimit(3...5)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.footnote, design: .monospaced))
                .focused($focused)
                .padding(13)
                .cardSurface(13)
                .accessibilityLabel(L.t("code.field"))
                .accessibilityIdentifier("code.input")
            if invalid {
                Text(L.t("code.invalid")).foregroundStyle(Theme.coralInk).font(.subheadline)
                    .accessibilityIdentifier("code.invalid")
            }
            PasteButton(payloadType: String.self) { values in
                if let first = values.first {
                    code = first
                    validate()
                }
            }
            .accessibilityIdentifier("code.paste")
            .tint(Theme.coralInk)
            ActionButton(title: L.t("code.preview"), symbol: "eye", id: "code.preview", action: validate)
                .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func previewCard(_ appearance: Appearance) -> some View {
        VStack(spacing: 10) {
            DeviceIllustration(appearance: appearance)
                .aspectRatio(1.02, contentMode: .fit)
                .frame(maxHeight: 220)
                .accessibilityHidden(true)
            Text(appearance.skin.name).font(.title3.bold())
                .accessibilityIdentifier("code.preview-skin")
            ActionButton(title: L.t("code.apply"), symbol: "checkmark", id: "code.apply") {
                model.selectSkin(appearance)
            }
            ActionButton(title: L.t("common.back"), id: "code.edit", primary: false) { preview = nil }
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .cardSurface()
    }

    private func validate() {
        focused = false
        preview = SkinCode.decode(code)
        invalid = preview == nil
    }
}

struct HelpPanel: View {
    var close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t("library.sync-help"), id: "help", close: close)
            ScrollView {
                Notice(title: L.t("library.sync-help"),
                       detail: L.t("library.how-to-sync"), imageName: "librarySyncLaptop")
                    .padding(.vertical, 12).pageMargins()
            }
        }
    }
}
