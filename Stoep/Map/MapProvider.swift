import MapboxMaps
import SwiftUI

/// Renders a `MapState`. Keeps Mapbox swappable for MapLibre or MapKit (see the Mapbox licence risk in the spec).
protocol MapProvider {
    associatedtype Body: View
    @ViewBuilder func makeMap(state: MapState) -> Body
}

/// Tilesets for the data layers. These are the Mapbox custom tilesets built from Leefbaarometer
/// data by the import job; leave an entry out until it's published. Flood has no clean live source
/// (the Klimaateffectatlas depth layer is Esri-licensed, not CC0) so it's read-only from `Report.Risks`.
enum MapLayerCatalog {
    static let tilesets: [MapDataLayer: String] = [:]

    /// RIVM's live, open (CC Public Domain Mark) road-traffic noise tiles from Atlas Leefomgeving.
    /// Fetched directly — no import job needed, unlike `tilesets` above.
    static let noiseTiles: [NoiseTimeOfDay: [String]] = [
        .day: ["https://data.rivm.nl/geo/alo/gwc/service/wmts/rest/rivm_Geluid_lden_wegverkeer_actueel/alo:rivm_20220601_Geluid_lden_wegverkeer_2020/EPSG:900913/EPSG:900913:{z}/{y}/{x}?format=image/png"],
        .night: ["https://data.rivm.nl/geo/alo/gwc/service/wmts/rest/rivm_Geluid_lnight_wegverkeer_actueel/alo:rivm_20220601_Geluid_lnight_wegverkeer_2020/EPSG:900913/EPSG:900913:{z}/{y}/{x}?format=image/png"],
    ]
}

/// The map used throughout the app: Mapbox when an access token is configured, MapKit otherwise
/// (so the app runs out of the box without secrets).
struct StoepMap: View {
    let state: MapState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if MapboxProvider.isConfigured {
                MapboxProvider().makeMap(state: state)
            } else {
                MapKitProvider().makeMap(state: state)
            }
        }
        .onChange(of: colorScheme, initial: true) {
            state.appearance = MapAppearance(colorScheme)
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
