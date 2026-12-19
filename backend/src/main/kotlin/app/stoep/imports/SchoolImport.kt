package app.stoep.imports

import app.stoep.sources.Locatieserver
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.slf4j.LoggerFactory
import java.io.InputStream
import java.sql.Date
import java.sql.Timestamp
import java.time.Instant
import java.time.LocalDate
import javax.sql.DataSource

/**
 * Loads every funded school location from DUO's open education data (CC BY 4.0) into PostGIS: primary (`adressen_bo`),
 * secondary (`adressen_vo`) and special (`adressen_so`) vestigingen. DUO publishes addresses without coordinates, so
 * each postcode and house number is looked up in the BAG through the PDOK Locatieserver (public domain). A vestiging
 * that cannot be placed is skipped and counted in the log.
 */
class SchoolImport(
    private val dataSource: DataSource,
    private val locatieserver: Locatieserver,
    private val sources: Sources = Sources(),
    private val today: LocalDate = LocalDate.now(),
) {
    /** Where the open data lives; tests point these at recorded files. */
    data class Sources(
        val primary: () -> InputStream = { LeefbaarometerImport.download(PRIMARY_URL) },
        val secondary: () -> InputStream = { LeefbaarometerImport.download(SECONDARY_URL) },
        val special: () -> InputStream = { LeefbaarometerImport.download(SPECIAL_URL) },
    )

    /** A vestiging as DUO lists it, before it has coordinates. */
    data class Vestiging(
        val id: String,
        val name: String,
        val type: String,
        val levels: List<String>,
        val denomination: String,
        val postcode: String,
        val houseNumber: Int,
    )

    private val log = LoggerFactory.getLogger(SchoolImport::class.java)

    /** Replaces the school table in one transaction and returns how many schools were loaded. */
    suspend fun run(): Int {
        val vestigingen = read(sources.primary, ::primary) + read(sources.secondary, ::secondary) + read(sources.special, ::special)
        log.info("Read {} vestigingen", vestigingen.size)

        // Many vestigingen share an address, so each address is looked up once. A few requests at a time.
        val gate = Semaphore(PARALLEL_LOOKUPS)
        val located = coroutineScope {
            vestigingen.map { it.postcode to it.houseNumber }.distinct().map { address ->
                async { gate.withPermit { address to locate(address.first, address.second) } }
            }.awaitAll().toMap()
        }
        val placed = vestigingen.mapNotNull { v -> located[v.postcode to v.houseNumber]?.let { v to it } }
        log.info("Located {} of {} vestigingen; {} could not be placed in the BAG", placed.size, vestigingen.size, vestigingen.size - placed.size)
        check(placed.size >= vestigingen.size * MIN_LOCATED) { "Only ${placed.size} of ${vestigingen.size} schools could be located: PDOK down?" }

        dataSource.connection.use { connection ->
            connection.autoCommit = false
            try {
                connection.createStatement().use { it.execute("TRUNCATE school") }
                connection.prepareStatement(
                    """
                    INSERT INTO school (id, name, type, levels, denomination, lat, lon, geom)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ST_SetSRID(ST_MakePoint(?, ?), 4326))
                    ON CONFLICT (id) DO NOTHING
                    """.trimIndent(),
                ).use { statement ->
                    placed.forEach { (v, point) ->
                        statement.setString(1, v.id)
                        statement.setString(2, v.name)
                        statement.setString(3, v.type)
                        statement.setString(4, v.levels.joinToString(","))
                        statement.setString(5, denominationCode(v.denomination))
                        statement.setDouble(6, point.first)
                        statement.setDouble(7, point.second)
                        statement.setDouble(8, point.second)
                        statement.setDouble(9, point.first)
                        statement.addBatch()
                    }
                    statement.executeBatch()
                }
                connection.prepareStatement(
                    """
                    INSERT INTO layer_import (layer, source, as_of, row_count, imported_at) VALUES ('schools', ?, ?, ?, ?)
                    ON CONFLICT (layer) DO UPDATE SET source = EXCLUDED.source, as_of = EXCLUDED.as_of,
                        row_count = EXCLUDED.row_count, imported_at = EXCLUDED.imported_at
                    """.trimIndent(),
                ).use { statement ->
                    statement.setString(1, "DUO Open Onderwijsdata: adressen_bo, adressen_vo, adressen_so (CC BY 4.0)")
                    statement.setDate(2, Date.valueOf(today))
                    statement.setInt(3, placed.size)
                    statement.setTimestamp(4, Timestamp.from(Instant.now()))
                    statement.executeUpdate()
                }
                connection.commit()
            } catch (e: Exception) {
                connection.rollback()
                throw e
            }
        }
        return placed.size
    }

    private suspend fun locate(postcode: String, houseNumber: Int): Pair<Double, Double>? {
        val docs = try {
            locatieserver.search("$postcode $houseNumber", rows = 5)
        } catch (e: Exception) {
            log.warn("Could not look up {} {}: {}", postcode, houseNumber, e.message)
            return null
        }
        // The search is fuzzy; only an address with this postcode and number counts. Suffixes (13A) are close enough.
        val doc = docs.firstOrNull { it.postcode == postcode && it.huisnummer == houseNumber } ?: return null
        return doc.coordinate?.let { (lat, lon) -> lat to lon }
    }

    private fun read(open: () -> InputStream, parse: (Map<String, String>) -> Vestiging?): List<Vestiging> =
        open().bufferedReader().use { reader -> Csv.rows(reader.lineSequence()).mapNotNull(parse).toList() }

    companion object {
        const val PRIMARY_URL = "https://onderwijsdata.duo.nl/dataset/786f12ea-6224-42fd-ab72-de4d7d879535/resource/dcc9c9a5-6d01-410b-967f-810557588ba4/download/vestigingenbo.csv"
        const val SECONDARY_URL = "https://onderwijsdata.duo.nl/dataset/c8e6ffdd-cc2b-44ee-880f-0ff03f72e868/resource/5187f8d5-ff9c-4284-8e06-4311f0354956/download/vestigingenvo.csv"
        const val SPECIAL_URL = "https://onderwijsdata.duo.nl/dataset/033ab279-8e6f-44a2-8455-6ad42147762f/resource/8f0f1639-712d-4adb-bb59-cabd43730dc8/download/vestigingenso.csv"
        private const val PARALLEL_LOOKUPS = 8
        private const val MIN_LOCATED = 0.9

        fun primary(row: Map<String, String>) = vestiging(row, "primary", emptyList())

        fun special(row: Map<String, String>) = vestiging(row, "special", emptyList())

        fun secondary(row: Map<String, String>): Vestiging? {
            val levels = levels(row["ONDERWIJSSTRUCTUUR"].orEmpty())
            val type = if ("havo" in levels || "vwo" in levels) "secondary_havo_vwo" else "secondary_vmbo"
            return vestiging(row, type, levels)
        }

        private fun vestiging(row: Map<String, String>, type: String, levels: List<String>): Vestiging? {
            val id = row["VESTIGINGSCODE"]?.trim().orEmpty()
            val name = row["VESTIGINGSNAAM"]?.trim().orEmpty()
            val postcode = row["POSTCODE"]?.replace(" ", "")?.uppercase().orEmpty()
            // "13-A", "13 A" and "13A" all start with the house number.
            val houseNumber = HOUSE_NUMBER.find(row["HUISNUMMER-TOEVOEGING"].orEmpty().trim())?.value?.toIntOrNull()
            if (id.isEmpty() || name.isEmpty() || !POSTCODE.matches(postcode) || houseNumber == null) return null
            return Vestiging(id, name, type, levels, row["DENOMINATIE"].orEmpty().trim(), postcode, houseNumber)
        }

        private val HOUSE_NUMBER = Regex("^\\d+")
        private val POSTCODE = Regex("\\d{4}[A-Z]{2}")

        /** DUO's `ONDERWIJSSTRUCTUUR`, e.g. `VBO/MAVO/HAVO` → `vmbo, havo`. */
        internal fun levels(structure: String): List<String> = structure.split('/').mapNotNull {
            when (it.trim().uppercase()) {
                "VBO", "MAVO" -> "vmbo"
                "PRO" -> "pro"
                "HAVO" -> "havo"
                "VWO" -> "vwo"
                "BRUGJAAR" -> "bridge"
                else -> null
            }
        }.distinct()

        /** DUO's denomination text as a code the app translates; anything not listed is `other`. */
        internal fun denominationCode(text: String): String? {
            val value = text.trim().lowercase()
            return when {
                value.isEmpty() -> null
                value == "openbaar" -> "public"
                value.startsWith("rooms-katholiek") -> "roman_catholic"
                value.startsWith("protestants-christelijk") -> "protestant"
                value.startsWith("gereformeerd") || value == "reformatorisch" -> "reformed"
                value == "islamitisch" -> "islamic"
                value == "antroposofisch" -> "anthroposophic"
                value == "interconfessioneel" -> "interconfessional"
                value == "algemeen bijzonder" -> "general_special"
                else -> "other"
            }
        }
    }
}
