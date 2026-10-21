import Foundation
import Testing
@testable import Stoep

struct ListingURLParserTests {
    @Test func parsesDetailURLWithSuffix() throws {
        let url = try #require(URL(string: "https://www.example.nl/detail/koop/amsterdam/appartement-van-baerlestraat-45-2/43123456/"))
        let address = try #require(ListingURLParser.parse(url))
        #expect(address == ParsedListingAddress(street: "Van Baerlestraat", number: "45", suffix: "2", city: "Amsterdam"))
        #expect(address.query == "Van Baerlestraat 45 2, Amsterdam")
    }

    @Test func parsesLegacyURLWithLeadingID() throws {
        let url = try #require(URL(string: "https://www.example.nl/koop/amstelveen/huis-43123456-dorpsstraat-20/"))
        let address = try #require(ListingURLParser.parse(url))
        #expect(address.street == "Dorpsstraat")
        #expect(address.number == "20")
        #expect(address.suffix == nil)
        #expect(address.city == "Amstelveen")
    }

    @Test func parsesMultiWordCity() throws {
        let url = try #require(URL(string: "https://example.com/koop/den-haag/huis-laan-van-meerdervoort-100/"))
        let address = try #require(ListingURLParser.parse(url))
        #expect(address.city == "Den Haag")
        #expect(address.street == "Laan Van Meerdervoort")
    }

    @Test func returnsNilWithoutAddress() throws {
        let url = try #require(URL(string: "https://www.example.nl/zoeken/koop?selected_area=amsterdam"))
        #expect(ListingURLParser.parse(url) == nil)
    }

    @Test func findsURLInSharedText() {
        let text = "Look at this one! https://www.example.nl/koop/amsterdam/huis-bloemgracht-72/ 😍"
        #expect(ListingURLParser.firstURL(in: text)?.host() == "www.example.nl")
    }
}

struct AppLinkTests {
    @Test(arguments: [
        AppLink.openListing(URL(string: "https://www.example.nl/koop/amsterdam/huis-bloemgracht-72/?a=1&b=2")!),
        AppLink.search("Bloemgracht 72, Amsterdam"),
        AppLink.report(bagId: "0363010000990001"),
    ])
    func roundTrips(link: AppLink) {
        #expect(AppLink(url: link.url) == link)
    }
}

struct ReportDecodingTests {
    /// Unit tests are hosted in the app, so `Bundle.main` holds the app resources.
    @Test func decodesBundledSamples() throws {
        let reports = SampleStoepAPI.loadReports(bundle: .main)
        #expect(reports.count == 4)
        #expect(reports[0].energy?.label == "D")
        #expect(reports[0].risks?.heatStress == .high)
        #expect(reports[0].energy?.registeredOn != nil)
    }

    @Test func unknownCodesFallBack() throws {
        let json = #"{"floodDepthM": 0.2, "heatStress": "extreme", "foundationRisk": "low", "noiseDb": 55}"#
        let risks = try JSONDecoder.stoep.decode(Report.Risks.self, from: Data(json.utf8))
        #expect(risks.heatStress == .unknown)
        #expect(risks.foundationRisk == .low)
    }
}
