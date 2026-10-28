import MapboxMaps
import UIKit

/// Mapbox rendering of a `SunPathGeometry`: a directional "sun" light that casts shadows from 3D buildings and trees,
/// a ground ring with an hour band, a dashed ground line from sunrise to sunset, and the sun path raised to its real
/// height with a dot at each hour, so the arc reads as standing over the ground line.
struct SunStudyContent: MapStyleContent {
    let geometry: SunPathGeometry

    private static let sunColor = UIColor.systemOrange
    private static let sunDisc = UIColor(named: "Sun") ?? .systemYellow
    private static let bandLow = UIColor(red: 0.97, green: 0.86, blue: 0.62, alpha: 1)
    private static let bandHigh = UIColor(red: 0.95, green: 0.62, blue: 0.16, alpha: 1)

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

        StyleImage(id: "sun-hour", image: Self.dot(diameter: 11, fill: Self.sunColor, rim: 2))
        StyleImage(id: "sun-end", image: Self.dot(diameter: 17, fill: Self.sunColor, rim: 3))
        StyleImage(id: "sun-now", image: Self.dot(diameter: 30, fill: Self.sunDisc, rim: 3, glow: true))

        // The hour band: one segment per daylight hour, deeper orange the higher the sun gets that hour.
        GeoJSONSource(id: "sun-hours")
            .data(.featureCollection(FeatureCollection(features: geometry.sunHours.map { hour in
                var feature = Feature(geometry: .lineString(LineString(hour.segment)))
                feature.properties = ["strength": .number(hour.strength)]
                return feature
            })))
        LineLayer(id: "sun-hours", source: "sun-hours")
            .lineColor(Exp(.interpolate) {
                Exp(.linear)
                Exp(.get) { "strength" }
                0
                Self.bandLow
                1
                Self.bandHigh
            })
            .lineOpacity(0.85)
            .lineWidth(Exp(.interpolate) { Exp(.exponential) { 2 }; Exp(.zoom); 15; 8; 18; 34 })
            .lineCap(.butt)
            .lineEmissiveStrength(1)

        GeoJSONSource(id: "sun-ring")
            .data(.geometry(.multiLineString(MultiLineString([geometry.ring] + geometry.ticks))))
        LineLayer(id: "sun-ring", source: "sun-ring")
            .lineColor(.white)
            .lineWidth(2.5)
            .lineEmissiveStrength(1)

        if let sunrise = geometry.sunrise, let sunset = geometry.sunset {
            // The path's shadow on the ground: the arc stands over this line.
            GeoJSONSource(id: "sun-chord")
                .data(.geometry(.lineString(LineString([sunrise.coordinate, sunset.coordinate]))))
            LineLayer(id: "sun-chord", source: "sun-chord")
                .lineColor(.white)
                .lineOpacity(0.8)
                .lineWidth(1.5)
                .lineDashArray([3, 3])
                .lineEmissiveStrength(1)
        }

        GeoJSONSource(id: "sun-center")
            .data(.geometry(.point(Point(geometry.center))))
        CircleLayer(id: "sun-center", source: "sun-center")
            .circleRadius(7)
            .circleColor(UIColor.white.withAlphaComponent(0.25))
            .circleStrokeColor(.white)
            .circleStrokeWidth(2)
            .circlePitchAlignment(.map)
            .circleEmissiveStrength(1)

        // Thin posts from the ground up to each hour and to the sun, so the path's height reads from any angle.
        stems(id: "sun-hour-stems", geometry.hourMarks, radius: 0.22, opacity: 0.55)
        stems(id: "sun-now-stem", [geometry.sunPoint].compactMap { $0 }, radius: 0.4, opacity: 0.9)

        if geometry.arc.count > 1 {
            elevatedLine(id: "sun-arc", points: geometry.arc, color: Self.sunColor, width: 3.5)
        }
        if let sunPoint = geometry.sunPoint {
            // The sun's ray down to the building.
            elevatedLine(id: "sun-ray", points: [.init(coordinate: geometry.center, height: 0), sunPoint],
                         color: UIColor.white.withAlphaComponent(0.85), width: 2)
        }

