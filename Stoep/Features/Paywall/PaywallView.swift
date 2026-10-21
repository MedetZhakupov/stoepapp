import StoreKit
import SwiftUI

/// Stoep Pro paywall: native `SubscriptionStoreView` with a 3-day free trial.
struct PaywallView: View {
    var onClose: () -> Void

    @Environment(SubscriptionStore.self) private var subscriptions
    @State private var monthlyPrice: String?

    var body: some View {
        SubscriptionStoreView(groupID: SubscriptionStore.groupID) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Try Stoep Pro free for 3 days")
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 14) {
                    BenefitRow(systemImage: "building.2.crop.circle", text: "3D reports for any home")
                    BenefitRow(systemImage: "square.3.layers.3d", text: "Neighbourhood and risk layers")
                    BenefitRow(systemImage: "infinity", text: "Unlimited reports")
                }

                Group {
                    if let monthlyPrice {
                        Text("Free for 3 days, then \(monthlyPrice) per month. Your subscription renews automatically until you cancel in Settings.")
                    } else {
                        Text("Free for 3 days, then a monthly price. Your subscription renews automatically until you cancel in Settings.")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 72)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.hidden, for: .cancellation)
        .subscriptionStorePolicyDestination(url: Legal.termsURL, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: Legal.privacyURL, for: .privacyPolicy)
        .overlay(alignment: .topLeading) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(Text("Close"))
            .padding(16)
        }
        .onInAppPurchaseCompletion { _, result in
            guard case .success(.success(let verification)) = result,
                  case .verified(let transaction) = verification else { return }
            let isTrial = transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial
            Analytics.track(isTrial ? .trialStarted : .subscribed, ["product": transaction.productID])
            await subscriptions.refresh()
            onClose()
        }
        .task {
            Analytics.track(.paywallShown)
            monthlyPrice = try? await Product.products(for: [SubscriptionStore.monthlyProductID]).first?.displayPrice
        }
    }
}

private struct BenefitRow: View {
    let systemImage: String
    let text: LocalizedStringKey

    var body: some View {
        Label {
            Text(text).font(.body.weight(.medium))
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .font(.title2)
        }
    }
}
