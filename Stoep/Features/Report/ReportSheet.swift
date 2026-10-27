import SwiftUI

struct ReportSheet: View {
    let model: ExploreModel

    var body: some View {
        Group {
            if model.isSearching {
                // Search from the address chip shows here rather than as a sheet on top of this one.
                SearchView(model: model)
            } else {
                state
            }
        }
        .animation(.default, value: model.sheet)
    }

    @ViewBuilder
    private var state: some View {
        switch model.sheet {
        case .resolving, .loading, .none:
            LoadingReportPlaceholder()
        case .matches(let candidates):
            MatchPicker(candidates: candidates, select: model.select)
        case .noMatch(let query):
            InlineMessage(
                systemImage: "mappin.slash",
                title: "We couldn't find this address",
                message: query.isEmpty ? Text("Try typing the address instead.") : Text("Check the address and search again: \(query)"),
                actionTitle: "Search instead"
            ) {
                model.beginSearch(prefill: query)
            }
        case .loaded(let report):
            ReportView(report: report, detent: model.detent, expand: { model.detent = $0 }, openLayer: model.openLayer)
                .environment(\.openPassSheet) { _ in model.presentPassSheet(from: .lockedSection) }
        case .failed(let failure):
            InlineMessage(
                systemImage: failure == .offline ? "wifi.slash" : "exclamationmark.triangle",
                title: failure.title,
                message: failure.message,
                actionTitle: "Try again",
                action: model.retry
            )
        }
    }
}

private extension ReportFailure {
    var title: LocalizedStringKey {
        switch self {
        case .offline: "You're offline"
        case .notFound: "No report for this address"
        case .generic: "Something went wrong"
        }
    }

    var message: Text {
        switch self {
        case .offline: Text("Connect to the internet and try again.")
        case .notFound: Text("We couldn't find data for this home yet.")
        case .generic: Text("We couldn't load this report. Please try again.")
        }
    }
}

/// "Which home?": one row per home at an address with several (apartments, suffixes).
struct MatchPicker: View {
    let candidates: [AddressCandidate]
    let select: (AddressCandidate) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text("Which home?")
                    .stoepFont(.title)
                    .foregroundStyle(.stoepInk)
                    .accessibilityAddTraits(.isHeader)
                Text("This address has more than one home.")
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
                    .padding(.bottom, 8)
                ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                    if index > 0 {
                        Divider().overlay(Color.stoepSeparator).padding(.leading, 52)
                    }
                    Button {
                        select(candidate)
                    } label: {
                        MatchRow(candidate: candidate)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct MatchRow: View {
    let candidate: AddressCandidate

    var body: some View {
        let parts = candidate.label.components(separatedBy: ", ")
        HStack(spacing: 12) {
            Image(systemName: "house.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.stoepAccentText)
                .frame(width: 40, height: 40)
                .background(.stoepAccentTint, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: parts.first ?? candidate.label)
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepInk)
                if parts.count > 1 {
                    Text(verbatim: parts.dropFirst().joined(separator: ", "))
                        .font(.stoep(.footnote))
                        .foregroundStyle(.stoepInkSecondary)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .scaledSymbol(size: 13, weight: .semibold)
                .foregroundStyle(.stoepInkTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// While the camera flies in: the report header as a placeholder, with a line saying what's happening.
struct LoadingReportPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                ReportHeader(report: .placeholder)
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(.stoepTile).frame(height: 44)
                    }
                }
            }
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Text("Gathering open data for this home…")
                .font(.stoep(.footnote))
                .foregroundStyle(.stoepInkSecondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Errors and empty results are shown inline in the sheet over the map, never as alerts or a blank screen.
struct InlineMessage: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: Text
    let actionTitle: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: systemImage)
                    .scaledSymbol(size: 40, relativeTo: .largeTitle)
                    .foregroundStyle(.stoepInkSecondary)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.stoep(.section))
                    .foregroundStyle(.stoepInk)
                    .accessibilityAddTraits(.isHeader)
                message
                    .font(.stoep(.subheadline))
                    .foregroundStyle(.stoepInkSecondary)
                Button(action: action) {
                    Text(actionTitle)
                        .font(.stoep(.headline))
                        .foregroundStyle(.stoepAccentText)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .background(.stoepTile, in: .capsule)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
