package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter

/**
 * Rijksmonument status from the RCE protected-sites layer on PDOK (WFS, keyless).
 * RCE places each monument point on its BAG address, so a pand is a monument when a
 * rijksmonument point falls inside its footprint.
 */
class RceMonuments(
    private val http: HttpClient,
    private val wfsUrl: String = "https://service.pdok.nl/rce/ps-ch/wfs/v1_0",
) {
    suspend fun isMonument(footprint: List<List<Pair<Double, Double>>>): Boolean? {
        val points = footprint.flatten()
        if (points.isEmpty()) return null
        val minLon = points.minOf { it.first }
        val maxLon = points.maxOf { it.first }
        val minLat = points.minOf { it.second }
        val maxLat = points.maxOf { it.second }

        val body = http.getJson(SOURCE, wfsUrl) {
            parameter("service", "WFS")
            parameter("version", "2.0.0")
            parameter("request", "GetFeature")
            parameter("typeNames", "ps-ch:rce_inspire_points")
            parameter("outputFormat", "application/json")
            parameter("srsName", "EPSG:4326")
            parameter("count", "50")
            // EPSG:4326 in WFS 2.0 is lat,lon.
            parameter("bbox", "$minLat,$minLon,$maxLat,$maxLon,urn:ogc:def:crs:EPSG::4326")
        } ?: return null

        return body["features"].array
            .filter { it["properties"]["namespace"].string == RIJKSMONUMENTEN }
            .mapNotNull { feature ->
                val coordinates = feature["geometry"]["coordinates"].array
                val lon = coordinates.getOrNull(0).double
                val lat = coordinates.getOrNull(1).double
                if (lon != null && lat != null) lon to lat else null
            }
            .any { point -> footprint.any { ring -> contains(ring, point) } }
    }

    companion object {
        const val SOURCE = "RCE Monumentenregister"
        private const val RIJKSMONUMENTEN = "nlps-rijksmonumenten"

        /** Ray casting point-in-polygon on (lon, lat) pairs. */
        internal fun contains(ring: List<Pair<Double, Double>>, point: Pair<Double, Double>): Boolean {
            val (x, y) = point
            var inside = false
            var j = ring.lastIndex
            for (i in ring.indices) {
                val (xi, yi) = ring[i]
                val (xj, yj) = ring[j]
                if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside
                j = i
            }
            return inside
        }
    }
}
