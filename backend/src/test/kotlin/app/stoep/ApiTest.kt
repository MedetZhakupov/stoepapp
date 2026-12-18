package app.stoep

import app.stoep.cache.InMemoryReportCache
import app.stoep.report.CandidatesResponse
import app.stoep.report.Report
import app.stoep.sources.LiveabilityLookup
import app.stoep.sources.LiveabilityScore
import app.stoep.sources.upstreamClient
import io.ktor.client.request.get
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpStatusCode
import io.ktor.http.encodeURLParameter
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import kotlinx.serialization.json.jsonObject
import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ApiTest {
    private val bagId = "0363010001025354"

    private fun api(
        fixtures: Fixtures = Fixtures(),
        config: Config = Config(),
        cache: InMemoryReportCache = InMemoryReportCache(),
        liveability: LiveabilityLookup? = null,
        block: suspend ApplicationTestBuilder.() -> Unit,
    ) = testApplication {
        application { stoep(Dependencies.create(upstreamClient(fixtures.engine), config, cache, liveability)) }
        block()
        assertEquals(emptyList(), fixtures.unmatched, "Requests without a fixture")
    }

    private suspend fun HttpResponse.candidates() = apiJson.decodeFromString<CandidatesResponse>(bodyAsText()).candidates
    private suspend fun HttpResponse.report() = apiJson.decodeFromString<Report>(bodyAsText())

    @Test
    fun suggestReturnsCandidates() = api {
        val response = client.get("/v1/suggest?q=${"keizersgr 130".encodeURLParameter()}")
        assertEquals(HttpStatusCode.OK, response.status)
        val candidates = response.candidates()
        assertEquals(7, candidates.size)
        val home = candidates.first { it.bagId == bagId }
        assertEquals("Keizersgracht 130C, 1015CW Amsterdam", home.label)
        assertEquals(52.37668716, home.lat, 1e-6)
        assertEquals(4.88663056, home.lon, 1e-6)
    }

    @Test
    fun resolveTypedAddressKeepsTheHouseNumber() = api {
        val candidates = client.get("/v1/resolve?q=${"Keizersgracht 130 C, Amsterdam".encodeURLParameter()}").candidates()
        assertTrue(candidates.isNotEmpty() && candidates.size <= 5)
        assertTrue(candidates.all { it.label.contains(" 130") })
    }

    @Test
    fun resolveListingUrlUsesOnlyThePath() {
        val fixtures = Fixtures()
        api(fixtures) {
            val link = "https://www.example.nl/detail/koop/amsterdam/appartement-keizersgracht-130-c/43123456/"
            val candidates = client.get("/v1/resolve?url=${link.encodeURLParameter()}").candidates()
            assertEquals(listOf(bagId), candidates.map { it.bagId })
            assertTrue(fixtures.requests.none { it.url.host == "www.example.nl" }, "Never request the listing page")
        }
    }

    @Test
    fun resolveWithoutInputIsABadRequest() = api {
        assertEquals(HttpStatusCode.BadRequest, client.get("/v1/resolve").status)
    }

    @Test
    fun unparseableListingUrlHasNoCandidates() = api {
        val link = "https://www.example.nl/zoeken/koop?selected_area=amsterdam"
        assertEquals(emptyList(), client.get("/v1/resolve?url=${link.encodeURLParameter()}").candidates())
    }

    @Test
    fun reportFromKeylessSources() {
        val fixtures = Fixtures()
        api(fixtures) {
            val response = client.get("/v1/report/$bagId?sourceUrl=${"https://www.example.nl/x/".encodeURLParameter()}")
            assertEquals(HttpStatusCode.OK, response.status)
            val report = response.report()

            assertEquals("Keizersgracht", report.address.street)
            assertEquals("130", report.address.number)
            assertEquals("C", report.address.suffix)
            assertEquals("1015CW", report.address.postcode)
            assertEquals("https://www.example.nl/x/", report.sourceUrl)

            val building = assertNotNull(report.free.building)
            assertEquals(1755, building.buildYear)
            assertEquals(120, building.areaM2)
            assertEquals("woonfunctie", building.use)
            assertEquals(5, building.unitsInBuilding)
            // The rijksmonument point in the bounding box sits on the neighbouring pand.
            assertEquals(false, building.monument)
            assertEquals(true, report.free.expat?.vveLikely)

            assertEquals("BU0363AC02", report.address.buurtCode)
            assertEquals("Leliegracht e.o.", report.address.buurtName)
            val neighbourhood = assertNotNull(report.pass?.neighbourhood)
            assertEquals("Leliegracht e.o.", neighbourhood.name)
            assertEquals(1240, neighbourhood.households)
            assertEquals(10.5, neighbourhood.familiesPct)
            assertEquals(41.0, neighbourhood.ownerOccupiedPct)
            // Income only exists in the 2023 table: 75.6 thousand euros.
            assertEquals(75_600, neighbourhood.avgIncomeEur)

            // No keys configured: energy and nearby are skipped without calling their APIs.
            assertNull(report.free.energy)
            assertNull(report.free.nearby)
            assertTrue(fixtures.requests.none { it.url.host == "public.ep-online.nl" || it.url.host == "api.mapbox.com" })

            assertEquals(listOf("building", "neighbourhood", "risks", "expat"), report.sources.map { it.section })
            assertEquals("Kadaster BAG", report.sources[0].name)
            assertEquals("CBS Kerncijfers wijken en buurten", report.sources[1].name)
            assertEquals(LocalDate.parse("2026-10-15"), report.sources[1].asOf)
        }
    }

    @Test
    fun reportJsonUsesCodesAndDateFormatsTheAppDecodes() = api {
        val body = client.get("/v1/report/$bagId").bodyAsText()
        val json = apiJson.parseToJsonElement(body).jsonObject
        assertTrue(json["id"].toString().startsWith("\"rpt_"))
        assertTrue(Regex("\"\\d{4}-\\d{2}-\\d{2}T[\\d:.]+Z\"").matches(json["generatedAt"].toString()))
        assertTrue(Regex("\"asOf\":\"\\d{4}-\\d{2}-\\d{2}\"").containsMatchIn(body))
        assertFalse(body.contains("null"), "Nulls are left out")
        assertTrue(json.containsKey("free") && json.containsKey("pass") && json.containsKey("sources"))
        assertTrue(json["free"]!!.jsonObject.containsKey("teasers"))
    }

    @Test
    fun reportWithKeysAddsEnergyAndNearby() {
        val fixtures = Fixtures()
        api(fixtures, Config(epOnlineApiKey = "test-ep-key", mapboxServerToken = "pk.test")) {
            val report = client.get("/v1/report/$bagId").report()

            val energy = assertNotNull(report.free.energy)
            assertEquals("C", energy.label)
            assertEquals(LocalDate.parse("2024-03-18"), energy.registeredOn)
            val epRequest = fixtures.requests.first { it.url.host == "public.ep-online.nl" }
            assertEquals("test-ep-key", epRequest.headers["Authorization"])

            val nearby = report.free.nearby.orEmpty()
            assertEquals(
                listOf(
                    "supermarket" to "AH Westerstraat", "supermarket" to "XKopen", "supermarket" to "Jumbo",
                    "tram" to "Westermarkt", "bus" to "Westermarkt", "bus" to "Dam", "tram" to "Dam",
                    "park" to "Frederik Hendrikplatsoen Tuin", "metro" to "Rokin", "train" to "Amsterdam Centraal Station",
                ),
                nearby.map { it.type to it.name },
            )
            // Every place can go on the map. Filters drop the bowling alley and skate pool tagged as parks, the generic
            // "Grocery store", metro stations offered as trains (Rokin), a second Centraal entrance (Eurostar Lounge)
            // and Westerpark, just outside the 1.5 km park radius.
            assertTrue(nearby.all { it.lat != null && it.lon != null })
            assertTrue(nearby.none { it.name in setOf("Marnix Bowl", "Skate Pool", "Grocery store", "Eurostar Lounge Amsterdam", "Westerpark") })
            assertEquals(listOf("Amsterdam Centraal Station"), nearby.filter { it.type == "train" }.map { it.name })
            assertEquals(
                listOf("metro" to 1000, "tram" to 1000, "bus" to 1000, "train" to 3000, "supermarket" to 1000, "park" to 1500),
                report.free.nearbySearched.orEmpty().map { it.type to it.radiusM },
            )
            assertTrue(report.free.nearbySearched.orEmpty().all { it.status == null })
            assertEquals(listOf("building", "energy", "neighbourhood", "risks", "nearby", "expat"), report.sources.map { it.section })
        }
    }

    @Test
    fun unknownOrInvalidBagIdIsNotFound() = api {
        assertEquals(HttpStatusCode.NotFound, client.get("/v1/report/0363010000000000").status)
        assertEquals(HttpStatusCode.NotFound, client.get("/v1/report/not-an-id").status)
    }

    @Test
    fun secondRequestIsServedFromCache() {
        val fixtures = Fixtures()
        api(fixtures) {
            val first = client.get("/v1/report/$bagId").report()
            val calls = fixtures.requests.size
            val second = client.get("/v1/report/$bagId?sourceUrl=${"https://www.example.nl/y/".encodeURLParameter()}").report()
            assertEquals(calls, fixtures.requests.size, "No upstream calls on a cache hit")
            assertEquals(first.id, second.id)
            assertEquals("https://www.example.nl/y/", second.sourceUrl)
        }
    }

    @Test
    fun failedSectionIsLeftOutAndNotCached() {
        val cache = InMemoryReportCache()
        api(Fixtures(failingHosts = setOf("service.pdok.nl")), cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.free.building?.monument)
            assertEquals(1755, report.free.building?.buildYear)
            assertTrue(report.sources.none { it.status != null }, "Only the monument field is missing")
            assertNull(cache.get(bagId), "Retry on the next request instead of caching a partial report")
        }
    }

    @Test
    fun upstreamOutageOnResolveIsABadGateway() = api(Fixtures(failingHosts = setOf("api.pdok.nl"))) {
        assertEquals(HttpStatusCode.BadGateway, client.get("/v1/suggest?q=keizersgr").status)
    }

    @Test
    fun failedSourceIsMarkedUnavailable() {
        val cache = InMemoryReportCache()
        api(Fixtures(failingHosts = setOf("opendata.cbs.nl")), cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.pass?.neighbourhood)
            assertNotNull(report.free.building)
            val source = report.sources.single { it.section == "neighbourhood" }
            assertEquals("unavailable", source.status)
            assertEquals("CBS Kerncijfers wijken en buurten", source.name)
            assertNull(cache.get(bagId))
        }
    }

    @Test
    fun failedNearbyKindIsMarkedUnavailable() {
        val fixtures = Fixtures(mapboxPlace = "missing")
        val cache = InMemoryReportCache()
        api(fixtures, Config(mapboxServerToken = "pk.test"), cache) {
            val report = client.get("/v1/report/$bagId").report()
            // No fixtures at all: every lookup 404s, which means "nothing found", not a failure.
            assertEquals(emptyList(), report.free.nearby)
            assertEquals(6, report.free.nearbySearched?.size)
            fixtures.unmatched.clear()
        }
        val outage = Fixtures(failingHosts = setOf("api.mapbox.com"))
        api(outage, Config(mapboxServerToken = "pk.test"), InMemoryReportCache()) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.free.nearby)
            assertEquals("unavailable", report.sources.single { it.section == "nearby" }.status)
        }
    }

    private val amsterdamLiveability = object : LiveabilityLookup {
        override suspend fun at(lat: Double, lon: Double) = LiveabilityScore(4.62, 4.18, LocalDate.parse("2020-01-01"))
    }

    @Test
    fun reportHasNoiseAndNoFloodDepthForADryAddress() = api {
        val report = client.get("/v1/report/$bagId").report()
        val risks = assertNotNull(report.pass?.risks)
        // Keizersgracht is outside every cell of the 1-in-1,000-years flood map; RIVM reads 49 dB (Lden, road traffic).
        assertNull(risks.floodDepthM)
        assertEquals(49, risks.noiseDb)
        // Heat and foundation have no open source, so they stay out rather than being guessed.
        assertNull(risks.heatStress)
        assertNull(risks.foundationRisk)
        val source = report.sources.single { it.section == "risks" }
        assertNull(source.status)
        assertEquals("Rijkswaterstaat ROR overstromingsgevaarkaarten; RIVM Atlas Leefomgeving", source.name)
        assertNull(report.free.teasers.risksMediumOrHigh)
    }

    @Test
    fun floodDepthComesFromTheDeepestClassAtThePoint() {
        api(Fixtures(floodFixture = "ror3-4.9722-51.8319.json")) {
            val risks = assertNotNull(client.get("/v1/report/$bagId").report().pass?.risks)
            assertEquals(3.5, risks.floodDepthM)
        }
    }

    @Test
    fun liveabilityIsOfferedWhenTheLayerIsImported() = api(liveability = amsterdamLiveability) {
        val report = client.get("/v1/report/$bagId").report()
        assertEquals(4.62, report.free.liveability?.score)
        assertEquals(4.18, report.free.liveability?.cityAvg)
        val source = report.sources.single { it.section == "liveability" }
        assertEquals("Leefbaarometer 3.0 (BZK)", source.name)
        assertEquals(LocalDate.parse("2020-01-01"), source.asOf)
        assertEquals(listOf("building", "neighbourhood", "liveability", "risks", "expat"), report.sources.map { it.section })
    }

    @Test
    fun liveabilityIsLeftOutWithoutADatabaseAndWhenNoBuurtMatches() {
        api {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.free.liveability)
            assertTrue(report.sources.none { it.section == "liveability" })
        }
        val none = object : LiveabilityLookup {
            override suspend fun at(lat: Double, lon: Double): LiveabilityScore? = null
        }
        val cache = InMemoryReportCache()
        api(liveability = none, cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.free.liveability)
            assertTrue(report.sources.none { it.section == "liveability" })
            assertNotNull(cache.get(bagId), "A point outside every buurt is an answer, not a failure")
        }
    }

    @Test
    fun failedLiveabilityLookupIsMarkedUnavailable() {
        val broken = object : LiveabilityLookup {
            override suspend fun at(lat: Double, lon: Double): LiveabilityScore? = throw java.sql.SQLException("connection refused")
        }
        val cache = InMemoryReportCache()
        api(liveability = broken, cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.free.liveability)
            assertEquals("unavailable", report.sources.single { it.section == "liveability" }.status)
            assertNull(cache.get(bagId))
        }
    }

    @Test
    fun halfFailedRisksKeepTheOtherNumberAndAreNotCached() {
        val cache = InMemoryReportCache()
        api(Fixtures(failingHosts = setOf("ldo-geoserver.lizard.net")), cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertEquals(49, report.pass?.risks?.noiseDb)
            assertNull(report.pass?.risks?.floodDepthM)
            assertNull(report.sources.single { it.section == "risks" }.status)
            assertNull(cache.get(bagId), "Flood is retried on the next request")
        }
    }

    @Test
    fun risksAreUnavailableWhenBothSourcesFail() {
        val cache = InMemoryReportCache()
        api(Fixtures(failingHosts = setOf("ldo-geoserver.lizard.net", "data.rivm.nl")), cache = cache) {
            val report = client.get("/v1/report/$bagId").report()
            assertNull(report.pass?.risks)
            assertEquals("unavailable", report.sources.single { it.section == "risks" }.status)
            assertNull(cache.get(bagId))
        }
    }
}
