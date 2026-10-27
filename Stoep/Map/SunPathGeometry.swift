import CoreLocation
import Foundation

/// A sun study around one building at one moment, set by the Sunlight layer and drawn by the map provider.
nonisolated struct SunStudy: Equatable, Sendable {
    var center: CLLocationCoordinate2D
    var date: Date

    static func == (lhs: SunStudy, rhs: SunStudy) -> Bool {
        lhs.date == rhs.date && lhs.center.latitude == rhs.center.latitude && lhs.center.longitude == rhs.center.longitude
    }
}

/// The 3D shapes of a sun study: a ground ring with compass ticks, the day's sun path as a dome-shaped arc
/// over the building, and the current sun. Heights are metres above ground; providers draw them as floating 3D blocks.
nonisolated struct SunPathGeometry: Sendable {
    struct Point3D: Sendable {
        var coordinate: CLLocationCoordinate2D
        var height: Double
    }

    /// A small floating 3D block: a polygon footprint extruded from `base` to `top` metres above the ground.
    /// Providers draw these as fill extrusions, which stay truly 3D at any camera pitch.
    struct Block: Sendable {
        var footprint: [CLLocationCoordinate2D]
        var base: Double
        var top: Double
    }

    let sun: SolarPosition
    let ring: [CLLocationCoordinate2D]
    let ticks: [[CLLocationCoordinate2D]]
    /// Daylight part of the sun path, sunrise to sunset.
    let arc: [Point3D]
    /// The sun's current spot on the dome, or `nil` while it's below the horizon.
    let sunPoint: Point3D?
    /// Where the sun stands at noon (azimuth, degrees from north): the sunny side of the building.
    let noonAzimuth: Double
    /// A ground arc on the ring, centred on `noonAzimuth`, marking the sunny side.
    let sunnySide: [CLLocationCoordinate2D]

    /// The day's sun path as a string of small beads in the sky.
    var arcBlocks: [Block] { arc.map { Self.block(at: $0, radius: 0.9, halfHeight: 0.9) } }

    /// Beads from the building up to the sun, every few metres.
    var rayBlocks: [Block] {
        guard let sunPoint else { return [] }
        let groundCenter = center
        let length = (pow(Self.groundDistance(groundCenter, sunPoint.coordinate), 2) + pow(sunPoint.height, 2)).squareRoot()
        let count = max(Int(length / 2.5), 1)
        return (1..<count).map { index in
            let t = Double(index) / Double(count)
            let coordinate = CLLocationCoordinate2D(
                latitude: groundCenter.latitude + (sunPoint.coordinate.latitude - groundCenter.latitude) * t,
                longitude: groundCenter.longitude + (sunPoint.coordinate.longitude - groundCenter.longitude) * t
            )
            return Self.block(at: Point3D(coordinate: coordinate, height: sunPoint.height * t), radius: 0.35, halfHeight: 0.35)
        }
    }

    /// The sun itself: three stacked blocks, wide in the middle and narrower above and below, so it reads as a ball.
    var sunBlocks: [Block] {
        guard let sunPoint else { return [] }
        let layers: [(radius: Double, offset: Double, halfHeight: Double)] = [(2.4, -2.6, 0.9), (3.6, 0, 1.7), (2.4, 2.6, 0.9)]
        return layers.map { layer in
            Self.block(at: Point3D(coordinate: sunPoint.coordinate, height: sunPoint.height + layer.offset),
                       radius: layer.radius, halfHeight: layer.halfHeight)
        }
    }

    /// The building the study is centred on.
    let center: CLLocationCoordinate2D

    init(study: SunStudy, radius: Double = 55, step: TimeInterval = 5 * 60, calendar: Calendar = .current) {
        let center = study.center
        self.center = center
        sun = SolarCalculator.position(at: study.date, coordinate: center)

        ring = stride(from: 0.0, through: 360, by: 5).map { Self.offset(center, meters: radius, azimuth: $0) }
        ticks = [0.0, 90, 180, 270].map { azimuth in
            [Self.offset(center, meters: radius * 0.88, azimuth: azimuth), Self.offset(center, meters: radius * 1.12, azimuth: azimuth)]
        }

        let dayStart = calendar.startOfDay(for: study.date)
        arc = stride(from: 0.0, through: 24 * 3600, by: step).compactMap { seconds in
            let position = SolarCalculator.position(at: dayStart.addingTimeInterval(seconds), coordinate: center)
            return position.isAboveHorizon ? Self.domePoint(center, position: position, radius: radius) : nil
        }
        sunPoint = sun.isAboveHorizon ? Self.domePoint(center, position: sun, radius: radius) : nil

        noonAzimuth = SolarCalculator.position(at: dayStart.addingTimeInterval(12 * 3600), coordinate: center).azimuthDegrees
        sunnySide = stride(from: noonAzimuth - Self.sunnySideHalfWidth, through: noonAzimuth + Self.sunnySideHalfWidth, by: 5)
            .map { Self.offset(center, meters: radius, azimuth: $0) }
    }

    /// Half the angle the sunny-side arc covers, in degrees.
    static let sunnySideHalfWidth = 45.0

    // MARK: - Local flat-earth maths (fine at building scale)

    private static let metresPerDegree = 111_320.0

    /// The sun on a dome of `radius` around the building: low sun sits far out and near the ground, high sun close in and up.
    private static func domePoint(_ center: CLLocationCoordinate2D, position: SolarPosition, radius: Double) -> Point3D {
        let elevation = position.elevationDegrees * .pi / 180
        return Point3D(
            coordinate: offset(center, meters: radius * cos(elevation), azimuth: position.azimuthDegrees),
            height: radius * sin(elevation)
        )
    }

    /// An octagon footprint around `point`, extruded `halfHeight` below and above it (never below the ground).
    static func block(at point: Point3D, radius: Double, halfHeight: Double) -> Block {
        let footprint = stride(from: 0.0, through: 360, by: 45).map { offset(point.coordinate, meters: radius, azimuth: $0) }
        return Block(footprint: footprint, base: max(point.height - halfHeight, 0), top: max(point.height + halfHeight, halfHeight * 2))
    }

    static func offset(_ center: CLLocationCoordinate2D, meters: Double, azimuth: Double) -> CLLocationCoordinate2D {
        let angle = azimuth * .pi / 180
        return CLLocationCoordinate2D(
            latitude: center.latitude + meters * cos(angle) / metresPerDegree,
            longitude: center.longitude + meters * sin(angle) / (metresPerDegree * cos(center.latitude * .pi / 180))
        )
    }

    static func groundDistance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let dy = (b.latitude - a.latitude) * metresPerDegree
        let dx = (b.longitude - a.longitude) * metresPerDegree * cos(a.latitude * .pi / 180)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Which light the base map should use: night below the horizon, dawn or dusk while the sun is low, day otherwise.
    var lightPhase: LightPhase {
        if sun.elevationDegrees < -4 { return .night }
        if sun.elevationDegrees < 6 { return sun.azimuthDegrees < 180 ? .dawn : .dusk }
        return .day
    }

    enum LightPhase: Sendable { case day, dawn, dusk, night }
}