        dots(id: "sun-hour", geometry.hourMarks, icon: "sun-hour")
        dots(id: "sun-end", [geometry.sunrise, geometry.sunset].compactMap { $0 }, icon: "sun-end")
        dots(id: "sun-now", [geometry.sunPoint].compactMap { $0 }, icon: "sun-now")
    }

    /// A line whose height above the ground follows `points`, via `line-z-offset` interpolated on `line-progress`.
    @MapStyleContentBuilder
    private func elevatedLine(id: String, points: [SunPathGeometry.Point3D], color: UIColor, width: Double) -> some MapStyleContent {
        let stops = SunPathGeometry.heightStops(along: points)
        Self.lineSource(id: id, points: points)
        LineLayer(id: id, source: id)
            .lineColor(color)
            .lineWidth(width)
            .lineCap(.round)
            .lineJoin(.round)
            .lineElevationReference(.sea)
            .lineZOffset(Exp(.interpolate) {
                Exp(.linear)
                Exp(.lineProgress)
                for stop in stops {
                    stop.progress
                    stop.height
                }
            })
            .lineEmissiveStrength(1)
    }

    @MapStyleContentBuilder
    private func stems(id: String, _ points: [SunPathGeometry.Point3D], radius: Double, opacity: Double) -> some MapStyleContent {
        GeoJSONSource(id: id)
            .data(.featureCollection(FeatureCollection(features: points.map { point in
                var feature = Feature(geometry: .polygon(Polygon([SunPathGeometry.footprint(around: point.coordinate, radius: radius)])))
                feature.properties = ["height": .number(point.height)]
                return feature
            })))
        FillExtrusionLayer(id: id, source: id)
            .fillExtrusionColor(.white)
            .fillExtrusionOpacity(opacity)
            .fillExtrusionHeight(Exp(.get) { "height" })
            .fillExtrusionEmissiveStrength(1)
            .fillExtrusionCastShadows(false)
    }

    /// `line-progress` needs line metrics on the source.
    private static func lineSource(id: String, points: [SunPathGeometry.Point3D]) -> GeoJSONSource {
        var source = GeoJSONSource(id: id).data(.geometry(.lineString(LineString(points.map(\.coordinate)))))
        source.lineMetrics = true
        return source
    }

    /// Dots floating at each point's height, hidden where a building stands in front of them.
    @MapStyleContentBuilder
    private func dots(id: String, _ points: [SunPathGeometry.Point3D], icon: String) -> some MapStyleContent {
        GeoJSONSource(id: id)
            .data(.featureCollection(FeatureCollection(features: points.map { point in
                var feature = Feature(geometry: .point(Point(point.coordinate)))
                feature.properties = ["height": .number(point.height)]
                return feature
            })))
        SymbolLayer(id: id, source: id)
            .iconImage(icon)
            .iconAllowOverlap(true)
            .iconIgnorePlacement(true)
            .iconPitchAlignment(.viewport)
            .symbolZOffset(Exp(.get) { "height" })
            .iconEmissiveStrength(1)
    }

    /// A round dot with a white rim; the sun gets a soft glow around it.
    private static func dot(diameter: CGFloat, fill: UIColor, rim: CGFloat, glow: Bool = false) -> UIImage {
        let padding: CGFloat = glow ? diameter * 0.5 : 1
        let size = CGSize(width: diameter + padding * 2, height: diameter + padding * 2)
        return UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(x: padding, y: padding, width: diameter, height: diameter)
            if glow {
                context.cgContext.setShadow(offset: .zero, blur: padding, color: fill.withAlphaComponent(0.9).cgColor)
            }
            UIColor.white.setFill()
            UIBezierPath(ovalIn: rect).fill()
            context.cgContext.setShadow(offset: .zero, blur: 0)
            fill.setFill()
            UIBezierPath(ovalIn: rect.insetBy(dx: rim, dy: rim)).fill()
        }
    }
}
