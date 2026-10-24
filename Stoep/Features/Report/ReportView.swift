import SwiftData
import SwiftUI

/// The full property report. The peek detent shows the header; medium shows key facts; large shows everything.
struct ReportView: View {
    let report: Report
    /// Opens a map layer for this address. `nil` where the map isn't interactive (onboarding).
    var openLayer: ((MapDataLayer) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ReportHeader(report: report)
                if report.isBasic {
                    BasicReportNotice()
                }
                if let openLayer {
                    LayerShortcutsSection(openLayer: openLayer)
                }
                BuildingSection(report: report)
                EnergySection(report: report)
                ValueSection(report: report)
                NeighbourhoodSection(report: report)
                RisksSection(report: report)
                NearbySection(report: report)
                ExpatSection(report: report)
                Text("Stoep combines Dutch open data. Figures can be out of date; check them before you make an offer.")
                    .font(.stoep(.footnote))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 40)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct ReportHeader: View {
    let report: Report

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Query private var saved: [SavedHome]
    @State private var savedCount = 0

    init(report: Report) {
        self.report = report
        let bagId = report.address.bagId
        _saved = Query(filter: #Predicate<SavedHome> { $0.bagId == bagId })
    }

    private var isSaved: Bool { !saved.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: report.address.line1)
                    .stoepFont(.title)
                Text(verbatim: report.address.line2)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            if let value = report.value, let low = value.estimateLow, let high = value.estimateHigh {
                ValueRangeText(low: low, high: high)
                    .font(.stoep(.headline))
                    .foregroundStyle(Color.accentColor)
            }

            HStack(spacing: 10) {
                Button(action: toggleSaved) {
                    Label(isSaved ? "Saved" : "Save", systemImage: isSaved ? "heart.fill" : "heart")
                }
                .buttonStyle(.glassProminent)

                if let url = report.sourceUrl {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Open listing", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.glass)
                }
            }
            .sensoryFeedback(.success, trigger: savedCount)
        }
    }

    private func toggleSaved() {
        if let home = saved.first {
            modelContext.delete(home)
        } else {
            modelContext.insert(SavedHome(report: report))
            savedCount += 1
        }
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
                .foregroundStyle(Color.accentColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 16))
    }
}

/// Map layers that work for any address, straight from public data.
struct LayerShortcutsSection: View {
    let openLayer: (MapDataLayer) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach([MapDataLayer.sunlight, .noise]) { layer in
                Button {
                    openLayer(layer)
                } label: {
                    Label(layer.title, systemImage: layer.systemImage)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
    }
}
