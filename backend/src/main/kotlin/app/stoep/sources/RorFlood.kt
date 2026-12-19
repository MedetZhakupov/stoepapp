package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter

/**
 * Maximum water depth if the flood scenario happens, from the ROR3 flood-hazard maps (Richtlijn Overstromingsrisico's,
 * Rijkswaterstaat; Public Domain Mark) on the keyless WFS run for them by Nelen & Schuurmans.
 *
 * The maps give depth in six classes on a 5 m grid, not metres. Each class is answered with its midpoint, and
 * "more than 5 m" with 5.0. The "kleine kans" scenario (about once in 1,000 years) stands for a major flood.
 * Water that stays out of every cell is `null`: no flooding in this scenario.
 */
class RorFlood(
    private val http: HttpClient,
    private val wfsUrl: String = "https://ldo-geoserver.lizard.net/geoserver/ror3/wfs",
    private val layer: String = SCENARIO_LAYER,
) {
    suspend fun depthAt(lat: Double, lon: Double): Double? {
        val body = http.getJson(SOURCE, wfsUrl) {
            parameter("service", "WFS")
            parameter("version", "2.0.0")
            parameter("request", "GetFeature")
            parameter("typeNames", layer)
            parameter("outputFormat", "application/json")
            parameter("propertyName", "ror")
            // The layer is stored in RD; the SRID prefix makes the server convert the WGS84 point.
            parameter("cql_filter", "INTERSECTS(geom,SRID=4326;POINT($lon $lat))")
        } ?: throw UpstreamException(SOURCE, 404)

        // Cells can overlap; the deepest class counts.
        val classes = body["features"].array.map { feature ->
            feature["properties"]["ror"].int ?: throw IllegalStateException("$SOURCE feature without a depth class")
        }
        val deepest = classes.maxOrNull() ?: return null
        return DEPTH_BY_CLASS[deepest] ?: throw IllegalStateException("$SOURCE returned unknown depth class $deepest")
    }

    companion object {
        const val SOURCE = "Rijkswaterstaat ROR overstromingsgevaarkaarten"
        const val SCENARIO_LAYER = "ror3:t1000_maximale_waterdiepte"

        /** Legend of `ror`: under 0.5 m, 0.5–1, 1–1.5, 1.5–2, 2–5, over 5 m. Midpoints in metres. */
        internal val DEPTH_BY_CLASS = mapOf(1 to 0.25, 2 to 0.75, 3 to 1.25, 4 to 1.75, 5 to 3.5, 6 to 5.0)
    }
}
