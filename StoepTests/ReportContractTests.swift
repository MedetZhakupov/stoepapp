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

    /// What the backend returns for Keizersgracht 130C: liveability and risks, with heat and foundation absent.
    @Test func decodesTheBackendRisksAndLiveabilitySource() throws {
        let body = #"""
        {
          "id": "rpt_2", "generatedAt": "2026-12-18T11:00:00Z",
          "address": { "bagId": "0363010001025354", "street": "Keizersgracht", "number": "130", "city": "Amsterdam", "lat": 52.3767, "lon": 4.8866 },
          "free": { "liveability": { "score": 4.62, "cityAvg": 4.18 }, "teasers": {} },
          "pass": { "risks": { "floodDepthM": 3.5, "noiseDb": 49 } },
          "sources": [
            { "section": "liveability", "name": "Leefbaarometer 3.0 (BZK)", "asOf": "2020-01-01" },
            { "section": "risks", "name": "Rijkswaterstaat ROR overstromingsgevaarkaarten; RIVM Atlas Leefomgeving" }
          ]
        }
        """#
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(body.utf8))
        #expect(report.risks?.floodDepthM == 3.5)
        #expect(report.risks?.noiseDb == 49)
        #expect(report.risks?.heatStress == nil)
        #expect(report.risks?.foundationRisk == nil)
        #expect(report.source(for: .liveability)?.name == "Leefbaarometer 3.0 (BZK)")
        #expect(report.source(for: .risks)?.isUnavailable == false)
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
        #expect(report.lockedSections == [.neighbourhood, .safety])
    }
    /// What the backend returns for a home with schools and safety, and without a pass.
    @Test func decodesSchoolsAndSafetyAndLocksThemWithoutAPass() throws {
        let body = #"""
        {
          "id": "rpt_3", "generatedAt": "2026-12-19T12:00:00Z",
          "address": { "bagId": "0363010001025354", "street": "Keizersgracht", "number": "130", "city": "Amsterdam", "lat": 52.3767, "lon": 4.8866 },
          "free": { "teasers": { "schoolsWithin1km": 3, "safetyAvailable": true } },
          "pass": {
            "schools": [
              { "id": "20YA00", "name": "Theo Thijssen", "type": "primary", "denomination": "public", "distanceM": 350 },
              { "id": "16PS18", "name": "Montessori Lyceum Pax", "type": "secondary_havo_vwo", "levels": ["vmbo", "havo", "vwo"], "distanceM": 2400 }
            ],
            "safety": { "level": "wijk", "residents": 5000, "per1000": 80.0, "cityAvgPer1000": 100.0, "trend": "up",
                        "topCategories": [{ "code": "bicycle_theft", "sharePct": 31.5 }] }
          },
          "sources": [
            { "section": "schools", "name": "DUO Open Onderwijsdata (CC BY 4.0)", "asOf": "2026-12-19" },
            { "section": "safety", "name": "Politie", "asOf": "2026-11-16" }
          ]
        }
        """#
        let report = try JSONDecoder.stoep.decode(Report.self, from: Data(body.utf8))
        #expect(report.schools?.count == 2)
        #expect(report.schools?.first?.isSecondary == false)
        #expect(report.schools?.last?.isSecondary == true)
        #expect(report.schools?.last?.levels == ["vmbo", "havo", "vwo"])
        #expect(report.safety?.level == "wijk")
        #expect(report.safety?.topCategories.first?.code == "bicycle_theft")
        #expect(report.free.teasers?.schoolsWithin1km == 3)
        #expect(report.lockedSections == [.schools, .safety])

        // Without a pass the backend leaves `pass` out; `sources` still says both sections exist.
        let free = report.freeOnly
        #expect(free.schools == nil)
        #expect(free.safety == nil)
        #expect(free.lockedSections == [.schools, .safety])
    }
}
