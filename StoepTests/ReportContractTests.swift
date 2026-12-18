import Foundation
import Testing
@testable import Stoep

/// The `/v1/report` shape from spec v2 §11: `free`, `pass` and `sources` with an optional status.
struct ReportContractTests {
    private let json = #"""
    {
      "id": "rpt_1", "generatedAt": "2026-10-26T10:00:00Z",
      "address": { "bagId": "0363010001025354", "street": "Keizersgracht", "number": "130", "suffix": "C", "postcode": "1015CW",
                   "city": "Amsterdam", "lat": 52.3767, "lon": 4.8866, "buurtCode": "BU0363AC02", "buurtName": "Leliegracht e.o." },
      "free": {
        "building": { "buildYear": 1755, "areaM2": 120, "use": "woonfunctie", "unitsInBuilding": 5, "monument": false },
        "valueLatest": { "year": 2025, "wozEur": 512000 },
        "liveability": { "score": 4.1, "cityAvg": 3.9 },
        "expat": { "vveLikely": true },
        "teasers": { "risksMediumOrHigh": 2, "worksWithin250m": 3 }
      },
      "pass": {
        "neighbourhood": { "name": "Leliegracht e.o.", "households": 1240, "familiesPct": 10.5 },
        "works": [{ "id": "w1", "type": "building_permit", "status": "granted", "date": "2026-08-14", "distanceM": 120,
                    "lat": 52.37, "lon": 4.89, "title": "Omgevingsvergunning Keizersgracht 128", "url": "https://zoek.officielebekendmakingen.nl/x" }],
        "safety": { "level": "buurt", "residents": 1825, "per1000": 48.2, "cityAvgPer1000": 61.0, "trend": "down",
                    "topCategories": [{ "code": "bicycle_theft", "sharePct": 31 }] }
      },
      "sources": [
        { "section": "building", "name": "Kadaster BAG", "asOf": "2026-10-25" },
        { "section": "energy", "name": "EP-Online", "status": "unavailable" }
      ]
    }
    """#

    @Test func decodesFreeAndPassParts() throws {
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(json.utf8))
        #expect(report.free.teasers?.worksWithin250m == 3)
        #expect(report.free.teasers?.schoolsWithin1km == nil)
        #expect(report.pass?.works?.first?.status == "granted")
        #expect(report.pass?.safety?.topCategories.first?.code == "bicycle_theft")
        #expect(report.source(for: .energy)?.isUnavailable == true)
        #expect(report.source(for: .building)?.isUnavailable == false)
    }

    @Test func mergedAccessorsReadBothParts() throws {
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(json.utf8))
        #expect(report.building?.buildYear == 1755)
        #expect(report.neighbourhood?.code == "BU0363AC02")
        #expect(report.neighbourhood?.households == 1240)
        #expect(report.neighbourhood?.liveability?.score == 4.1)
        #expect(report.value?.woz == [Report.WOZPoint(year: 2025, eur: 512000)])
        #expect(report.nearby.isEmpty)
    }

    @Test func withoutPassOnlyFreeDataShows() throws {
        var report = try JSONDecoder.stoep.decode(Report.self, from: Data(json.utf8))
        report.pass = nil
        #expect(report.neighbourhood?.name == "Leliegracht e.o.")
        #expect(report.neighbourhood?.households == nil)
        #expect(report.value?.estimateLow == nil)
        #expect(report.risks == nil)
    }

    @Test func freeOnlyDropsPassButKeepsTeasers() throws {
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(json.utf8)).freeOnly
        #expect(report.pass == nil)
        #expect(report.free.teasers?.risksMediumOrHigh == 2)
        #expect(report.value?.woz.count == 1)
        #expect(report.value?.estimateLow == nil)
        #expect(report.building?.buildYear == 1755)
    }

    @Test func reportWithoutPassStillKnowsWhichSectionsAreLocked() throws {
        // What the backend sends without a verified X-Stoep-Pass: no `pass` key, `sources` untouched.
        let withheld = json
            .replacingOccurrences(of: #""sources": ["#, with: #""sources": [{ "section": "neighbourhood", "name": "CBS", "asOf": "2026-10-15" },"#)
        var object = try #require(JSONSerialization.jsonObject(with: Data(withheld.utf8)) as? [String: Any])
        object["pass"] = nil
        let report = try JSONDecoder.stoep.decode(Report.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(report.pass == nil)
        #expect(report.lockedSections == [.neighbourhood])
        #expect(report.free.building?.buildYear == 1755)
    }

    @Test func reportWithPassLocksWhatThePassHolds() throws {
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(json.utf8))
        #expect(report.lockedSections == [.neighbourhood])
    }
}
