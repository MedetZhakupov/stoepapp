package app.stoep.imports

import org.slf4j.LoggerFactory
import java.io.InputStream
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.sql.Connection
import java.sql.Date
import java.sql.Timestamp
import java.time.Instant
import java.time.LocalDate
import java.util.zip.ZipInputStream
import javax.sql.DataSource

/**
 * Loads the Leefbaarometer 3.0 measurement of 2020 (Ministerie van BZK, CC0) into PostGIS: buurt polygons with their
 * score, and each municipality's score. The buurt GeoPackage is the first entry of the open-data zip, so the download
 * is read only up to it. Scores come from the CSVs, because the GeoPackage holds names and shapes only.
 */
class LeefbaarometerImport(
    private val dataSource: DataSource,
    private val sources: Sources = Sources(),
) {
    /** Where the open data lives; tests point these at recorded files. */
    data class Sources(
        val zip: () -> InputStream = { download(ZIP_URL) },
        val buurtCsv: () -> InputStream = { download(BUURT_CSV_URL) },
        val gemeenteCsv: () -> InputStream = { download(GEMEENTE_CSV_URL) },
    )

    private val log = LoggerFactory.getLogger(LeefbaarometerImport::class.java)

    /** Replaces the liveability tables in one transaction and returns how many buurten were loaded. */
    fun run(): Int {
        val buurtScores = scores(sources.buurtCsv, "bu_code", "bu_naam")
        val municipalityScores = scores(sources.gemeenteCsv, "gm_code", "gm_naam")
        log.info("Read {} buurt and {} municipality scores for {}", buurtScores.size, municipalityScores.size, YEAR)

        val gpkg = Files.createTempFile("leefbaarometer-buurt", ".gpkg")
        try {
            extractBuurtGeoPackage(sources.zip(), gpkg)
            return dataSource.connection.use { connection ->
                connection.autoCommit = false
                try {
                    val loaded = load(connection, gpkg, buurtScores, municipalityScores)
                    connection.commit()
                    loaded
                } catch (e: Exception) {
                    connection.rollback()
                    throw e
                }
            }
        } finally {
            Files.deleteIfExists(gpkg)
        }
    }

    private fun load(
        connection: Connection,
        gpkg: Path,
        buurtScores: Map<String, Score>,
        municipalityScores: Map<String, Score>,
    ): Int {
        connection.createStatement().use {
            it.execute("TRUNCATE liveability_buurt, liveability_municipality")
        }
        connection.prepareStatement("INSERT INTO liveability_municipality (code, name, score) VALUES (?, ?, ?)").use { statement ->
            municipalityScores.forEach { (code, score) ->
                statement.setString(1, code)
                statement.setString(2, score.name)
                statement.setDouble(3, score.value)
                statement.addBatch()
            }
            statement.executeBatch()
        }

        var loaded = 0
        connection.prepareStatement(
            """
            INSERT INTO liveability_buurt (code, name, municipality_code, score, geom)
            VALUES (?, ?, ?, ?, ST_Multi(ST_CollectionExtract(ST_MakeValid(ST_SetSRID(ST_GeomFromWKB(?), 28992)), 3)))
            """.trimIndent(),
        ).use { statement ->
            GeoPackage.read(gpkg, BUURT_TABLE, listOf("bu_code", "bu_naam")) { attributes, wkb ->
                val code = attributes[0] ?: return@read
                // A buurt without a published score (under 100 residents) is left out.
                val score = buurtScores[code] ?: return@read
                statement.setString(1, code)
                statement.setString(2, attributes[1])
                statement.setString(3, municipalityCode(code))
                statement.setDouble(4, score.value)
                statement.setBytes(5, wkb)
                statement.addBatch()
                if (++loaded % 1000 == 0) statement.executeBatch()
            }
            statement.executeBatch()
        }

        connection.prepareStatement(
            """
            INSERT INTO layer_import (layer, source, as_of, row_count, imported_at) VALUES ('liveability', ?, ?, ?, ?)
            ON CONFLICT (layer) DO UPDATE SET source = EXCLUDED.source, as_of = EXCLUDED.as_of,
                row_count = EXCLUDED.row_count, imported_at = EXCLUDED.imported_at
            """.trimIndent(),
        ).use { statement ->
            statement.setString(1, "Leefbaarometer 3.0, meting $YEAR (BZK, CC0)")
            statement.setDate(2, Date.valueOf(LocalDate.of(YEAR, 1, 1)))
            statement.setInt(3, loaded)
            statement.setTimestamp(4, Timestamp.from(Instant.now()))
            statement.executeUpdate()
        }
        log.info("Loaded {} buurten", loaded)
        return loaded
    }

    private class Score(val value: Double, val name: String?)

    /** The 2020 score per area code; `NA` (suppressed for small areas) is left out. */
    private fun scores(open: () -> InputStream, codeColumn: String, nameColumn: String): Map<String, Score> =
        open().bufferedReader().use { reader ->
            Csv.rows(reader.lineSequence())
                .filter { it["jaar"] == YEAR.toString() }
                .mapNotNull { row -> row["lbm"]?.toDoubleOrNull()?.let { row.getValue(codeColumn) to Score(it, row[nameColumn]) } }
                .toMap()
        }

    companion object {
        const val YEAR = 2020
        private const val BUURT_TABLE = "buurt 2020"
        private const val DATASET = "https://data.overheid.nl/sites/default/files/dataset/f37c3649-cc52-4e48-a864-870ae42807a2/resources"
        const val ZIP_URL = "$DATASET/lbom.zip"
        const val BUURT_CSV_URL = "$DATASET/Leefbaarometer%203.0%20-%20meting%202020%20-%20scores%20buurt.csv"
        const val GEMEENTE_CSV_URL = "$DATASET/Leefbaarometer%203.0%20-%20meting%202020%20-%20scores%20gemeente.csv"

        /** `BU03630000` belongs to `GM0363`. */
        fun municipalityCode(buurtCode: String) = "GM" + buurtCode.substring(2, 6)

        /** Copies the buurt GeoPackage out of the zip and stops reading, so the large grid files are never downloaded. */
        internal fun extractBuurtGeoPackage(zip: InputStream, target: Path) {
            ZipInputStream(zip).use { entries ->
                while (true) {
                    val entry = entries.nextEntry ?: error("No buurt GeoPackage in the Leefbaarometer zip")
                    if (entry.name.endsWith("/buurt 2020.gpkg") || entry.name == "buurt 2020.gpkg") {
                        Files.copy(entries, target, StandardCopyOption.REPLACE_EXISTING)
                        return
                    }
                }
            }
        }

        private val client: HttpClient = HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NORMAL).build()

        /** Streams a download; the import job has no request timeout because the zip is large. */
        fun download(url: String): InputStream {
            val response = client.send(
                HttpRequest.newBuilder(URI(url)).header("User-Agent", "Stoep/0.1 (+https://stoep.app)").GET().build(),
                HttpResponse.BodyHandlers.ofInputStream(),
            )
            check(response.statusCode() == 200) { "$url responded ${response.statusCode()}" }
            return response.body()
        }
    }
}
