import SwiftUI

/// A glass name-and-value label on the map, e.g. a neighbourhood and its liveability score.
struct MapLabelView: View {
    let label: MapLabel

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: label.title)
                .font(.stoep(.subheadline, weight: .bold))
                .foregroundStyle(.stoepInk)
            Text(verbatim: label.value)
                .font(.stoep(.value))
                .foregroundStyle(.stoepAccentText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
    }
}
