import Charts
import SwiftUI

struct BuildingSection: View {
    let report: Report

    var body: some View {
        if let building = report.building {
            ReportSectionView(title: "The building", systemImage: "building.2", source: report.source(for: .building)) {
                if let year = building.buildYear {
                    FactRow(label: "Build year", info: "The year construction was finished, from the national building register (BAG).") {
                        Text(year, format: .number.grouping(.never))
                    }
                }
                if let area = building.areaM2 {
                    FactRow(label: "Living area", info: "Usable floor area in square metres as registered in the BAG.") {
                        Text(verbatim: area.formattedArea)
                    }
                }
                if let use = building.use {
                    FactRow(label: "Use", info: "What the building is registered for. Only residential use can be lived in without a permit.") {
                        Text(BuildingUse.title(for: use))
                    }
                }
                if let units = building.unitsInBuilding {
                    FactRow(label: "Homes in the building", info: "With more than one home in the building there is usually a VvE (owners' association).") {
                        Text(units, format: .number)
                    }
                }
                if let monument = building.monument {
                    FactRow(label: "Monument", info: "Listed buildings have stricter rules for renovations, and sometimes subsidies.") {
                        Text(monument ? "Yes" : "No")
                    }
                }
            }
        }
    }
}

enum BuildingUse {
    static func title(for code: String) -> LocalizedStringKey {
        switch code {
        case "woonfunctie": "Residential"
        case "winkelfunctie": "Retail"
        case "kantoorfunctie": "Office"
        case "bijeenkomstfunctie": "Assembly"
        case "logiesfunctie": "Short stay"
        default: "Other"
        }
    }
}

struct EnergySection: View {
    let report: Report

    var body: some View {
        if let energy = report.energy, let label = energy.label {
            ReportSectionView(title: "Energy", systemImage: "bolt.house", source: report.source(for: .energy)) {
                FactRow(label: "Energielabel", info: "The official Dutch energy label, from A++++ (very efficient) to G (very inefficient).") {
                    EnergyLabelBadge(label: label)
                }
                if let date = energy.registeredOn {
                    FactRow(label: "Registered on") {
                        Text(date, format: .dateTime.day().month(.abbreviated).year())
                    }
                }
                Text(Self.note(for: label))
                    .font(.stoep(.callout))
            }
        }
    }

    static func note(for label: String) -> LocalizedStringKey {
        switch label.prefix(1) {
        case "A": "Very efficient. Expect low energy bills."
        case "B", "C": "About average. Some insulation could still lower your bills."
        case "D", "E": "Below average. Budget for insulation or higher energy bills."
        default: "Inefficient. Expect high energy bills and plan for insulation."
        }
    }
}

struct ValueSection: View {
    let report: Report
    var locked: Report.Pass?

    var body: some View {
        if report.value == nil, locked?.value != nil {
            LockedSectionView(section: .value, title: "Value", systemImage: "eurosign.circle", teaser: Self.teaser)
        } else if let value = report.value {
            ReportSectionView(title: "Value", systemImage: "eurosign.circle", source: report.source(for: .value)) {
                if let low = value.estimateLow, let high = value.estimateHigh {
                    FactRow(label: "Estimate", info: "The latest WOZ value indexed with the CBS house price index. A rough guide, not a valuation.") {
                        ValueRangeText(low: low, high: high)
                            .foregroundStyle(.stoepAccentText)
                    }
                    Text("Indicative, not a valuation")
                        .font(.stoep(.caption))
                        .foregroundStyle(.stoepInkSecondary)
                }
                if let latest = value.woz.max(by: { $0.year < $1.year }) {
                    FactRow(label: "WOZ value \(latest.year, format: .number.grouping(.never))", info: "The WOZ value is the municipality's yearly valuation for property tax, set on 1 January of the year before.") {
                        Text(latest.eur, format: .euros)
                    }
                }
                if value.woz.count > 1 {
                    WOZChart(points: value.woz)
                }
                if locked?.value != nil {
                    LockedRows(section: .value, teaser: Self.teaser)
                }
            }
        }
    }

    private static let teaser = Text("WOZ history and an indicative value range")
}

