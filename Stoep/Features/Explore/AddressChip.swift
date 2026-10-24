import SwiftUI

/// The address at the top of the map in Property mode. Tapping it searches again with the address
/// prefilled; the clear button goes back to Find.
struct AddressChip: View {
    let address: String
    let search: () -> Void
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: search) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.stoepInkSecondary)
                    Text(verbatim: address)
                        .font(.stoep(.headline))
                        .foregroundStyle(.stoepInk)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Search an address"))

            Button(action: clear) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.stoepInkTertiary)
                    .frame(width: 32, height: 32)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Clear and search again"))
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 48)
        .glassEffect(.regular.interactive(), in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
