import Combine
import StoreKit
import SwiftUI

@main
struct RetroPlayerApp: App {
    var body: some Scene {
        WindowGroup { PlayerRoot() }
    }
}

struct PlayerRoot: View {
    @StateObject private var model = PlayerModel()
    @StateObject private var purchases = Purchases()
    @Environment(\.scenePhase) private var scene
    @Environment(\.requestReview) private var requestReview
    @State private var initialized = false
    @State private var ratingOpportunity = false
    @State private var foregroundDate = Date.distantPast
    @State private var unfolded = false
    @State private var hingeNote = "no hinge event"
    @State private var width: CGFloat = 0
    private var wide: Bool { width >= StageLayout.minSplitWidth }
    private var split: Bool { wide || Launch.splitPreview }

    private let pulse = Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"

    var body: some View {
        stage
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .modifier(UnfoldWatcher(unfolded: $unfolded, note: $hingeNote))
            .overlay(alignment: .topLeading) {
                if Launch.seed {
                    Color.clear.frame(width: 1, height: 1)
                        .accessibilityElement().accessibilityIdentifier("duo.state")
                        .accessibilityLabel("unfolded=\(unfolded) wide=\(wide) split=\(split) \(hingeNote)")
                }
            }
            .preferredColorScheme(.dark)
            .task {
                guard !initialized else { return }
                initialized = true
                model.start()
                prepareReviewOpportunity()
            }
            .task { await purchases.observeLegacyTransactions() }
            .onChange(of: scene) { _, phase in
                guard initialized else { return }
                if phase == .active {
                    model.foreground()
                    prepareReviewOpportunity()
                }
                if phase == .background {
                    ratingOpportunity = false
                    model.background()
                }
            }
            .onReceive(pulse) { _ in
                guard initialized, scene == .active else { return }
                model.poll()
                tickPrompts()
            }
            .fullScreenCover(isPresented: Binding(get: { model.panel != nil && !(split && model.panel == .library) },
                                                  set: { if !$0 { model.dismissPanel() } })) {
                PanelContent(model: model, purchases: purchases)
                    .preferredColorScheme(.light)
            }
    }

    private var arrangementAvailable: Bool { if #available(iOS 27.1, *) { return true } else { return false } }
    @ViewBuilder private var stage: some View {
        switch StageLayout.decide(width: width, unfolded: unfolded, arrangementAvailable: arrangementAvailable,
                                  splitPreview: Launch.splitPreview) {
        case .arrangement:
            if #available(iOS 27.1, *) {
                ArrangementView {
                    PlayerView(model: model)
                } secondary: {
                    libraryPane
                }
                .arrangementViewStyle(.split)
            } else {
                HStack(spacing: 0) { PlayerView(model: model); libraryPane }
            }
        case .sideBySide:
            HStack(spacing: 0) { PlayerView(model: model); libraryPane }
        case .stacked:
            VStack(spacing: 0) { PlayerView(model: model); libraryPane }
        case .single:
            PlayerView(model: model)
        }
    }
    private var libraryPane: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            LibraryView(model: model, embedded: true)
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.coralInk)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("duo.library")
    }

    private func tickPrompts() {
        if model.presentMilestoneIfIdle() { return }
        guard ratingOpportunity, Date().timeIntervalSince(foregroundDate) > 2 else { return }
        if model.markReview(version: version) {
            ratingOpportunity = false
            requestReview()
        }
    }

    private func prepareReviewOpportunity() {
        foregroundDate = Date()
        ratingOpportunity = model.reviewEligible(version: version)
    }
}

struct PanelContent: View {
    @ObservedObject var model: PlayerModel
    @ObservedObject var purchases: Purchases

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            switch model.panel {
            case .library: LibraryView(model: model)
            case .settings: SettingsPanel(model: model, purchases: purchases)
            case .queue: QueuePanel(model: model)
            case .display: DisplayPanel(model: model)
            case .share: CardSharePanel(model: model)
            case .importCode: ImportPanel(model: model)
            case .help: HelpPanel(close: model.dismissPanel)
            case .milestone(let milestone): CardSharePanel(model: model, milestone: milestone)
            case nil: EmptyView()
            }
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.coralInk)
    }
}

struct UnfoldWatcher: ViewModifier {
    @Binding var unfolded: Bool
    @Binding var note: String
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, new in
                unfolded = new.hinge?.status == .fullyOpen
                note = new.hinge.map { "hinge=\(String(describing: $0.status))" } ?? "hinge=nil"
            }
        } else {
            content
        }
    }
}
