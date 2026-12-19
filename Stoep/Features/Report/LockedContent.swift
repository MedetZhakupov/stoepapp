import SwiftUI

extension EnvironmentValues {
    /// Opens the pass sheet from a locked section. `nil` where buying isn't offered (the onboarding sample).
    @Entry var openPassSheet: ((ReportSection?) -> Void)? = nil
}

extension Report {
    /// The report as a user without a Stoep Pass sees it: the `pass` part removed, `free` untouched.
    var freeOnly: Report {
        var report = self
        report.pass = nil
        return report
    }

    /// The pass sections that exist for this address, so the app knows where to put a lock.
    /// With the `pass` part present they are the sections it holds. Without it (the backend withholds it without a
    /// verified pass) `sources` says which sections have data: it lists them whether or not the pass part is sent.
    var lockedSections: Set<ReportSection> {
        let candidates: [ReportSection] = [.value, .neighbourhood, .risks, .schools, .safety]
        if let pass {
            var sections = Set<ReportSection>()
            if pass.value != nil { sections.insert(.value) }
            if pass.neighbourhood != nil { sections.insert(.neighbourhood) }
            if pass.risks != nil { sections.insert(.risks) }
            if pass.schools != nil { sections.insert(.schools) }
            if pass.safety != nil { sections.insert(.safety) }
            return sections
        }
        return Set(candidates.filter { section in
            source(for: section).map { !$0.isUnavailable } ?? false
        })
    }
}

/// Teaser line and a redacted placeholder for pass-only content (spec v2 §4.3). The teaser comes from
/// `free.teasers` or a plain description of what's included; the placeholder text is never shown unredacted.
struct LockedRows: View {
    /// `nil` for the summary row at the medium detent, which covers several sections.
    let section: ReportSection?
    let teaser: Text

    @Environment(\.openPassSheet) private var openPassSheet

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock.fill")
                    .scaledSymbol(size: 13, weight: .semibold, relativeTo: .subheadline)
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
                Analytics.track(.lockedSectionTapped, ["section": section?.rawValue ?? "summary"])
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

/// The pass status at the medium detent (spec v2 §3): what's locked without a pass, or that the pass is active.
struct PassSummary: View {
    let hasLockedContent: Bool

    @Environment(\.passActive) private var passActive

    var body: some View {
        if passActive {
            Label("Stoep Pass active", systemImage: "checkmark.seal.fill")
                .font(.stoep(.subheadline, weight: .semibold))
                .foregroundStyle(.stoepInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.stoepTile, in: .capsule)
                .labelStyle(BrickIconLabelStyle())
        } else if hasLockedContent {
            LockedRows(section: nil, teaser: Text("Value history, neighbourhood figures and risks"))
                .padding(16)
                .background(.stoepTile, in: .rect(cornerRadius: StoepRadius.card))
        }
    }
}

private struct BrickIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(.stoepBrick)
            configuration.title
        }
    }
}

