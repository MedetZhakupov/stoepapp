import CoreLocation
import Foundation

/// A sun position in the sky: elevation above the horizon and azimuth measured clockwise from north.
nonisolated struct SolarPosition: Sendable {
    var elevationDegrees: Double
    var azimuthDegrees: Double
    var isAboveHorizon: Bool { elevationDegrees > 0 }
}

/// Low-precision solar position and sunrise/sunset, from NOAA's public-domain solar calculator formulas.
/// Accurate to about a minute — plenty for an on-device sun-path illustration, entirely offline.
nonisolated enum SolarCalculator {
    static func position(at date: Date, coordinate: CLLocationCoordinate2D) -> SolarPosition {
        let geometry = solarGeometry(for: date)
        let timeOffset = geometry.equationOfTimeMinutes + 4 * coordinate.longitude
        var trueSolarTime = (utcHours(of: date) * 60 + timeOffset).truncatingRemainder(dividingBy: 1440)
        if trueSolarTime < 0 { trueSolarTime += 1440 }
        let hourAngleDegrees = trueSolarTime / 4 - 180

        let latitudeRad = coordinate.latitude.radians
        let hourAngleRad = hourAngleDegrees.radians

        let cosZenith = (sin(latitudeRad) * sin(geometry.declinationRad)
            + cos(latitudeRad) * cos(geometry.declinationRad) * cos(hourAngleRad)).clamped()
        let zenithRad = acos(cosZenith)
        let elevation = 90 - zenithRad.degrees

        let cosAzimuth = (-(sin(latitudeRad) * cosZenith - sin(geometry.declinationRad))
            / (cos(latitudeRad) * sin(zenithRad))).clamped()
        var azimuth = acos(cosAzimuth).degrees
        if hourAngleDegrees > 0 { azimuth = 360 - azimuth }

        return SolarPosition(elevationDegrees: elevation, azimuthDegrees: azimuth)
    }

    /// Sunrise and sunset as absolute instants on the given calendar day. `nil` during polar day/night.
    static func sunriseSunset(on date: Date, coordinate: CLLocationCoordinate2D) -> (sunrise: Date?, sunset: Date?) {
        let geometry = solarGeometry(for: noon(of: date))
        let latitudeRad = coordinate.latitude.radians

        let cosHourAngle = cos(90.833.radians) / (cos(latitudeRad) * cos(geometry.declinationRad))
            - tan(latitudeRad) * tan(geometry.declinationRad)
        guard cosHourAngle >= -1, cosHourAngle <= 1 else { return (nil, nil) }
        let hourAngle = acos(cosHourAngle).degrees

        let sunriseUTCMinutes = 720 - 4 * (coordinate.longitude + hourAngle) - geometry.equationOfTimeMinutes
        let sunsetUTCMinutes = 720 - 4 * (coordinate.longitude - hourAngle) - geometry.equationOfTimeMinutes

        let startOfDay = utcCalendar.startOfDay(for: date)
        return (startOfDay.addingTimeInterval(sunriseUTCMinutes * 60), startOfDay.addingTimeInterval(sunsetUTCMinutes * 60))
    }

    // MARK: - Shared geometry

    private struct SolarGeometry {
        var equationOfTimeMinutes: Double
        var declinationRad: Double
    }

    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func utcHours(of date: Date) -> Double {
        let components = utcCalendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(components.hour ?? 0) + Double(components.minute ?? 0) / 60 + Double(components.second ?? 0) / 3600
    }

    private static func noon(of date: Date) -> Date {
        utcCalendar.startOfDay(for: date).addingTimeInterval(12 * 3600)
    }

    /// The fractional-year angle (gamma), equation of time and solar declination used by both
    /// `position(at:coordinate:)` and `sunriseSunset(on:coordinate:)`.
    private static func solarGeometry(for date: Date) -> SolarGeometry {
        let dayOfYear = Double(utcCalendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let gamma = 2 * .pi / 365 * (dayOfYear - 1 + (utcHours(of: date) - 12) / 24)

        let equationOfTime = 229.18 * (
            0.000075
            + 0.001868 * cos(gamma) - 0.032077 * sin(gamma)
            - 0.014615 * cos(2 * gamma) - 0.040849 * sin(2 * gamma)
        )
        let declination = 0.006918
            - 0.399912 * cos(gamma) + 0.070257 * sin(gamma)
            - 0.006758 * cos(2 * gamma) + 0.000907 * sin(2 * gamma)
            - 0.002697 * cos(3 * gamma) + 0.00148 * sin(3 * gamma)

        return SolarGeometry(equationOfTimeMinutes: equationOfTime, declinationRad: declination)
    }
}

private nonisolated extension Double {
    var radians: Double { self * .pi / 180 }
    var degrees: Double { self * 180 / .pi }
    func clamped() -> Double { Swift.min(1, Swift.max(-1, self)) }
}
