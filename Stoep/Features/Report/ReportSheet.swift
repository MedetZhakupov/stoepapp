import SwiftUI

struct ReportSheet: View {
    let model: ExploreModel
    @Environment(SubscriptionStore.self) private var subscriptions

    var body: some View {
        Group {
            if model.map.isLayerExplorerPresented {
                LayerExplorerSheet(
                    map: model.map,
                    report: model.currentReport,
                    coordinate: model.currentReport?.address.coordinate ?? model.map.camera.center
                )
            } else {
                switch model.sheet {
                case .resolving, .none:
                    ReportView(report: .placeholder)
                        .redacted(reason: .placeholder)
                        .allowsHitTesting(false)
                case .loading:
                    ReportView(report: .placeholder)
                        .redacted(reason: .placeholder)
                        .allowsHitTesting(false)
                case .matches(let candidates):
                    MatchPicker(candidates: candidates, select: model.select)
                case .noMatch(let query):
                    InlineMessage(
                        systemImage: "mappin.slash",
                        title: "We couldn't find this address",
                        message: query.isEmpty ? Text("Try typing the address instead.") : Text("Check the address and search again: \(query)"),
                        actionTitle: "Search instead"
                    ) {
                        model.dismissSheet()
                        model.isSearching = true
                    }
                case .loaded(let report):
                    ReportView(report: report) { layer in
                        guard subscriptions.isPro else {
                            model.isPaywallPresented = true
                            return
                        }
                        model.map.openExplorer(for: layer)
                    }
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
        .animation(.default, value: model.sheet)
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

struct MatchPicker: View {
    let candidates: [AddressCandidate]
    let select: (AddressCandidate) -> Void

    var body: some View {
        NavigationStack {
            List(candidates) { candidate in
                Button {
                    select(candidate)
                } label: {
                    Label(candidate.label, systemImage: "house")
                        .foregroundStyle(.primary)
                }
            }
            .navigationTitle(Text("Which home?"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Errors and empty results are shown inline in the sheet, never as alerts.
struct InlineMessage: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: Text
    let actionTitle: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            message
        } actions: {
            Button(actionTitle, action: action)
                .buttonStyle(.glassProminent)
        }
    }
}
