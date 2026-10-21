import StoreKit

/// Tracks the Stoep Pro entitlement (StoreKit 2). No server check in the POC.
@Observable
final class SubscriptionStore {
    /// Subscription group ID. Matches `Stoep.storekit`; replace with the App Store Connect group ID before release.
    static let groupID = "21500001"
    static let monthlyProductID = "com.medetzhakupov.stoep.pro.monthly"

    private(set) var isPro = false

    /// Checks current entitlements, then listens for renewals, refunds and purchases made elsewhere.
    func start() async {
        await refresh()
        for await update in Transaction.updates {
            if case .verified(let transaction) = update {
                await transaction.finish()
            }
            await refresh()
        }
    }

    func refresh() async {
        #if DEBUG
        // Launch with `-unlockPro` to test gated screens without StoreKit (e.g. when launched outside Xcode).
        if ProcessInfo.processInfo.arguments.contains("-unlockPro") {
            isPro = true
            return
        }
        #endif
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.subscriptionGroupID == Self.groupID,
               transaction.revocationDate == nil {
                active = true
            }
        }
        isPro = active
    }

    /// Fed by `.subscriptionStatusTask(for:)` on the root view.
    func update(with statuses: [Product.SubscriptionInfo.Status]) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-unlockPro") { return }
        #endif
        isPro = statuses.contains { status in
            switch status.state {
            case .subscribed, .inGracePeriod, .inBillingRetryPeriod: true
            default: false
            }
        }
    }
}
