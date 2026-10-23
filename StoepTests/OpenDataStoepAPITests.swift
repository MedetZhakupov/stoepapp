import Foundation
import Testing
@testable import Stoep

struct OpenDataStoepAPITests {
    private func doc(_ name: String, id: String, number: Int, letter: String? = nil, addition: String? = nil, city: String = "Amsterdam") -> PDOKLocatieserver.Document {
        PDOKLocatieserver.Document(
            weergavenaam: name, adresseerbaarobject_id: id, centroide_ll: "POINT(4.87815 52.35795)",
            straatnaam: "Van Baerlestraat", huisnummer: number, huisletter: letter, huisnummertoevoeging: addition,
            postcode: "1071AP", woonplaatsnaam: city, buurtcode: "BU0363KA02", buurtnaam: "Museumkwartier"
        )
    }

    @Test func decodesPDOKDocument() throws {
        let json = #"{"response":{"docs":[{"weergavenaam":"Keizersgracht 123, 1015CJ Amsterdam","adresseerbaarobject_id":"0363010000700611","centroide_ll":"POINT(4.88736806 52.37640267)","straatnaam":"Keizersgracht","huisnummer":123,"postcode":"1015CJ","woonplaatsnaam":"Amsterdam","buurtcode":"BU0363AC02","buurtnaam":"Leliegracht e.o."}]}}"#
        struct Wrapper: Decodable { struct Body: Decodable { var docs: [PDOKLocatieserver.Document] }; var response: Body }
        let document = try #require(try JSONDecoder().decode(Wrapper.self, from: Data(json.utf8)).response.docs.first)
        let address = try #require(document.address)
        #expect(address.bagId == "0363010000700611")
        #expect(address.line1 == "Keizersgracht 123")
        #expect(address.line2 == "1015 CJ Amsterdam")
        #expect(abs(address.lat - 52.3764) < 0.001 && abs(address.lon - 4.8874) < 0.001)
    }

    @Test func combinesLetterAndAddition() {
        #expect(doc("x", id: "1", number: 45, letter: "A", addition: "2").suffix == "A-2")
        #expect(doc("x", id: "1", number: 45, addition: "H").suffix == "H")
        #expect(doc("x", id: "1", number: 45).suffix == nil)
    }

    @Test func filtersNearMissesByHouseNumberAndSuffix() {
        let docs = [
            doc("Van Baerlestraat 45-H", id: "a", number: 45, addition: "H"),
            doc("Van Baerlestraat 45-1", id: "b", number: 45, addition: "1"),
            doc("Van Baerlestraat 20A-2", id: "c", number: 20, letter: "A", addition: "2"),
            doc("Van Baerlestraat 45, Haarlem", id: "d", number: 45, city: "Haarlem"),
        ]
        let typed = OpenDataStoepAPI.matches(docs, number: 45, suffix: nil, city: nil)
        #expect(typed.map(\.bagId) == ["a", "b", "d"])

        let fromLink = OpenDataStoepAPI.matches(docs, number: 45, suffix: "1", city: "Amsterdam")
        #expect(fromLink.map(\.bagId) == ["b"])
    }

    @Test func findsHouseNumberButNotPostcode() {
        #expect(OpenDataStoepAPI.houseNumber(in: "Keizersgracht 123, 1015CJ Amsterdam") == 123)
        #expect(OpenDataStoepAPI.houseNumber(in: "1015 CJ Keizersgracht 123A") == 123)
        #expect(OpenDataStoepAPI.houseNumber(in: "Van Baerlestraat 45-2 Amsterdam") == 45)
        #expect(OpenDataStoepAPI.houseNumber(in: "Keizersgracht Amsterdam") == nil)
    }

    @Test func basicReportHasAddressAndNeighbourhoodOnly() throws {
        let document = doc("Van Baerlestraat 45-H", id: "0363010000123456", number: 45, addition: "H")
        let address = try #require(document.address)
        let report = OpenDataStoepAPI.basicReport(for: address, doc: document, sourceURL: nil)
        #expect(report.isBasic)
        #expect(report.address.line1 == "Van Baerlestraat 45-H")
        #expect(report.neighbourhood?.name == "Museumkwartier")
        #expect(report.building == nil && report.value == nil)
    }

    @Test func sampleReportsAreNotBasic() {
        #expect(SampleStoepAPI.loadReports().allSatisfy { !$0.isBasic })
    }
}
