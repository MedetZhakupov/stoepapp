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
                PaywallMapHeader()

                Text("Try Stoep Pro free for 3 days")
                    .stoepFont(.display)
                    .foregroundStyle(.stoepInk)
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
                .font(.stoep(.footnote))
                .foregroundStyle(.stoepInkSecondary)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .tint(.stoepAccent)
        .background(.stoepBackground)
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
            Text(text).font(.stoep(.body)).foregroundStyle(.stoepInk)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.stoepAccentText)
                .font(.system(size: 28))
                .frame(width: 36)
        }
    }
}

/// The live map with a sun study around the sample house, fading into the page.
private struct PaywallMapHeader: View {
    @State private var map: MapState = {
        let map = MapState()
        map.interactive = false
        return map
    }()

    var body: some View {
        StoepMap(state: map)
            .frame(height: 330)
            .clipShape(.rect(cornerRadius: StoepRadius.card))
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                guard let house = OnboardingData.load()?.house.coordinate else { return }
                // Mid-afternoon, so the shadows and the sun path read well.
                let afternoon = Calendar.current.startOfDay(for: .now).addingTimeInterval(15 * 3600)
                map.highlightedBuilding = house
                map.sunStudy = SunStudy(center: house, date: afternoon)
                map.move(to: MapCamera(center: house, zoom: 17, pitch: 60, bearing: 20), transition: .jump)
            }
    }
}
