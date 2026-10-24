import Foundation
import SwiftData

/// A recently opened home, shown under "Recent" on Find. Kept on device only, newest first, at most `limit`.
@Model
final class RecentHome {
    @Attribute(.unique) var bagId: String
    var addressLine1: String
    var neighbourhood: String?
    var city: String
    var lat: Double
    var lon: Double
    var energyLabel: String?
    var sourceURL: URL?
    var openedAt: Date

    static let limit = 10

    init(report: Report, openedAt: Date = .now) {
        bagId = report.address.bagId
        addressLine1 = report.address.line1
        city = report.address.city
        lat = report.address.lat
        lon = report.address.lon
        self.openedAt = openedAt
        update(from: report)
    }

    private func update(from report: Report) {
        neighbourhood = report.neighbourhood?.name
        energyLabel = report.energy?.label
        sourceURL = report.sourceUrl ?? sourceURL
    }

    /// Moves `report` to the top of the recents, then trims the list to `limit`.
    static func record(_ report: Report, in context: ModelContext, at date: Date = .now) {
        let bagId = report.address.bagId
        let existing = try? context.fetch(FetchDescriptor<RecentHome>(predicate: #Predicate { $0.bagId == bagId })).first
        if let existing {
            existing.openedAt = date
            existing.update(from: report)
        } else {
            context.insert(RecentHome(report: report, openedAt: date))
        }
        let all = (try? context.fetch(FetchDescriptor<RecentHome>(sortBy: [SortDescriptor(\.openedAt, order: .reverse)]))) ?? []
        for stale in all.dropFirst(limit) {
            context.delete(stale)
        }
    }
}
