import MapKit
import SwiftUI

/// Fallback provider used when no Mapbox token is configured. Data-layer tilesets are Mapbox-only.
struct MapKitMapView: View {
    @Bindable var state: MapState
    @State private var position: MapCameraPosition
    /// Where the map is now, including after the user panned; zoom steps start from here.
    @State private var visibleCamera: MapKit.MapCamera?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: MapState) {
        self.state = state
        _position = State(initialValue: .camera(Self.camera(for: state.camera)))
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $position, interactionModes: state.interactive ? .all : []) {
                ForEach(state.areas) { area in
                    MapPolygon(coordinates: area.ring)
                        .foregroundStyle(area.color.opacity(area.opacity))
                }
                if let building = state.highlightedBuilding {
                    MapCircle(center: building, radius: 9)
                        .foregroundStyle(state.selectedBuildingColor.opacity(0.6))
                }
                ForEach(state.labels) { label in
                    Annotation(label.title, coordinate: label.coordinate) {
                        MapLabelView(label: label)
                    }
                    .annotationTitles(.hidden)
                }
                ForEach(state.places) { place in
                    Annotation(place.label, coordinate: place.coordinate) {
                        PlaceMarker(place: place)
                    }
                    .annotationTitles(.hidden)
                }
                ForEach(state.pins) { pin in
                    Annotation(pin.label, coordinate: pin.coordinate, anchor: .bottom) {
                        HomePin(kind: pin.kind)
                            .onTapGesture { state.onPinTap?(pin) }
                            .accessibilityAddTraits(.isButton)
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(
                elevation: state.is3D ? .realistic : .flat,
                // "Around you" draws its own markers instead of the map's points of interest.
                pointsOfInterest: .excludingAll
            ))
            .mapControls { }
            .safeAreaPadding(.bottom, state.bottomInset)
            .onTapGesture { point in
                if let coordinate = proxy.convert(point, from: .local) {
                    state.onTap?(coordinate)
                }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 4).onChanged { _ in state.onUserGesture?() })
            .simultaneousGesture(MagnifyGesture().onChanged { _ in state.onUserGesture?() })
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: state.bottomInset)
            .onMapCameraChange { context in visibleCamera = context.camera }
            .onChange(of: state.zoomRevision) {
                guard var camera = visibleCamera else { return }
                camera.distance /= pow(2, state.zoomDelta)
                if reduceMotion {
                    position = .camera(camera)
                } else {
                    withAnimation(.smooth(duration: 0.3)) { position = .camera(camera) }
                }
            }
            .onChange(of: state.cameraRevision) {
                let target = MapCameraPosition.camera(Self.camera(for: state.camera))
                if state.cameraTransition == .fly && !reduceMotion {
                    withAnimation(.smooth(duration: 1.4)) { position = target }
                } else {
                    position = target
                }
            }
        }
    }

    /// Converts a Mapbox-style zoom level into a MapKit camera distance.
    private static func camera(for camera: MapCamera) -> MapKit.MapCamera {
        let distance = 40_000_000 / pow(2, camera.zoom) * cos(camera.center.latitude * .pi / 180) * 2.2
        return MapKit.MapCamera(centerCoordinate: camera.center, distance: distance, heading: camera.bearing, pitch: camera.pitch)
    }
}
