import Foundation
import SwiftData

/// A saved home, kept on device only (no accounts).
///
/// Value range and energy label are copied from the last report so the Saved list renders offline.
@Model
final class SavedHome {
    @Attribute(.unique) var bagId: String
    var nickname: String?
    var note: String?
    var addressLine1: String
    var city: String
    var lat: Double
    var lon: Double
    var estimateLow: Int?
    var estimateHigh: Int?
    var energyLabel: String?
    var sourceURL: URL?
    var savedAt: Date

    init(report: Report) {
        bagId = report.address.bagId
        addressLine1 = report.address.line1
        city = report.address.city
        lat = report.address.lat
        lon = report.address.lon
        estimateLow = report.value?.estimateLow
        estimateHigh = report.value?.estimateHigh
        energyLabel = report.energy?.label
        sourceURL = report.sourceUrl
        savedAt = .now
    }
}
