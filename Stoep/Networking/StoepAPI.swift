import Foundation

/// The app's only data dependency: the Stoep backend (`/v1/resolve`, `/v1/suggest`, `/v1/report`).
protocol StoepAPI: Sendable {
    func resolve(listingURL: URL) async throws -> [AddressCandidate]
    func resolve(query: String) async throws -> [AddressCandidate]
    func suggest(_ partial: String) async throws -> [AddressCandidate]
    func report(bagId: String, sourceURL: URL?) async throws -> Report
}

nonisolated enum StoepAPIError: Error, Equatable {
    case badStatus(Int)
    case notFound
    case offline
}

enum APIEnvironment {
    /// Live client when `StoepAPIBaseURL` is set (Config/Base.xcconfig), otherwise bundled sample data.
    static func makeClient(bundle: Bundle = .main) -> any StoepAPI {
        if let value = bundle.object(forInfoDictionaryKey: "StoepAPIBaseURL") as? String,
           !value.isEmpty, let baseURL = URL(string: value) {
            return StoepAPIClient(baseURL: baseURL)
        }
        return SampleStoepAPI()
    }

    static var usesSampleData: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "StoepAPIBaseURL") as? String ?? "").isEmpty
    }
}
