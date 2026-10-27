import Foundation
import Testing
@testable import Stoep

/// Bundled onboarding content (spec v2 §5): page 3's sample permits use the same codes as the report.
struct OnboardingDataTests {
    @Test func samplePermitsDecodeWithKnownCodes() throws {
        let data = try #require(OnboardingData.load())
        #expect(data.permits.count == 3)
        let types: Set = ["building_permit", "demolition", "zoning_plan", "infrastructure", "other"]
        let statuses: Set = ["applied", "granted", "objection_period", "in_progress", "planned"]
        for permit in data.permits {
            #expect(types.contains(permit.type))
            #expect(statuses.contains(permit.status))
            #expect(permit.day != nil)
            #expect(permit.distanceM <= 250)
        }
    }
}
