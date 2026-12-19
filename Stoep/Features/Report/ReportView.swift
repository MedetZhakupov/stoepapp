import SwiftUI

/// The property report in the sheet. Peek shows the header and quick actions; medium adds the map tiles and
/// key facts; large shows every section.
struct ReportView: View {
    let report: Report
    var detent: PresentationDetent = .large
    /// Moves the sheet to another detent. `nil` where the sheet can't be resized from content (onboarding).
    var expand: ((PresentationDetent) -> Void)?
    /// Opens a map layer for this address. `nil` where the map isn't interactive (onboarding).
    var openLayer: ((MapDataLayer) -> Void)?

    @Environment(\.passActive) private var passActive

    private var isPeek: Bool { detent == .peek }
    private var isLarge: Bool { detent == .large }

    /// What this user may see: without a pass, the `pass` part is left out and its sections show locked.
    private var shown: Report { passActive ? report : report.freeOnly }
    /// Sections whose data is locked. Only used to decide where to show a lock; no pass data is ever displayed.
    private var locked: Set<ReportSection> { passActive ? [] : report.lockedSections }

    var body: some View {
        let report = shown
        ScrollView {
            VStack(alignment: .leading, spacing: isPeek ? 16 : 24) {
                ReportHeader(report: report, showsValuationNote: !isPeek)

                if isPeek {
                    PeekActions(openLayer: openLayer) { expand?(.medium) }
                } else {
                    if report.isBasic {
                        BasicReportNotice()
                    }
                    if !isLarge {
                        // Pass status near the top at medium, so the locked rows show without scrolling.
                        PassSummary(hasLockedContent: !locked.isEmpty)
                    }
                    // Flood and noise are free map layers (§6.2), so their tiles read the full report.
                    OnTheMapSection(report: self.report, openLayer: openLayer)
                    if isLarge {
                        BuildingSection(report: report)
                        EnergySection(report: report)
                        ValueSection(report: report, locked: locked)
                        NeighbourhoodSection(report: report, locked: locked, openLayer: openLayer)
                        RisksSection(report: report, locked: locked)
                        SchoolsSection(report: report, locked: locked)
                        SafetySection(report: report, locked: locked)
                        NearbySection(report: report, openLayer: openLayer)
                        ExpatSection(report: report)
                        Text("Stoep combines Dutch open data. Figures can be out of date; check them before you make an offer.")
                            .font(.stoep(.footnote))
                            .foregroundStyle(.stoepInkSecondary)
                    } else {
                        KeyFactsCard(report: report, openLayer: openLayer)
                        if let expand {
                            Button {
                                expand(.large)
                            } label: {
                                Text("Read the full report")
                                    .font(.stoep(.headline))
                                    .foregroundStyle(.stoepAccentText)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(.stoepTile, in: .capsule)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Sunlight, Noise and "Report" (expands to medium), at peek.
private struct PeekActions: View {
    let openLayer: ((MapDataLayer) -> Void)?
    let showReport: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            if let openLayer {
                action("Sunlight", systemImage: MapDataLayer.sunlight.systemImage) { openLayer(.sunlight) }
                action("Noise", systemImage: MapDataLayer.noise.systemImage) { openLayer(.noise) }
            }
            action("Report", systemImage: "chevron.up", action: showReport)
                .accessibilityHint(Text("Show more of the report"))
        }
    }

    private func action(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.titleAndIcon)
                .font(.stoep(.subheadline, weight: .bold))
                .foregroundStyle(.stoepAccentText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(.stoepTile, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

/// Three tiles that each open a map layer: Sunlight, Noise, Flood.
struct OnTheMapSection: View {
    let report: Report
    let openLayer: ((MapDataLayer) -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("On the map")
                .font(.stoep(.headline))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                FactTile(systemImage: MapDataLayer.sunlight.systemImage, title: "Sunlight", fact: Text("Sunny side: \(CompassDirection.sunnySide(at: report.address.coordinate))")) {
                    openLayer?(.sunlight)
                }
                FactTile(systemImage: MapDataLayer.noise.systemImage, title: "Noise", fact: noiseFact) {
                    openLayer?(.noise)
                }
                FactTile(systemImage: MapDataLayer.flood.systemImage, title: "Flood", fact: floodFact) {
                    openLayer?(.flood)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(openLayer == nil)
        }
    }

    private var noiseFact: Text {
        guard let db = report.risks?.noiseDb else { return Text(verbatim: "–") }
        return Text("\(db) dB") + Text(verbatim: " · ") + Text(RiskLevel(noiseDb: db).title)
    }

    private var floodFact: Text {
        // Without `risks` (the backend withholds `pass` without a verified pass) nothing is known, not "no zones".
        guard let risks = report.risks else { return Text(verbatim: "–") }
        guard let depth = risks.floodDepthM else { return Text("No zones within 1 km") }
        return Text(depth.formattedDepth) + Text(verbatim: " · ") + Text(RiskLevel(floodDepthM: depth).title)
    }
}

/// Built, energy label and liveability on one card, at medium.
private struct KeyFactsCard: View {
    let report: Report
    let openLayer: ((MapDataLayer) -> Void)?

    var body: some View {
        let rows = rowViews
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider().overlay(Color.stoepSeparator) }
                    row
                }
            }
            .padding(16)
            .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.card))
        }
    }

    private var rowViews: [AnyView] {
        var rows: [AnyView] = []
        if let year = report.building?.buildYear {
            rows.append(AnyView(FactRow(label: "Built") {
                if report.building?.monument == true {
                    Text("\(year, format: .number.grouping(.never)) · Monument")
                } else {
                    Text(year, format: .number.grouping(.never))
                }
            }))
        }
        if let label = report.energy?.label {
            rows.append(AnyView(FactRow(label: "Energy label") { EnergyLabelBadge(label: label) }))
        }
        if let liveability = report.neighbourhood?.liveability {
            rows.append(AnyView(FactRow(label: "Liveability") {
                Text("\(liveability.score, format: .number.precision(.fractionLength(1))) vs \(liveability.cityAvg, format: .number.precision(.fractionLength(1))) city average")
            }))
        }
        return rows
    }
}

struct ReportHeader: View {
    let report: Report
    var showsValuationNote = false

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: report.address.line1)
                        .stoepFont(.title)
                        .foregroundStyle(.stoepInk)
                    Text(verbatim: subtitle)
                        .font(.stoep(.subheadline))
                        .foregroundStyle(.stoepInkSecondary)
                }
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity, alignment: .leading)

