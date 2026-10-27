import SwiftUI

/// Every place from the report, grouped by kind; the map shows the same places as markers while this layer is on.
struct NearbyLayerCard: View {
    let report: Report?

    var body: some View {
        let groups = report?.nearbyGroups ?? []
        VStack(alignment: .leading, spacing: 12) {
            Text("Around you")
                .font(.stoep(.section))
                .foregroundStyle(.stoepInk)
                .accessibilityAddTraits(.isHeader)

            if groups.isEmpty {
                Text("No places nearby in the data yet.")
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInkSecondary)
            } else {
                ScrollView {
                    NearbyList(groups: groups)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 240)
                .scrollBounceBehavior(.basedOnSize)
            }

            if let source = report?.source(for: .nearby) {
                SourceFootnote(source: source)
            }
        }
    }
}
