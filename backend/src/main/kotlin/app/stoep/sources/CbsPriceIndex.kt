package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import java.time.LocalDate
import java.time.LocalDateTime

/**
 * CBS price index of existing owner-occupied homes (table 85773NED, 2020 = 100, national, monthly, keyless).
 * Used to move the buurt's average WOZ value from its value date to today.
 */
class CbsPriceIndex(
    private val http: HttpClient,
    private val baseUrl: String = "https://opendata.cbs.nl/ODataApi/odata/85773NED",
) {
    /** The index at [valueYear]-01 and at the newest month CBS has published. */
    data class Change(val valueYear: Int, val atValueDate: Double, val latest: Double, val latestMonth: String, val asOf: LocalDate?) {
        val factor get() = latest / atValueDate
    }

    /** `null` when CBS has no index for that January or no newer month. */
    suspend fun change(valueYear: Int): Change? {
        val body = http.getJson(SOURCE, "$baseUrl/TypedDataSet") {
            parameter("\$format", "json")
            parameter("\$select", "Perioden,PrijsindexVerkoopprijzen_1")
            parameter("\$filter", "Perioden ge '${valueYear}MM01'")
        } ?: return null
        // The table also holds quarters (`2026KW03`) and years; only whole months are used.
        val months = body["value"].array.mapNotNull { row ->
            val period = row["Perioden"].string?.takeIf { MONTH.matches(it) } ?: return@mapNotNull null
            row["PrijsindexVerkoopprijzen_1"].double?.let { period to it }
        }.sortedBy { it.first }
        val start = months.firstOrNull { it.first == "${valueYear}MM01" } ?: return null
        val (latestMonth, latest) = months.last()
        if (latestMonth <= start.first) return null
        return Change(valueYear, start.second, latest, latestMonth, modified())
    }

    private suspend fun modified(): LocalDate? {
        val body = http.getJson(SOURCE, "$baseUrl/TableInfos") { parameter("\$format", "json") }
        return body["value"].array.firstOrNull()["Modified"].string
            ?.let { runCatching { LocalDateTime.parse(it).toLocalDate() }.getOrNull() }
    }

    companion object {
        const val SOURCE = "CBS Prijsindex bestaande koopwoningen"
        private val MONTH = Regex("\\d{4}MM\\d{2}")
    }
}