                SaveButton(report: report)
            }

            if let value = report.value, let low = value.estimateLow, let high = value.estimateHigh {
                VStack(alignment: .leading, spacing: 2) {
                    ValueRangeText(low: low, high: high)
                        .font(.stoep(.value))
                        .foregroundStyle(.stoepAccentText)
                    if showsValuationNote {
                        Text("Indicative, not a valuation")
                            .font(.stoep(.caption))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                }
            } else if let latest = report.free.valueLatest {
                // Without a pass the estimate range is locked; the latest WOZ value is free.
                Text("WOZ \(latest.year, format: .number.grouping(.never)): \(latest.wozEur, format: .euros)")
                    .font(.stoep(.value))
                    .foregroundStyle(.stoepAccentText)
            }

            if let url = report.sourceUrl {
                Button {
                    openURL(url)
                } label: {
                    Label("Open listing", systemImage: "arrow.up.right.square")
                        .font(.stoep(.headline))
                        .foregroundStyle(.stoepAccentText)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.stoepTile, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

extension ReportHeader {
    /// "1015 TL · Jordaan-Zuid", or the city when the neighbourhood isn't known.
    var subtitle: String {
        let address = report.address
        let postcode = address.postcode.flatMap { $0.count == 6 ? "\($0.prefix(4)) \($0.suffix(2))" : nil }
        let place = report.neighbourhood?.name ?? address.city
        return [postcode, place].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ValueRangeText: View {
    let low: Int
    let high: Int

    var body: some View {
        Text("\(low, format: .euros) – \(high, format: .euros)")
    }
}

extension FormatStyle where Self == IntegerFormatStyle<Int>.Currency {
    /// Whole euros in the current locale: "€512,000" (en) / "€ 512.000" (nl).
    static var euros: IntegerFormatStyle<Int>.Currency {
        .currency(code: "EUR").precision(.fractionLength(0))
    }
}

extension Report {
    /// Only the address and neighbourhood are known, e.g. a searched address outside the sample data.
    var isBasic: Bool {
        building == nil && energy == nil && value == nil && risks == nil
    }
}

struct BasicReportNotice: View {
    var body: some View {
        Label {
            Text("Building, energy, value and risk details aren't available for this address yet. You can already explore its sunlight and noise.")
                .font(.stoep(.callout))
        } icon: {
            Image(systemName: "info.circle")
                .foregroundStyle(.stoepAccentText)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.tile))
    }
}
