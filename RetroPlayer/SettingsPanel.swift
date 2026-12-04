import SwiftUI
import UIKit

struct SettingsPanel: View {
    @ObservedObject var model: PlayerModel
    @ObservedObject var purchases: Purchases
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L.t("settings.title"), id: "settings", close: model.dismissPanel)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L.t("feedback.title")).font(.headline)
                    VStack(spacing: 0) {
                        feedbackToggle(.click, symbol: "waveform", title: L.t("feedback.click"), tint: Theme.goldTint)
                        Divider()
                        feedbackToggle(.haptic, symbol: "waveform.path", title: L.t("feedback.haptic"), tint: Theme.mintTint)
                    }
                    .padding(.horizontal, 10)
                    .cardSurface()
                    if let message = model.feedbackMessage {
                        Text(message).font(.caption).foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 8) {
                        IconTile(title: L.t("code.import"), symbol: "clipboard", tint: Theme.lcd, id: "skins.import") {
                            model.panel = .importCode
                        }
                        IconTile(title: L.t("code.copy"), symbol: "square.and.arrow.up", tint: Theme.coralTint, id: "skins.copy") {
                            UIPasteboard.general.string = SkinCode.encode(model.appearance)
                            copied = true
                        }
                    }
                    if copied {
                        Text(L.t("code.copied")).font(.caption).foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("skins.copied")
                    }
                    contact
                    ActionButton(title: L.t("purchase.restore"), symbol: "arrow.clockwise",
                                 id: "settings.restore", primary: false) {
                        Task { await purchases.restore() }
                    }
                    .disabled(purchases.busy)
                    if purchases.busy { ProgressView() }
                    if let message = purchases.message {
                        Text(message).font(.footnote).foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("settings.restore-result")
                    }
                }
                .padding(.vertical, 12)
                .pageMargins()
            }
        }
    }

    private func feedbackToggle(_ option: FeedbackOption, symbol: String, title: String, tint: Color) -> some View {
        Toggle(isOn: Binding(get: { model.feedbackEnabled(option) },
                             set: { model.setFeedback(option, enabled: $0) })) {
            IconRow(symbol: symbol, tint: tint, title: title, detail: "")
        }
        .tint(Theme.coralInk)
        .accessibilityIdentifier("feedback." + option.rawValue)
    }

    private var contact: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"
        let address = "2522855586@qq.com"
        return Link(destination: URL(string: "mailto:" + address + "?subject=Retro%20Music%20Player%20" + version + "%20Feedback")!) {
            IconRow(symbol: "envelope", tint: Theme.mintTint, title: L.t("settings.contact"), detail: address)
                .padding(.horizontal, 10)
                .cardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.contact")
    }
}
