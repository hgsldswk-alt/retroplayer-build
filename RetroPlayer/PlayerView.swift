import SwiftUI

struct LCDScreen: View {
    @ObservedObject var clock: PlaybackClock
    let track: Track?
    let playing: Bool
    let starting: Bool
    let selecting: Bool
    let message: String?
    var onSeek: ((TimeInterval) -> Void)?
    var retry: () -> Void
    var samples: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragPosition: Double?
    private var duration: TimeInterval { max(track?.duration ?? 0, 1) }
    private var displayed: TimeInterval { dragPosition ?? (selecting ? 0 : min(max(0, clock.position), duration)) }

    private var status: String {
        if selecting { return L.t("play.selected") }
        if starting { return L.t("play.starting") }
        return playing ? L.t("play.playing") : L.t("play.ready")
    }

    var body: some View {
        GeometryReader { geometry in
            let artSize = max(32, min(geometry.size.width * 0.55, geometry.size.height - 131))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Label(status, systemImage: selecting ? "list.bullet" : "waveform")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .accessibilityIdentifier("play.status")
                    Spacer(minLength: 3)
                    if let state = track?.download {
                        Label(state.label, systemImage: state.symbol)
                            .font(.caption2.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Divider().overlay(Theme.lcdInk.opacity(0.25))
                if let message {
                    Text(message)
                        .font(.caption)
                        .lineLimit(3)
                        .accessibilityIdentifier("play.error")
                    lcdAction(L.t("play.retry"), icon: "arrow.clockwise", id: "play.retry", action: retry)
                } else if track == nil {
                    Spacer(minLength: 0)
                    trackTitle
                    Text(L.t("play.choose-detail")).font(.caption).lineLimit(2)
                    lcdAction(L.t("library.samples"), icon: "headphones", id: "play.samples", action: samples)
                } else {
                    Spacer(minLength: 0)
                    if geometry.size.height >= 215 {
                        ArtworkTile(track: track, size: artSize)
                            .frame(width: artSize)
                            .frame(maxWidth: .infinity)
                        trackDetails
                    } else {
                        HStack(spacing: 10) {
                            ArtworkTile(track: track, size: 43).frame(width: 43)
                            trackDetails
                        }
                    }
                }
                Spacer(minLength: 0)
                progressBar
                HStack {
                    Text(Self.time(displayed))
                    Spacer()
                    Text(Self.time(track?.duration ?? 0))
                }
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .accessibilityHidden(true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background {
            Rectangle().fill(playing ? Theme.lcd : Color(rgb: 0x9BAFB7))
                .overlay {
                    RadialGradient(colors: [.white.opacity(playing ? 0.40 : 0), .clear],
                                   center: .top, startRadius: 0, endRadius: 245)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: playing)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("play.lcd")
    }

    private var trackTitle: some View {
        Text(track?.title ?? L.t("play.choose"))
            .font(.system(.title3, design: .monospaced).weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityIdentifier("play.track-title")
    }

    private var trackDetails: some View {
        VStack(alignment: .leading, spacing: 2) {
            trackTitle
            if let track {
                Text(track.artist + " ? " + track.album)
                    .font(.caption).lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lcdAction(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .frame(minHeight: 44)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var progressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(rgb: 0xA4BFCC))
                Capsule().fill(Color(rgb: 0x28586B)).frame(width: geometry.size.width * displayed / duration)
            }
            .frame(height: 5)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard onSeek != nil else { return }
                    dragPosition = seekPosition(value.location.x, width: geometry.size.width)
                }
                .onEnded { value in
                    onSeek?(seekPosition(value.location.x, width: geometry.size.width))
                    dragPosition = nil
                })
        }
        .frame(height: 17)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("play.progress"))
        .accessibilityValue(Self.time(displayed))
        .accessibilityAdjustableAction { direction in
            if direction == .increment { onSeek?(displayed + 5) }
            if direction == .decrement { onSeek?(displayed - 5) }
        }
        .accessibilityIdentifier("play.progress")
    }

    private func seekPosition(_ x: CGFloat, width: CGFloat) -> TimeInterval {
        min(max(x / max(width, 1), 0), 1) * duration
    }

    private static func time(_ seconds: TimeInterval) -> String {
        let value = Int(min(max(0, seconds), 359_999))
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

struct DialWheel: View {
    let playing: Bool
    let browsing: Bool
    let trim: Trim
    var turn: (Int) -> Void
    var menu: () -> Void
    var previous: () -> Void
    var center: () -> Void
    var next: () -> Void

    @State private var steps = WheelSteps()
    @State private var dragMoved = false
    @State private var release = Date.distantPast
    @State private var tick = 0

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(rgb: 0xFFF8E8), trim.color, Color(rgb: 0xDAC9B1)],
                                         center: .topLeading, startRadius: 0, endRadius: size))
                    .overlay(Circle().strokeBorder(Color(rgb: 0xBAAA92)))
                    .shadow(color: Theme.ink.opacity(0.22), radius: 2, x: 0, y: 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L.t("play.wheel"))
                    .accessibilityAdjustableAction { direction in
                        if direction == .increment { turn(1); tick += 1 }
                        if direction == .decrement { turn(-1); tick -= 1 }
                    }
                    .accessibilityIdentifier("play.wheel-adjustable")
                Circle().strokeBorder(Color(rgb: 0xCBBBA6), lineWidth: 1).padding(8).allowsHitTesting(false)
                    .accessibilityHidden(true)
                Capsule().fill(Theme.coralInk.opacity(0.48))
                    .frame(width: 2, height: 7)
                    .offset(y: -size * 0.46)
                    .rotationEffect(.degrees(Double(tick % 16) * WheelSteps.degreesPerStep))
                    .allowsHitTesting(false).accessibilityHidden(true)
                Button { activate(menu) } label: {
                    Text(L.t("wheel.menu"))
                        .font(.system(.caption2, design: .monospaced).weight(.black))
                        .tracking(0.9)
                        .frame(minWidth: 56, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("play.wheel-menu")
                .position(x: size * 0.5, y: size * 0.15)
                dialButton(browsing ? "chevron.up" : "backward.end.fill",
                           title: L.t(browsing ? "wheel.previous-item" : "play.previous"), id: "play.previous", action: previous)
                    .position(x: size * 0.15, y: size * 0.5)
                dialButton(browsing ? "chevron.down" : "forward.end.fill",
                           title: L.t(browsing ? "wheel.next-item" : "play.next"), id: "play.next", action: next)
                    .position(x: size * 0.85, y: size * 0.5)
                dialButton(browsing ? "checkmark" : (playing ? "pause.fill" : "play.fill"),
                           title: L.t(browsing ? "wheel.confirm" : "play.toggle"), id: "play.wheel-play", action: center)
                    .position(x: size * 0.5, y: size * 0.85)
                Button { activate(center) } label: {
                    Circle().fill(Theme.coralInk.opacity(0.80))
                        .frame(width: size * 0.05, height: size * 0.05)
                        .frame(width: size * 0.34, height: size * 0.34)
                        .contentShape(RoundedRectangle(cornerRadius: size * 0.105))
                }
                .buttonStyle(CenterKeyStyle(radius: size * 0.105))
                .accessibilityLabel(L.t(browsing ? "wheel.confirm" : "play.toggle"))
                .accessibilityIdentifier("play.center")
                .position(x: size / 2, y: size / 2)
            }
            .foregroundStyle(Theme.ink)
            .contentShape(Circle())
            .coordinateSpace(name: "dial")
            .simultaneousGesture(drag(size))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("play.wheel")
        }
    }

    private func dialButton(_ symbol: String, title: String, id: String, action: @escaping () -> Void) -> some View {
        Button { activate(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private func drag(_ size: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 7, coordinateSpace: .named("dial"))
            .onChanged { value in
                let origin = size / 2
                func angle(_ point: CGPoint) -> Double? {
                    let x = point.x - origin
                    let y = point.y - origin
                    let radius = hypot(x, y)
                    guard radius > size * 0.20, radius < size * 0.63 else { return nil }
                    return Double(atan2(y, x)) * 180 / Double.pi
                }
                guard let start = angle(value.startLocation) else { return }
                if !dragMoved {
                    dragMoved = true
                    _ = steps.update(start)
                }
                guard let current = angle(value.location) else { steps.reset(); return }
                let increment = steps.update(current)
                if increment != 0 {
                    tick += increment
                    turn(increment)
                }
            }
            .onEnded { _ in
                if dragMoved { release = Date() }
                dragMoved = false
                steps.reset()
            }
    }

    private func activate(_ action: () -> Void) {
        guard !dragMoved, Date().timeIntervalSince(release) > 0.13 else { return }
        action()
    }
}

private struct CenterKeyStyle: ButtonStyle {
    let radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let key = RoundedRectangle(cornerRadius: radius)
        let pressed = configuration.isPressed
        return configuration.label
            .background {
                key.fill(LinearGradient(colors: [Color(rgb: 0xFAF2DF), Color(rgb: 0xE2D4BF)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(key.strokeBorder(Color(rgb: 0xBAAC99)))
                    .shadow(color: .black.opacity(pressed ? 0.13 : 0.28),
                            radius: pressed ? 0.7 : 3, y: pressed ? 0.5 : 3)
            }
            .offset(y: pressed ? 1.5 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
    }
}
