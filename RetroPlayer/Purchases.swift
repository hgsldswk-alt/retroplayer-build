import Combine
import StoreKit

@MainActor
final class Purchases: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var message: String?

    private let legacyProID = "com.hgsldswk.retroplayer.pro"

    func observeLegacyTransactions() async {
        guard !Launch.seed else { return }
        for await result in StoreKit.Transaction.updates {
            guard !Task.isCancelled else { return }
            if case .verified(let transaction) = result, isLegacyPro(transaction) {
                await transaction.finish()
            }
        }
    }

    func restore() async {
        guard !busy, !Launch.seed else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await AppStore.sync()
            for await result in StoreKit.Transaction.currentEntitlements {
                if case .verified(let transaction) = result, isLegacyPro(transaction),
                   transaction.revocationDate == nil, !transaction.isUpgraded {
                    message = L.t("purchase.restored")
                    return
                }
            }
            message = L.t("purchase.none")
        } catch {
            message = L.t("purchase.restore-error")
        }
    }

    private func isLegacyPro(_ transaction: StoreKit.Transaction) -> Bool {
        transaction.productID == legacyProID && transaction.productType == .nonConsumable
    }
}
