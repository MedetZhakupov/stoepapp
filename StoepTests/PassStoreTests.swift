import Foundation
import StoreKitTest
import Testing
@testable import Stoep

/// Buys passes against `Stoep.storekit` in a local StoreKit test session.
@MainActor
@Suite(.serialized)
struct PassStoreTests {
    // Test purchases persist in the app's local StoreKit store, so every test clears them on the way out too.
    private func session() throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "Stoep")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    @Test func loadsBothPassesInOrder() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PassStore()
        await store.loadProducts()
        #expect(store.products.map(\.id) == ["nl.stoep.pass.3m", "nl.stoep.pass.6m"])
        #expect(store.products.allSatisfy { $0.type == .nonRenewable })
        #expect(!store.isActive)
    }

    @Test func buyingTwiceStacksTheExpiry() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PassStore()
        await store.loadProducts()
        let threeMonths = try #require(store.products.first { $0.id == PassProduct.threeMonths.rawValue })
        let sixMonths = try #require(store.products.first { $0.id == PassProduct.sixMonths.rawValue })

        #expect(try await store.purchase(threeMonths) == .purchased)
        #expect(store.isActive)
        let first = try #require(store.passExpiry)
        #expect(abs(first.timeIntervalSinceNow - 90 * 86_400) < 3_600)

        #expect(try await store.purchase(sixMonths) == .purchased)
        let second = try #require(store.passExpiry)
        #expect(abs(second.timeIntervalSince(first) - 180 * 86_400) < 3_600)
    }
}
