import Foundation
import Testing
@testable import Stoep

/// Expiry stacking for Stoep Pass (spec v2 §6.3): `expiry = max(expiry, purchaseDate) + duration`, in date order.
struct PassExpiryTests {
    private func day(_ string: String) -> Date {
        try! Date("\(string)T12:00:00Z", strategy: .iso8601)
    }

    private func buy(_ product: PassProduct, on date: String) -> PassPurchase {
        PassPurchase(product: product, purchaseDate: day(date))
    }

    @Test func noPurchasesMeansNoPass() {
        #expect(PassStore.expiry(of: []) == nil)
    }

    @Test func singlePassRunsForItsDuration() {
        #expect(PassStore.expiry(of: [buy(.threeMonths, on: "2026-01-01")]) == day("2026-04-01"))
        #expect(PassStore.expiry(of: [buy(.sixMonths, on: "2026-01-01")]) == day("2026-06-30"))
    }

    @Test func backToBackPassesAddUp() {
        // The second pass is bought on the day the first ends.
        let purchases = [buy(.threeMonths, on: "2026-01-01"), buy(.threeMonths, on: "2026-04-01")]
        #expect(PassStore.expiry(of: purchases) == day("2026-06-30"))
    }

    @Test func passAfterAGapStartsOnItsPurchaseDate() {
        let purchases = [buy(.threeMonths, on: "2026-01-01"), buy(.sixMonths, on: "2026-09-01")]
        #expect(PassStore.expiry(of: purchases) == day("2027-02-28"))
    }

    @Test func overlappingPassExtendsFromTheCurrentExpiry() {
        // Bought a month before the 3-month pass ends: 180 days on top of 1 April, not of 1 March.
        let purchases = [buy(.threeMonths, on: "2026-01-01"), buy(.sixMonths, on: "2026-03-01")]
        #expect(PassStore.expiry(of: purchases) == day("2026-09-28"))
    }

    @Test func orderOfTransactionsDoesNotMatter() {
        let purchases = [buy(.sixMonths, on: "2026-03-01"), buy(.threeMonths, on: "2026-01-01"), buy(.threeMonths, on: "2026-02-01")]
        // 1 Jan +90 = 1 Apr; +90 = 30 Jun; +180 = 27 Dec.
        #expect(PassStore.expiry(of: purchases) == day("2026-12-27"))
    }

    // MARK: - X-Stoep-Pass header

    private func signed(_ product: PassProduct, on date: String) -> PassPurchase {
        PassPurchase(product: product, purchaseDate: day(date), signedTransaction: "jws-\(date)")
    }

    @Test func proofHoldsTheTransactionsOfTheCurrentRunOldestFirst() {
        let purchases = [signed(.threeMonths, on: "2026-04-01"), signed(.threeMonths, on: "2026-01-01")]
        #expect(PassStore.proof(of: purchases) == "jws-2026-01-01,jws-2026-04-01")
    }

    @Test func proofLeavesOutPassesBeforeAGap() {
        let purchases = [signed(.threeMonths, on: "2026-01-01"), signed(.sixMonths, on: "2026-09-01")]
        #expect(PassStore.proof(of: purchases) == "jws-2026-09-01")
    }

    @Test func proofKeepsTheNewestWhenTheRunIsLong() {
        let purchases = [
            signed(.threeMonths, on: "2026-01-01"), signed(.threeMonths, on: "2026-04-01"),
            signed(.threeMonths, on: "2026-06-30"), signed(.threeMonths, on: "2026-09-28"),
        ]
        #expect(PassStore.proof(of: purchases, limit: 3) == "jws-2026-04-01,jws-2026-06-30,jws-2026-09-28")
    }

    @Test func proofIsNilWithoutSignedTransactions() {
        #expect(PassStore.proof(of: []) == nil)
        #expect(PassStore.proof(of: [buy(.threeMonths, on: "2026-01-01")]) == nil)
    }
}
