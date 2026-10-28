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

/// The 3D shapes of a sun study: a ground ring with compass ticks and hour bands, the day's sun path as a dome-shaped
/// arc over the building with a mark at each hour, and the current sun. Heights are metres above ground.
nonisolated struct SunPathGeometry: Sendable {
    struct Point3D: Sendable {
        var coordinate: CLLocationCoordinate2D
        var height: Double
    }

    /// One daylight hour on the band outside the ring, under where the sun is that hour.
    struct SunHour: Sendable {
        var segment: [CLLocationCoordinate2D]
        /// How high the sun gets that hour, from 0 (horizon) to 1 (the day's highest).
        var strength: Double
    }

    let sun: SolarPosition
    /// The building the study is centred on.
    let center: CLLocationCoordinate2D
    let ring: [CLLocationCoordinate2D]
    let ticks: [[CLLocationCoordinate2D]]
    /// Daylight part of the sun path, sunrise to sunset.
    let arc: [Point3D]
    /// The sun on the path at each whole hour.
    let hourMarks: [Point3D]
    /// The sun's current spot on the dome, or `nil` while it's below the horizon.
    let sunPoint: Point3D?
    /// Where the sun stands at noon (azimuth, degrees from north): the sunny side of the building.
    let noonAzimuth: Double
    /// The band outside the ring, one segment per daylight hour.
    let sunHours: [SunHour]

    /// Sunrise and sunset: the ends of the path, on the ground.
    var sunrise: Point3D? { arc.first }
    var sunset: Point3D? { arc.last }

    init(study: SunStudy, radius: Double = 55, step: TimeInterval = 5 * 60, calendar: Calendar = .current) {
        let center = study.center
        self.center = center
        sun = SolarCalculator.position(at: study.date, coordinate: center)

        ring = stride(from: 0.0, through: 360, by: 5).map { Self.offset(center, meters: radius, azimuth: $0) }
        ticks = [0.0, 90, 180, 270].map { azimuth in
            [Self.offset(center, meters: radius * 0.88, azimuth: azimuth), Self.offset(center, meters: radius * 1.12, azimuth: azimuth)]
        }

        let dayStart = calendar.startOfDay(for: study.date)
        let daylight = stride(from: 0.0, through: 24 * 3600, by: step)
            .map { (seconds: $0, position: SolarCalculator.position(at: dayStart.addingTimeInterval($0), coordinate: center)) }
            .filter { $0.position.isAboveHorizon }
        arc = daylight.map { Self.domePoint(center, position: $0.position, radius: radius) }
        hourMarks = daylight.filter { $0.seconds.truncatingRemainder(dividingBy: 3600) == 0 }
            .map { Self.domePoint(center, position: $0.position, radius: radius) }
        sunPoint = sun.isAboveHorizon ? Self.domePoint(center, position: sun, radius: radius) : nil

        noonAzimuth = SolarCalculator.position(at: dayStart.addingTimeInterval(12 * 3600), coordinate: center).azimuthDegrees
        let highest = max(daylight.map(\.position.elevationDegrees).max() ?? 1, 1)
        let hours = Dictionary(grouping: daylight) { Int($0.seconds / 3600) }.sorted { $0.key < $1.key }.map(\.value)
        sunHours = hours.indices.map { index in
            // An hour runs from where the sun is at its start to where the next hour starts, less a small gap.
            let hour = hours[index]
            let start = hour.first!.position.azimuthDegrees
            let end = index + 1 < hours.count ? hours[index + 1].first!.position.azimuthDegrees : hour.last!.position.azimuthDegrees
            let from = start + Self.bandGap, to = max(end - Self.bandGap, from + 0.5)
            let segment = (stride(from: from, to: to, by: 1).map { $0 } + [to])
                .map { Self.offset(center, meters: radius * Self.bandRadius, azimuth: $0) }
            return SunHour(segment: segment, strength: max(hour.map(\.position.elevationDegrees).max()!, 0) / highest)
        }
    }

    /// The hour band sits just outside the ring, as a share of the ring radius.
    static let bandRadius = 1.14
    /// Degrees left open between two hours on the band.
    private static let bandGap = 1.2

    /// Heights along `points` as (progress, height) stops for a `line-progress` interpolation, progress 0–1 by ground distance.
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

    /// A small octagon around `point`, for a thin post standing on the ground.
    static func footprint(around point: CLLocationCoordinate2D, radius: Double) -> [CLLocationCoordinate2D] {
        stride(from: 0.0, through: 360, by: 45).map { offset(point, meters: radius, azimuth: $0) }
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
