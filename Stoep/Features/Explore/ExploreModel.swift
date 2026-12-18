import CoreLocation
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

/// The three modes of the one Explore map. Close always goes back exactly one mode.
enum ExploreMode: Equatable {
    /// Search-first start screen, with the city dimmed behind it.
    case find
    /// The report sheet over the map, flown in on one building.
    case property
    /// A full-screen view of one data layer.
    case layerFocus(MapDataLayer)

    var focusedLayer: MapDataLayer? {
        if case .layerFocus(let layer) = self { layer } else { nil }
    }
}

/// Drives Explore: the find/property/layer-focus modes, search, link resolution, the match picker,
/// the report sheet and the map camera.
@Observable
final class ExploreModel {
    let map = MapState()

    private(set) var mode: ExploreMode = .find { didSet { updateMapInset() } }

    var searchText = "" { didSet { if searchText != oldValue { selectedFromSuggestion = nil } } }
    var isSearching = false {
        didSet {
            // In Property, search opens inside the report sheet at large and closes back to where it was.
            guard isSearching != oldValue, mode == .property else { return }
            if isSearching {
                detentBeforeSearch = detent
                detent = .large
            } else if let previous = detentBeforeSearch {
                detentBeforeSearch = nil
                if detent == .large { detent = previous }
            }
        }
    }
    private var detentBeforeSearch: PresentationDetent?
    private(set) var suggestions: [AddressCandidate] = []

    var sheet: ReportSheetState? { didSet { updateMapInset() } }
    var detent: PresentationDetent = .peek { didSet { updateMapInset() } }
    /// The sheet detent when layer focus opened, restored when it closes.
    private var detentBeforeFocus: PresentationDetent = .peek
    /// Height of the Explore screen, used to work out how much of the map the sheet covers.
    var containerHeight: CGFloat = 0 { didSet { updateMapInset() } }
    /// Set by locked sections and layers (spec v2 step 3); the property sheet steps aside while it shows.
    var passSheetSource: PassSheetSource?

