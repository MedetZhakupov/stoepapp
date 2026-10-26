import SwiftUI

/// Top of Saved: whether a Stoep Pass is active, and the way to buy or extend one (spec v2 §6.3).
struct PassStatusCard: View {
    var openPassSheet: () -> Void

    @Environment(PassStore.self) private var pass

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("Stoep Pass").font(.stoep(.headline)).foregroundStyle(.stoepInk)
            } icon: {
                Image(systemName: pass.isActive ? "checkmark.seal.fill" : "seal")
                    .foregroundStyle(pass.isActive ? .stoepBrick : .stoepAccentText)
            }

            status
                .font(.stoep(.subheadline))
                .foregroundStyle(.stoepInkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let action {
                Button(action: openPassSheet) { Text(action) }
                    .buttonStyle(.glass)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var status: some View {
        if let expiry = pass.passExpiry, pass.isActive {
            if pass.isEndingSoon {
                Text("Still searching? Your pass ends on \(expiry, format: .dateTime.day().month(.wide).year()).")
            } else {
                Text("Active until \(expiry, format: .dateTime.day().month(.wide).year()).")
            }
        } else if let expiry = pass.passExpiry {
            Text("Your pass ended on \(expiry, format: .dateTime.day().month(.wide).year()).")
        } else {
            Text("The basic report is free. Pay once to unlock the full report for your whole search.")
        }
    }

    private var action: LocalizedStringKey? {
        if pass.isActive { return pass.isEndingSoon ? "Extend your pass" : nil }
        return pass.passExpiry == nil ? "See Stoep Pass" : "Extend your pass"
    }
}
