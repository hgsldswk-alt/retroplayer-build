import SwiftUI

struct PlayerView: View {
    @ObservedObject var model: PlayerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedIndex = 0
    @State private var flip: SkinFlip?

    var body: some View {
        GeometryReader { geometry in
            let size = CGSize(width: geometry.size.width - 12, height: geometry.size.height - 10)
            let wheelSize = min(geometry.size.width * 0.78, size.height * 0.56)
            ZStack {
                front(appearance: model.appearance, wheelSize: wheelSize)
                    .opacity(flip == nil ? 1 : 0)
                    .allowsHitTesting(flip == nil)
                    .accessibilityHidden(flip != nil)
                if let flip {
                    TimelineView(.animation(paused: Launch.captureSkinFlip)) { context in
                        let angle = flip.angle(at: context.date)
                        if angle < 90 || angle >= 270 {
                            front(appearance: angle < 90 ? flip.previous : flip.next, wheelSize: wheelSize)
                                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.56)
                                .accessibilityHidden(true)
                        } else {
                            back(flip.next)
                                .rotation3DEffect(.degrees(angle - 180), axis: (x: 0, y: 1, z: 0), perspective: 0.56)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(rgb: 0x111111).ignoresSafeArea())
        .onChange(of: model.machineScreen) { _, _ in selectedIndex = 0 }
        .onChange(of: model.appearance) { previous, next in
            guard !reduceMotion || Launch.captureSkinFlip else { return }
            flip = SkinFlip(previous: previous, next: next, start: Date())
        }
        .task(id: flip) {
            guard let flip, !Launch.captureSkinFlip else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled && self.flip == flip { self.flip = nil }
        }
    }

    @ViewBuilder private func front(appearance: Appearance, wheelSize: CGFloat) -> some View {
        if appearance.skin == .deck {
            TapeDeckFront(model: model, clock: model.clock, menu: deckMenu,
                          up: { turn(-1) }, down: { turn(1) }, confirm: confirm, toggleMenu: openMenu)
        } else {
            wheelFront(appearance: appearance, wheelSize: wheelSize)
        }
    }

    private var deckMenu: some View {
        screen
            .padding(5)
            .background(Color(rgb: 0x222728), in: RoundedRectangle(cornerRadius: 12))
    }

    private func wheelFront(appearance: Appearance, wheelSize: CGFloat) -> some View {
        VStack(spacing: 8) {
            header(for: appearance)
            screen
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(5)
                .background(Color(rgb: 0x222728), in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(.white.opacity(0.36))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 12)
            ZStack(alignment: .bottomTrailing) {
                DialWheel(playing: model.isPlaying, browsing: model.machineScreen != .play, trim: appearance.trim,
                          turn: turn, menu: openMenu, previous: { stepOrSkip(-1) },
                          center: confirm, next: { stepOrSkip(1) })
                    .frame(width: wheelSize, height: wheelSize)
                    .frame(maxWidth: .infinity)
                speaker
                    .padding(.trailing, 12)
                    .padding(.bottom, 12)
            }
            .padding(.top, 2)
            .padding(.bottom, 12)
        }
        .padding(.top, 5)
        .background { shell(appearance.skin) }
        .foregroundStyle(Theme.ink)
    }

    private func header(for appearance: Appearance) -> some View {
        HStack(spacing: 1) {
            Text(verbatim: "RETROPLAYER")
                .font(.system(.caption2, design: .monospaced).weight(.black))
                .tracking(2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(appearance.skin.name)
                .accessibilityIdentifier("play.skin")
            if appearance.skin == .cassette {
                TapeReels(playing: model.isPlaying && model.screenActive && model.panel == nil, size: 18)
                    .frame(maxWidth: 66)
                    .padding(.leading, 8)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            chassisButton("square.and.arrow.up", title: L.t("share.now"), id: "play.share") {
                model.panel = .share
            }
            chassisButton("gearshape", title: L.t("settings.title"), id: "play.settings") {
                model.panel = .settings
            }
        }
        .padding(.leading, 17)
        .padding(.trailing, 6)
        .background {
            Rectangle().fill(.clear).contentShape(Rectangle())
                .onLongPressGesture { model.panel = .settings }
                .accessibilityHidden(true)
        }
    }

    private func chassisButton(_ symbol: String, title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private var speaker: some View {
        VStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { _ in
                Capsule()
                    .fill(.black.opacity(0.43))
                    .overlay(alignment: .bottom) { Capsule().fill(.white.opacity(0.30)).frame(height: 0.5) }
                    .frame(width: 17, height: 2)
            }
        }
        .contentShape(Rectangle())
        .onLongPressGesture { model.panel = .settings }
        .accessibilityHidden(true)
    }

    private func shell(_ skin: Skin) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 24,
                                          bottomTrailingRadius: 38, topTrailingRadius: 26)
        return shape.fill(LinearGradient(colors: skin.shell, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                if skin == .mist {
                    Canvas { context, size in
                        var grain = Path()
                        for y in stride(from: 0.0, to: Double(size.height), by: 3) {
                            grain.move(to: CGPoint(x: 0, y: y))
                            grain.addLine(to: CGPoint(x: size.width, y: y))
                        }
                        context.stroke(grain, with: .color(.white.opacity(0.10)), lineWidth: 0.5)
                    }
                    .clipShape(shape)
                }
            }
            .overlay {
                shape.inset(by: 1).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.70), .white.opacity(0.13), .black.opacity(0.44)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
            }
            .overlay(shape.strokeBorder(.black.opacity(0.48)))
            .shadow(color: .black.opacity(0.65), radius: 5, y: 3)
            .contentShape(shape)
            .onLongPressGesture { model.panel = .settings }
            .accessibilityHidden(true)
    }

    private func back(_ next: Appearance) -> some View {
        VStack {
            Spacer()
            VStack(spacing: 7) {
                Text(verbatim: "RETROPLAYER")
                    .font(.system(.headline, design: .monospaced).weight(.black))
                    .tracking(3)
                Text(next.skin.name)
                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .accessibilityIdentifier("play.flip-back")
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(.black.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 26)
            Spacer()
            HStack {
                ForEach(0..<6, id: \.self) { _ in
                    Capsule().fill(.black.opacity(0.34)).frame(width: 18, height: 3)
                }
            }
            .padding(.bottom, 13)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .background { shell(next.skin) }
    }

    private var seekAction: ((TimeInterval) -> Void)? {
        guard model.highlighted == nil, model.canSeek else { return nil }
        return { model.seek($0) }
    }

    private var browseAction: (() -> Void)? {
        guard model.machineScreen == .library else { return nil }
        return { model.openLibraryTools() }
    }

    private var screen: some View {
        Group {
            if model.machineScreen == .play {
                LCDScreen(clock: model.clock, track: model.displayTrack, playing: model.isPlaying,
                          starting: model.isStarting, selecting: model.highlighted != nil, message: model.message,
                          onSeek: seekAction,
                          retry: { model.center() }, samples: { model.useSamples() })
            } else {
                LCDList(title: screenTitle, items: items, selectedIndex: selectedIndex,
                        browse: browseAction)
                    .id(model.machineScreen)
            }
        }
        .foregroundStyle(Theme.lcdInk)
        .background {
            ZStack {
                Theme.lcd
                LCDGlass()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 13))
    }

    private var screenTitle: String {
        switch model.machineScreen {
        case .play: return L.t("play.title")
        case .menu: return L.t("wheel.menu")
        case .library: return L.t("tab.library")
        case .recent: return L.t("library.recent")
        case .skins: return L.t("tab.skins")
        }
    }

    private var items: LCDItems {
        switch model.machineScreen {
        case .play:
            return LCDItems([])
        case .menu:
            return LCDItems([
                LCDItem(id: "menu.library", title: L.t("tab.library"), icon: "music.note.list", action: { show(.library) }),
                LCDItem(id: "menu.skins", title: L.t("tab.skins"), icon: "paintpalette", action: { show(.skins) }),
                LCDItem(id: "menu.recent", title: L.t("library.recent"), icon: "clock", action: { show(.recent) }),
                LCDItem(id: "play.queue", title: L.t("queue.title"), icon: "list.bullet", action: { model.panel = .queue }),
                LCDItem(id: "play.display", title: L.t("display.title"), icon: "mic", action: model.openDisplay,
                        enabled: model.canOpenDisplay),
                LCDItem(id: "menu.settings", title: L.t("settings.title"), icon: "gearshape", action: { model.panel = .settings })
            ])
        case .skins:
            return LCDItems(Skin.allCases.map { skin in
                LCDItem(id: "skins.swatch." + skin.id, title: skin.name,
                        icon: model.appearance.skin == skin ? "checkmark.circle.fill" : "circle",
                        action: { model.selectSkin(Appearance(skin: skin)) })
            })
        case .library:
            let tracks = eligible(model.visibleLibrary.tracks)
            if !tracks.isEmpty { return trackItems(tracks, prefix: "lcd.track.") }
            var actions = [LCDItem(id: "lcd.browse", title: L.t("library.browse"), icon: "magnifyingglass",
                                   action: model.openLibraryTools)]
            if !model.demo {
                actions.append(LCDItem(id: "lcd.samples", title: L.t("library.samples"), icon: "headphones",
                                       action: model.useSamples))
            }
            return LCDItems(actions)
        case .recent:
            let tracks = eligible(model.recentTracks)
            if !tracks.isEmpty { return trackItems(tracks, prefix: "lcd.recent.") }
            return LCDItems([LCDItem(id: "lcd.recent.empty", title: L.t("play.recent.browse"), icon: "music.note.list",
                            action: { show(.library) })])
        }
    }

    private func eligible(_ tracks: [Track]) -> [Track] {
        model.preferences.downloadedOnly ? tracks.filter { $0.download == .local } : tracks
    }

    private func trackItems(_ tracks: [Track], prefix: String) -> LCDItems {
        LCDItems(tracks: tracks, prefix: prefix) { track, order in
            model.startTrack(track, in: order)
        }
    }

    private func turn(_ steps: Int) {
        guard steps != 0 else { return }
        if model.machineScreen == .play {
            model.moveWheel(steps)
            return
        }
        let count = items.count
        guard count > 0 else { return }
        selectedIndex = (min(selectedIndex, count - 1) + steps % count + count) % count
        for _ in 0..<abs(steps) { model.tickFeedback() }
    }

    private func stepOrSkip(_ step: Int) {
        if model.machineScreen == .play { model.skip(step) }
        else { turn(step) }
    }

    private func confirm() {
        if model.machineScreen == .play {
            model.center()
        } else {
            let choices = items
            guard !choices.isEmpty else { return }
            let choice = choices[min(selectedIndex, choices.count - 1)]
            if choice.enabled { choice.action() }
        }
    }

    private func show(_ screen: MachineScreen) {
        selectedIndex = 0
        model.show(screen)
    }

    private func openMenu() {
        switch model.machineScreen {
        case .play: show(.menu)
        case .menu: show(.play)
        case .library, .recent, .skins: show(.menu)
        }
    }
}

private struct SkinFlip: Equatable {
    let previous: Appearance
    let next: Appearance
    let start: Date

    func angle(at time: Date) -> Double {
        if Launch.captureSkinFlip { return 145 }
        let progress = min(1, max(0, time.timeIntervalSince(start) / 0.6))
        let eased = progress * progress * (3 - 2 * progress)
        return eased * 360
    }
}
