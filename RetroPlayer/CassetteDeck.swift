import SwiftUI

struct CassetteDeck: View {
    let title: String
    var trim: Trim = .original

    var body: some View {
        VStack(spacing: 4) {
            VStack(spacing: 7) {
                if title.isEmpty {
                    Image(systemName: "opticaldisc")
                        .font(.caption2.bold())
                } else {
                    Text(title)
                        .lineLimit(1)
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .leading) {
                            Image(systemName: "opticaldisc").font(.caption2.bold())
                        }
                }
                TapeReels(playing: false, size: 30)
                    .frame(maxWidth: 225)
                    .accessibilityHidden(true)
            }
            .padding(7)
            .background {
                let bands = [
                    Gradient.Stop(color: Color(rgb: 0xF7EDCE), location: 0),
                    .init(color: Color(rgb: 0xF7EDCE), location: 0.24),
                    .init(color: Theme.mint, location: 0.24),
                    .init(color: Theme.mint, location: 0.39),
                    .init(color: Theme.gold, location: 0.39),
                    .init(color: Theme.gold, location: 0.57),
                    .init(color: Color(rgb: 0xD77859), location: 0.57),
                    .init(color: Color(rgb: 0xD77859), location: 0.77),
                    .init(color: Theme.goldTint, location: 0.77)
                ]
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(stops: bands, startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(rgb: 0xA49B80)))
            }
            RoundedRectangle(cornerRadius: 3).fill(trim == .original ? Color(rgb: 0x596C67).opacity(0.45) : trim.color)
                .frame(width: 101, height: 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            RoundedRectangle(cornerRadius: 13)
                .fill(LinearGradient(colors: [Color(rgb: 0xF3F0D9), Color(rgb: 0xAAB6AF), Color(rgb: 0xFAF8E8),
                                              Color(rgb: 0x93A39D), Color(rgb: 0xD6DDD8)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 13).inset(by: 2).strokeBorder(.white.opacity(0.58)))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color(rgb: 0x8B9892)))
                .shadow(color: Theme.ink.opacity(0.21), radius: 4, x: 0, y: 3)
        }
        .overlay(alignment: .topLeading) { screw }
        .overlay(alignment: .bottomLeading) { screw }
        .overlay(alignment: .topTrailing) { screw }
        .overlay(alignment: .bottomTrailing) { screw }
        .accessibilityHidden(true)
    }

    private var screw: some View {
        Circle().fill(Theme.muted).frame(width: 4, height: 4)
            .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 0.6))
            .padding(5)
    }

}

struct TapeReels: View {
    let playing: Bool
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: !playing || reduceMotion)) { context in
            let seconds = playing && !reduceMotion ? context.date.timeIntervalSinceReferenceDate : 0
            let angle = seconds.truncatingRemainder(dividingBy: 1.6) * 225
            HStack(spacing: 6) {
                reel(angle)
                reel(angle)
            }
            .padding(4)
            .background {
                Capsule().fill(LinearGradient(colors: [Color(rgb: 0x50625A), Color(rgb: 0x25312D)],
                                               startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.45)))
            }
        }
    }

    private func reel(_ angle: Double) -> some View {
        ZStack {
            Circle().fill(Color(rgb: 0xE2D9BE))
            ForEach(0..<4, id: \.self) { index in
                Capsule().fill(Color(rgb: 0x6E8279))
                    .frame(width: size * 0.17, height: size * 0.30)
                    .offset(y: -size * 0.27)
                    .rotationEffect(.degrees(Double(index) * 90))
            }
            Circle().fill(Color(rgb: 0x263A36)).frame(width: size * 0.37)
                .overlay(Circle().strokeBorder(Theme.cream))
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(angle))
        .overlay(Circle().strokeBorder(Theme.cream, lineWidth: 1))
    }
}
