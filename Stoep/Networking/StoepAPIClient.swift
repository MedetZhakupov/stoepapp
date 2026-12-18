import Foundation
import OSLog

nonisolated struct StoepAPIClient: StoepAPI {
    let baseURL: URL
    var session: URLSession = .shared

    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "api")

    private struct CandidatesResponse: Decodable {
        var candidates: [AddressCandidate]
    }

    func resolve(listingURL: URL) async throws -> [AddressCandidate] {
        try await get("v1/resolve", query: ["url": listingURL.absoluteString], as: CandidatesResponse.self).candidates
    }

    func resolve(query: String) async throws -> [AddressCandidate] {
        try await get("v1/resolve", query: ["q": query], as: CandidatesResponse.self).candidates
    }

    func suggest(_ partial: String) async throws -> [AddressCandidate] {
        try await get("v1/suggest", query: ["q": partial], as: CandidatesResponse.self).candidates
    }

    func report(bagId: String, sourceURL: URL?, passProof: String?) async throws -> Report {
        var query: [String: String] = [:]
        if let sourceURL { query["sourceUrl"] = sourceURL.absoluteString }
        return try await get("v1/report/\(bagId)", query: query, as: Report.self, headers: passProof.map { ["X-Stoep-Pass": $0] } ?? [:])
    }

    private func get<T: Decodable>(_ path: String, query: [String: String], as type: T.Type, headers: [String: String] = [:]) async throws -> T {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        var request = URLRequest(url: components.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Locale.current.language.languageCode?.identifier ?? "en", forHTTPHeaderField: "Accept-Language")

        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }

        let started = ContinuousClock.now
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw StoepAPIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Self.log.info("GET \(path, privacy: .public) \(status) in \(ContinuousClock.now - started, privacy: .public)")

        switch status {
        case 200..<300: return try JSONDecoder.stoep.decode(T.self, from: data)
        case 404: throw StoepAPIError.notFound
        default: throw StoepAPIError.badStatus(status)
        }
    }
}
