import SwiftUI

/// Flood has no clean live tile source for the app to overlay (see `MapLayerCatalog`), so this reads
/// straight from `Report.Risks.floodDepthM`, matching how the rest of Stoep turns API numbers into sentences.
struct FloodLayerCard: View {
    let report: Report?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("River flood", systemImage: "water.waves")
                .font(.stoep(.headline))

            if let depth = report?.risks?.floodDepthM {
                HStack(alignment: .firstTextBaseline) {
                    Text("Expected depth in a major flood")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(Measurement(value: depth, unit: UnitLength.meters), format: .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
                        .font(.stoep(.value))
                    RiskCapsule(level: depth < 0.2 ? .low : depth < 0.5 ? .medium : .high)
                }
            } else {
                Text("No zones within 1 km")
                    .foregroundStyle(.secondary)
            }

            Text("From the Klimaateffectatlas flood scenarios.")
                .font(.stoep(.source))
                .foregroundStyle(.secondary)
        }
    }
}
