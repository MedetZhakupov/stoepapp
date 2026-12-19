import SwiftUI

/// The map shows the Rijkswaterstaat flood-depth tiles (`MapLayerCatalog.rasterTiles`); this card reads the depth at
/// the address from `Report.Risks.floodDepthM`, matching how the rest of Stoep turns API numbers into sentences.
struct FloodLayerCard: View {
    let report: Report?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("River flood")
                    .font(.stoep(.section))
                    .foregroundStyle(.stoepInk)
                    .accessibilityAddTraits(.isHeader)
                Text("If a major river flood happened here")
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
            }

            if let depth = report?.risks?.floodDepthM {
                let level = RiskLevel(floodDepthM: depth)
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    tile {
                        Text(verbatim: depth.formattedDepth)
                            .stoepFont(.title)
                            .foregroundStyle(.stoepInk)
                    } caption: {
                        Text("expected water depth")
                    }
                    tile {
                        Text(level.title)
                            .stoepFont(.title)
                            .foregroundStyle(level.textColor)
                    } caption: {
                        Text("risk at this address")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                FloodScale(depth: depth)
            } else if report?.risks == nil {
                // No `risks` means the backend withheld `pass` (or the source failed): don't claim there are no zones.
                Text("Not available right now")
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
            } else {
                Text("No zones within 1 km")
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
            }

            Text("Rijkswaterstaat flood maps (ROR), 1-in-1,000-years scenario. Depth is the middle of a map class.")
                .font(.stoep(.source))
                .foregroundStyle(.stoepInkSecondary)
        }
    }

    private func tile(@ViewBuilder value: () -> some View, @ViewBuilder caption: () -> Text) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            value()
            caption()
                .font(.stoep(.caption))
                .foregroundStyle(.stoepInkSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.tile))
        .accessibilityElement(children: .combine)
    }
}

/// Low under 0.2 m, medium, high from 0.5 m, with a marker at the expected depth.
struct FloodScale: View {
    let depth: Double

    /// The scale shows 0 to 1 m; deeper water sits at the end.
    private var fraction: Double { min(max(depth / 1.0, 0), 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geometry in
                let width = geometry.size.width
                HStack(spacing: 2) {
                    Rectangle().fill(RiskLevel.low.color.opacity(0.6)).frame(width: width * 0.2)
                    Rectangle().fill(RiskLevel.medium.color.opacity(0.6)).frame(width: width * 0.3)
                    Rectangle().fill(RiskLevel.high.color.opacity(0.6))
                }
                .frame(height: 10)
                .clipShape(.capsule)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(.stoepInk)
                        .frame(width: 4, height: 20)
                        .overlay(Capsule().stroke(.stoepSurface, lineWidth: 1.5))
                        .offset(x: fraction * (width - 4))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 20)
            ViewThatFits(in: .horizontal) {
                HStack {
                    labels
                }
                VStack(alignment: .leading, spacing: 2) {
                    labels
                }
            }
            .font(.stoep(.caption))
            .foregroundStyle(.stoepInkSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var labels: some View {
        Text("Low · under \(0.2.formattedDepth)")
        Spacer(minLength: 8)
        Text("Medium")
        Spacer(minLength: 8)
        Text("High · \(0.5.formattedDepth) and up")
    }
}
