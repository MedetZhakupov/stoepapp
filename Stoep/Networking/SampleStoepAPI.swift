import Foundation

/// Serves the bundled `SampleReports.json` so the app runs without a backend.
nonisolated struct SampleStoepAPI: StoepAPI {
    private let reports: [Report]

    init(bundle: Bundle = .main) {
        reports = Self.loadReports(bundle: bundle)
    }

    static func loadReports(bundle: Bundle = .main) -> [Report] {
        guard let url = bundle.url(forResource: "SampleReports", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder.stoep.decode([Report].self, from: data)) ?? []
    }

    func resolve(listingURL: URL) async throws -> [AddressCandidate] {
        guard let parsed = ListingURLParser.parse(listingURL) else { return [] }
        return try await resolve(query: parsed.query)
    }

    func resolve(query: String) async throws -> [AddressCandidate] {
        try await Task.sleep(for: .milliseconds(300))
        return matches(query)
    }

    func suggest(_ partial: String) async throws -> [AddressCandidate] {
        matches(partial)
    }

    func report(bagId: String, sourceURL: URL?, passProof: String?) async throws -> Report {
        try await Task.sleep(for: .milliseconds(700))
        guard var report = reports.first(where: { $0.address.bagId == bagId }) else { throw StoepAPIError.notFound }
        report.sourceUrl = sourceURL ?? report.sourceUrl
        return report
    }

    private func matches(_ text: String) -> [AddressCandidate] {
        let tokens = text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
        guard !tokens.isEmpty else { return [] }
        return reports
            .filter { report in
                let haystack = "\(report.address.line1) \(report.address.postcode ?? "") \(report.address.city)".lowercased()
                return tokens.allSatisfy { haystack.contains($0) }
            }
            .prefix(5)
            .map { AddressCandidate(bagId: $0.address.bagId, label: "\($0.address.line1), \($0.address.city)", lat: $0.address.lat, lon: $0.address.lon) }
    }
}
