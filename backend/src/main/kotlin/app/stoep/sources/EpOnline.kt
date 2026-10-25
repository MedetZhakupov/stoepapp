package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.header
import io.ktor.http.HttpHeaders
import java.time.LocalDate

/** Registered energy labels from EP-Online (RVO), API v5. Needs `EP_ONLINE_API_KEY`. */
class EpOnline(
    private val http: HttpClient,
    private val apiKey: String,
    private val baseUrl: String = "https://public.ep-online.nl/api/v5",
) {
    data class Label(val label: String, val registeredOn: LocalDate?)

    val isEnabled: Boolean get() = apiKey.isNotBlank()

    /** The most recently registered label, or `null` when the address has none. */
    suspend fun label(verblijfsobjectId: String): Label? {
        if (!isEnabled) return null
        val body = http.getJson(SOURCE, "$baseUrl/PandEnergielabel/AdresseerbaarObject/$verblijfsobjectId") {
            header(HttpHeaders.Authorization, apiKey)
        } ?: return null
        return body.array
            .mapNotNull { entry ->
                val label = entry["Energieklasse"].string?.trim()?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
                // Registratiedatum is "2021-05-03T00:00:00" (no zone).
                val date = entry["Registratiedatum"].string?.take(10)?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
                Label(label, date)
            }
            .maxByOrNull { it.registeredOn ?: LocalDate.MIN }
    }

    companion object {
        const val SOURCE = "EP-Online"
    }
}
