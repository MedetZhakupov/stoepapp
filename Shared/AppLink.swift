import Foundation

/// Deep links into the app, used by the share extension (`stoep://open?url=…`) and saved-home shortcuts.
nonisolated enum AppLink: Equatable, Sendable {
    /// Resolve a shared listing link.
    case openListing(URL)
    /// Resolve free text, e.g. when no URL could be found in shared text.
    case search(String)
    /// Open the report for a BAG verblijfsobject ID.
    case report(bagId: String)

    static let scheme = "stoep"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .openListing(let listing):
            components.host = "open"
            components.queryItems = [URLQueryItem(name: "url", value: listing.absoluteString)]
        case .search(let query):
            components.host = "search"
            components.queryItems = [URLQueryItem(name: "q", value: query)]
        case .report(let bagId):
            components.host = "report"
            components.path = "/\(bagId)"
        }
        return components.url!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let query = { (name: String) in components.queryItems?.first(where: { $0.name == name })?.value }

        switch components.host {
        case "open":
            guard let value = query("url"), let listing = URL(string: value) else { return nil }
            self = .openListing(listing)
        case "search":
            guard let value = query("q"), !value.isEmpty else { return nil }
            self = .search(value)
        case "report":
            let bagId = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !bagId.isEmpty else { return nil }
            self = .report(bagId: bagId)
        default:
            return nil
        }
    }
}
