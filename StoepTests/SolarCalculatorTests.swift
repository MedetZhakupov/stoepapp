import CoreLocation
import Foundation
import Testing
@testable import Stoep

struct SolarCalculatorTests {
    /// Amsterdam, around the June solstice — comfortably north of the equator with a long summer day.
    static let amsterdam = CLLocationCoordinate2D(latitude: 52.3676, longitude: 4.9041)
    static let solstice = Date(timeIntervalSince1970: 1_718_928_000) // 2024-06-21 00:00 UTC

    @Test func sunIsUpAtLocalNoonAndDownAtLocalMidnight() {
        let noon = Self.solstice.addingTimeInterval(12 * 3600 - 4.9041 / 15 * 3600)
        let midnight = Self.solstice.addingTimeInterval(-4.9041 / 15 * 3600)

        #expect(SolarCalculator.position(at: noon, coordinate: Self.amsterdam).isAboveHorizon)
        #expect(!SolarCalculator.position(at: midnight, coordinate: Self.amsterdam).isAboveHorizon)
    }

    @Test func solarNoonIsNearDueSouthAndIsTheDaysHighestPoint() {
        let localNoon = Self.solstice.addingTimeInterval(12 * 3600 - 4.9041 / 15 * 3600)
        let noonPosition = SolarCalculator.position(at: localNoon, coordinate: Self.amsterdam)

        // Azimuth is measured clockwise from north, so solar noon in the northern hemisphere should sit near 180°.
        #expect(abs(noonPosition.azimuthDegrees - 180) < 5)

        for offsetHours in stride(from: -6.0, through: 6.0, by: 1.0) where offsetHours != 0 {
            let other = SolarCalculator.position(at: localNoon.addingTimeInterval(offsetHours * 3600), coordinate: Self.amsterdam)
            #expect(other.elevationDegrees < noonPosition.elevationDegrees)
        }
    }

    @Test func sunriseAndSunsetBracketTheDaylightHours() throws {
        let (sunrise, sunset) = SolarCalculator.sunriseSunset(on: Self.solstice, coordinate: Self.amsterdam)
        let sunrise_ = try #require(sunrise)
        let sunset_ = try #require(sunset)

        #expect(sunrise_ < sunset_)
        // Amsterdam's June solstice day is long: well over 16 hours between sunrise and sunset.
        #expect(sunset_.timeIntervalSince(sunrise_) > 16 * 3600)

        // Elevation should be essentially zero right at the computed sunrise/sunset instants.
        #expect(abs(SolarCalculator.position(at: sunrise_, coordinate: Self.amsterdam).elevationDegrees) < 1)
        #expect(abs(SolarCalculator.position(at: sunset_, coordinate: Self.amsterdam).elevationDegrees) < 1)
    }

    @Test func polarNightHasNoSunriseOrSunset() {
        let polar = CLLocationCoordinate2D(latitude: 78, longitude: 15) // Svalbard
        let midwinter = Date(timeIntervalSince1970: 1_703_030_400) // 2023-12-20 00:00 UTC
        let (sunrise, sunset) = SolarCalculator.sunriseSunset(on: midwinter, coordinate: polar)
        #expect(sunrise == nil)
        #expect(sunset == nil)
    }
}
