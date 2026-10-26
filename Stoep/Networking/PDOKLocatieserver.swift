import Foundation
import OSLog

/// PDOK Locatieserver: the national address search (BAG-based). Public, free, no API key.
/// https://api.pdok.nl/bzk/locatieserver/search/v3_1
nonisolated struct PDOKLocatieserver: Sendable {
    var baseURL = URL(string: "https://api.pdok.nl/bzk/locatieserver/search/v3_1")!
    var session: URLSession = .shared

    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "pdok")
    private static let fields = [
        "weergavenaam", "adresseerbaarobject_id", "centroide_ll", "straatnaam", "huisnummer", "huisletter",
        "huisnummertoevoeging", "postcode", "woonplaatsnaam", "buurtcode", "buurtnaam",
    ].joined(separator: ",")

    /// One address result. Field names follow PDOK's Dutch schema.
    struct Document: Decodable, Equatable, Sendable {
        var weergavenaam: String
        var adresseerbaarobject_id: String?
        var centroide_ll: String?
        var straatnaam: String?
        var huisnummer: Int?
        var huisletter: String?
        var huisnummertoevoeging: String?
        var postcode: String?
        var woonplaatsnaam: String?
        var buurtcode: String?
        var buurtnaam: String?
    }

    private struct Response: Decodable {
        struct Body: Decodable { var docs: [Document] }
        var response: Body
    }

    /// Typeahead, tuned for partial input.
    func suggest(_ text: String, rows: Int = 8) async throws -> [Document] {
        try await get("suggest", query: [("q", text), ("fq", "type:adres"), ("rows", "\(rows)"), ("fl", Self.fields)])
    }

    /// Full-text search for a complete address.
    func search(_ text: String, rows: Int = 10) async throws -> [Document] {
        try await get("free", query: [("q", text), ("fq", "type:adres"), ("rows", "\(rows)"), ("fl", Self.fields)])
    }

    /// The address for a BAG verblijfsobject ID.
    func address(bagId: String) async throws -> Document? {
        try await get("free", query: [
            ("q", "*:*"), ("fq", "type:adres"), ("fq", "adresseerbaarobject_id:\(bagId)"), ("rows", "1"), ("fl", Self.fields),
        ]).first
    }

    private func get(_ path: String, query: [(String, String)]) async throws -> [Document] {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        let started = ContinuousClock.now
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: components.url!)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw StoepAPIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Self.log.info("PDOK \(path, privacy: .public) \(status) in \(ContinuousClock.now - started, privacy: .public)")
        guard (200..<300).contains(status) else { throw StoepAPIError.badStatus(status) }
        return try JSONDecoder().decode(Response.self, from: data).response.docs
    }
}

nonisolated extension PDOKLocatieserver.Document {
    /// `centroide_ll` is WKT, `POINT(lon lat)`.
    var coordinate: (lat: Double, lon: Double)? {
        guard let point = centroide_ll?.wholeMatch(of: /POINT\((?<lon>[-\d.]+) (?<lat>[-\d.]+)\)/),
              let lon = Double(point.lon), let lat = Double(point.lat) else { return nil }
        return (lat, lon)
    }

    /// House letter and addition as one suffix: "A", "2", "A-2".
    var suffix: String? {
        let parts = [huisletter, huisnummertoevoeging].compactMap { $0?.isEmpty == false ? $0 : nil }
        return parts.isEmpty ? nil : parts.joined(separator: "-")
    }

    var candidate: AddressCandidate? {
        guard let bagId = adresseerbaarobject_id, let coordinate else { return nil }
        return AddressCandidate(bagId: bagId, label: weergavenaam, lat: coordinate.lat, lon: coordinate.lon)
    }

    var address: Address? {
        guard let bagId = adresseerbaarobject_id, let coordinate, let straatnaam, let huisnummer else { return nil }
        return Address(bagId: bagId, street: straatnaam, number: String(huisnummer), suffix: suffix,
                       postcode: postcode, city: woonplaatsnaam ?? "", lat: coordinate.lat, lon: coordinate.lon,
                       buurtCode: buurtcode, buurtName: buurtnaam)
    }
}
