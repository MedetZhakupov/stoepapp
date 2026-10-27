import CoreLocation
import SwiftUI

nonisolated struct MapCamera: Equatable, Sendable {
    var center: CLLocationCoordinate2D
    var zoom: Double
    var pitch: Double = 0
    var bearing: Double = 0

    static let amsterdam = MapCamera(center: .init(latitude: 52.3676, longitude: 4.8941), zoom: 13, pitch: 45)

    /// Close-up on a single building, slightly pitched so it reads as 3D.
    static func building(_ coordinate: CLLocationCoordinate2D, bearing: Double = 20) -> MapCamera {
        MapCamera(center: coordinate, zoom: 17.2, pitch: 60, bearing: bearing)
    }

    static func == (lhs: MapCamera, rhs: MapCamera) -> Bool {
        lhs.center.latitude == rhs.center.latitude && lhs.center.longitude == rhs.center.longitude
            && lhs.zoom == rhs.zoom && lhs.pitch == rhs.pitch && lhs.bearing == rhs.bearing
    }
}

enum CameraTransition: Equatable {
    /// Animated flight. Providers downgrade this to `.jump` when Reduce Motion is on.
    case fly
    case jump
}

struct MapPin: Identifiable, Equatable {
    enum Kind: Equatable {
        /// A home: the selected address or a saved one.
        case home
        /// A permit or plan nearby (upcoming works), in the brick accent.
        case works
    }

    var id: String
    var coordinate: CLLocationCoordinate2D
    var label: String
    var kind: Kind = .home

    static func == (lhs: MapPin, rhs: MapPin) -> Bool {
        lhs.id == rhs.id && lhs.label == rhs.label && lhs.kind == rhs.kind
            && lhs.coordinate.latitude == rhs.coordinate.latitude && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// A place from "Around you" (a stop, station, shop or park), drawn as a small marker while that layer is open.
struct MapPlace: Identifiable, Equatable {
    var id: String
    var coordinate: CLLocationCoordinate2D
    var systemImage: String
    var label: String
    /// The home itself, so the places have a point of reference at the wider zoom.
    var isHome = false

    static func == (lhs: MapPlace, rhs: MapPlace) -> Bool {
        lhs.id == rhs.id && lhs.coordinate.latitude == rhs.coordinate.latitude && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// A name-and-value label drawn over the map, e.g. a neighbourhood and its score.
struct MapLabel: Identifiable, Equatable {
    var id: String
    var coordinate: CLLocationCoordinate2D
    var title: String
    var value: String

    static func == (lhs: MapLabel, rhs: MapLabel) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.value == rhs.value
            && lhs.coordinate.latitude == rhs.coordinate.latitude && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// A filled area, e.g. a neighbourhood shaded by liveability score.
struct MapArea: Identifiable {
    var id: String
    var ring: [CLLocationCoordinate2D]
    var color: Color
    var opacity: Double = 0.45
}

enum MapDataLayer: String, CaseIterable, Identifiable {
    case liveability, flood, noise, sunlight, nearby

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .liveability: "Liveability"
        case .flood: "Flood risk"
        case .noise: "Noise"
        case .sunlight: "Sunlight"
        case .nearby: "Nearby places"
        }
    }

    var systemImage: String {
        switch self {
        case .liveability: "heart.text.square"
        case .flood: "water.waves"
        case .noise: "speaker.wave.3"
        case .sunlight: "sun.max"
        case .nearby: "mappin.and.ellipse"
        }
    }
}

/// Light or dark map, following the system appearance. Dark is the night-blue city.
enum MapAppearance: Equatable {
    case light, dark

    init(_ colorScheme: ColorScheme) {
        self = colorScheme == .dark ? .dark : .light
    }

    var traitCollection: UITraitCollection {
        UITraitCollection(userInterfaceStyle: self == .dark ? .dark : .light)
    }
}

/// Which time-of-day variant of the noise overlay (and its RIVM tile source) is shown.
enum NoiseTimeOfDay: String, CaseIterable, Identifiable {
    case day, night

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .day: "All day"
        case .night: "Night"
        }
    }
}

/// Provider-agnostic description of what the map shows.
///
/// Screens talk only to `MapState`; a `MapProvider` renders it. Gesture callbacks report plain coordinates,
/// so hit-testing (e.g. "which neighbourhood was tapped") stays in app code and works with any provider.
@Observable
final class MapState {
    private(set) var camera: MapCamera
    private(set) var cameraTransition: CameraTransition = .jump
    /// Bumped on every `move`, so providers re-apply the camera even when the target is unchanged (recenter).
    private(set) var cameraRevision = 0

    var pins: [MapPin] = []
    /// "Around you" markers; only while the nearby layer is focused.
    var places: [MapPlace] = []
    var areas: [MapArea] = []
    var labels: [MapLabel] = []
    var activeLayers: Set<MapDataLayer> = []
    /// The layer shown full screen in layer focus, if any.
    private(set) var focusedLayer: MapDataLayer?
    var noiseTimeOfDay: NoiseTimeOfDay = .day
    /// Sun position, shadows and sun path for one moment. Mapbox only; MapKit ignores it.
    var sunStudy: SunStudy?
    var is3D = true
    /// Points at the bottom covered by UI (e.g. the report sheet). The camera centres in the area above it.
    var bottomInset: CGFloat = 0
    /// Building drawn in `selectedBuildingColor`.
    var highlightedBuilding: CLLocationCoordinate2D?
    var selectedBuildingColor: Color = .stoepAccent
    /// Set by `StoepMap` from the colour scheme; providers style the base map from it.
    var appearance: MapAppearance = .light
    var interactive = true

    @ObservationIgnored var onTap: ((CLLocationCoordinate2D) -> Void)?
    @ObservationIgnored var onPinTap: ((MapPin) -> Void)?
    /// Called when the user starts a pan, pinch or rotate.
    @ObservationIgnored var onUserGesture: (() -> Void)?

    init(camera: MapCamera = .amsterdam) {
        self.camera = camera
    }

    func move(to camera: MapCamera, transition: CameraTransition = .fly) {
        var camera = camera
        if !is3D { camera.pitch = 0 }
        self.camera = camera
        cameraTransition = transition
        cameraRevision &+= 1
    }

    /// Zooms in (positive) or out (negative) from wherever the map is now, including after the user panned.
    func zoom(by delta: Double) {
        zoomDelta = delta
        zoomRevision &+= 1
    }

    private(set) var zoomDelta: Double = 0
    /// Bumped on every `zoom(by:)` so providers apply the delta even when it repeats.
    private(set) var zoomRevision = 0

    func setIs3D(_ value: Bool) {
        is3D = value
        var target = camera
        target.pitch = value ? max(camera.pitch, 45) : 0
        move(to: target)
    }

    /// Shows one layer's overlay for layer focus, swapping out any previously focused layer.
    func openExplorer(for layer: MapDataLayer) {
        if let focusedLayer, focusedLayer != layer { activeLayers.remove(focusedLayer) }
        if layer != .sunlight { sunStudy = nil }
        if layer != .liveability { labels = [] }
        if layer != .nearby { places = [] }
        focusedLayer = layer
        activeLayers.insert(layer)
    }

    func closeExplorer() {
        if let focusedLayer { activeLayers.remove(focusedLayer) }
        sunStudy = nil
        labels = []
        places = []
        focusedLayer = nil
    }
}
