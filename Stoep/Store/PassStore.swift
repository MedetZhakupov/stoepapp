import Foundation
import OSLog
import StoreKit
import SwiftUI

/// The two one-off Stoep Pass products (non-renewing; no subscription group, no trial).
nonisolated enum PassProduct: String, CaseIterable, Sendable {
    case threeMonths = "nl.stoep.pass.3m"
    case sixMonths = "nl.stoep.pass.6m"

    /// Apple doesn't track expiry for non-renewing products, so the app owns the duration.
    var days: Int {
        switch self {
        case .threeMonths: 90
        case .sixMonths: 180
        }
    }

    static var ids: Set<String> { Set(allCases.map(\.rawValue)) }
}

/// One verified pass purchase, as far as expiry is concerned.
nonisolated struct PassPurchase: Equatable, Sendable {
    var product: PassProduct
    var purchaseDate: Date
    /// The signed transaction (JWS) the backend verifies against Apple's root certificate. `nil` in tests.
    var signedTransaction: String? = nil
}

/// Owns the Stoep Pass: products, purchases and the expiry the app computes from them.
@Observable
final class PassStore {
    enum PurchaseOutcome: Equatable {
        case purchased, cancelled, pending
    }

    private(set) var products: [Product] = []
    private(set) var passExpiry: Date?
    /// Value for the `X-Stoep-Pass` header: the signed transactions behind the current pass, or `nil` without one.
    private(set) var passProof: String?
    private(set) var productsFailed = false

    var isActive: Bool { passExpiry.map { $0 > .now } ?? false }

    /// The last 14 days of an active pass, when Saved suggests extending it.
    var isEndingSoon: Bool {
        guard let passExpiry, isActive else { return false }
        return passExpiry.timeIntervalSinceNow < 14 * 86_400
    }

    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "pass")

    /// Loads products and purchases, then listens for purchases made elsewhere (other devices, Ask to Buy).
    func start() async {
        await loadProducts()
        await refresh()
        for await update in Transaction.updates {
            await refresh()
            if case .verified(let transaction) = update { await transaction.finish() }
        }
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: PassProduct.ids)
            products = PassProduct.allCases.compactMap { pass in loaded.first { $0.id == pass.rawValue } }
            productsFailed = products.isEmpty
        } catch {
            Self.log.error("Pass products failed to load: \(error.localizedDescription, privacy: .public)")
            productsFailed = true
        }
    }

    /// Recomputes expiry from every verified, non-revoked pass transaction.
    ///
    /// `Transaction.all` rather than `currentEntitlements`: the latter carries only the latest transaction per
    /// product, which would drop an earlier purchase of the same pass and break stacking.
    func refresh() async {
        var purchases: [PassPurchase] = []
        for await result in Transaction.all {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil,
                  let product = PassProduct(rawValue: transaction.productID) else { continue }
            purchases.append(PassPurchase(product: product, purchaseDate: transaction.purchaseDate, signedTransaction: result.jwsRepresentation))
        }
        passExpiry = Self.expiry(of: purchases)
        passProof = isActive ? Self.proof(of: purchases) : nil
    }

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        let wasActive = isActive
        switch try await product.purchase() {
        case .success(.verified(let transaction)):
            await refresh()
            await transaction.finish()
            Analytics.track(wasActive ? .passExtended : .passPurchased, ["product": transaction.productID])
            return .purchased
        case .success(.unverified(_, let error)):
            throw error
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Restore Purchases: asks the App Store to sync this Apple Account's transactions.
    func restore() async throws {
        try await AppStore.sync()
        await refresh()
        if isActive { Analytics.track(.passRestored) }
    }

    /// Folds purchases in date order: a pass bought while another is active starts when that one ends.
    nonisolated static func expiry(of purchases: [PassPurchase], calendar: Calendar = .gregorianUTC) -> Date? {
        purchases.sorted { $0.purchaseDate < $1.purchaseDate }.reduce(nil) { expiry, purchase in
            let start = max(expiry ?? purchase.purchaseDate, purchase.purchaseDate)
            return calendar.date(byAdding: .day, value: purchase.product.days, to: start)
        }
    }
}

extension PassStore {
    /// The header the backend gets: at most `limit` newest signed transactions from the run of back-to-back passes that
    /// ends in the current expiry, comma separated. Earlier passes that ended before a gap don't affect expiry, so
    /// they're left out; a run longer than `limit` loses its oldest passes, which can only shorten the expiry the
    /// backend computes. Each transaction is about 4.5 KB, hence the cap.
    nonisolated static func proof(of purchases: [PassPurchase], limit: Int = 3, calendar: Calendar = .gregorianUTC) -> String? {
        var run: [PassPurchase] = []
        var expiry: Date?
        for purchase in purchases.sorted(by: { $0.purchaseDate < $1.purchaseDate }) {
            if let expiry, purchase.purchaseDate >= expiry { run = [] }
            let start = max(expiry ?? purchase.purchaseDate, purchase.purchaseDate)
            expiry = calendar.date(byAdding: .day, value: purchase.product.days, to: start)
            run.append(purchase)
        }
        let signed = run.suffix(limit).compactMap(\.signedTransaction)
        return signed.isEmpty ? nil : signed.joined(separator: ",")
    }
}

nonisolated extension Calendar {
    static let gregorianUTC: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}

extension EnvironmentValues {
    /// Whether a Stoep Pass is active. Gates pass sections and layers.
    @Entry var passActive = false
}
