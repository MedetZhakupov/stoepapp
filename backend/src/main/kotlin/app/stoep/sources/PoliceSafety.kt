package app.stoep.sources

import app.stoep.report.CrimeCategory
import app.stoep.report.Safety
import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlinx.serialization.json.JsonObject
import java.time.Clock
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs
import kotlin.math.roundToInt

data class SafetyFigures(val safety: Safety, val asOf: LocalDate?)

/**
 * Registered crime in the buurt of an address, from the police's open data "Geregistreerde misdrijven; soort misdrijf,
 * wijk, buurt, jaarcijfers" (table 47018NED on the CBS StatLine API for the police, CC BY 4.0), over residents from CBS
 * Kerncijfers wijken en buurten (also CC BY 4.0). Both are keyless.
 *
 * The figure is crimes recorded per 1,000 residents in the newest year the police have published, next to the
 * municipality's. Road accidents (`1.3.1`) are not crimes and are left out of both. A buurt with fewer than
 * [MIN_RESIDENTS] residents swings too much from year to year, so its wijk is used instead (`level: wijk`); if that is
 * also too small, or the police publish nothing for it, the section is `null`.
 */
class PoliceSafety(
    private val http: HttpClient,
    private val clock: Clock = Clock.systemUTC(),
    private val crimeUrl: String = "https://dataderden.cbs.nl/ODataApi/odata/$CRIME_TABLE",
    private val cbsUrl: String = "https://opendata.cbs.nl/ODataApi/odata",
) {
    private val modified = ConcurrentHashMap<String, LocalDate>()

    /** `null` when the police publish nothing usable for the buurt or its wijk. */
    suspend fun at(buurtCode: String): SafetyFigures? {
        if (!BUURT_CODE.matches(buurtCode)) return null
        val municipality = "GM" + buurtCode.substring(2, 6)
        val wijk = "WK" + buurtCode.substring(2, 8)
        val years = (clock.instant().atZone(ZoneOffset.UTC).year - 1 downTo clock.instant().atZone(ZoneOffset.UTC).year - 3).toList()

        for ((code, level) in listOf(buurtCode to "buurt", wijk to "wijk")) {
            val byYear = crime(code, years)
            // The newest year in which the police published a total for this area.
            val year = years.firstOrNull { byYear[it]?.total != null } ?: continue
            val current = byYear.getValue(year)
            val residents = residents(code, year) ?: continue
            if (residents < MIN_RESIDENTS) continue

            val city = crime(municipality, listOf(year))[year]?.total ?: return null
            val cityResidents = residents(municipality, year) ?: return null
            if (cityResidents <= 0) return null

            val total = current.total ?: continue
            val previous = byYear[year - 1]?.total
            return SafetyFigures(
                Safety(
                    level = level,
                    residents = residents,
                    per1000 = round1(total * 1000.0 / residents),
                    cityAvgPer1000 = round1(city * 1000.0 / cityResidents),
                    trend = previous?.let { trend(total, it) },
                    topCategories = topCategories(current.byCategory, total),
                ),
                asOf = asOf(),
            )
        }
        return null
    }

    /** Crimes of one area, per year. */
    private class Year(val total: Int?, val byCategory: Map<String, Int>)

    private suspend fun crime(code: String, years: List<Int>): Map<Int, Year> {
        val periods = years.joinToString(" or ") { "Perioden eq '${it}JJ00'" }
        val body = http.getJson(SOURCE, "$crimeUrl/TypedDataSet") {
            parameter("\$format", "json")
            parameter("\$filter", "WijkenEnBuurten eq '${key(code)}' and ($periods)")
            parameter("\$select", "SoortMisdrijf,Perioden,GeregistreerdeMisdrijven_1")
            parameter("\$top", "1000")
        } ?: return emptyMap()
        val rows = body["value"].array.mapNotNull { it as? JsonObject }
            .mapNotNull { row ->
                val year = row["Perioden"].string?.take(4)?.toIntOrNull() ?: return@mapNotNull null
                val category = row["SoortMisdrijf"].string?.trim() ?: return@mapNotNull null
                Triple(year, category, row["GeregistreerdeMisdrijven_1"].int) // `null`: not published
            }
        return rows.groupBy { it.first }.mapValues { (_, yearRows) ->
            val counts = yearRows.mapNotNull { (_, category, count) -> count?.let { category to it } }.toMap()
            // Accidents are in the published total but are not crimes.
            val total = counts[TOTAL]?.let { it - (counts[ACCIDENTS] ?: 0) }
            Year(total, counts.filterKeys { it != TOTAL && it != ACCIDENTS })
        }
    }

    /** Residents on 1 January of the year, from the Kerncijfers table of that year (the newest if there is none yet). */
    private suspend fun residents(code: String, year: Int): Int? {
        val table = KERNCIJFERS[year] ?: KERNCIJFERS.getValue(KERNCIJFERS.keys.max())
        val body = http.getJson(CbsNeighbourhoods.SOURCE, "$cbsUrl/$table/TypedDataSet") {
            parameter("\$format", "json")
            parameter("\$filter", "WijkenEnBuurten eq '${key(code)}'")
            parameter("\$select", "WijkenEnBuurten,AantalInwoners_5")
        } ?: return null
        return (body["value"].array.firstOrNull() as? JsonObject)?.get("AantalInwoners_5").int
    }

    private suspend fun asOf(): LocalDate? {
        modified[CRIME_TABLE]?.let { return it }
        val body = http.getJson(SOURCE, "$crimeUrl/TableInfos") { parameter("\$format", "json") }
        val date = body["value"].array.firstOrNull()["Modified"].string
            ?.let { runCatching { LocalDateTime.parse(it).toLocalDate() }.getOrNull() }
        return date?.also { modified[CRIME_TABLE] = it }
    }

    companion object {
        const val SOURCE = "Politie, Geregistreerde misdrijven per wijk en buurt (via CBS); CBS Kerncijfers wijken en buurten"
        const val CRIME_TABLE = "47018NED"
        const val MIN_RESIDENTS = 200
        private const val TOTAL = "0.0.0"
        private const val ACCIDENTS = "1.3.1"
        private val BUURT_CODE = Regex("BU\\d{4}[0-9A-Z]{4}")

        /** Kerncijfers table per year; its residents are those of 1 January of that year. */
        private val KERNCIJFERS = mapOf(2025 to "86165NED", 2024 to "85984NED", 2023 to "85618NED")

        /** The police table pads wijk and municipality codes with spaces to 10 characters. */
        private fun key(code: String) = code.padEnd(10)

        private fun round1(value: Double) = (value * 10).roundToInt() / 10.0

        /** More than 10% either way counts; a year with under 20 crimes is too small to call. */
        internal fun trend(now: Int, before: Int): String? = when {
            before < 20 -> null
            now > before * 1.1 -> "up"
            now < before * 0.9 -> "down"
            else -> "flat"
        }

        /** The three most common kinds as a share of all crimes, merged where several police categories map to one code. */
        internal fun topCategories(counts: Map<String, Int>, total: Int): List<CrimeCategory> {
            if (total <= 0) return emptyList()
            return counts.entries.groupBy({ CATEGORY_CODES[it.key] ?: "other" }, { it.value }).mapValues { it.value.sum() }
                .filterKeys { it != "other" }
                .entries.sortedByDescending { it.value }.take(3).filter { it.value > 0 }
                .map { CrimeCategory(it.key, round1(it.value * 100.0 / total)) }
        }

        /** Police category → the code the app writes a label for. Unlisted ones (environmental, administrative) count as `other`. */
        internal val CATEGORY_CODES = mapOf(
            "1.1.1" to "home_burglary", "1.1.2" to "shed_burglary", "1.2.1" to "theft_from_vehicle",
            "1.2.2" to "vehicle_theft", "1.2.3" to "bicycle_theft", "1.2.4" to "pickpocketing",
            "1.2.5" to "theft_from_vehicle", "1.4.1" to "sexual_offence", "1.4.2" to "homicide",
            "1.4.3" to "public_violence", "1.4.4" to "threat", "1.4.5" to "assault", "1.4.6" to "robbery",
            "1.4.7" to "robbery", "1.6.1" to "arson", "2.1.1" to "drug_alcohol_nuisance", "2.2.1" to "vandalism",
            "2.4.1" to "neighbour_dispute", "2.4.2" to "trespass", "2.5.1" to "business_burglary",
            "2.5.2" to "shoplifting", "3.1.1" to "drug_trade",
        )
    }
}
