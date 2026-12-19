import CoreImage
import CoreImage.CIFilterBuiltins
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum StoreLink {
    static var url: URL? {
        url(for: Bundle.main.object(forInfoDictionaryKey: "APP_STORE_ID") as? String)
    }

    static func url(for id: String?) -> URL? {
        guard let id, !id.isEmpty, id.first != "0",
              id.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(id)")
    }
}

enum ShareCardSize {
    static let width: CGFloat = 360
    static let height: CGFloat = 450
    static let scale: CGFloat = 3
}

struct ShareImage: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { (image: ShareImage) in
            let name = "RetroPlayer-\(UUID().uuidString).png"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try image.png.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
        DataRepresentation(exportedContentType: .png) { (image: ShareImage) in image.png }
    }
}

struct CardSharePanel: View {
    @ObservedObject var model: PlayerModel
    var milestone: Milestone? = nil
    @State private var includeTrack = false
    @State private var rendered: ShareImage?
    @State private var copied = false
    @State private var failed = false
    @State private var sourceTrack: Track?
    @State private var sourceAppearance: Appearance?
    private let qrURL = StoreLink.url

    static let hashtags = "#RetroPlayer #复古播放器 #レトロプレーヤー"

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: milestone.map { $0.title } ?? L.t("share.now"), id: "share", close: model.dismissPanel)
            ScrollView {
                VStack(spacing: 14) {
                    if let rendered, let image = UIImage(data: rendered.png) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: 300)
                            .accessibilityLabel(L.t("share.preview"))
                            .accessibilityIdentifier("share.preview")
                    } else if failed {
                        Notice(title: L.t("share.failed"),
                               detail: L.t("share.failed-detail"), imageName: "shareImageError")
                    } else {
                        ProgressView().frame(minHeight: 260)
                    }
                    if milestone == nil && sourceTrack != nil {
                        Toggle(L.t("share.include-track"), isOn: $includeTrack)
                            .tint(Theme.coral)
                            .padding(12).cardSurface(14)
                            .accessibilityIdentifier("share.include-track")
                    }
                    if let rendered {
                        ShareLink(item: rendered, message: Text(Self.hashtags),
                                  preview: SharePreview(L.t("share.preview"))) {
                            Label(L.t("share.send"), systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .contentShape(Rectangle())
                                .foregroundStyle(.white)
                                .background(Theme.coral, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("share.send")
                    }
                    ActionButton(title: L.t("share.copy-tags"), symbol: "number", id: "share.copy-tags", primary: false) {
                        UIPasteboard.general.string = Self.hashtags
                        copied = true
                    }
                    if copied { Text(L.t("share.tags-copied")).font(.caption).foregroundStyle(Theme.muted) }
                }
                .padding(.vertical, 9).pageMargins()
            }
        }
        .onAppear {
            sourceTrack = model.current ?? model.highlighted
            sourceAppearance = model.appearance
            render()
        }
        .onChange(of: includeTrack) { _, _ in render() }
    }

    @MainActor private func render() {
        let track = milestone == nil && includeTrack ? sourceTrack : nil
        let card = ShareCard(appearance: sourceAppearance ?? Appearance(), milestone: milestone, track: track, qrURL: qrURL)
        if let png = card.image()?.pngData() {
            rendered = ShareImage(png: png)
            failed = false
        } else {
            rendered = nil
            failed = true
        }
    }
}

struct ShareCard: View {
    let appearance: Appearance
    let milestone: Milestone?
    let track: Track?
    let qrURL: URL?

    @MainActor func image() -> UIImage? {
        let renderer = ImageRenderer(content: self.environment(\.dynamicTypeSize, .medium).environment(\.colorScheme, .light))
        renderer.scale = ShareCardSize.scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L.t("app.name"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.coralInk)
                    Text(milestone.map { $0.title } ?? L.t("share.now"))
                        .font(.system(size: 33, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.7).lineLimit(1)
                }
                Spacer()
            }
            DeviceIllustration(appearance: appearance)
                .frame(width: 246, height: 222)
            if let track {
                VStack(spacing: 2) {
                    Text(track.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Text(track.artist).font(.system(size: 12)).lineLimit(1)
                }
                .foregroundStyle(Theme.ink)
            }
            Spacer(minLength: 2)
            HStack(spacing: 8) {
                Text(CardSharePanel.hashtags)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.coralInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let qrURL, let code = qr(qrURL) {
                    Image(decorative: code, scale: 1).interpolation(.none).resizable()
                        .frame(width: 55, height: 55)
                        .padding(9)
                        .background(.white, in: RoundedRectangle(cornerRadius: 5))
                }
            }
        }
        .padding(24)
        .frame(width: ShareCardSize.width, height: ShareCardSize.height)
        .background(Theme.paper)
        .overlay {
            Rectangle().strokeBorder(LinearGradient(colors: [Theme.coral, Theme.coralTint, Theme.coral],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 8)
        }
    }

    private func qr(_ url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }
}

struct DeviceIllustration: View {
    let appearance: Appearance

    var body: some View {
        switch appearance.skin {
        case .cassette:
                CassetteDeck(title: "", trim: appearance.trim)
                .padding(10)
        case .coral:
            deviceImage("deviceCoral")
        case .mint:
            deviceImage("deviceMint")
        case .mist:
            deviceImage("deviceMist")
        case .deck:
            CassetteDeck(title: "", trim: appearance.trim)
                .padding(10)
                .background(Color(rgb: 0x2F3A40), in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private func deviceImage(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .padding(8)
            .accessibilityHidden(true)
    }
}
