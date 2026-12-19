import SwiftUI

enum Theme {
    static let coral = Color(rgb: 0xE8574A)
    static let coralInk = Color(rgb: 0x982F27)
    static let coralTint = Color(rgb: 0xF8E0D9)
    static let cream = Color(rgb: 0xF3EBDD)
    static let lcd = Color(rgb: 0xCFE3F5)
    static let mint = Color(rgb: 0x8CC5B0)
    static let gold = Color(rgb: 0xE3B448)
    static let mist = Color(rgb: 0x8FA9C4)
    static let paper = Color(rgb: 0xF7F3EB)
    static let card = Color(rgb: 0xFFFDF9)
    static let ink = Color(rgb: 0x242F2C)
    static let muted = Color(rgb: 0x545D57)
    static let line = Color(rgb: 0xE6E0D6)
    static let lcdInk = Color(rgb: 0x193747)
    static let mintTint = Color(rgb: 0xDCEAE3)
    static let goldTint = Color(rgb: 0xF1E5BD)
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

extension Skin {
    var color: Color {
        switch self {
        case .coral: return Theme.coral
        case .cassette: return Theme.gold
        case .mint: return Theme.mint
        case .mist: return Theme.mist
        case .deck: return Color(rgb: 0x2F3A40)
        }
    }

    var shell: [Color] {
        switch self {
        case .coral: return [Color(rgb: 0xFA8B7C), Theme.coral, Theme.coral, Color(rgb: 0xC64339)]
        case .cassette: return [Color(rgb: 0xEEE3C8), Color(rgb: 0xFFF9E9), Color(rgb: 0xE5D9BB)]
        case .mint: return [Color(rgb: 0xC8E1D4), Theme.mint, Color(rgb: 0x559582)]
        case .mist: return [Color(rgb: 0xC6D6E1), Theme.mist, Color(rgb: 0x6C88A8)]
        case .deck: return [Color(rgb: 0x3B4850), Color(rgb: 0x2F3A40), Color(rgb: 0x262F34)]
        }
    }
}

extension Trim {
    var color: Color {
        switch self {
        case .original, .cream: return Theme.cream
        case .mustard: return Theme.goldTint
        case .mint: return Theme.mintTint
        case .blue: return Theme.lcd
        }
    }
}

extension View {
    func cardSurface(_ radius: CGFloat = 17) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line).allowsHitTesting(false))
            .shadow(color: Color(rgb: 0x483011).opacity(0.07), radius: 12, x: 0, y: 4)
    }

    func pageMargins() -> some View {
        frame(maxWidth: 540)
            .padding(.horizontal, 17)
            .frame(maxWidth: .infinity)
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let id: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(id)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, 8)
        .pageMargins()
    }
}

struct IconButton: View {
    let symbol: String
    let title: String
    let id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 46, height: 46)
                .contentShape(Rectangle())
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }
}

struct IconBadge: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: 38, height: 38)
            .background(tint, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}

struct IconRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 9) {
            IconBadge(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Theme.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 50)
    }
}

struct IconTile: View {
    let title: String
    let symbol: String
    let tint: Color
    let id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconBadge(symbol: symbol, tint: tint)
                Text(title).font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(7)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
            .cardSurface(15)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct StatusPill: View {
    let title: String
    var symbol: String? = nil
    var tint = Theme.mintTint

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption2.weight(.bold))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(tint, in: Capsule())
    }
}

struct ActionButton: View {
    let title: String
    var symbol: String? = nil
    let id: String
    var primary = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title).multilineTextAlignment(.center)
            }
            .font(primary ? .title3.bold() : .subheadline.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: primary ? 52 : 44)
            .contentShape(Rectangle())
            .foregroundStyle(primary ? .white : Theme.coralInk)
            .background(primary ? Theme.coral : Theme.coralTint, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct EmptyIllustration: View {
    let imageName: String
    var compact = false

    var body: some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .frame(width: compact ? 48 : 100, height: compact ? 40 : 94)
            .accessibilityHidden(true)
    }
}

struct Notice: View {
    let title: String
    let detail: String
    let imageName: String

    var body: some View {
        VStack(spacing: 8) {
            EmptyIllustration(imageName: imageName)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(18)
        .cardSurface()
    }
}

struct ArtworkTile: View {
    let track: Track?
    var size: CGFloat = 56
    var revealLibraryArtwork = true

    var body: some View {
        Group {
            if revealLibraryArtwork, let artwork = track?.item?.artwork,
               let image = artwork.image(at: CGSize(width: size * 2, height: size * 2)) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                OriginalCover(style: revealLibraryArtwork ? track?.sample ?? "midnight" : "midnight")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: size)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
    }
}

struct OriginalCover: View {
    let style: String

    var body: some View {
        Image(imageName)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }

    private var imageName: String {
        switch style {
        case "coastline": return "coverCoastline"
        case "window": return "coverWindow"
        default: return "coverMidnight"
        }
    }
}
