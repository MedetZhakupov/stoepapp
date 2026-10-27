import StoreKit
import SwiftUI

/// Where the pass sheet was opened from, for `pass_sheet_shown`.
enum PassSheetSource: String {
    case lockedSection = "locked_section"
    case lockedLayer = "locked_layer"
    case saved
    case about
}

/// Stoep Pass sheet: what's included, the two one-off options and Restore Purchases. Not a full-screen paywall.
struct PassSheet: View {
    var source: PassSheetSource
    var onClose: () -> Void

    @Environment(PassStore.self) private var pass
    @State private var buying: String?
    @State private var restoring = false
    @State private var notice: Notice?
    @State private var purchased = 0

    private enum Notice: Equatable {
        case pending, failed, restoreFailed, nothingToRestore
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Stoep Pass")
                            .stoepFont(.display)
                            .foregroundStyle(.stoepInk)
                        Text("No subscription. A Stoep Pass covers your whole search.")
                            .font(.stoep(.body))
                            .foregroundStyle(.stoepInkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        IncludedRow(systemImage: "chart.line.uptrend.xyaxis", text: "Full value & WOZ history")
                        IncludedRow(systemImage: "hammer", text: "Upcoming works, schools & safety")
                        IncludedRow(systemImage: "square.3.layers.3d", text: "All risk layers")
                    }

                    if let passExpiry = pass.passExpiry, pass.isActive {
                        Text("Your pass runs until \(passExpiry, format: .dateTime.day().month(.wide).year()). Buying again adds to that date.")
                            .font(.stoep(.subheadline))
                            .foregroundStyle(.stoepInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    options

                    if let notice {
                        Text(noticeText(notice))
                            .font(.stoep(.subheadline))
                            .foregroundStyle(notice == .pending ? .stoepInk : .stoepRiskHighText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("One-time purchase. Doesn't renew.")
                            .font(.stoep(.footnote))
                            .foregroundStyle(.stoepInkSecondary)
                        Button {
                            Task { await restore() }
                        } label: {
                            if restoring { ProgressView() } else { Text("Restore Purchases") }
                        }
                        .buttonStyle(.glass)
                        .disabled(restoring)
                        HStack(spacing: 16) {
                            Link("Terms of Use", destination: Legal.termsURL)
                            Link("Privacy Policy", destination: Legal.privacyURL)
                        }
                        .font(.stoep(.footnote))
                    }
                }
                .padding(24)
            }
            .background(.stoepBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onClose) { Image(systemName: "xmark") }
                        .accessibilityLabel(Text("Close"))
                }
            }
        }
        .sensoryFeedback(.success, trigger: purchased)
        .task {
            Analytics.track(.passSheetShown, ["source": source.rawValue])
            if pass.products.isEmpty { await pass.loadProducts() }
        }
    }

    @ViewBuilder private var options: some View {
        if pass.products.isEmpty {
            if pass.productsFailed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Couldn't load the Stoep Pass options.")
                        .font(.stoep(.subheadline))
                        .foregroundStyle(.stoepInk)
                    Button("Try again") { Task { await pass.loadProducts() } }
                        .buttonStyle(.glass)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: 12) {
                ForEach(pass.products, id: \.id) { product in
                    PassOptionButton(
                        product: product,
                        isBuying: buying == product.id,
                        isDisabled: buying != nil
                    ) {
                        Task { await buy(product) }
                    }
                }
            }
        }
    }

    private func buy(_ product: Product) async {
        buying = product.id
        notice = nil
        defer { buying = nil }
        do {
            switch try await pass.purchase(product) {
            case .purchased:
                purchased += 1
                onClose()
            case .pending:
                notice = .pending
            case .cancelled:
                break
            }
        } catch {
            notice = .failed
        }
    }

    private func restore() async {
        restoring = true
        notice = nil
        defer { restoring = false }
        do {
            try await pass.restore()
            if pass.isActive { onClose() } else { notice = .nothingToRestore }
        } catch {
            notice = .restoreFailed
        }
    }

    private func noticeText(_ notice: Notice) -> LocalizedStringKey {
        switch notice {
        case .pending: "Waiting for approval. Your pass starts as soon as the purchase is approved."
        case .failed: "The purchase didn't go through. You haven't been charged."
        case .restoreFailed: "Couldn't reach the App Store. Try again in a moment."
        case .nothingToRestore: "No Stoep Pass found for this Apple Account."
        }
    }
}

private struct PassOptionButton: View {
    let product: Product
    let isBuying: Bool
    let isDisabled: Bool
    let action: () -> Void

    private var pass: PassProduct? { PassProduct(rawValue: product.id) }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title).font(.stoep(.headline))
                        if pass == .sixMonths {
                            Text("Best value")
                                .font(.stoep(.caption))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.stoepBrick, in: .capsule)
                                .foregroundStyle(.stoepOnBrick)
                        }
                    }
                    Text(duration).font(.stoep(.subheadline)).opacity(0.85)
                }
                Spacer()
                if isBuying {
                    ProgressView()
                } else {
                    Text(verbatim: product.displayPrice)
                        .font(.stoep(.headline))
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.stoepAccent)
        .disabled(isDisabled)
        .accessibilityElement(children: .combine)
    }

    private var title: LocalizedStringKey {
        pass == .sixMonths ? "6 months" : "3 months"
    }

    private var duration: LocalizedStringKey {
        pass == .sixMonths ? "180 days, one payment" : "90 days, one payment"
    }
}

private struct IncludedRow: View {
    let systemImage: String
    let text: LocalizedStringKey

    var body: some View {
        Label {
            Text(text).font(.stoep(.body)).foregroundStyle(.stoepInk)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.stoepAccentText)
                .scaledSymbol(size: 22)
                .frame(minWidth: 32)
        }
    }
}
