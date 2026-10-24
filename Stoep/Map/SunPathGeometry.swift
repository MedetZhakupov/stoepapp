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
/// over the building, and the current sun. Heights are metres above ground; providers turn them into elevated lines.
nonisolated struct SunPathGeometry: Sendable {
    struct Point3D: Sendable {
        var coordinate: CLLocationCoordinate2D
        var height: Double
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

    init(study: SunStudy, radius: Double = 55, step: TimeInterval = 10 * 60, calendar: Calendar = .current) {
        let center = study.center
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

    /// `(progress, height)` stops along `points`, where progress is the 0…1 fraction of the line's ground length.
    /// Feeds an `interpolate` on `line-progress`, so one line can rise and fall like the sun.
    static func heightStops(along points: [Point3D]) -> [(progress: Double, height: Double)] {
        guard points.count > 1 else { return [] }
        var distances: [Double] = [0]
        for (a, b) in zip(points, points.dropFirst()) {
            distances.append(distances.last! + groundDistance(a.coordinate, b.coordinate))
        }
        guard let total = distances.last, total > 0 else { return [] }
        var stops: [(Double, Double)] = []
        for (distance, point) in zip(distances, points) {
            let progress = distance / total
            // `interpolate` needs strictly increasing inputs.
            if let last = stops.last, progress <= last.0 { continue }
            stops.append((progress, point.height))
        }
        return stops
    }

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
}
