package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlinx.serialization.json.JsonElement
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/**
 * Building facts from the keyless PDOK BAG OGC API (v2): the verblijfsobject gives use and floor area,
 * its pand gives build year, unit count and footprint.
 */
class BagClient(
    private val http: HttpClient,
    private val baseUrl: String = "https://api.pdok.nl/kadaster/bag/ogc/v2",
) {
    data class Facts(
        val use: String?,
        val areaM2: Int?,
        val buildYear: Int?,
        val unitsInBuilding: Int?,
        /** Outer rings of the pand footprint, each a list of (lon, lat). */
        val footprint: List<List<Pair<Double, Double>>>,
        val asOf: LocalDate,
    )

    /** `null` when the ID is not a verblijfsobject (e.g. a ligplaats or standplaats). */
    suspend fun facts(verblijfsobjectId: String): Facts? {
        val vbo = http.getJson(SOURCE, "$baseUrl/collections/verblijfsobject/items") {
            parameter("f", "json")
            parameter("identificatie", verblijfsobjectId)
        }
        val feature = vbo["features"].array.firstOrNull() ?: return null
        val properties = feature["properties"]
        // Hrefs look like …/collections/pand/items/{uuid}; rebuild them on our own base URL.
        val pandId = properties["pand.href"].array.firstNotNullOfOrNull { it.string?.substringAfterLast('/') }
        val pand = pandId?.let {
            http.getJson(SOURCE, "$baseUrl/collections/pand/items/$it") { parameter("f", "json") }
        }

        return Facts(
            use = primaryUse(properties["gebruiksdoel"].string),
            areaM2 = properties["oppervlakte"].int,
            buildYear = pand["properties"]["bouwjaar"].int,
            unitsInBuilding = pand["properties"]["aantal_verblijfsobjecten"].int,
            footprint = pand?.let { outerRings(it["geometry"]) }.orEmpty(),
            asOf = vbo["timeStamp"].string?.let { runCatching { Instant.parse(it) }.getOrNull() }
                ?.atZone(ZoneOffset.UTC)?.toLocalDate() ?: LocalDate.now(ZoneOffset.UTC),
        )
    }

    companion object {
        const val SOURCE = "Kadaster BAG"

        /** BAG lists several uses as "kantoorfunctie,woonfunctie"; a home is reported as `woonfunctie`. */
        internal fun primaryUse(value: String?): String? {
            val uses = value?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }.orEmpty()
            return if ("woonfunctie" in uses) "woonfunctie" else uses.firstOrNull()
        }

        internal fun outerRings(geometry: JsonElement?): List<List<Pair<Double, Double>>> {
            fun ring(element: JsonElement?) = element.array.mapNotNull { point ->
                val lon = point.array.getOrNull(0).double
                val lat = point.array.getOrNull(1).double
                if (lon != null && lat != null) lon to lat else null
            }
            val coordinates = geometry["coordinates"]
            return when (geometry["type"].string) {
                "Polygon" -> listOf(ring(coordinates.array.firstOrNull()))
                "MultiPolygon" -> coordinates.array.map { ring(it.array.firstOrNull()) }
                else -> emptyList()
            }.filter { it.size >= 3 }
        }
    }
}
