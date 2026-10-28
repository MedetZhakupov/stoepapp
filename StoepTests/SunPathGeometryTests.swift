import CoreLocation
import Foundation
import Testing
@testable import Stoep

struct SunPathGeometryTests {
    private let amsterdam = CLLocationCoordinate2D(latitude: 52.37375, longitude: 4.88095)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @Test func middaySunIsUpInTheSouth() throws {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(6, 21, 13)), calendar: calendar)
        let sun = try #require(geometry.sunPoint)
        #expect(sun.height > 40, "Midsummer noon sun is ~61° up, so near the top of a 55 m dome")
        #expect(sun.coordinate.latitude < amsterdam.latitude, "Sun is south of the building")
        #expect(geometry.ring.count == 73)
    }

    @Test func hourBandFollowsTheSun() throws {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(3, 21, 9)), calendar: calendar)
        #expect(geometry.noonAzimuth > 135 && geometry.noonAzimuth < 225, "Noon sun is in the southern sky")
        #expect((11...14).contains(geometry.sunHours.count), "About 12 daylight hours at the equinox")
        let strongest = try #require(geometry.sunHours.max { $0.strength < $1.strength })
        #expect(strongest.strength == 1)
        let middle = try #require(strongest.segment.dropFirst(strongest.segment.count / 2).first)
        #expect(middle.latitude < amsterdam.latitude, "The strongest hour sits on the south side of the ring")
        #expect(geometry.sunHours.first!.strength < 0.3 && geometry.sunHours.last!.strength < 0.3, "Morning and evening are weak")
    }

    @Test func noSunAtNight() {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(10, 23, 23)), calendar: calendar)
        #expect(geometry.sunPoint == nil)
        #expect(!geometry.arc.isEmpty, "The day's arc is still drawn")
    }

    @Test func arcStaysOnTheDome() {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(10, 23, 12)), radius: 55, calendar: calendar)
        for point in geometry.arc {
            let ground = SunPathGeometry.groundDistance(amsterdam, point.coordinate)
            let distance = (ground * ground + point.height * point.height).squareRoot()
            #expect(abs(distance - 55) < 0.5)
        }
    }

    @Test func pathRisesFromTheGroundAndMarksTheHours() throws {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(6, 21, 13)), radius: 55, calendar: calendar)
        let sunrise = try #require(geometry.sunrise), sunset = try #require(geometry.sunset)
        #expect(sunrise.height < 2 && sunset.height < 2, "The path starts and ends on the ground")
        #expect((15...17).contains(geometry.hourMarks.count), "About 16 daylight hours at midsummer")
        #expect(geometry.hourMarks.map(\.height).max()! > 40)
        let stops = SunPathGeometry.heightStops(along: geometry.arc)
        #expect(stops.first!.progress == 0 && abs(stops.last!.progress - 1) < 1e-9)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.progress < $1.progress })
    }

    @Test func lightFollowsTheSun() {
        func phase(_ hour: Int) -> SunPathGeometry.LightPhase {
            SunPathGeometry(study: SunStudy(center: amsterdam, date: date(10, 23, hour)), calendar: calendar).lightPhase
        }
        #expect(phase(13) == .day)
        #expect(phase(2) == .night)
    }
}
