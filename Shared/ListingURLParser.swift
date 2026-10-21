import Foundation

/// The address part of a shared listing link.
///
/// Stoep never requests the listing page: everything here comes from the URL path alone.
nonisolated struct ParsedListingAddress: Equatable, Sendable {
    var street: String
    var number: String
    var suffix: String?
    var city: String?

    /// Free-text query for address search, e.g. "Keizersgracht 123 A, Amsterdam".
    var query: String {
        var line = "\(street) \(number)"
        if let suffix { line += " \(suffix.uppercased())" }
        if let city { line += ", \(city)" }
        return line
    }
}

/// Extracts street, house number and city from the path of a listing URL.
///
/// Works with the common Dutch listing URL shapes, e.g. `/detail/koop/amsterdam/appartement-keizersgracht-123-a/43123456/`
/// or `/koop/amsterdam/huis-43123456-keizersgracht-123/`. Returns `nil` when no address-like segment is found;
/// callers then fall back to a prefilled search.
nonisolated enum ListingURLParser {
    /// Pulls the first web URL out of shared text (share sheets often pass "Check this out: https://…").
    static func firstURL(in text: String) -> URL? {
        if let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme?.hasPrefix("http") == true {
            return url
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, range: range)?.url
    }

    static func parse(_ url: URL) -> ParsedListingAddress? {
        let segments = url.pathComponents
            .filter { $0 != "/" }
            .map { ($0.removingPercentEncoding ?? $0).lowercased() }

        for (index, segment) in segments.enumerated().reversed() {
            guard var address = parseAddressSegment(segment) else { continue }
            address.city = city(before: index, in: segments)
            return address
        }
        return nil
    }

    // MARK: - Private

    private static let propertyTypePrefixes = [
        "appartement", "huis", "woning", "studio", "kamer", "penthouse", "benedenwoning", "bovenwoning",
        "maisonnette", "woonboot", "apartment", "house", "room", "parkeergelegenheid", "bouwgrond",
    ]

    private static let nonCitySegments: Set<String> = [
        "detail", "koop", "huur", "te-koop", "te-huur", "for-sale", "for-rent", "nl", "en", "aanbod",
        "apartment-for-rent", "house-for-rent", "apartments", "houses", "woningen", "listing", "listings",
    ]

    private static func parseAddressSegment(_ segment: String) -> ParsedListingAddress? {
        var slug = segment
        for prefix in propertyTypePrefixes where slug.hasPrefix(prefix + "-") {
            slug.removeFirst(prefix.count + 1)
            break
        }
        // Listing IDs sit before or after the address slug.
        slug = slug.replacing(/^\d{5,}-/, with: "").replacing(/-\d{5,}$/, with: "")

        let addressPattern = /(?<street>[\p{L}'.]+(?:-[\p{L}'.]+)*)-(?<number>\d{1,5})(?:-(?<suffix>[\p{L}\d]{1,4}))?/
        guard let match = slug.wholeMatch(of: addressPattern) else { return nil }
        let streetWords = match.street.split(separator: "-").map(String.init)
        // A bare number after a property type ("huis-12345") is an ID, not an address.
        guard !streetWords.isEmpty, !streetWords.allSatisfy({ propertyTypePrefixes.contains($0) }) else { return nil }

        return ParsedListingAddress(
            street: titleCased(streetWords),
            number: String(match.number),
            suffix: match.suffix.map(String.init),
            city: nil
        )
    }

    private static func city(before index: Int, in segments: [String]) -> String? {
        for candidate in segments[..<index].reversed() {
            if nonCitySegments.contains(candidate) { continue }
            guard candidate.wholeMatch(of: /[\p{L}]+(?:-[\p{L}]+)*/) != nil else { continue }
            return titleCased(candidate.split(separator: "-").map(String.init))
        }
        return nil
    }

    private static func titleCased(_ words: [String]) -> String {
        words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}
