import CoreLocation
import SwiftUI
import Testing
@testable import Stoep

/// The Find → Property → Layer focus transition table (design spec §5.1), driven by the bundled sample reports.
@MainActor
struct ExploreModeTests {
    static let bloemgracht = AddressCandidate(bagId: "0363010000990001", label: "Bloemgracht 72, 1015TL Amsterdam", lat: 52.37375, lon: 4.88095)
    static var coordinate: CLLocationCoordinate2D { .init(latitude: bloemgracht.lat, longitude: bloemgracht.lon) }

    private func makeModel() -> ExploreModel {
        ExploreModel(api: SampleStoepAPI())
    }

    /// A model showing the loaded Bloemgracht report in Property.
    private func propertyModel() async throws -> ExploreModel {
        let model = makeModel()
        model.select(Self.bloemgracht)
        try await waitForReport(model)
        return model
    }

    private func waitForReport(_ model: ExploreModel) async throws {
        for _ in 0..<100 where model.currentReport == nil {
            try await Task.sleep(for: .milliseconds(30))
        }
        try #require(model.currentReport != nil)
    }

    @Test func startsOnFindOverTheCity() {
        let model = makeModel()
        #expect(model.mode == .find)
        #expect(model.map.camera == ExploreModel.cityOverview)
    }

    @Test func selectingASuggestionFliesToTheBuildingAtPeek() {
        let model = makeModel()
        model.select(Self.bloemgracht)
        #expect(model.mode == .property)
        #expect(model.detent == .peek)
        #expect(model.map.camera == .building(Self.coordinate))
        #expect(model.map.camera.pitch == 60)
        #expect(model.map.cameraTransition == .fly)
    }

    @Test func openingARecentOrSavedHomeFliesToTheBuilding() async throws {
        let model = makeModel()
        model.openReport(bagId: Self.bloemgracht.bagId, coordinate: Self.coordinate)
        #expect(model.mode == .property)
        #expect(model.detent == .peek)
        #expect(model.map.camera == .building(Self.coordinate))
        try await waitForReport(model)
        #expect(model.currentReport?.address.bagId == Self.bloemgracht.bagId)
    }

    @Test func pastedLinkGoesToProperty() {
        let model = makeModel()
        model.openPasted("Look: https://www.example.nl/detail/koop/amsterdam/appartement-bloemgracht-72/43123456/")
        #expect(model.mode == .property)
        #expect(model.sheet == .resolving || model.sheet == nil)
    }

    @Test func deepLinkSkipsFind() async throws {
        let app = AppModel(api: SampleStoepAPI())
        app.selectedTab = .saved
        app.handle(AppLink.report(bagId: Self.bloemgracht.bagId).url)
        #expect(app.selectedTab == .explore)
        #expect(app.explore.mode == .property)
        try await waitForReport(app.explore)
        #expect(app.explore.map.camera == .building(Self.coordinate))
    }

    @Test func layerTileOpensLayerFocusWithACloseCamera() async throws {
        let model = try await propertyModel()
        model.openLayer(.sunlight)
        #expect(model.mode == .layerFocus(.sunlight))
        #expect(model.map.focusedLayer == .sunlight)
        #expect(model.map.camera == MapCamera(center: Self.coordinate, zoom: 17, pitch: 60, bearing: 20))
    }

    @Test func carouselSwitchesLayerAndKeepsTheCamera() async throws {
        let model = try await propertyModel()
        model.openLayer(.sunlight)
        let camera = model.map.camera
        let revision = model.map.cameraRevision
        model.openLayer(.noise)
        #expect(model.mode == .layerFocus(.noise))
        #expect(model.map.focusedLayer == .noise)
        #expect(!model.map.activeLayers.contains(.sunlight))
        #expect(model.map.camera == camera)
        #expect(model.map.cameraRevision == revision)
    }

    @Test func closingLayerFocusRestoresThePreviousDetent() async throws {
        let model = try await propertyModel()
        model.detent = .medium
        model.openLayer(.noise)
        model.detent = .peek
        model.closeLayerFocus()
        #expect(model.mode == .property)
        #expect(model.detent == .medium)
        #expect(model.map.focusedLayer == nil)
        #expect(model.map.activeLayers.isEmpty)
        #expect(model.map.camera == .building(Self.coordinate))
    }

    @Test func clearingTheAddressReturnsToFind() async throws {
        let model = try await propertyModel()
        model.clearProperty()
        #expect(model.mode == .find)
        #expect(model.sheet == nil)
        #expect(model.map.highlightedBuilding == nil)
        #expect(model.map.camera == ExploreModel.cityOverview)
    }

    @Test func carouselOrderIsCyclic() {
        #expect(LayerCarousel.layer(offsetBy: 1, from: .nearby) == .flood)
        #expect(LayerCarousel.layer(offsetBy: -1, from: .flood) == .nearby)
        #expect(LayerCarousel.layer(offsetBy: -2, from: .sunlight) == .flood)
    }

    @Test func carouselSlidesTheShortWayRound() {
        #expect(LayerCarousel.shortestStep(from: .nearby, to: .flood) == 1)
        #expect(LayerCarousel.shortestStep(from: .flood, to: .nearby) == -1)
        #expect(LayerCarousel.shortestStep(from: .flood, to: .sunlight) == 2)
        #expect(LayerCarousel.shortestStep(from: .noise, to: .nearby) == -2)
        #expect(LayerCarousel.shortestStep(from: .sunlight, to: .sunlight) == 0)
    }
}

extension ExploreModeTests {
    @Test func nearbyCameraFitsTheFarthestPlace() {
        let home = CLLocationCoordinate2D(latitude: 52.3767, longitude: 4.8866)
        let close = ExploreModel.nearbyCamera(around: home, places: [.init(latitude: 52.3780, longitude: 4.8870)])
        let far = ExploreModel.nearbyCamera(around: home, places: [.init(latitude: 52.3790, longitude: 4.9000)])
        #expect(far.zoom < close.zoom)
        #expect(far.center.latitude == home.latitude)
        #expect((11...16.5).contains(far.zoom) && (11...16.5).contains(close.zoom))
    }
}
