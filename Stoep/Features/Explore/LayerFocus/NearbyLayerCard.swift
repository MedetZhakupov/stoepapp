import SwiftUI

/// The nearest places from the report. The map shows the base map's own places while this layer is on.
struct NearbyLayerCard: View {
    let report: Report?

    private var places: [Report.NearbyPlace] {
        Array((report?.nearby ?? []).sorted { $0.distanceM < $1.distanceM }.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Around you")
                .font(.stoep(.section))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)

            if places.isEmpty {
                Text("No places nearby in the data yet.")
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
            }
            ForEach(places) { place in
                HStack(spacing: 12) {
                    Image(systemName: place.type.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.stoepAccentText)
                        .frame(width: 36, height: 36)
                        .background(.stoepTile, in: .circle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: place.name)
                            .font(.stoep(.body))
                            .foregroundStyle(.stoepInk)
                        Text(place.type.title)
                            .font(.stoep(.caption))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                    Spacer(minLength: 8)
                    Text(verbatim: place.distanceM.formattedDistance)
                        .font(.stoep(.value))
                        .foregroundStyle(.stoepInkSecondary)
                }
                .accessibilityElement(children: .combine)
            }

            Text("Source: \("Mapbox")")
                .font(.stoep(.source))
                .foregroundStyle(.stoepInkSecondary)
        }
    }
}
