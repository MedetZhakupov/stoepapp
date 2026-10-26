import SwiftUI

extension EnvironmentValues {
    /// Opens the pass sheet from a locked section. `nil` where buying isn't offered (the onboarding sample).
    @Entry var openPassSheet: ((ReportSection) -> Void)? = nil
}

extension Report {
    /// The report as a user without a Stoep Pass sees it: the `pass` part removed, `free` untouched.
    var freeOnly: Report {
        var report = self
        report.pass = nil
        return report
    }
}

/// Teaser line and a redacted placeholder for pass-only content (spec v2 §4.3). The teaser comes from
/// `free.teasers` or a plain description of what's included; the placeholder text is never shown unredacted.
struct LockedRows: View {
    let section: ReportSection
    let teaser: Text

    @Environment(\.openPassSheet) private var openPassSheet

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.stoepBrick)
                teaser
                    .font(.stoep(.subheadline, weight: .semibold))
                    .foregroundStyle(.stoepInk)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(0..<2, id: \.self) { _ in
                    HStack {
                        Text(verbatim: "Placeholder label")
                        Spacer()
                        Text(verbatim: "000,000")
                    }
                }
            }
            .font(.stoep(.body))
            .foregroundStyle(.stoepInkSecondary)
            .redacted(reason: .placeholder)
            .accessibilityHidden(true)
            if openPassSheet != nil {
                Text("Unlock with Stoep Pass")
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepAccentText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)

        if let openPassSheet {
            Button {
                Analytics.track(.lockedSectionTapped, ["section": section.rawValue])
                openPassSheet(section)
            } label: { content }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(teaser + Text(verbatim: ". ") + Text("Locked. Part of Stoep Pass."))
            .accessibilityAddTraits(.isButton)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(teaser + Text(verbatim: ". ") + Text("Locked. Part of Stoep Pass."))
        }
    }
}

/// A whole section that is part of Stoep Pass: header, lock glyph and `LockedRows`.
struct LockedSectionView: View {
    let section: ReportSection
    let title: LocalizedStringKey
    let systemImage: String
    let teaser: Text

    var body: some View {
        ReportSectionView(title: title, systemImage: systemImage) {
            LockedRows(section: section, teaser: teaser)
        }
    }
}
