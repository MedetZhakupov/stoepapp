import CoreLocation
import MapboxMaps
import Testing
@testable import Stoep

/// The highlighted building is the one whose footprint holds the address, not whatever is drawn at its pixel.
struct BuildingSelectionTests {
    // Keizersgracht 123's pand footprint (BAG), simplified to its bounding box.
    private let footprint = Polygon([[
        LocationCoordinate2D(latitude: 52.37627, longitude: 4.88727),
        LocationCoordinate2D(latitude: 52.37627, longitude: 4.88764),
        LocationCoordinate2D(latitude: 52.37649, longitude: 4.88764),
        LocationCoordinate2D(latitude: 52.37649, longitude: 4.88727),
        LocationCoordinate2D(latitude: 52.37627, longitude: 4.88727),
    ]])

    @Test func addressInsideFootprintMatches() {
        let address = CLLocationCoordinate2D(latitude: 52.37640267, longitude: 4.88736806)
        #expect(MapboxMapView.footprint(.polygon(footprint), contains: address))
        #expect(MapboxMapView.footprint(.multiPolygon(MultiPolygon([footprint])), contains: address))
    }

    @Test func neighbourAddressDoesNotMatch() {
        // Keizersgracht 130C, across the canal.
        let neighbour = CLLocationCoordinate2D(latitude: 52.37668716, longitude: 4.88663056)
        #expect(!MapboxMapView.footprint(.polygon(footprint), contains: neighbour))
        #expect(!MapboxMapView.footprint(.point(Point(neighbour)), contains: neighbour))
    }
}
