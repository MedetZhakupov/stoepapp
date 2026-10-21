import Foundation

/// Response of `GET /v1/report/{bagId}`.
///
/// The API returns codes and numbers only; every user-facing sentence is produced by the app from these codes.
nonisolated struct Report: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var generatedAt: Date
    var address: Address
    var sourceUrl: URL?
    var building: Building?
    var energy: Energy?
    var value: Value?
    var neighbourhood: Neighbourhood?
    var risks: Risks?
    var nearby: [NearbyPlace]
    var expat: ExpatNotes?
    var sources: [SourceRef]

    func source(for section: ReportSection) -> SourceRef? {
        sources.first { $0.section == section.rawValue }
    }
}

nonisolated enum ReportSection: String, CaseIterable, Sendable {
    case building, energy, value, neighbourhood, risks, nearby, expat
}

extension Report {
    nonisolated struct Building: Codable, Hashable, Sendable {
        var buildYear: Int?
        var areaM2: Int?
        /// BAG gebruiksdoel code, e.g. `woonfunctie`.
        var use: String?
        var unitsInBuilding: Int?
        var monument: Bool?
    }

    nonisolated struct Energy: Codable, Hashable, Sendable {
        /// "A++++" … "G"
        var label: String?
        var registeredOn: Date?
    }

    nonisolated struct Value: Codable, Hashable, Sendable {
        var woz: [WOZPoint]
        var estimateLow: Int?
        var estimateHigh: Int?
        /// `woz_indexed` or `cbs_m2` (fallback when WOZ data can't be used).
        var method: String?
    }

    nonisolated struct WOZPoint: Codable, Hashable, Identifiable, Sendable {
        var year: Int
        var eur: Int
        var id: Int { year }
    }

    nonisolated struct Neighbourhood: Codable, Hashable, Sendable {
        var code: String
        var name: String
        var households: Int?
        var familiesPct: Double?
        var ownerOccupiedPct: Double?
        var avgIncomeEur: Int?
        var liveability: Liveability?
    }

    nonisolated struct Liveability: Codable, Hashable, Sendable {
        var score: Double
        var cityAvg: Double
    }

    nonisolated struct Risks: Codable, Hashable, Sendable {
        var floodDepthM: Double?
        var heatStress: RiskLevel?
        var foundationRisk: RiskLevel?
        var noiseDb: Int?
    }

    nonisolated struct NearbyPlace: Codable, Hashable, Identifiable, Sendable {
        var type: PlaceType
        var name: String
        var distanceM: Int
        var id: String { "\(type.rawValue)-\(name)" }
    }

    nonisolated struct ExpatNotes: Codable, Hashable, Sendable {
        var erfpacht: Bool?
        var vveLikely: Bool?
    }

    nonisolated struct SourceRef: Codable, Hashable, Sendable {
        var section: String
        var name: String
        var asOf: Date?
    }
}

nonisolated enum RiskLevel: String, Codable, Hashable, Sendable {
    case low, medium, high, unknown

    init(from decoder: Decoder) throws {
        self = RiskLevel(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

nonisolated enum PlaceType: String, Codable, Hashable, Sendable {
    case train, metro, tram, bus, supermarket, school, park, other

    init(from decoder: Decoder) throws {
        self = PlaceType(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

extension JSONDecoder {
    /// Decodes the API's ISO-8601 timestamps and plain `yyyy-MM-dd` dates.
    nonisolated static var stoep: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let string = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(string, strategy: .iso8601) { return date }
            if let date = try? Date(string, strategy: .iso8601.year().month().day()) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unrecognised date \(string)"))
        }
        return decoder
    }
}
