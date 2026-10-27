package app.stoep.sources

import app.stoep.report.NearbyPlace
import app.stoep.report.NearbySearch
import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.JsonElement
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * "Around you": the nearest places of each kind, each kind looked up on its own so dense areas can't crowd one out.
 * Tram, bus and metro stops come from Mapbox Tilequery (Streets v8 `transit_stop_label`); train stations,
 * supermarkets and parks from the Mapbox Search Box category API. Needs `MAPBOX_SERVER_TOKEN`.
 * Primary schools come from DUO (spec v2 step 6), not from here.
 */
class MapboxNearby(
    private val http: HttpClient,
    private val token: String,
    private val tilequeryUrl: String = "https://api.mapbox.com/v4/mapbox.mapbox-streets-v8/tilequery",
    private val searchBoxUrl: String = "https://api.mapbox.com/search/searchbox/v1/category",
) {
    /** Every place found, plus which kinds were searched and how far, so "none within 1 km" can be shown. */
    data class Nearby(val places: List<NearbyPlace>, val searched: List<NearbySearch>) {
        val isPartial: Boolean get() = searched.any { it.status == NearbySearch.UNAVAILABLE }
    }

    val isEnabled: Boolean get() = token.isNotBlank()

    suspend fun places(lat: Double, lon: Double): Nearby? {
        if (!isEnabled) return null
        val lookups: List<Pair<List<Category>, suspend () -> List<NearbyPlace>>> = listOf(
            TRANSIT to { transit(lat, lon) },
            listOf(TRAIN) to { searchBox("train_station", lat, lon, TRAIN) { it.maki == "rail" } },
            listOf(SUPERMARKET) to { searchBox("supermarket", lat, lon, SUPERMARKET) { it.maki == "grocery" && !it.isGenericName } },
            listOf(PARK) to { searchBox("park", lat, lon, PARK) { it.maki == "park" && "outdoors" in it.categories } },
        )
        val results = coroutineScope {
            lookups.map { (categories, lookup) ->
                async {
                    try {
                        categories to Result.success(lookup())
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        categories to Result.failure<List<NearbyPlace>>(e)
                    }
                }
            }.awaitAll()
        }
        // Nothing came back at all: let the report mark the whole section unavailable.
        results.firstOrNull { it.second.isFailure }?.let { first ->
            if (results.all { it.second.isFailure }) throw first.second.exceptionOrNull()!!
        }
        return Nearby(
            places = results.flatMap { it.second.getOrDefault(emptyList()) }.sortedBy { it.distanceM },
            searched = results.flatMap { (categories, result) ->
                categories.map { NearbySearch(it.type, it.radiusM, if (result.isFailure) NearbySearch.UNAVAILABLE else null) }
            },
        )
    }

    private suspend fun transit(lat: Double, lon: Double): List<NearbyPlace> {
        val body = http.getJson(SOURCE, "$tilequeryUrl/$lon,$lat.json") {
            parameter("radius", TRANSIT.maxOf { it.radiusM })
            parameter("limit", 50)
            parameter("layers", "transit_stop_label")
            parameter("dedupe", true)
            parameter("access_token", token)
        } ?: return emptyList()
        val places = body["features"].array.mapNotNull { feature ->
            val properties = feature["properties"]
            val category = TRANSIT.firstOrNull { it.type == transitType(properties["mode"].string) } ?: return@mapNotNull null
            val name = properties["name"].string?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val distance = properties["tilequery"]["distance"].double ?: return@mapNotNull null
            val (placeLon, placeLat) = coordinates(feature) ?: return@mapNotNull null
            category to NearbyPlace(category.type, name, distance.roundToInt(), placeLat, placeLon)
        }
        return TRANSIT.flatMap { category -> nearest(places.filter { it.first == category }.map { it.second }, category) }
    }

    private suspend fun searchBox(
        canonicalId: String,
        lat: Double,
        lon: Double,
        category: Category,
        keep: (Poi) -> Boolean,
    ): List<NearbyPlace> {
        val body = http.getJson(SOURCE, "$searchBoxUrl/$canonicalId") {
            parameter("proximity", "$lon,$lat")
            parameter("origin", "$lon,$lat")
            parameter("limit", 10)
            parameter("language", "nl")
            parameter("access_token", token)
        } ?: return emptyList()
        val places = body["features"].array.mapNotNull { feature ->
            val poi = Poi(feature)
            if (!keep(poi)) return@mapNotNull null
            val name = poi.name ?: return@mapNotNull null
            val (placeLon, placeLat) = coordinates(feature) ?: return@mapNotNull null
            // Search Box reports the distance from `origin`; fall back to measuring it.
            val distance = poi.distance ?: metres(lat, lon, placeLat, placeLon)
            NearbyPlace(category.type, name, distance.roundToInt(), placeLat, placeLon)
        }
        return nearest(places, category)
    }

    /** The nearest few within the radius, one per name and at least 300 m apart for stations (one entrance each). */
    private fun nearest(places: List<NearbyPlace>, category: Category): List<NearbyPlace> {
        val kept = mutableListOf<NearbyPlace>()
        for (place in places.filter { it.distanceM <= category.radiusM }.sortedBy { it.distanceM }) {
            if (kept.size == category.limit) break
            if (kept.any { it.name.equals(place.name, ignoreCase = true) }) continue
            if (category.minSpacingM > 0 && kept.any { metres(it.lat!!, it.lon!!, place.lat!!, place.lon!!) < category.minSpacingM }) continue
            kept += place
        }
        return kept
    }

    private class Poi(feature: JsonElement) {
        private val properties = feature["properties"]
        val name: String? = properties["name"].string?.takeIf { it.isNotBlank() }
        val maki: String? = properties["maki"].string
        val categories: List<String> = properties["poi_category_ids"].array.mapNotNull { it.string }
        val distance: Double? = properties["distance"].double

        /** Search Box sometimes names a shop after its category ("Grocery store"). */
        val isGenericName: Boolean get() = name?.lowercase() in GENERIC_NAMES
    }

    /** A kind of place, how far we look and how many we keep. */
    data class Category(val type: String, val radiusM: Int, val limit: Int, val minSpacingM: Int = 0)

    companion object {
        const val SOURCE = "Mapbox"

        val TRAIN = Category("train", radiusM = 3000, limit = 2, minSpacingM = 300)
        val TRANSIT = listOf(
            Category("metro", radiusM = 1000, limit = 2),
            Category("tram", radiusM = 1000, limit = 2),
            Category("bus", radiusM = 1000, limit = 2),
        )
        val SUPERMARKET = Category("supermarket", radiusM = 1000, limit = 3)
        val PARK = Category("park", radiusM = 1500, limit = 2)

        private val GENERIC_NAMES = setOf("grocery store", "supermarket", "supermarkt", "park")

        internal fun transitType(mode: String?) = when (mode) {
            "metro_rail" -> "metro"
            "light_rail", "tram" -> "tram"
            "bus" -> "bus"
            else -> null
        }

        private fun coordinates(feature: JsonElement): Pair<Double, Double>? {
            val point = feature["geometry"]["coordinates"].array
            val lon = point.getOrNull(0).double ?: return null
            val lat = point.getOrNull(1).double ?: return null
            return lon to lat
        }

        /** Great-circle distance in metres. */
        internal fun metres(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
            fun rad(degrees: Double) = degrees * PI / 180
            val dLat = rad(lat2 - lat1)
            val dLon = rad(lon2 - lon1)
            val a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2)
            return 6_371_000 * 2 * atan2(sqrt(a), sqrt(1 - a))
        }
    }
}
