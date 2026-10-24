import Foundation
import SwiftData
import Testing
@testable import Stoep

@MainActor
struct RecentHomeTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: RecentHome.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    private func report(_ bagId: String) -> Report {
        var report = Report.placeholder
        report.address.bagId = bagId
        return report
    }

    private func recents(in context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<RecentHome>(sortBy: [SortDescriptor(\.openedAt, order: .reverse)])).map(\.bagId)
    }

    @Test func newestFirstWithoutDuplicates() throws {
        let context = try makeContext()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        RecentHome.record(report("a"), in: context, at: start)
        RecentHome.record(report("b"), in: context, at: start.addingTimeInterval(1))
        RecentHome.record(report("a"), in: context, at: start.addingTimeInterval(2))
        #expect(try recents(in: context) == ["a", "b"])
    }

    @Test func keepsAtMostTen() throws {
        let context = try makeContext()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for index in 0..<12 {
            RecentHome.record(report("home-\(index)"), in: context, at: start.addingTimeInterval(Double(index)))
        }
        let ids = try recents(in: context)
        #expect(ids.count == RecentHome.limit)
        #expect(ids.first == "home-11")
        #expect(!ids.contains("home-0") && !ids.contains("home-1"))
    }
}
