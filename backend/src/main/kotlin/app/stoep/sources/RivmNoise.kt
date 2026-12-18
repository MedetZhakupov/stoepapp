package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlin.math.roundToInt

/**
 * Road-traffic noise (Lden, dB) at a point, from RIVM's Atlas Leefomgeving (keyless, Public Domain Mark): a
 * GetFeatureInfo on the same raster layer the app draws as the Noise map layer, so the number matches the map.
 */
class RivmNoise(
    private val http: HttpClient,
    private val wmsUrl: String = "https://data.rivm.nl/geo/alo/wms",
    private val layer: String = LDEN_ROAD_2020,
) {
    /** Lden in whole dB, or `null` where the map has no value (outside the mapped noise contours). */
    suspend fun lden(lat: Double, lon: Double): Int? {
        // A 101×101 px window of about 110 m around the point; the centre pixel (50, 50) is the point itself.
        val body = http.getJson(SOURCE, wmsUrl) {
            parameter("service", "WMS")
            parameter("version", "1.3.0")
            parameter("request", "GetFeatureInfo")
            parameter("layers", layer)
            parameter("query_layers", layer)
            parameter("crs", "EPSG:4326")
            // WMS 1.3.0 with EPSG:4326 is lat,lon order.
            parameter("bbox", "${fmt(lat - HALF_WINDOW)},${fmt(lon - HALF_WINDOW)},${fmt(lat + HALF_WINDOW)},${fmt(lon + HALF_WINDOW)}")
            parameter("width", "101")
            parameter("height", "101")
            parameter("i", "50")
            parameter("j", "50")
            parameter("info_format", "application/json")
        } ?: throw UpstreamException(SOURCE, 404)

        val value = body["features"].array.firstNotNullOfOrNull { it["properties"]["GRAY_INDEX"].double } ?: return null
        // The raster uses small values or NaN for "no data"; real contours start at 35 dB.
        return if (value.isNaN() || value < MIN_DB) null else value.roundToInt()
    }

    companion object {
        const val SOURCE = "RIVM Atlas Leefomgeving"
        const val LDEN_ROAD_2020 = "rivm_20220601_Geluid_lden_wegverkeer_2020"
        private const val HALF_WINDOW = 0.0005
        private const val MIN_DB = 35.0

        private fun fmt(degrees: Double) = "%.6f".format(java.util.Locale.ROOT, degrees)
    }
}
