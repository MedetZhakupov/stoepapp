import Foundation

/// The app's only data dependency: the Stoep backend (`/v1/resolve`, `/v1/suggest`, `/v1/report`).
protocol StoepAPI: Sendable {
    func resolve(listingURL: URL) async throws -> [AddressCandidate]
    func resolve(query: String) async throws -> [AddressCandidate]
    func suggest(_ partial: String) async throws -> [AddressCandidate]
    /// `passProof` is `PassStore.passProof`; the backend leaves `pass` out of the report without a verified one.
    func report(bagId: String, sourceURL: URL?, passProof: String?) async throws -> Report
}

nonisolated enum StoepAPIError: Error, Equatable {
    case badStatus(Int)
    case notFound
    case offline
}

enum APIEnvironment {
    /// The Stoep backend when `StoepAPIBaseURL` is set (Config/Base.xcconfig). Otherwise search goes straight to
    /// PDOK and reports come from sample data, or a basic report for addresses without one.
    static func makeClient(bundle: Bundle = .main) -> any StoepAPI {
        if let value = bundle.object(forInfoDictionaryKey: "StoepAPIBaseURL") as? String,
           !value.isEmpty, let baseURL = URL(string: value) {
            return StoepAPIClient(baseURL: baseURL)
        }
        return OpenDataStoepAPI()
    }

    static var usesSampleData: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "StoepAPIBaseURL") as? String ?? "").isEmpty
    }
}
