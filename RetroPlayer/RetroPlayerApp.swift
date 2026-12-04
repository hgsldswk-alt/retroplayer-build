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

    private let pulse = Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"

    var body: some View {
        PlayerView(model: model)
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
            .fullScreenCover(isPresented: Binding(get: { model.panel != nil },
                                                  set: { if !$0 { model.dismissPanel() } })) {
                PanelContent(model: model, purchases: purchases)
                    .preferredColorScheme(.light)
            }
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
