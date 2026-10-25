package app.stoep.sources

import app.stoep.report.NearbyPlace
import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlin.math.roundToInt

/**
 * Nearby transit stops, shops, schools and parks from the Mapbox Streets tileset via the Tilequery API.
 * Needs `MAPBOX_SERVER_TOKEN`.
 */
class MapboxNearby(
    private val http: HttpClient,
    private val token: String,
    private val baseUrl: String = "https://api.mapbox.com/v4/mapbox.mapbox-streets-v8/tilequery",
) {
    val isEnabled: Boolean get() = token.isNotBlank()

    suspend fun places(lat: Double, lon: Double): List<NearbyPlace> {
        if (!isEnabled) return emptyList()
        val body = http.getJson(SOURCE, "$baseUrl/$lon,$lat.json") {
            parameter("radius", RADIUS_M)
            parameter("limit", 50)
            parameter("layers", "transit_stop_label,poi_label")
            parameter("dedupe", true)
            parameter("access_token", token)
        } ?: return emptyList()

        return body["features"].array
            .mapNotNull { feature ->
                val properties = feature["properties"]
                val name = properties["name"].string?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
                val distance = properties["tilequery"]["distance"].double ?: return@mapNotNull null
                val type = when (properties["tilequery"]["layer"].string) {
                    "transit_stop_label" -> transitType(properties["mode"].string)
                    "poi_label" -> poiType(properties["maki"].string)
                    else -> null
                } ?: return@mapNotNull null
                NearbyPlace(type, name, distance.roundToInt())
            }
            .distinctBy { it.type to it.name }
            .groupBy { it.type }
            .flatMap { (_, places) -> places.sortedBy { it.distanceM }.take(PER_TYPE) }
            .sortedBy { it.distanceM }
    }

    companion object {
        const val SOURCE = "Mapbox"
        private const val RADIUS_M = 1500
        private const val PER_TYPE = 2

        internal fun transitType(mode: String?) = when (mode) {
            "rail" -> "train"
            "metro_rail" -> "metro"
            "light_rail", "tram" -> "tram"
            "bus" -> "bus"
            else -> null
        }

        internal fun poiType(maki: String?) = when (maki) {
            "grocery" -> "supermarket"
            "school", "college" -> "school"
            "park" -> "park"
            else -> null
        }
    }
}
