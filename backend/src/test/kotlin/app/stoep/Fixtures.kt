package app.stoep

import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockRequestHandleScope
import io.ktor.client.engine.mock.respond
import io.ktor.client.request.HttpRequestData
import io.ktor.client.request.HttpResponseData
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList

/** Loads a recorded response from `src/test/resources/fixtures`. */
fun fixture(name: String): String? = Fixtures::class.java.getResource("/fixtures/$name")?.readText()

/**
 * Serves upstream requests from recorded fixtures, so tests never reach the network.
 * Requests without a fixture get a 404 and are listed in [unmatched].
 */
class Fixtures(
    private val rceFixture: String = "rce-points-keizersgracht-130.json",
    /** Fixture suffix for the Mapbox lookups, e.g. `keizersgracht-130`. */
    private val mapboxPlace: String = "keizersgracht-130",
    /** Overrides for the flood and noise lookups, which otherwise answer from the point asked about. */
    private val floodFixture: String? = null,
    private val noiseFixture: String? = null,
    /** Hosts that answer 503, to simulate an outage. */
    private val failingHosts: Set<String> = emptySet(),
) {
    val requests = CopyOnWriteArrayList<HttpRequestData>()
    val unmatched = CopyOnWriteArrayList<String>()

    val engine = MockEngine { request ->
        requests += request
        if (request.url.host in failingHosts) return@MockEngine respond("", HttpStatusCode.ServiceUnavailable)
        val name = fixtureName(request)
        val body = name?.let(::fixture)
        when {
            body != null -> json(body)
            name == EMPTY_LOCATIESERVER -> json("""{"response":{"numFound":0,"start":0,"docs":[]}}""")
            else -> {
                unmatched += request.url.toString()
                respond("", HttpStatusCode.NotFound)
            }
        }
    }

    private fun MockRequestHandleScope.json(body: String): HttpResponseData =
        respond(body, HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json"))

    private fun fixtureName(request: HttpRequestData): String? {
        val url = request.url
        val path = url.encodedPath
        val params = url.parameters
        return when (url.host) {
            "api.pdok.nl" -> when {
                path.endsWith("/locatieserver/search/v3_1/free") -> {
                    val lookup = params.getAll("fq").orEmpty().firstOrNull { it.startsWith("adresseerbaarobject_id:") }
                    val name = if (lookup != null) "locatieserver-lookup-${lookup.substringAfter(':')}.json"
                    else "locatieserver-free-${slug(params["q"].orEmpty())}.json"
                    if (fixture(name) != null) name else EMPTY_LOCATIESERVER
                }
                path.endsWith("/locatieserver/search/v3_1/suggest") -> {
                    val name = "locatieserver-suggest-${slug(params["q"].orEmpty())}.json"
                    if (fixture(name) != null) name else EMPTY_LOCATIESERVER
                }
                path.endsWith("/collections/verblijfsobject/items") -> "bag-verblijfsobject-${params["identificatie"]}.json"
                path.contains("/collections/pand/items/") -> "bag-pand-${path.substringAfterLast('/')}.json"
                else -> null
            }
            "opendata.cbs.nl" -> {
                val table = path.split('/').dropLast(1).last()
                when {
                    table == "85773NED" && path.endsWith("/TypedDataSet") -> "cbs-85773NED-index.json"
                    path.endsWith("/TypedDataSet") -> {
                        val code = Regex("'((?:BU|WK|GM)[0-9A-Z]+) *'").find(params["\$filter"].orEmpty())?.groupValues?.get(1)
                        "cbs-$table-$code.json"
                    }
                    path.endsWith("/TableInfos") -> "cbs-$table-tableinfos.json"
                    else -> null
                }
            }
            "dataderden.cbs.nl" -> when {
                path.endsWith("/TypedDataSet") -> {
                    val code = Regex("'((?:BU|WK|GM)[0-9A-Z]+) *'").find(params["\$filter"].orEmpty())?.groupValues?.get(1)
                    "police-47018NED-$code.json"
                }
                path.endsWith("/TableInfos") -> "police-47018NED-tableinfos.json"
                else -> null
            }
            "service.pdok.nl" -> rceFixture.takeIf { path.startsWith("/rce/") }
            "public.ep-online.nl" -> "ep-online-${path.substringAfterLast('/')}.json"
            "ldo-geoserver.lizard.net" -> floodFixture ?: run {
                val point = Regex("POINT\\(([-\\d.]+) ([-\\d.]+)\\)").find(params["cql_filter"].orEmpty())
                point?.let { "ror3-%.4f-%.4f.json".format(Locale.ROOT, it.groupValues[1].toDouble(), it.groupValues[2].toDouble()) }
            }
            "data.rivm.nl" -> noiseFixture ?: run {
                val bbox = params["bbox"].orEmpty().split(',').mapNotNull { it.toDoubleOrNull() }
                // bbox is minLat,minLon,maxLat,maxLon around the point.
                if (bbox.size == 4) "rivm-noise-%.4f-%.4f.json".format(Locale.ROOT, (bbox[0] + bbox[2]) / 2, (bbox[1] + bbox[3]) / 2) else null
            }
            "api.mapbox.com" -> when {
                path.contains("/tilequery/") -> "mapbox-tilequery-transit-$mapboxPlace.json"
                path.contains("/search/searchbox/v1/category/") -> "mapbox-searchbox-${path.substringAfterLast('/')}-$mapboxPlace.json"
                else -> null
            }
            else -> null
        }
    }

    companion object {
        private const val EMPTY_LOCATIESERVER = "<empty>"

        fun slug(text: String) = text.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-')
    }
}
