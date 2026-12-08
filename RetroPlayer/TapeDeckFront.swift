import SwiftUI

struct TapeDeckFront<Menu: View>: View {
    @ObservedObject var model: PlayerModel
    @ObservedObject var clock: PlaybackClock
    let menu: Menu
    let up: () -> Void
    let down: () -> Void
    let confirm: () -> Void
    let toggleMenu: () -> Void
    @State private var side = 0
    @State private var flipAngle = 0.0

    private var browsing: Bool { model.machineScreen != .play }
    private var tracks: [Track] {
        if !model.queue.isEmpty { return model.queue }
        return model.current.map { [$0] } ?? []
    }
    private var index: Int {
        guard let current = model.current else { return 0 }
        return tracks.firstIndex { $0.id == current.id } ?? 0
    }
    private var played: Double {
        TapeSide.playedShare(durations: tracks.map(\.duration), index: index, position: clock.position)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                topBar
                window
                counter
                keys
                Text(L.t(browsing ? "deck.hint.menu" : (model.isPlaying ? "deck.hint.play" : "deck.hint.pause")))
                    .font(.system(size: 12))
                    .foregroundStyle(Color(rgb: 0xC3CCD0))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 26)
                    .fill(LinearGradient(colors: [Color(rgb: 0x3B4850), Color(rgb: 0x2F3A40)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
            }
            .zIndex(1)
            sidePanel
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .rotation3DEffect(.degrees(flipAngle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }

    private var topBar: some View {
        HStack {
            Text(verbatim: browsing ? "TAPE DECK · MENU" : "TAPE DECK · SIDE \(side % 2 == 0 ? "A" : "B")")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Color(rgb: 0xDFE6E8))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Circle().fill(model.isPlaying ? Color(rgb: 0x7BE0A8) : Color(rgb: 0x5B676D)).frame(width: 8, height: 8)
                Text(verbatim: model.isPlaying ? "PLAY" : "PAUSE")
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(Color(rgb: 0xDFE6E8))
            .accessibilityHidden(true)
            Spacer(minLength: 4)
            Button(action: toggleMenu) {
                Text(verbatim: browsing ? "BACK" : "MENU")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(browsing ? Theme.gold : Color(rgb: 0xF1E5BD), in: RoundedRectangle(cornerRadius: 8))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.ink)
            .accessibilityIdentifier("deck.menu")
        }
    }

    @ViewBuilder private var window: some View {
        Group {
            if browsing {
                menu.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                cassette
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(rgb: 0x1D2428), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(rgb: 0x56636A), lineWidth: 2))
    }

    private var cassette: some View {
        VStack(spacing: 6) {
            HStack {
                Text(model.current?.title ?? L.t("deck.empty"))
                    .font(.system(size: 13, weight: .heavy))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(verbatim: "\(model.current?.artist ?? "") · \(String(format: "%02d/%02d", index + 1, max(tracks.count, 1)))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(rgb: 0x545D57))
                    .lineLimit(1)
            }
            .padding(.bottom, 3)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.coral).frame(height: 2) }
            HStack(spacing: 0) {
                Theme.coral; Theme.gold; Theme.mint
            }
            .frame(height: 7)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            HStack {
                Text(verbatim: "SIDE \(side % 2 == 0 ? "A" : "B")")
                Spacer()
                Text(verbatim: "\(Self.clockText(sideElapsed)) / \(Self.clockText(sideTotal)) · \(Int((played * 100).rounded()))%")
                    .accessibilityIdentifier("deck.sideProgress")
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(Color(rgb: 0x545D57))
            reels
        }
        .padding(.horizontal, 20)
        .padding(.top, 9)
        .padding(.bottom, 16)
        .background(Color(rgb: 0xF3EBDD), in: RoundedRectangle(cornerRadius: 12))
        .overlay { screws }
        .overlay(alignment: .bottom) {
            HStack(spacing: 10) {
                ForEach(Array([16.0, 26.0, 16.0].enumerated()), id: \.offset) { _, width in
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                        .fill(Color(rgb: 0x1D2428)).frame(width: width, height: 10)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private var reels: some View {
        GeometryReader { proxy in
            let scale = TapeSide.scale(areaWidth: proxy.size.width, areaHeight: proxy.size.height)
            let spinning = model.isPlaying && model.screenActive && model.panel == nil
            ZStack {
                RoundedRectangle(cornerRadius: 30).fill(Color(rgb: 0x2B3236))
                HStack(spacing: 0) {
                    reel(TapeSide.diameter(share: 1 - played, scale: scale), spinning: spinning)
                        .frame(maxWidth: .infinity)
                    reel(TapeSide.diameter(share: played, scale: scale), spinning: spinning)
                        .frame(maxWidth: .infinity)
                }
                RoundedRectangle(cornerRadius: 2).fill(Color(rgb: 0x5A3D2E))
                    .frame(width: proxy.size.width * 0.56, height: 6)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 14)
                Label(L.t(spinning ? "deck.spinning" : "deck.stopped"), systemImage: spinning ? "arrow.clockwise" : "pause.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(rgb: 0xC3CCD0))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 30))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.t(spinning ? "deck.spinning" : "deck.stopped"))
            .accessibilityIdentifier("deck.reels")
        }
        .frame(minHeight: 120)
    }

    private func reel(_ diameter: CGFloat, spinning: Bool) -> some View {
        TimelineView(.animation(paused: !spinning)) { context in
            let angle = spinning ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) * 90 : 0
            ZStack {
                Circle().fill(Color(rgb: 0x3B2F2A))
                Circle()
                    .fill(AngularGradient(colors: [Color(rgb: 0xFDFAF3), Color(rgb: 0xCFC7B8), Color(rgb: 0xFDFAF3)], center: .center))
                    .frame(width: diameter * 0.4, height: diameter * 0.4)
                    .rotationEffect(.degrees(angle))
                Circle().fill(Color(rgb: 0x2B3236)).frame(width: diameter * 0.16, height: diameter * 0.16)
            }
            .frame(width: diameter, height: diameter)
        }
    }

    private var screws: some View {
        GeometryReader { proxy in
            let points = [CGPoint(x: 10, y: 10), CGPoint(x: proxy.size.width - 10, y: 10),
                          CGPoint(x: 10, y: proxy.size.height - 10), CGPoint(x: proxy.size.width - 10, y: proxy.size.height - 10),
                          CGPoint(x: proxy.size.width / 2, y: proxy.size.height - 20)]
            ForEach(points.indices, id: \.self) { i in
                Circle().fill(Color(rgb: 0xCFC6B6))
                    .overlay(Circle().strokeBorder(Color(rgb: 0x9D9384)))
                    .overlay(Rectangle().fill(Color(rgb: 0x7D7466)).frame(width: 6, height: 1))
                    .frame(width: 9, height: 9)
                    .position(points[i])
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var counter: some View {
        let duration = model.current?.duration ?? 0
        let share = duration > 0 ? min(max(clock.position / duration, 0), 1) : 0
        return HStack(spacing: 10) {
            lcd(Self.clockText(clock.position))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(rgb: 0x56636A))
                    Capsule().fill(Theme.gold).frame(width: proxy.size.width * share)
                }
            }
            .frame(height: 6)
            lcd(Self.clockText(duration))
        }
        .accessibilityElement(children: .combine)
    }

    private func lcd(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 14, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color(rgb: 0x1F3A4D))
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Theme.lcd, in: RoundedRectangle(cornerRadius: 8))
    }

    private var keys: some View {
        HStack(spacing: 7) {
            if browsing {
                DeckKey(symbol: "arrowtriangle.up.fill", title: L.t("deck.key.up"), id: "deck.up", tint: Color(rgb: 0xC9CDD0), action: up)
                DeckKey(symbol: "circle.fill", title: L.t("deck.key.ok"), id: "deck.ok", tint: Theme.mint, action: confirm)
                DeckKey(symbol: "arrow.uturn.backward", title: L.t("deck.key.back"), id: "deck.back", tint: Color(rgb: 0xF3EBDD), action: toggleMenu)
                DeckKey(symbol: "arrowtriangle.down.fill", title: L.t("deck.key.down"), id: "deck.down", tint: Color(rgb: 0xC9CDD0), action: down)
            } else {
                DeckKey(symbol: "backward.fill", title: "REW", id: "deck.rew", tint: Color(rgb: 0xC9CDD0),
                        action: { model.skip(-1) }, hold: { model.seek(max(clock.position - 10, 0)) })
                DeckKey(symbol: "play.fill", title: "PLAY", id: "deck.play", tint: Theme.mint,
                        latched: model.isPlaying, led: true, action: { model.center() })
                DeckKey(symbol: "stop.fill", title: "STOP", id: "deck.stop", tint: Color(rgb: 0xF3EBDD),
                        action: { model.stopToTrackStart() })
                DeckKey(symbol: "forward.fill", title: "FF", id: "deck.ff", tint: Color(rgb: 0xC9CDD0),
                        action: { model.skip(1) }, hold: { model.seek(clock.position + 10) })
            }
            DeckKey(symbol: "arrow.left.arrow.right", title: L.t("deck.key.flip"), id: "deck.flip", tint: Theme.gold) {
                guard model.flipSide() else { return }
                side += 1
                withAnimation(.easeInOut(duration: 0.4)) { flipAngle += 360 }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: side)
    }

    private var sidePanel: some View {
        HStack(spacing: 8) {
            panelButton("list.bullet", L.t("deck.queue"), id: "deck.queue") { model.panel = .queue }
            panelButton("music.note", L.t("deck.lyrics"), id: "deck.lyrics") { model.panel = .display }
        }
        .padding(.horizontal, 10)
        .padding(.top, 24)
        .padding(.bottom, 10)
        .background(Color(rgb: 0x262F34), in: UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22))
        .padding(.top, -14)
    }

    private func panelButton(_ symbol: String, _ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 28)
                    .background(Color(rgb: 0xDCEAE3), in: RoundedRectangle(cornerRadius: 9))
                Text(title).font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color(rgb: 0x3B4850), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(rgb: 0x56636A)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(rgb: 0xEEF2F3))
        .accessibilityIdentifier(id)
    }

    static func clockText(_ seconds: TimeInterval) -> String {
        let s = seconds.isFinite ? max(0, Int(seconds)) : 0
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private var sideTotal: TimeInterval { tracks.reduce(0) { $0 + ($1.duration.isFinite ? max(0, $1.duration) : 0) } }
    private var sideElapsed: TimeInterval { sideTotal * played }
}

private struct DeckKey: View {
    let symbol: String
    let title: String
    let id: String
    let tint: Color
    var latched = false
    var led = false
    let action: () -> Void
    var hold: (() -> Void)?
    @State private var pressed = false

    init(symbol: String, title: String, id: String, tint: Color, latched: Bool = false, led: Bool = false,
         action: @escaping () -> Void, hold: (() -> Void)? = nil) {
        self.symbol = symbol; self.title = title; self.id = id; self.tint = tint
        self.latched = latched; self.led = led; self.action = action; self.hold = hold
    }

    var body: some View {
        let down = pressed || latched
        VStack(spacing: 3) {
            if led {
                Circle().fill(latched ? Color(rgb: 0x7BE0A8) : Color(rgb: 0x7A8580)).frame(width: 7, height: 7)
                    .shadow(color: latched ? Color(rgb: 0x7BE0A8) : .clear, radius: 3)
            }
            Image(systemName: symbol).font(.system(size: 17, weight: .bold))
            Text(verbatim: title).font(.system(size: 12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(led && !latched ? Color(rgb: 0x55605B) : Theme.ink)
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 72)
        .background((led && !latched) ? Color(rgb: 0xC4CFCA) : tint, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(down ? 0.08 : 0)))
        .shadow(color: .black.opacity(0.35), radius: 0, y: down ? 1 : 4)
        .offset(y: down ? 3 : 0)
        .contentShape(Rectangle())
        .onTapGesture { action() }
        .onLongPressGesture(minimumDuration: 0.4, perform: { hold?() }, onPressingChanged: { pressed = $0 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(latched ? .isSelected : [])
        .accessibilityAction { action() }
        .accessibilityIdentifier(id)
    }
}
