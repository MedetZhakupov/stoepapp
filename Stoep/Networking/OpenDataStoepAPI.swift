import Foundation

/// Stands in for the Stoep backend until it exists: address search and link resolving go straight to
/// PDOK Locatieserver; reports come from the bundled samples, or a basic report built from the PDOK address.
nonisolated struct OpenDataStoepAPI: StoepAPI {
    var pdok = PDOKLocatieserver()
    var samples: [Report] = SampleStoepAPI.loadReports()

    func resolve(listingURL: URL) async throws -> [AddressCandidate] {
        guard let parsed = ListingURLParser.parse(listingURL) else { return [] }
        let docs = try await pdok.search(parsed.query)
        return Self.matches(docs, number: Int(parsed.number), suffix: parsed.suffix, city: parsed.city)
    }

    func resolve(query: String) async throws -> [AddressCandidate] {
        let docs = try await pdok.search(query)
        return Self.matches(docs, number: Self.houseNumber(in: query), suffix: nil, city: nil)
    }

    func suggest(_ partial: String) async throws -> [AddressCandidate] {
        try await pdok.suggest(partial).compactMap(\.candidate)
    }

    func report(bagId: String, sourceURL: URL?) async throws -> Report {
        if var sample = samples.first(where: { $0.address.bagId == bagId }) {
            sample.sourceUrl = sourceURL ?? sample.sourceUrl
            return sample
        }
        guard let doc = try await pdok.address(bagId: bagId), let address = doc.address else {
            throw StoepAPIError.notFound
        }
        // A real address that is also one of the sample homes gets the full sample report.
        if var sample = samples.first(where: { Self.sameHome($0.address, address) }) {
            sample.address = address
            sample.sourceUrl = sourceURL
            return sample
        }
        return Self.basicReport(for: address, doc: doc, sourceURL: sourceURL)
    }

    // MARK: - Matching

    /// Keeps results with the searched house number (and suffix/city when known), since PDOK's
    /// full-text search also returns near misses. Falls back to the top results if nothing matches exactly.
    static func matches(_ docs: [PDOKLocatieserver.Document], number: Int?, suffix: String?, city: String?) -> [AddressCandidate] {
        var filtered = docs
        if let number { filtered = filtered.filter { $0.huisnummer == number } }
        if let city {
            let sameCity = filtered.filter { $0.woonplaatsnaam?.caseInsensitiveCompare(city) == .orderedSame }
            if !sameCity.isEmpty { filtered = sameCity }
        }
        if let suffix {
            let sameSuffix = filtered.filter { normalized($0.suffix) == normalized(suffix) }
            if !sameSuffix.isEmpty { filtered = sameSuffix }
        }
        let candidates = (filtered.isEmpty && number == nil ? docs : filtered).compactMap(\.candidate)
        return Array(candidates.prefix(5))
    }

    /// First house number in free text, skipping the digits of a postcode ("1015 CJ" / "1015CJ").
    static func houseNumber(in text: String) -> Int? {
        for match in text.matches(of: /(?:^|\D)(\d{1,5})(?!\d)(?!\s?[A-Za-z]{2}\b)/) {
            if let number = Int(match.output.1) { return number }
        }
        return nil
    }

    private static func normalized(_ suffix: String?) -> String {
        (suffix ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func sameHome(_ a: Address, _ b: Address) -> Bool {
        a.street.caseInsensitiveCompare(b.street) == .orderedSame && a.number == b.number
            && normalized(a.suffix) == normalized(b.suffix) && a.city.caseInsensitiveCompare(b.city) == .orderedSame
    }

    static func basicReport(for address: Address, doc: PDOKLocatieserver.Document, sourceURL: URL?) -> Report {
        let neighbourhood = doc.buurtcode.map {
            Report.Neighbourhood(code: $0, name: doc.buurtnaam ?? "", households: nil, familiesPct: nil,
                                 ownerOccupiedPct: nil, avgIncomeEur: nil, liveability: nil)
        }
        return Report(
            id: "basic_\(address.bagId)",
            generatedAt: .now,
            address: address,
            sourceUrl: sourceURL,
            building: nil, energy: nil, value: nil,
            neighbourhood: neighbourhood,
            risks: nil,
            nearby: [],
            expat: nil,
            sources: [
                .init(section: "neighbourhood", name: "PDOK Locatieserver", asOf: .now),
            ]
        )
    }
}
