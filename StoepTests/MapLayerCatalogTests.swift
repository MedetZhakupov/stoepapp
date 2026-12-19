import Testing
@testable import Stoep

/// Which overlay each data layer draws: the published liveability tileset, and the open flood and noise tiles.
struct MapLayerCatalogTests {
    @Test func liveabilityTilesetFollowsTheOwnerTheImportJobPublishedUnder() {
        let tilesets = MapLayerCatalog.vectorTilesets(owner: "stoep-owner")
        #expect(tilesets[.liveability] == .init(url: "mapbox://stoep-owner.stoep-liveability", sourceLayer: "liveability"))
    }

    @Test func noOwnerMeansNoTilesetRatherThanABrokenURL() {
        #expect(MapLayerCatalog.vectorTilesets(owner: "").isEmpty)
        // An unresolved build setting is left as the literal placeholder.
        #expect(MapLayerCatalog.vectorTilesets(owner: "$(MAPBOX_TILESET_OWNER)").isEmpty)
    }

    @Test func floodAndNoiseDrawLiveOpenTiles() throws {
        let flood = try #require(MapLayerCatalog.rasterTiles[.flood]?.first)
        #expect(flood.contains("ror3:t1000_maximale_waterdiepte"))
        #expect(flood.contains("{bbox-epsg-3857}"))
        #expect(MapLayerCatalog.noiseTiles[.day] != nil)
        #expect(MapLayerCatalog.noiseTiles[.night] != nil)
    }
}
