import Foundation

/// Response of `GET /v1/report/{bagId}` (spec v2, §11).
///
/// The API returns codes and numbers only; every user-facing sentence is produced by the app from these codes.
/// `free` is always present. `pass` holds the Stoep Pass sections; it is `null` when the backend can't verify a pass
/// (phase 2). Inside either part, a `null` section means its source failed or isn't built yet.
nonisolated struct Report: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var generatedAt: Date
    var address: Address
    var sourceUrl: URL?
    var free: Free
    var pass: Pass?
    var sources: [SourceRef]

    func source(for section: ReportSection) -> SourceRef? {
        sources.first { $0.section == section.rawValue }
    }
}

nonisolated enum ReportSection: String, CaseIterable, Sendable {
    case building, energy, value, neighbourhood, liveability, risks, works, schools, safety, nearby, expat
}

extension Report {
    nonisolated struct Free: Codable, Hashable, Sendable {
        var building: Building?
        var energy: Energy?
        var valueLatest: ValueLatest?
        var liveability: Liveability?
        var nearby: [NearbyPlace]?
        /// The kinds of place looked up for `nearby` and how far. A kind with no places: none within the radius.
        var nearbySearched: [NearbySearch]?
        var expat: ExpatNotes?
        var teasers: Teasers?
    }

    nonisolated struct Pass: Codable, Hashable, Sendable {
        var value: Value?
        var neighbourhood: NeighbourhoodStats?
        var risks: Risks?
        var works: [WorkItem]?
        var schools: [School]?
        var internationalSchools: [InternationalSchool]?
        var safety: Safety?
    }

    /// Counts computed from pass data, shown on locked sections. `nil` when the source isn't available.
    nonisolated struct Teasers: Codable, Hashable, Sendable {
        var risksMediumOrHigh: Int?
        var worksWithin250m: Int?
        var schoolsWithin1km: Int?
        var safetyAvailable: Bool?
    }

    nonisolated struct ValueLatest: Codable, Hashable, Sendable {
        var year: Int
        var wozEur: Int
    }

    nonisolated struct NeighbourhoodStats: Codable, Hashable, Sendable {
        var name: String?
        var households: Int?
        var familiesPct: Double?
        var ownerOccupiedPct: Double?
        var avgIncomeEur: Int?
    }

    nonisolated struct WorkItem: Codable, Hashable, Identifiable, Sendable {
        var id: String
        /// `building_permit`, `demolition`, `zoning_plan`, `infrastructure`, `other`.
        var type: String
        /// `applied`, `granted`, `objection_period`, `in_progress`, `planned`.
        var status: String
        var date: Date?
        var distanceM: Int
        var lat: Double
        var lon: Double
        /// Notice title as published; shown verbatim, never translated or rewritten.
        var title: String
        var url: URL?
    }

    nonisolated struct School: Codable, Hashable, Identifiable, Sendable {
        var id: String
        var name: String
        /// `primary`, `secondary_vmbo`, `secondary_havo_vwo`, `special`.
        var type: String
        /// `public`, `roman_catholic`, `protestant`, `reformed`, `islamic`, `anthroposophic`, `interconfessional`, `general_special`, `other`.
        var denomination: String?
        /// Secondary schools: the levels taught, from `vmbo`, `pro`, `havo`, `vwo`, `bridge`.
        var levels: [String]?
        var distanceM: Int
        /// `good`, `sufficient`, `insufficient`, `very_weak`, `none`.
        var inspection: String?
        var inspectedOn: Date?
    }

    nonisolated struct InternationalSchool: Codable, Hashable, Identifiable, Sendable {
        var id: String
        var name: String
        var curriculum: String
        var ageFrom: Int?
        var ageTo: Int?
        var distanceM: Int
        var url: URL?
    }

    nonisolated struct Safety: Codable, Hashable, Sendable {
        /// `buurt` or `wijk`.
        var level: String
        var residents: Int
        var per1000: Double
        var cityAvgPer1000: Double
        /// `up`, `down`, `flat`.
        var trend: String?
        var topCategories: [CrimeCategory]
    }

    nonisolated struct CrimeCategory: Codable, Hashable, Sendable {
        var code: String
        var sharePct: Double
    }
}

// MARK: - Merged view

nonisolated extension Report {
    /// Neighbourhood as the report shows it: code and name from the address, liveability from `free`,
    /// statistics from `pass`.
    struct Neighbourhood: Hashable, Sendable {
        var code: String
        var name: String
        var households: Int?
        var familiesPct: Double?
        var ownerOccupiedPct: Double?
        var avgIncomeEur: Int?
        var liveability: Liveability?
    }

    // These read free and pass parts together, so a report with a pass shows everything.
    // Locked-section gating (spec v2 step 3) decides per section what to show without a pass.
    var building: Building? { free.building }
    var energy: Energy? { free.energy }
    var expat: ExpatNotes? { free.expat }
    var nearby: [NearbyPlace] { free.nearby ?? [] }
    var risks: Risks? { pass?.risks }

    var value: Value? {
        if let value = pass?.value { return value }
        guard let latest = free.valueLatest else { return nil }
        return Value(woz: [WOZPoint(year: latest.year, eur: latest.wozEur)], estimateLow: nil, estimateHigh: nil, method: nil)
    }

    var neighbourhood: Neighbourhood? {
        let stats = pass?.neighbourhood
        guard address.buurtCode != nil || stats != nil || free.liveability != nil else { return nil }
        return Neighbourhood(
            code: address.buurtCode ?? "", name: address.buurtName ?? stats?.name ?? "",
            households: stats?.households, familiesPct: stats?.familiesPct,
            ownerOccupiedPct: stats?.ownerOccupiedPct, avgIncomeEur: stats?.avgIncomeEur,
            liveability: free.liveability
        )
    }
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
        /// `cbs_buurt_woz_indexed`: the buurt's average WOZ value moved to today with the CBS price index. Indicative only.
        var method: String?
    }

    nonisolated struct WOZPoint: Codable, Hashable, Identifiable, Sendable {
        var year: Int
        var eur: Int
        var id: Int { year }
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
        var lat: Double?
        var lon: Double?
        var id: String { "\(type.rawValue)-\(name)" }
    }

    nonisolated struct NearbySearch: Codable, Hashable, Sendable {
        var type: PlaceType
        var radiusM: Int
        /// `unavailable` when this kind's lookup failed.
        var status: String?

        var isUnavailable: Bool { status == "unavailable" }
    }

    nonisolated struct ExpatNotes: Codable, Hashable, Sendable {
        var erfpacht: Bool?
        var vveLikely: Bool?
    }

    nonisolated struct SourceRef: Codable, Hashable, Sendable {
        var section: String
        var name: String
        var asOf: Date?
        /// `unavailable` when the source failed; the section is then `null`.
        var status: String?

        var isUnavailable: Bool { status == "unavailable" }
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
