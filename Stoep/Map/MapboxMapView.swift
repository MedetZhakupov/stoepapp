import MapboxMaps
import SwiftUI

struct MapboxMapView: View {
    @Bindable var state: MapState
    @State private var viewport: Viewport
    @State private var selectedBuilding: StandardBuildingsFeature?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: MapState) {
        self.state = state
        _viewport = State(initialValue: Self.viewport(for: state.camera, bottomInset: state.bottomInset))
    }

    var body: some View {
        MapReader { proxy in
            Map(viewport: $viewport) {
                TapInteraction { context in
                    state.onTap?(context.coordinate)
                    return false
                }

                ForEvery(state.areas) { area in
                    PolygonAnnotation(polygon: Polygon([area.ring + [area.ring[0]]]))
                        .fillColor(StyleColor(UIColor(area.color)))
                        .fillOpacity(area.opacity)
                }

                ForEvery(state.pins) { pin in
                    MapViewAnnotation(coordinate: pin.coordinate) {
                        HomePin(isSelected: pin.isSelected, kind: pin.kind)
                            .onTapGesture { state.onPinTap?(pin) }
                            .accessibilityLabel(Text(pin.label))
                            .accessibilityAddTraits(.isButton)
                    }
                    .allowOverlap(true)
                }

                ForEvery(state.labels) { label in
                    MapViewAnnotation(coordinate: label.coordinate) {
                        MapLabelView(label: label)
                    }
                    .allowOverlap(true)
                }

                ForEvery(Array(state.activeLayers), id: \.self) { layer in
                    if layer == .noise, let tiles = MapLayerCatalog.noiseTiles[state.noiseTimeOfDay] {
                        let sourceId = "src-noise-\(state.noiseTimeOfDay.rawValue)"
                        let noiseSource: RasterSource = {
                            var source = RasterSource(id: sourceId).tiles(tiles)
                            source.tileSize = 256
                            return source
                        }()
                        noiseSource
                        RasterLayer(id: "lyr-\(sourceId)", source: sourceId)
                            .rasterOpacity(0.7)
                    } else if let tileset = MapLayerCatalog.tilesets[layer] {
                        RasterSource(id: "src-\(layer.rawValue)").url(tileset)
                        RasterLayer(id: "lyr-\(layer.rawValue)", source: "src-\(layer.rawValue)")
                            .rasterOpacity(0.6)
                    }
                }

                if let selectedBuilding {
                    FeatureState(selectedBuilding, .init(select: true))
                }

                if let study = state.sunStudy {
                    SunStudyContent(geometry: SunPathGeometry(study: study))
                }
            }
            .mapStyle(mapStyle)
            .gestureHandlers(MapGestureHandlers(onBegin: { _ in state.onUserGesture?() }))
            .gestureOptions(state.interactive ? GestureOptions() : .disabled)
            // Stoep has its own Recenter control; the compass would sit under the glass controls.
            .ornamentOptions(OrnamentOptions(scaleBar: ScaleBarViewOptions(visibility: .hidden), compass: CompassViewOptions(visibility: .hidden)))
            .ignoresSafeArea()
            .onChange(of: state.cameraRevision) {
                applyCamera()
            }
            .onChange(of: state.bottomInset) {
                // Re-frame the current target when the sheet changes height.
                let target = Self.viewport(for: state.camera, bottomInset: state.bottomInset)
                withViewportAnimation(.easeOut(duration: reduceMotion ? 0 : 0.35)) { viewport = target }
            }
            .onChange(of: state.zoomRevision) {
                guard let map = proxy.map else { return }
                let current = map.cameraState
                let target = Viewport.camera(center: current.center, zoom: current.zoom + state.zoomDelta,
                                             bearing: current.bearing, pitch: current.pitch)
                withViewportAnimation(.easeOut(duration: reduceMotion ? 0 : 0.3)) { viewport = target }
            }
            .onChange(of: state.highlightedBuilding?.latitude) {
                highlightBuilding(proxy: proxy)
            }
        }
    }

    /// Mapbox Standard: day in light mode; in dark mode the night preset with a night-blue palette,
    /// where the selected building glows like a lit window.
    private var mapStyle: MapStyle {
        let isDark = state.appearance == .dark
        let selected = UIColor(state.selectedBuildingColor).resolvedColor(with: state.appearance.traitCollection)
        return .standard(
            lightPreset: isDark ? .night : .day,
            showPointOfInterestLabels: state.activeLayers.contains(.nearby),
            show3dObjects: state.is3D,
            colorBuildings: isDark ? Self.nightBuildings : nil,
            colorBuildingSelect: StyleColor(selected),
            colorLand: isDark ? Self.nightLand : nil,
            colorWater: isDark ? Self.nightWater : nil
        )
    }

    private static let nightLand = StyleColor(UIColor(red: 0x0F / 255, green: 0x15 / 255, blue: 0x28 / 255, alpha: 1))
    private static let nightWater = StyleColor(UIColor(red: 0x1C / 255, green: 0x2F / 255, blue: 0x5A / 255, alpha: 1))
    private static let nightBuildings = StyleColor(UIColor(red: 0x22 / 255, green: 0x2A / 255, blue: 0x47 / 255, alpha: 1))

    private func applyCamera() {
        let target = Self.viewport(for: state.camera, bottomInset: state.bottomInset)
        if state.cameraTransition == .fly && !reduceMotion {
            withViewportAnimation(.fly(duration: 1.6)) { viewport = target }
        } else {
            viewport = target
        }
    }

    /// Selects the Standard-style building under the highlighted coordinate so it's painted in the accent colour.
    private func highlightBuilding(proxy: MapProxy) {
        guard let coordinate = state.highlightedBuilding else {
            selectedBuilding = nil
            return
        }
        // Wait for the camera flight to land before querying what's rendered under the point.
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.3 : 1.8))
            guard let map = proxy.map else { return }
            let point = map.point(for: coordinate)
            map.queryRenderedFeatures(with: point, featureset: .standardBuildings) { result in
                let building = try? result.get().first
                Task { @MainActor in selectedBuilding = building }
            }
        }
    }

    private static func viewport(for camera: MapCamera, bottomInset: CGFloat) -> Viewport {
        Viewport.camera(center: camera.center, zoom: camera.zoom, bearing: camera.bearing, pitch: camera.pitch)
            .padding(.bottom, bottomInset)
    }
}

private extension GestureOptions {
    static var disabled: GestureOptions {
        var options = GestureOptions()
        options.panEnabled = false
        options.pinchEnabled = false
        options.rotateEnabled = false
        options.pitchEnabled = false
        options.doubleTapToZoomInEnabled = false
        options.doubleTouchToZoomOutEnabled = false
        options.quickZoomEnabled = false
        return options
    }
}
