import SwiftUI

// Schools (DUO) and safety (police) are Stoep Pass sections: the backend only sends them with a verified pass, and
// without one the report shows a lock with a count from `free.teasers`.

extension Report {
    nonisolated var schools: [School]? { pass?.schools }
    nonisolated var safety: Safety? { pass?.safety }
}

extension Report.School {
    nonisolated var isSecondary: Bool { type.hasPrefix("secondary") }
    nonisolated var isSpecial: Bool { type == "special" }
}

/// Primary schools within 1.5 km, secondary within 3 km, then special education if there is any near.
struct SchoolsSection: View {
    let report: Report
    var locked: Set<ReportSection> = []

    var body: some View {
        if let schools = report.schools {
            ReportSectionView(title: "Schools", systemImage: "graduationcap", source: report.source(for: .schools)) {
                SchoolGroupView(title: "Primary schools", none: "None within 1.5 km", schools: schools.filter { !$0.isSecondary && !$0.isSpecial })
                SchoolGroupView(title: "Secondary schools", none: "None within 3 km", schools: schools.filter(\.isSecondary))
                let special = schools.filter(\.isSpecial)
                if !special.isEmpty {
                    SchoolGroupView(title: "Special education", none: nil, schools: special)
                }
                Text("Straight-line distances. Quality ratings from the Inspectorate are not included.")
                    .font(.stoep(.caption))
                    .foregroundStyle(.stoepInkSecondary)
            }
        } else if locked.contains(.schools) {
            LockedSectionView(section: .schools, title: "Schools", systemImage: "graduationcap", teaser: teaser)
        }
    }

    /// "3 schools within 1 km", from `free.teasers`; a plain description otherwise.
    private var teaser: Text {
        if let count = report.free.teasers?.schoolsWithin1km {
            count == 0 ? Text("No schools within 1 km") : Text("\(count) schools within 1 km")
        } else {
            Text("Primary and secondary schools nearby")
        }
    }
}

private struct SchoolGroupView: View {
    let title: LocalizedStringKey
    let none: LocalizedStringKey?
    let schools: [Report.School]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.stoep(.caption))
                .foregroundStyle(.stoepInkSecondary)
                .accessibilityAddTraits(.isHeader)
            if schools.isEmpty, let none {
                Text(none)
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
            }
            ForEach(schools) { school in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: school.name)
                            .font(.stoep(.body))
                            .foregroundStyle(.stoepInk)
                        Spacer(minLength: 8)
                        Text(verbatim: school.distanceM.formattedDistance)
                            .font(.stoep(.value))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                    if let detail = school.detail {
                        Text(verbatim: detail)
                            .font(.stoep(.caption))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

extension Report.School {
    /// "Roman Catholic · VMBO · HAVO", or nil when the data has neither.
    var detail: String? {
        let parts = [denominationTitle] + (levels ?? []).map(Self.levelTitle)
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }

    private var denominationTitle: String? {
        switch denomination {
        case "public": String(localized: "Public")
        case "roman_catholic": String(localized: "Roman Catholic")
        case "protestant": String(localized: "Protestant")
        case "reformed": String(localized: "Reformed")
        case "islamic": String(localized: "Islamic")
        case "anthroposophic": String(localized: "Anthroposophic")
        case "interconfessional": String(localized: "Interconfessional")
        case "general_special": String(localized: "General (non-denominational)")
        default: nil
        }
    }

    private static func levelTitle(_ level: String) -> String? {
        switch level {
        case "vmbo": "VMBO"
        case "pro": "PRO"
        case "havo": "HAVO"
        case "vwo": "VWO"
        case "bridge": String(localized: "Bridge year")
        default: nil
        }
    }
}

/// Registered crime per 1,000 residents next to the municipality, with the year-on-year trend and the most common kinds.
struct SafetySection: View {
    let report: Report
    var locked: Set<ReportSection> = []

    var body: some View {
        if let safety = report.safety {
            ReportSectionView(title: "Safety", systemImage: "shield.lefthalf.filled", source: report.source(for: .safety)) {
                FactRow(label: "Registered crimes", info: "Crimes recorded by the police in the latest full year, per 1,000 residents, without road accidents. Busy areas with many visitors score higher than their residents alone explain.") {
                    Text("\(safety.per1000, format: .number.precision(.fractionLength(0))) per 1,000 residents")
                }
                FactRow(label: "Municipality average") {
                    Text("\(safety.cityAvgPer1000, format: .number.precision(.fractionLength(0))) per 1,000 residents")
                }
                if let trend = safety.trendTitle {
                    FactRow(label: "Compared with the year before") { Text(trend) }
                }
                let categories = safety.topCategories.filter { $0.title != nil }
                if !categories.isEmpty {
                    Text("Most common")
                        .font(.stoep(.caption))
                        .foregroundStyle(.stoepInkSecondary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(categories, id: \.code) { category in
                        if let title = category.title {
                            FactRow(label: title) {
                                Text(category.sharePct / 100, format: .percent.precision(.fractionLength(0)))
                            }
                        }
                    }
                }
                if safety.level == "wijk" {
                    Text("Figures for the wider district, because this neighbourhood is small.")
                        .font(.stoep(.caption))
                        .foregroundStyle(.stoepInkSecondary)
                }
            }
        } else if locked.contains(.safety) {
            LockedSectionView(section: .safety, title: "Safety", systemImage: "shield.lefthalf.filled", teaser: Text("Registered crimes compared with the municipality"))
        }
    }
}

extension Report.Safety {
    var trendTitle: LocalizedStringKey? {
        switch trend {
        case "up": "Higher"
        case "down": "Lower"
        case "flat": "About the same"
        default: nil
        }
    }
}

extension Report.CrimeCategory {
    /// The label for a backend category code; nil for a code this app version doesn't know, so it isn't shown.
    var title: LocalizedStringKey? {
        switch code {
        case "home_burglary": "Home burglary"
        case "shed_burglary": "Garage or shed burglary"
        case "theft_from_vehicle": "Theft from vehicles"
        case "vehicle_theft": "Vehicle theft"
        case "bicycle_theft": "Bicycle and moped theft"
        case "pickpocketing": "Pickpocketing"
        case "sexual_offence": "Sexual offences"
        case "homicide": "Homicide"
        case "public_violence": "Public violence"
        case "threat": "Threats"
        case "assault": "Assault"
        case "robbery": "Robbery"
        case "arson": "Arson and explosions"
        case "drug_alcohol_nuisance": "Drug and alcohol nuisance"
        case "vandalism": "Vandalism"
        case "neighbour_dispute": "Neighbour disputes"
        case "trespass": "Trespassing"
        case "business_burglary": "Business burglary"
        case "shoplifting": "Shoplifting"
        case "drug_trade": "Drug dealing"
        default: nil
        }
    }
}
