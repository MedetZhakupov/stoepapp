import StoreKit

/// Tracks the Stoep Pro entitlement (StoreKit 2). No server check in the POC.
@Observable
final class SubscriptionStore {
    /// Subscription group ID. Matches `Stoep.storekit`; replace with the App Store Connect group ID before release.
    static let groupID = "21500001"
    static let monthlyProductID = "com.medetzhakupov.stoep.pro.monthly"

    /// Off during development: every Pro feature is open and the paywall never appears, in every build
    /// (Debug, devices, TestFlight). Set to `true` before release to turn the subscription back on.
    static let paywallEnabled = false

    /// Whether the user has an active Stoep Pro subscription.
    private(set) var isSubscribed = false

    /// Gate for Pro features and the paywall.
    var isPro: Bool { !Self.paywallEnabled || isSubscribed }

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
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.subscriptionGroupID == Self.groupID,
               transaction.revocationDate == nil {
                active = true
            }
        }
        isSubscribed = active
    }

    /// Fed by `.subscriptionStatusTask(for:)` on the root view.
    func update(with statuses: [Product.SubscriptionInfo.Status]) {
        isSubscribed = statuses.contains { status in
            switch status.state {
            case .subscribed, .inGracePeriod, .inBillingRetryPeriod: true
            default: false
            }
        }
    }
}
