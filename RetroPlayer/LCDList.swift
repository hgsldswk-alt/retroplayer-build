import SwiftUI

struct LCDItem {
    let id: String
    let title: String
    var detail: String? = nil
    let icon: String
    var action: () -> Void
    var enabled = true
}

struct LCDList: View {
    let title: String
    let items: LCDItems
    let selectedIndex: Int
    var browse: (() -> Void)?
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 46

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(.headline, design: .monospaced).weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("lcd.title")
                Spacer(minLength: 5)
                if !items.isEmpty {
                    Text("\(activeIndex + 1) / \(items.count)")
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .monospacedDigit()
                        .accessibilityIdentifier("lcd.position")
                }
                if let browse {
                    Button(action: browse) {
                        Image(systemName: "magnifyingglass")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L.t("library.browse"))
                    .accessibilityIdentifier("lcd.library-tools")
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            Divider()
                .overlay(Theme.lcdInk.opacity(0.25))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(0..<items.count, id: \.self) { index in
                            row(items[index], selected: index == activeIndex)
                                .id(index)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .onAppear { proxy.scrollTo(activeIndex, anchor: .center) }
                .onChange(of: activeIndex) { _, index in
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(index, anchor: .center) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var activeIndex: Int { max(0, min(selectedIndex, items.count - 1)) }

    private func row(_ item: LCDItem, selected: Bool) -> some View {
        Button(action: item.action) {
            HStack(spacing: 8) {
                Image(systemName: item.icon)
                    .font(.caption)
                    .frame(width: 19)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.subheadline.weight(selected ? .bold : .semibold))
                        .lineLimit(1)
                    if let detail = item.detail {
                        Text(detail).font(.caption2)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 2)
                if selected {
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: rowHeight)
            .foregroundStyle(selected ? Theme.lcd : Theme.lcdInk)
            .background(selected ? Theme.lcdInk : .clear, in: RoundedRectangle(cornerRadius: 4))
            .opacity(item.enabled ? 1 : 0.48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(item.id)
    }
}

struct LCDItems {
    private let actions: [LCDItem]
    private let tracks: [Track]
    private let prefix: String
    private let play: ((Track, [Track]) -> Void)?

    init(_ actions: [LCDItem]) {
        self.actions = actions
        tracks = []
        prefix = ""
        play = nil
    }

    init(tracks: [Track], prefix: String, play: @escaping (Track, [Track]) -> Void) {
        actions = []
        self.tracks = tracks
        self.prefix = prefix
        self.play = play
    }

    var count: Int { actions.count + tracks.count }
    var isEmpty: Bool { count == 0 }

    subscript(index: Int) -> LCDItem {
        guard let play else { return actions[index] }
        let track = tracks[index]
        let order = tracks
        return LCDItem(id: prefix + track.id, title: track.title, detail: track.artist, icon: track.download.symbol,
                       action: { play(track, order) })
    }
}

struct LCDGlass: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                var grid = Path()
                for x in stride(from: CGFloat(0), to: size.width, by: 4) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: CGFloat(0), to: size.height, by: 4) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(Theme.lcdInk.opacity(0.12)), lineWidth: 0.35)
            }
            LinearGradient(stops: [
                .init(color: .white.opacity(0.20), location: 0),
                .init(color: .white.opacity(0.04), location: 0.33),
                .init(color: .clear, location: 0.34),
                .init(color: .clear, location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