    private let api: any StoepAPI
    /// The `X-Stoep-Pass` value for report requests (`PassStore.passProof`); `nil` without a pass.
    var passProof: () -> String? = { nil }
    private var sourceURL: URL?
    private var lastAction: (() -> Void)?
    /// Search text at the moment a suggestion was picked, to ignore the submit iOS sends right after.
    private var selectedFromSuggestion: String?
    private var task: Task<Void, Never>?

    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "explore")

    init(api: any StoepAPI) {
        self.api = api
        map.move(to: Self.cityOverview, transition: .jump)
    }

    var currentReport: Report? {
        if case .loaded(let report) = sheet { report } else { nil }
    }

    /// The building the property sheet is about, once known.
    var propertyCoordinate: CLLocationCoordinate2D? {
        switch sheet {
        case .loaded(let report): report.address.coordinate
        case .loading(let candidate?): CLLocationCoordinate2D(latitude: candidate.lat, longitude: candidate.lon)
        default: nil
        }
    }

    /// What the address chip shows: the address once known, otherwise what was searched.
    var chipText: String {
        switch sheet {
        case .loaded(let report): report.address.line1
        case .loading(let candidate?): candidate.label.components(separatedBy: ", ").first ?? candidate.label
        case .noMatch(let query): query
        default: lastQuery
        }
    }

    /// The last search or the address parsed from the last link, for the chip while it resolves.
    private var lastQuery = ""

    /// Pulled back over the city, behind Find.
    static let cityOverview = MapCamera.amsterdam

    // MARK: - Entry points

    func open(listingURL: URL) {
        let parsed = ListingURLParser.parse(listingURL)
        if parsed == nil {
            Analytics.track(.parseFailed, ["host": listingURL.host() ?? "?"])
        }
        enterProperty()
        run(retry: { [weak self] in self?.open(listingURL: listingURL) }) { [self] in
            sheet = .resolving
            detent = .peek
            sourceURL = listingURL
            lastQuery = parsed?.query ?? ""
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
        enterProperty()
        run(retry: { [weak self] in self?.submitSearch(query) }) { [self] in
            sheet = .resolving
            detent = .peek
            sourceURL = nil
            lastQuery = query
            handle(try await api.resolve(query: query), fallbackQuery: query)
        }
    }

    func select(_ candidate: AddressCandidate) {
        // Tapping a suggestion also submits the search field (iOS 26); that submit must not replace this report.
        selectedFromSuggestion = searchText
        isSearching = false
        enterProperty()
        detent = .peek
        loadReport(bagId: candidate.bagId, candidate: candidate)
    }

    /// Opens a known home (a recent, a saved home or a `stoep://report` link) and flies to it when its position is known.
    func openReport(bagId: String, coordinate: CLLocationCoordinate2D? = nil, sourceURL: URL? = nil) {
        self.sourceURL = sourceURL
        enterProperty()
        detent = .peek
        if let coordinate {
            map.move(to: .building(coordinate))
        }
        loadReport(bagId: bagId, candidate: nil)
    }

    // MARK: - Modes

    /// Property → layer focus. Every current layer is free in spec v2; works and schools layers will be pass-only.
    func openLayer(_ layer: MapDataLayer) {
        if mode == .property { detentBeforeFocus = detent }
        guard let coordinate = propertyCoordinate ?? currentReport?.address.coordinate else { return }
        let fromProperty = mode == .property
        withAnimation(.snappy) { mode = .layerFocus(layer) }
        map.openExplorer(for: layer)
        if layer == .nearby, let report = currentReport {
            let home = MapPlace(id: "home", coordinate: report.address.coordinate, systemImage: "house.fill",
                                label: report.address.line1, isHome: true)
            map.places = [home] + report.nearby.compactMap { place in
                guard let lat = place.lat, let lon = place.lon else { return nil }
                return MapPlace(id: place.id, coordinate: .init(latitude: lat, longitude: lon), systemImage: place.type.systemImage, label: place.name)
            }
        }
        if layer == .liveability, let area = currentReport?.neighbourhood, let liveability = area.liveability {
            // Above the home pin, so both stay readable.
            map.labels = [MapLabel(
                id: area.code, coordinate: SunPathGeometry.offset(coordinate, meters: 90, azimuth: 0), title: area.name,
                value: liveability.score.formatted(.number.precision(.fractionLength(1)))
            )]
        }
        // Around you always frames every place; other layers keep the camera when switched in the carousel, and
        // coming from the report they close in on the building.
        if layer == .nearby {
            map.move(to: Self.nearbyCamera(around: coordinate, places: map.places.map(\.coordinate)))
        } else if fromProperty {
            map.move(to: Self.focusCamera(for: layer, at: coordinate))
        }
    }

    /// Layer focus → property, at the detent the sheet had before.
    func closeLayerFocus() {
        guard case .layerFocus = mode else { return }
        map.closeExplorer()
        detent = detentBeforeFocus
        withAnimation(.snappy) { mode = .property }
        if let coordinate = propertyCoordinate {
            map.move(to: .building(coordinate))
        }
    }

    /// Property → find: clears the address and pulls back over the city.
    func clearProperty() {
        task?.cancel()
        map.closeExplorer()
        sheet = nil
        sourceURL = nil
        searchText = ""
        map.highlightedBuilding = nil
        detent = .peek
        withAnimation(.snappy) { mode = .find }
        map.move(to: Self.cityOverview)
    }

    /// Opens Search, from Find or with the current address from the address chip.
    func beginSearch(prefill: String = "") {
        searchText = prefill
        isSearching = true
    }

    static func focusCamera(for layer: MapDataLayer, at coordinate: CLLocationCoordinate2D) -> MapCamera {
        switch layer {
        case .sunlight: MapCamera(center: coordinate, zoom: 17, pitch: 60, bearing: 20)
        case .liveability: MapCamera(center: coordinate, zoom: 14.6, pitch: 40, bearing: 10)
        // Wide enough for a station about a kilometre away.
        case .nearby: MapCamera(center: coordinate, zoom: 14.4, pitch: 35, bearing: 20)
        case .flood, .noise: MapCamera(center: coordinate, zoom: 16, pitch: 55, bearing: 20)
        }
    }

    /// Centred on the home and zoomed out until the farthest place fits, with some margin for the card below.
    static func nearbyCamera(around home: CLLocationCoordinate2D, places: [CLLocationCoordinate2D]) -> MapCamera {
        let origin = CLLocation(latitude: home.latitude, longitude: home.longitude)
        let farthest = places.map { origin.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) }.max() ?? 0
        // Metres per point at zoom z: 40 075 km × cos(lat) / (512 × 2^z). The map above the card is about 400 pt
        // tall and 390 pt wide; keep the farthest place within 110 pt of the centre, clear of the side controls.
        // Flat, so distances on screen match the list.
        let metresPerPointAtZoomZero = 40_075_000 * cos(home.latitude * .pi / 180) / 512
        let zoom = farthest > 0 ? log2(metresPerPointAtZoomZero * 110 / farthest) : 15.6
        return MapCamera(center: home, zoom: min(max(zoom, 11), 16.5), pitch: 0, bearing: 0)
    }

    private func enterProperty() {
        if mode != .property {
            map.closeExplorer()
            withAnimation(.snappy) { mode = .property }
        }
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

    func presentPassSheet(from source: PassSheetSource) {
        passSheetSource = source
    }

    // MARK: - Private

    /// Keeps the selected building visible above whatever covers the bottom of the map.
    /// At the large detent the map is hidden, so the inset stays put.
    private func updateMapInset() {
        let inset: CGFloat
        switch (mode, detent) {
        case (.find, _): inset = containerHeight * 0.45
        case (.layerFocus, _): inset = Self.layerFocusInset
        case (.property, .peek): inset = PresentationDetent.peekHeight
        case (.property, .medium): inset = containerHeight / 2
        default: return
        }
        if map.bottomInset != inset { map.bottomInset = inset }
    }

    /// Height of the focus card and carousel in layer focus.
    static let layerFocusInset: CGFloat = 340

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
        if let candidate {
            map.move(to: .building(.init(latitude: candidate.lat, longitude: candidate.lon)))
        }
        run(retry: { [weak self] in self?.loadReport(bagId: bagId, candidate: candidate) }) { [self] in
            sheet = .loading(candidate)
            let report = try await api.report(bagId: bagId, sourceURL: sourceURL, passProof: passProof())
            sheet = .loaded(report)
            if map.camera != .building(report.address.coordinate) {
                map.move(to: .building(report.address.coordinate))
            }
            map.highlightedBuilding = report.address.coordinate
            Analytics.track(.reportCreated, ["source": sourceURL == nil ? "search" : "link"])
        }
    }

    /// Fetches the open report again after the pass changed: the backend leaves `pass` out of a report requested
    /// without one, so a pass bought (or restored) while it is open has to be sent along. Keeps what's on screen
    /// if the request fails.
    func reloadReportForPassChange() {
        guard case .loaded(let current) = sheet else { return }
        let bagId = current.address.bagId
        Task {
            guard let report = try? await api.report(bagId: bagId, sourceURL: sourceURL, passProof: passProof()),
                  case .loaded(let open) = sheet, open.address.bagId == bagId else { return }
            sheet = .loaded(report)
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
    static let peekHeight: CGFloat = 214
    static let peek = PresentationDetent.height(peekHeight)
}
