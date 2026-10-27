import CoreLocation
import SwiftUI

/// Bundled onboarding content (`Onboarding.json`), so onboarding works offline and needs no API calls.
nonisolated struct OnboardingData: Decodable, Sendable {
    struct House: Decodable, Sendable {
        var name: String
        var lat: Double
        var lon: Double
        var bagId: String
        var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    }

    struct Neighbourhood: Decodable, Identifiable, Sendable {
        var code: String
        var name: String
        var score: Double
        var summary: [String: String]
        var polygon: [[Double]]
        var id: String { code }

        var localizedSummary: String {
            let language = Locale.current.language.languageCode?.identifier ?? "en"
            return summary[language] ?? summary["en"] ?? ""
        }
    }

    /// A sample upcoming-works item. Codes match `Report.WorkItem`; the title is sample text in the style of
    /// a published notice, shown verbatim like real titles.
    struct Permit: Decodable, Identifiable, Sendable {
        var id: String
        var type: String
        var status: String
        var date: String
        var distanceM: Int
        var lat: Double
        var lon: Double
        var title: String
        var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
        var day: Date? { try? Date(date, strategy: .iso8601.year().month().day()) }
    }

    var house: House
    var neighbourhoods: [Neighbourhood]
    var permits: [Permit]

    static func load(bundle: Bundle = .main) -> OnboardingData? {
        guard let url = bundle.url(forResource: "Onboarding", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(OnboardingData.self, from: data)
    }
}

/// `[lon, lat]` pairs (GeoJSON order) to coordinates.
nonisolated func ring(_ polygon: [[Double]]) -> [CLLocationCoordinate2D] {
    polygon.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
}

/// Even-odd point-in-polygon test, good enough for small neighbourhood shapes.
nonisolated func contains(_ ring: [CLLocationCoordinate2D], _ point: CLLocationCoordinate2D) -> Bool {
    var inside = false
    var j = ring.count - 1
    for i in ring.indices {
        let a = ring[i], b = ring[j]
        if (a.latitude > point.latitude) != (b.latitude > point.latitude),
           point.longitude < (b.longitude - a.longitude) * (point.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude {
            inside.toggle()
        }
        j = i
    }
    return inside
}

extension Color {
    /// Liveability 1–5 from red to green.
    static func liveability(_ score: Double) -> Color {
        let t = min(max((score - 3.5) / 1.5, 0), 1)
        return Color.red.mix(with: .green, by: t)
    }
}
