import MapboxMaps
import UIKit

/// Mapbox rendering of a `SunPathGeometry`: a directional "sun" light that casts shadows from 3D buildings and trees,
/// a ground ring, and the sun path drawn as elevated lines whose height follows the sun.
struct SunStudyContent: MapStyleContent {
    let geometry: SunPathGeometry

    private static let sunColor = UIColor.systemOrange
    private static let sunDisc = UIColor(named: "Sun") ?? .systemYellow

    var body: some MapStyleContent {
        let sun = geometry.sun
        let isUp = sun.isAboveHorizon

        AmbientLight(id: "sun-ambient")
            .intensity(isUp ? 0.45 : 0.2)
        DirectionalLight(id: "sun-light")
            // Polar angle runs from 0° (overhead) to 90° (horizon); a low sun gives long shadows.
            .direction(azimuthal: sun.azimuthDegrees, polar: min(max(90 - sun.elevationDegrees, 0), 89))
            .intensity(isUp ? 0.75 : 0.05)
            .castShadows(isUp)
            .shadowIntensity(0.9)

        // Sunny side: a wide ground arc on the side the sun shines from at noon.
        GeoJSONSource(id: "sun-side")
            .data(.geometry(.lineString(LineString(geometry.sunnySide))))
        LineLayer(id: "sun-side", source: "sun-side")
            .lineColor(Self.sunColor.withAlphaComponent(0.55))
            .lineWidth(24)
            .lineCap(.butt)
            .lineEmissiveStrength(1)

        GeoJSONSource(id: "sun-ring")
            .data(.geometry(.multiLineString(MultiLineString([geometry.ring] + geometry.ticks))))
        LineLayer(id: "sun-ring", source: "sun-ring")
            .lineColor(.white)
            .lineWidth(2.5)
            .lineEmissiveStrength(1)

        if geometry.arc.count > 1 {
            elevatedLine(id: "sun-arc", points: geometry.arc, color: Self.sunColor, width: 4)
        }

        if let sunPoint = geometry.sunPoint {
            // Ray from the building up to the sun.
            elevatedLine(id: "sun-ray", points: [.init(coordinate: centerCoordinate, height: 0), sunPoint],
                         color: Self.sunColor.withAlphaComponent(0.8), width: 2)
            // The sun itself: a tiny segment with a wide round cap reads as a dot at the right height.
            elevatedLine(id: "sun-disc", points: [sunPoint, nudged(sunPoint)], color: Self.sunDisc, width: 20)
        }
    }

    private var centerCoordinate: CLLocationCoordinate2D {
        let lats = geometry.ring.map(\.latitude), lons = geometry.ring.map(\.longitude)
        return CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2)
    }

    private func nudged(_ point: SunPathGeometry.Point3D) -> SunPathGeometry.Point3D {
        .init(coordinate: SunPathGeometry.offset(point.coordinate, meters: 0.3, azimuth: 90), height: point.height)
    }

    /// A line whose height above the ground follows `points`, via `line-z-offset` interpolated on `line-progress`.
    @MapStyleContentBuilder
    private func elevatedLine(id: String, points: [SunPathGeometry.Point3D], color: UIColor, width: Double) -> some MapStyleContent {
        lineSource(id: id, points: points)
        LineLayer(id: id, source: id)
            .lineColor(color)
            .lineWidth(width)
            .lineCap(.round)
            .lineElevationReference(.sea)
            .lineZOffset(Self.heightExpression(for: points))
            .lineEmissiveStrength(1)
    }

    private func lineSource(id: String, points: [SunPathGeometry.Point3D]) -> GeoJSONSource {
        var source = GeoJSONSource(id: id).data(.geometry(.lineString(LineString(points.map(\.coordinate)))))
        source.lineMetrics = true
        return source
    }

    private static func heightExpression(for points: [SunPathGeometry.Point3D]) -> Exp {
        let stops = SunPathGeometry.heightStops(along: points)
        return Exp(.interpolate) {
            Exp(.linear)
            Exp(.lineProgress)
            for stop in stops {
                stop.progress
                stop.height
            }
        }
    }
}
