import SwiftUI

/// A small tappable tile with a title and one short fact, e.g. the "On the map" tiles that open a layer.
struct FactTile: View {
    var systemImage: String?
    let title: LocalizedStringKey
    let fact: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.stoepAccentText)
                }
                Text(title)
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepInk)
                fact
                    .font(.stoep(.caption))
                    .foregroundStyle(.stoepInkSecondary)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.tile))
            .contentShape(.rect(cornerRadius: StoepRadius.tile))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
