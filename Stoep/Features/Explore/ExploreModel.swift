import OSLog
import SwiftUI

/// What the report sheet currently shows.
enum ReportSheetState: Equatable {
    case resolving
    case matches([AddressCandidate])
    case noMatch(query: String)
    case loading(AddressCandidate?)
    case loaded(Report)
    case failed(ReportFailure)
}

enum ReportFailure: Equatable {
    case offline
    case notFound
    case generic

    init(_ error: Error) {
        switch error as? StoepAPIError {
        case .offline: self = .offline
        case .notFound: self = .notFound
        default: self = .generic
        }
    }
}

/// Drives Explore: search, link resolution, the match picker, the report sheet and the map camera.
@Observable
final class ExploreModel {
    let map = MapState()

    var searchText = "" { didSet { if searchText != oldValue { selectedFromSuggestion = nil } } }
    var isSearching = false
    private(set) var suggestions: [AddressCandidate] = []

    var sheet: ReportSheetState? { didSet { updateMapInset() } }
    var detent: PresentationDetent = .peek { didSet { updateMapInset() } }
    /// Height of the Explore screen, used to work out how much of the map the sheet covers.
    var containerHeight: CGFloat = 0 { didSet { updateMapInset() } }
    var isPaywallPresented = false

    private let api: any StoepAPI
    private let subscriptions: SubscriptionStore
    private var sourceURL: URL?
    /// The report the user asked for while not subscribed; opened if they subscribe on the paywall.
    private var gatedBagId: String?
    private var lastAction: (() -> Void)?
    /// Search text at the moment a suggestion was picked, to ignore the submit iOS sends right after.
    private var selectedFromSuggestion: String?
    private var task: Task<Void, Never>?

    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "explore")

    init(api: any StoepAPI, subscriptions: SubscriptionStore) {
        self.api = api
        self.subscriptions = subscriptions
    }

    var currentReport: Report? {
        if case .loaded(let report) = sheet { report } else { nil }
    }

    // MARK: - Entry points

    func open(listingURL: URL) {
        let parsed = ListingURLParser.parse(listingURL)
        if parsed == nil {
            Analytics.track(.parseFailed, ["host": listingURL.host() ?? "?"])
        }
        run(retry: { [weak self] in self?.open(listingURL: listingURL) }) { [self] in
            sheet = .resolving
            detent = .peek
            sourceURL = listingURL
            let candidates = try await api.resolve(listingURL: listingURL)
            handle(candidates, fallbackQuery: parsed?.query ?? "")
        }
    }

    /// Opens a pasted string: a listing link if it contains one, otherwise an address search.
    func openPasted(_ text: String) {
        if let url = ListingURLParser.firstURL(in: text) {
            open(listingURL: url)
        } else {
            submitSearch(text)
        }
    }

    func submitSearch(_ query: String) {
        if let selected = selectedFromSuggestion, selected == query {
            selectedFromSuggestion = nil
            return
        }
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isSearching = false
        run(retry: { [weak self] in self?.submitSearch(query) }) { [self] in
            sheet = .resolving
            detent = .peek
            sourceURL = nil
            handle(try await api.resolve(query: query), fallbackQuery: query)
        }
    }

    func select(_ candidate: AddressCandidate) {
        // Tapping a suggestion also submits the search field (iOS 26); that submit must not replace this report.
        selectedFromSuggestion = searchText
        isSearching = false
        loadReport(bagId: candidate.bagId, candidate: candidate)
    }

    func openReport(bagId: String, sourceURL: URL? = nil) {
        self.sourceURL = sourceURL
        loadReport(bagId: bagId, candidate: nil)
    }

    /// Debounced autocomplete. Run from `.task(id: searchText)`, which cancels it when the text changes again.
    func loadSuggestions() async {
        let text = searchText
        guard text.count >= 3 else {
            suggestions = []
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        let results = (try? await api.suggest(text)) ?? []
        guard !Task.isCancelled, text == searchText else { return }
        suggestions = results
    }

    func retry() {
        lastAction?()
    }

    func dismissSheet() {
        task?.cancel()
        sheet = nil
        map.highlightedBuilding = nil
    }

    /// Called when the paywall closes. Opens the report the user wanted if they subscribed.
    func paywallDismissed() {
        guard let bagId = gatedBagId else { return }
        gatedBagId = nil
        if subscriptions.isPro {
            loadReport(bagId: bagId, candidate: nil)
        } else {
            dismissSheet()
        }
    }

    // MARK: - Private

    /// Keeps the selected building visible above the sheet. At the large detent the map is hidden, so the inset stays put.
    private func updateMapInset() {
        let inset: CGFloat
        switch (sheet, detent) {
        case (nil, _): inset = 0
        case (_, .peek): inset = 160
        case (_, .medium): inset = containerHeight / 2
        default: return
        }
        if map.bottomInset != inset { map.bottomInset = inset }
    }

    private func handle(_ candidates: [AddressCandidate], fallbackQuery: String) {
        switch candidates.count {
        case 0:
            // Listing URL formats change; fall back to a search prefilled with whatever we parsed.
            Self.log.notice("No address match for \(fallbackQuery, privacy: .private)")
            sheet = .noMatch(query: fallbackQuery)
            searchText = fallbackQuery
        case 1:
            loadReport(bagId: candidates[0].bagId, candidate: candidates[0])
        default:
            sheet = .matches(candidates)
            detent = .medium
        }
    }

    private func loadReport(bagId: String, candidate: AddressCandidate?) {
        guard subscriptions.isPro else {
            gatedBagId = bagId
            isPaywallPresented = true
            return
        }
        if let candidate {
            map.move(to: .building(.init(latitude: candidate.lat, longitude: candidate.lon)))
        }
        run(retry: { [weak self] in self?.loadReport(bagId: bagId, candidate: candidate) }) { [self] in
            sheet = .loading(candidate)
            let report = try await api.report(bagId: bagId, sourceURL: sourceURL)
            sheet = .loaded(report)
            if detent == .peek { detent = .medium }
            map.move(to: .building(report.address.coordinate))
            map.highlightedBuilding = report.address.coordinate
            Analytics.track(.reportCreated, ["source": sourceURL == nil ? "search" : "link"])
        }
    }

    private func run(retry: @escaping () -> Void, _ work: @escaping () async throws -> Void) {
        lastAction = retry
        task?.cancel()
        task = Task {
            do {
                try await work()
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                Self.log.error("Report flow failed: \(error.localizedDescription, privacy: .public)")
                sheet = .failed(ReportFailure(error))
            }
        }
    }
}

extension PresentationDetent {
    static let peek = PresentationDetent.height(160)
}
