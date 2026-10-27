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

    @Test func sunnySideFacesTheNoonSun() throws {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(3, 21, 9)), calendar: calendar)
        #expect(geometry.noonAzimuth > 135 && geometry.noonAzimuth < 225, "Noon sun is in the southern sky")
        let middle = try #require(geometry.sunnySide.dropFirst(geometry.sunnySide.count / 2).first)
        #expect(middle.latitude < amsterdam.latitude, "The arc sits on the south side of the ring")
        #expect(geometry.sunnySide.count == 19, "90° of arc in 5° steps")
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

    @Test func blocksFloatAtTheirHeight() throws {
        let geometry = SunPathGeometry(study: SunStudy(center: amsterdam, date: date(6, 21, 13)), radius: 55, calendar: calendar)
        let sunPoint = try #require(geometry.sunPoint)
        let sun = geometry.sunBlocks
        #expect(sun.count == 3)
        #expect(sun.map(\.base).min()! < sunPoint.height && sun.map(\.top).max()! > sunPoint.height && sun.allSatisfy { $0.base > 0 })
        #expect(geometry.arcBlocks.count == geometry.arc.count)
        // The ray climbs from the building to the sun.
        let ray = geometry.rayBlocks
        #expect(ray.count > 5)
        #expect(zip(ray, ray.dropFirst()).allSatisfy { $0.base <= $1.base })
    }

    @Test func lightFollowsTheSun() {
        func phase(_ hour: Int) -> SunPathGeometry.LightPhase {
            SunPathGeometry(study: SunStudy(center: amsterdam, date: date(10, 23, hour)), calendar: calendar).lightPhase
        }
        #expect(phase(13) == .day)
        #expect(phase(2) == .night)
    }
}
