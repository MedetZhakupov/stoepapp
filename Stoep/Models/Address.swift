import CoreLocation
import Foundation

nonisolated struct Address: Codable, Hashable, Sendable {
    var bagId: String
    var street: String
    var number: String
    var suffix: String?
    var postcode: String?
    var city: String
    var lat: Double
    var lon: Double
    /// CBS buurt code, e.g. `BU0363AC02`.
    var buurtCode: String? = nil
    /// Buurt name as published by CBS; a place name, never translated.
    var buurtName: String? = nil

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }

    /// "Keizersgracht 123-A". Street and city names come from BAG and are never translated.
    var line1: String {
        guard let suffix, !suffix.isEmpty else { return "\(street) \(number)" }
        return "\(street) \(number)-\(suffix)"
    }

    /// "1015 CJ Amsterdam"
    var line2: String {
        guard let postcode, postcode.count == 6 else { return city }
        return "\(postcode.prefix(4)) \(postcode.suffix(2)) \(city)"
    }
}

/// One result of `/v1/resolve` or `/v1/suggest`.
nonisolated struct AddressCandidate: Codable, Hashable, Identifiable, Sendable {
    var bagId: String
    var label: String
    var lat: Double
    var lon: Double

    var id: String { bagId }
}