struct WOZChart: View {
    let points: [Report.WOZPoint]

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Year", String(point.year)), y: .value("WOZ", point.eur))
                .foregroundStyle(.stoepAccent)
                .interpolationMethod(.monotone)
            PointMark(x: .value("Year", String(point.year)), y: .value("WOZ", point.eur))
                .foregroundStyle(.stoepAccent)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine().foregroundStyle(.stoepSeparator)
                AxisValueLabel {
                    if let eur = value.as(Int.self) {
                        Text(eur / 1000, format: .number).font(.stoep(.source)) + Text(verbatim: "k").font(.stoep(.source))
                    }
                }
            }
        }
        .frame(height: 140)
        .accessibilityLabel(Text("WOZ value history"))
    }
}

struct NeighbourhoodSection: View {
    let report: Report
    var locked: Report.Pass?
    var openLayer: ((MapDataLayer) -> Void)?

    var body: some View {
        if let area = report.neighbourhood {
            ReportSectionView(title: "Neighbourhood", systemImage: "person.3", source: report.source(for: .neighbourhood)) {
                Text(verbatim: area.name)
                    .font(.stoep(.headline))
                if let households = area.households {
                    FactRow(label: "Households") { Text(households, format: .number) }
                }
                if let pct = area.familiesPct {
                    FactRow(label: "Families with children", info: "Share of households with children living at home (CBS).") {
                        Text(pct / 100, format: .percent.precision(.fractionLength(0)))
                    }
                }
                if let pct = area.ownerOccupiedPct {
                    FactRow(label: "Owner-occupied", info: "Share of homes lived in by their owner, the rest is rented out.") {
                        Text(pct / 100, format: .percent.precision(.fractionLength(0)))
                    }
                }
                if let income = area.avgIncomeEur {
                    FactRow(label: "Average income", info: "Average yearly income per household in the neighbourhood (CBS).") {
                        Text(income, format: .euros)
                    }
                }
                if let liveability = area.liveability {
                    let row = FactRow(label: "Liveability", info: "Leefbaarometer score from 1 to 5, based on housing, safety, services and environment.") {
                        Text("\(liveability.score, format: .number.precision(.fractionLength(1))) vs \(liveability.cityAvg, format: .number.precision(.fractionLength(1))) city average")
                    }
                    if let openLayer {
                        Button { openLayer(.liveability) } label: {
                            HStack(spacing: 6) {
                                row
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.stoepInkTertiary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    } else {
                        row
                    }
                }
                if locked?.neighbourhood != nil {
                    LockedRows(section: .neighbourhood, teaser: Text("Households, families, owner-occupied homes and income"))
                }
            }
        }
    }
}

struct RisksSection: View {
    let report: Report
    var locked: Report.Pass?

    var body: some View {
        if report.risks == nil, locked?.risks != nil || report.free.teasers?.risksMediumOrHigh != nil {
            LockedSectionView(section: .risks, title: "Risks", systemImage: "exclamationmark.shield", teaser: teaser)
        } else if let risks = report.risks {
            ReportSectionView(title: "Risks", systemImage: "exclamationmark.shield", source: report.source(for: .risks)) {
                if let depth = risks.floodDepthM {
                    FactRow(label: "Flood depth", info: "Expected water depth in a rare, major flood (Klimaateffectatlas).") {
                        HStack {
                            Text(Measurement(value: depth, unit: UnitLength.meters), format: .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
                            RiskCapsule(level: RiskLevel(floodDepthM: depth))
                        }
                    }
                }
                if let heat = risks.heatStress {
                    FactRow(label: "Heat stress", info: "How hot the area gets on summer days compared with the surroundings.") {
                        RiskCapsule(level: heat)
                    }
                }
                if let foundation = risks.foundationRisk {
                    FactRow(label: "Foundation and subsidence", info: "Chance of foundation problems from wooden piles or sinking ground. Common in older canal houses.") {
                        RiskCapsule(level: foundation)
                    }
                }
                if let noise = risks.noiseDb {
                    FactRow(label: "Noise", info: "Average noise from traffic, trains and planes over 24 hours (Lden). Above 55 dB counts as noisy.") {
                        HStack {
                            Text("\(noise) dB")
                            RiskCapsule(level: RiskLevel(noiseDb: noise))
                        }
                    }
                }
            }
        }
    }
}

extension RisksSection {
    /// "2 risks rated medium or high", from `free.teasers`; a plain list of what's included otherwise.
    private var teaser: Text {
        if let count = report.free.teasers?.risksMediumOrHigh {
            count == 0 ? Text("No risks rated medium or high") : Text("\(count) risks rated medium or high")
        } else {
            Text("Flood depth, heat stress, foundation risk and noise")
        }
    }
}

struct NearbySection: View {
    let report: Report
    var openLayer: ((MapDataLayer) -> Void)?

    var body: some View {
        if !report.nearby.isEmpty {
            ReportSectionView(title: "Around you", systemImage: "figure.walk", source: report.source(for: .nearby)) {
                ForEach(report.nearby.sorted { $0.distanceM < $1.distanceM }) { place in
                    HStack(spacing: 12) {
                        Image(systemName: place.type.systemImage)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.stoepAccentText)
                            .frame(width: 36, height: 36)
                            .background(.stoepAccentTint, in: .circle)
                        VStack(alignment: .leading) {
                            Text(verbatim: place.name).foregroundStyle(.stoepInk)
                            Text(place.type.title).font(.stoep(.caption)).foregroundStyle(.stoepInkSecondary)
                        }
                        Spacer()
                        Text(verbatim: place.distanceM.formattedDistance)
                            .font(.stoep(.value))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let openLayer {
                    Button { openLayer(.nearby) } label: {
                        Label("Show on the map", systemImage: "map")
                            .font(.stoep(.headline))
                            .foregroundStyle(.stoepAccentText)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

extension PlaceType {
    var title: LocalizedStringKey {
        switch self {
        case .train: "Train station"
        case .metro: "Metro"
        case .tram: "Tram stop"
        case .bus: "Bus stop"
        case .supermarket: "Supermarket"
        case .school: "Primary school"
        case .park: "Park"
        case .other: "Place"
        }
    }

    var systemImage: String {
        switch self {
        case .train: "train.side.front.car"
        case .metro: "tram.tunnel.fill"
        case .tram: "tram.fill"
        case .bus: "bus.fill"
        case .supermarket: "cart.fill"
        case .school: "graduationcap.fill"
        case .park: "tree.fill"
        case .other: "mappin"
        }
    }
}

struct ExpatSection: View {
    let report: Report

    var body: some View {
        ReportSectionView(title: "Expat notes", systemImage: "globe.europe.africa", source: report.source(for: .expat)) {
            if let erfpacht = report.expat?.erfpacht {
                FactRow(label: "Erfpacht", info: "Ground lease: the municipality owns the land and you pay ground rent (canon) or have bought it off for a period.") {
                    Text(erfpacht ? "Yes" : "No")
                }
            }
            if let vve = report.expat?.vveLikely {
                Text(vve
                     ? "This is an apartment building, so there is likely a VvE. You pay a monthly fee for shared maintenance; ask for the minutes and the reserve fund."
                     : "This looks like a single-family home, so there is probably no VvE. You pay for all maintenance yourself.")
                    .font(.stoep(.callout))
            }
            GlossaryView()
        }
    }
}

struct GlossaryView: View {
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup("Glossary", isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                term("WOZ", "The municipality's yearly value of a home, used for property tax.")
                term("Erfpacht", "Ground lease. You own the house but rent the land from the municipality.")
                term("VvE", "Owners' association. All apartment owners in a building share maintenance costs through it.")
                term("Energielabel", "The official energy rating, from A++++ to G.")
                term("Kosten koper", "Buyer's costs: transfer tax, notary and other fees on top of the price, usually 2–6%.")
                term("Overbieden", "Bidding above the asking price, common in tight markets.")
            }
            .padding(.top, 8)
        }
        .font(.stoep(.callout))
    }

    private func term(_ name: String, _ explanation: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name).font(.stoep(.callout, weight: .bold))
            Text(explanation).font(.stoep(.callout)).foregroundStyle(.stoepInkSecondary)
        }
    }
}
