package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.roundToInt

/**
 * Neighbourhood numbers from CBS Kerncijfers wijken en buurten (OData v3, keyless).
 *
 * Each yearly table fills in over time (income lands about two years late), so the newest
 * table is read first and empty fields fall back to older tables.
 */
class CbsNeighbourhoods(
    private val http: HttpClient,
    private val baseUrl: String = "https://opendata.cbs.nl/ODataApi/odata",
    /** Newest first: 2025, 2024, 2023. */
    private val tables: List<String> = listOf("86165NED", "85984NED", "85618NED"),
) {
    data class Figures(
        val households: Int?,
        val familiesPct: Double?,
        val ownerOccupiedPct: Double?,
        val avgIncomeEur: Int?,
        val asOf: LocalDate?,
    )

    private val modified = ConcurrentHashMap<String, LocalDate>()

    /** `null` when no table has a row for the buurt code. */
    suspend fun figures(buurtCode: String): Figures? = coroutineScope {
        val rows = tables.map { table -> async { table to row(table, buurtCode) } }.awaitAll()
            .mapNotNull { (table, row) -> row?.let { table to it } }
        if (rows.isEmpty()) return@coroutineScope null

        fun first(field: String) = rows.firstNotNullOfOrNull { (_, row) -> row[field]?.double }

        // Both parts of a percentage come from the same year.
        val familiesPct = rows.firstNotNullOfOrNull { (_, row) ->
            val total = row["HuishoudensTotaal"]?.double
            val withChildren = row["HuishoudensMetKinderen"]?.double
            if (total != null && withChildren != null && total > 0) round1(withChildren / total * 100) else null
        }
        Figures(
            households = first("HuishoudensTotaal")?.roundToInt(),
            familiesPct = familiesPct,
            ownerOccupiedPct = first("Koopwoningen"),
            // CBS reports income in thousands of euros.
            avgIncomeEur = first("GemiddeldInkomenPerInkomensontvanger")?.let { (it * 1000).roundToInt() },
            asOf = modified(rows.first().first),
        )
    }

    /** One table row, keyed without CBS's per-table `_NN` column suffixes. */
    private suspend fun row(table: String, buurtCode: String): Map<String, JsonElement>? {
        require(BUURT_CODE.matches(buurtCode)) { "Not a buurt code: $buurtCode" }
        val body = http.getJson(SOURCE, "$baseUrl/$table/TypedDataSet") {
            parameter("\$format", "json")
            parameter("\$filter", "WijkenEnBuurten eq '$buurtCode'")
        } ?: return null
        val row = body["value"].array.firstOrNull() as? JsonObject ?: return null
        return row.mapKeys { (key, _) -> key.replace(COLUMN_SUFFIX, "") }
    }

    private suspend fun modified(table: String): LocalDate? {
        modified[table]?.let { return it }
        val body = http.getJson(SOURCE, "$baseUrl/$table/TableInfos") { parameter("\$format", "json") }
        val date = body["value"].array.firstOrNull()["Modified"].string
            ?.let { runCatching { LocalDateTime.parse(it).toLocalDate() }.getOrNull() }
        return date?.also { modified[table] = it }
    }

    companion object {
        const val SOURCE = "CBS Kerncijfers wijken en buurten"
        private val COLUMN_SUFFIX = Regex("_\\d+$")
        private val BUURT_CODE = Regex("BU[0-9A-Z]{8}")

        private fun round1(value: Double) = (value * 10).roundToInt() / 10.0
    }
}
