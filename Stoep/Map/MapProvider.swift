import MapboxMaps
import SwiftUI

/// Renders a `MapState`. Keeps Mapbox swappable for MapLibre or MapKit (see the Mapbox licence risk in the spec).
protocol MapProvider {
    associatedtype Body: View
    @ViewBuilder func makeMap(state: MapState) -> Body
}

/// Tilesets for the data layers. These are the Mapbox custom tilesets built from Leefbaarometer,
/// Klimaateffectatlas and RIVM data by the import job; leave an entry `nil` until it's published.
enum MapLayerCatalog {
    static let tilesets: [MapDataLayer: String] = [:]
}

/// The map used throughout the app: Mapbox when an access token is configured, MapKit otherwise
/// (so the app runs out of the box without secrets).
struct StoepMap: View {
    let state: MapState

    var body: some View {
        if MapboxProvider.isConfigured {
            MapboxProvider().makeMap(state: state)
        } else {
            MapKitProvider().makeMap(state: state)
        }
    }
}

struct MapboxProvider: MapProvider {
    static var isConfigured: Bool {
        let token = Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String ?? ""
        return token.hasPrefix("pk.")
    }

    func makeMap(state: MapState) -> some View {
        MapboxMapView(state: state)
    }
}

struct MapKitProvider: MapProvider {
    func makeMap(state: MapState) -> some View {
        MapKitMapView(state: state)
    }
}
