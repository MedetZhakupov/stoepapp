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
                    .foregroundStyle(.stoepInkSecondary)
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

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: report.address.line1)
                        .stoepFont(.title)
                        .foregroundStyle(.stoepInk)
                    Text(verbatim: report.address.line2)
                        .font(.stoep(.subheadline))
                        .foregroundStyle(.stoepInkSecondary)
                }
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity, alignment: .leading)

                SaveButton(report: report)
            }

            if let value = report.value, let low = value.estimateLow, let high = value.estimateHigh {
                ValueRangeText(low: low, high: high)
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
                        .font(.stoep(.headline))
                        .foregroundStyle(.stoepAccentText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(.stoepTile, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
