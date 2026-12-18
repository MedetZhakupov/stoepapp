package app.stoep

import app.stoep.sources.RivmNoise
import app.stoep.sources.RorFlood
import app.stoep.sources.UpstreamException
import app.stoep.sources.upstreamClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The flood and noise lookups against recorded responses. */
class RiskSourcesTest {
    private val fixtures = Fixtures()
    private val http = upstreamClient(fixtures.engine)

    @Test
    fun floodIsNullOutsideEveryCell() = runTest {
        assertNull(RorFlood(http).depthAt(52.37668716, 4.88663056))
    }

    @Test
    fun floodAnswersTheMidpointOfTheDepthClass() = runTest {
        // Gorinchem polder: class 5, "tussen 2,0 en 5,0 m".
        assertEquals(3.5, RorFlood(http).depthAt(51.8319, 4.9722))
    }

    @Test
    fun floodAsksForTheKleineKansLayerWithAWgs84Point() = runTest {
        RorFlood(http).depthAt(51.8319, 4.9722)
        val request = fixtures.requests.single()
        assertEquals("ror3:t1000_maximale_waterdiepte", request.url.parameters["typeNames"])
        assertEquals("INTERSECTS(geom,SRID=4326;POINT(4.9722 51.8319))", request.url.parameters["cql_filter"])
        assertTrue(fixtures.unmatched.isEmpty())
    }

    @Test
    fun floodTakesTheDeepestOfOverlappingCells() = runTest {
        val engine = MockEngine {
            respond(
                """{"features":[{"properties":{"ror":2}},{"properties":{"ror":4}},{"properties":{"ror":1}}]}""",
                HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json"),
            )
        }
        assertEquals(1.75, RorFlood(upstreamClient(engine)).depthAt(52.0, 5.0))
    }

    @Test
    fun floodFailsOnAnUnknownClassSoTheSectionIsMarkedUnavailable() = runTest {
        val engine = MockEngine { respond("""{"features":[{"properties":{"ror":9}}]}""", HttpStatusCode.OK) }
        assertFailsWith<IllegalStateException> { RorFlood(upstreamClient(engine)).depthAt(52.0, 5.0) }
    }

    @Test
    fun floodFailsOnAnOutage() = runTest {
        val engine = MockEngine { respond("", HttpStatusCode.ServiceUnavailable) }
        assertFailsWith<UpstreamException> { RorFlood(upstreamClient(engine)).depthAt(52.0, 5.0) }
    }

    @Test
    fun noiseIsTheRoundedLdenAtThePoint() = runTest {
        assertEquals(49, RivmNoise(http).lden(52.37668716, 4.88663056))
        assertEquals(37, RivmNoise(http).lden(52.0, 5.6))
    }

    @Test
    fun noiseIsNullWhereTheMapHasNoValue() = runTest {
        // GRAY_INDEX 0 over the IJsselmeer.
        assertNull(RivmNoise(http).lden(52.8, 5.4))
    }

    @Test
    fun noiseAsksForAPointCentredWindowOfTheSameLayerAsTheMap() = runTest {
        RivmNoise(http).lden(52.0, 5.6)
        val request = fixtures.requests.single()
        assertEquals(RivmNoise.LDEN_ROAD_2020, request.url.parameters["query_layers"])
        assertEquals("51.999500,5.599500,52.000500,5.600500", request.url.parameters["bbox"])
        assertEquals("50", request.url.parameters["i"])
        assertEquals("50", request.url.parameters["j"])
    }
}
