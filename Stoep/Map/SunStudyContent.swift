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

        // The sun path, the ray and the sun are floating 3D blocks (fill extrusions), so they keep their height
        // in the sky from any angle instead of lying flat on the map.
        blocks(id: "sun-arc", geometry.arcBlocks, color: Self.sunColor, opacity: 0.9)
        blocks(id: "sun-ray", geometry.rayBlocks, color: Self.sunColor, opacity: 0.75)
        blocks(id: "sun-disc", geometry.sunBlocks, color: Self.sunDisc, opacity: 1)
    }

    @MapStyleContentBuilder
    private func blocks(id: String, _ blocks: [SunPathGeometry.Block], color: UIColor, opacity: Double) -> some MapStyleContent {
        let features = blocks.map { block in
            var feature = Feature(geometry: .polygon(Polygon([block.footprint])))
            feature.properties = ["base": .number(block.base), "top": .number(block.top)]
            return feature
        }
        GeoJSONSource(id: id).data(.featureCollection(FeatureCollection(features: features)))
        FillExtrusionLayer(id: id, source: id)
            .fillExtrusionColor(color)
            .fillExtrusionOpacity(opacity)
            .fillExtrusionBase(Exp(.get) { "base" })
            .fillExtrusionHeight(Exp(.get) { "top" })
            .fillExtrusionEmissiveStrength(1)
            .fillExtrusionCastShadows(false)
    }
}
