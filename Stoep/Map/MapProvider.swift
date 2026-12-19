import MapboxMaps
import SwiftUI

/// Renders a `MapState`. Keeps Mapbox swappable for MapLibre or MapKit (see the Mapbox licence risk in the spec).
protocol MapProvider {
    associatedtype Body: View
    @ViewBuilder func makeMap(state: MapState) -> Body
}

/// Where each data layer's map overlay comes from.
///
/// - Liveability: a Mapbox vector tileset of the Leefbaarometer buurt scores, published by the backend import job
///   (`./gradlew importTilesets`, see backend/README.md). Its owner account is `MBXTilesetOwner` in Info.plist
///   (`MAPBOX_TILESET_OWNER` in Secrets.xcconfig); while that is empty the layer has no overlay, only the label.
/// - Flood: live Rijkswaterstaat ROR flood-depth tiles (Public Domain Mark). The Klimaateffectatlas depth layer is
///   not used: its Esri web services carry their own terms of use (see docs/decisions.md).
/// - Noise: live RIVM tiles, below.
enum MapLayerCatalog {
    /// A Mapbox vector tileset and the layer inside it that holds the data.
    struct VectorTileset: Equatable {
        var url: String
        var sourceLayer: String
    }

    static var tilesetOwner: String {
        (Bundle.main.object(forInfoDictionaryKey: "MBXTilesetOwner") as? String ?? "").trimmingCharacters(in: .whitespaces)
    }

    static var vectorTilesets: [MapDataLayer: VectorTileset] {
        vectorTilesets(owner: tilesetOwner)
    }

    static func vectorTilesets(owner: String) -> [MapDataLayer: VectorTileset] {
        guard !owner.isEmpty, !owner.hasPrefix("$(") else { return [:] }
        return [.liveability: VectorTileset(url: "mapbox://\(owner).stoep-liveability", sourceLayer: "liveability")]
    }

    /// Open flood-depth map, maximum water depth in the 1-in-1,000-years scenario ("kleine kans", the scenario the
    /// report's flood depth uses). WMS asked for 256 px web-mercator tiles.
    static let rasterTiles: [MapDataLayer: [String]] = [
        .flood: ["https://ldo-geoserver.lizard.net/geoserver/ror3/wms?service=WMS&version=1.1.1&request=GetMap&layers=ror3:t1000_maximale_waterdiepte&styles=&format=image/png&transparent=true&srs=EPSG:3857&width=256&height=256&bbox={bbox-epsg-3857}"],
    ]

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
