package app.stoep

import app.stoep.cache.connectDataSource
import app.stoep.imports.Csv
import app.stoep.imports.GeoPackage
import app.stoep.imports.LeefbaarometerImport
import app.stoep.imports.TilesetPublisher
import app.stoep.sources.PostgisLiveability
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.time.LocalDate
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private fun bytes(name: String) = ImportTest::class.java.getResource("/fixtures/$name")!!.readBytes()

/** The Leefbaarometer files, read from recorded excerpts of the open data (buurt 2020, three buurten in Amsterdam and Delfzijl). */
class ImportTest {
    @Test
    fun csvHandlesQuotedCommasAndDoubledQuotes() {
        assertEquals(listOf("a", "b,c", "d\"e", ""), Csv.parseLine("""a,"b,c","d""e","""))
        val rows = Csv.rows(sequenceOf("x,y", "1,\"two, 2\"", "").filter { true }).toList()
        assertEquals(listOf(mapOf("x" to "1", "y" to "two, 2")), rows)
    }

    @Test
    fun geoPackageHeaderIsStrippedToWkb() {
        // 'GP', version 0, flags 0x03 (little-endian, envelope xy = 32 bytes), SRS 28992, envelope, then WKB.
        val wkb = byteArrayOf(1, 6, 0, 0, 0, 0, 0, 0, 0)
        val blob = byteArrayOf('G'.code.toByte(), 'P'.code.toByte(), 0, 3, 0x40, 0x71, 0, 0) + ByteArray(32) + wkb
        assertEquals(wkb.toList(), GeoPackage.wkb(blob)?.toList())
        val empty = byteArrayOf('G'.code.toByte(), 'P'.code.toByte(), 0, 0x11, 0, 0, 0, 0)
        assertNull(GeoPackage.wkb(empty))
    }

    @Test
    fun geoPackageFeaturesAreRead() {
        val file = Files.createTempFile("buurt", ".gpkg")
        try {
            Files.write(file, bytes("leefbaarometer-buurt-2020.gpkg"))
            val read = mutableListOf<Pair<List<String?>, Int>>()
            GeoPackage.read(file, "buurt 2020", listOf("bu_code", "bu_naam")) { attributes, wkb ->
                read += attributes to wkb[1].toInt()
            }
            // Every geometry is WKB type 6, a multipolygon.
            assertEquals(
                setOf(
                    listOf<String?>("BU03630201", "Leliegracht e.o.") to 6,
                    listOf<String?>("BU03630202", "Felix Meritisbuurt") to 6,
                    listOf<String?>("BU00100221", "Bosplan Tuikwerderrak") to 6,
                ),
                read.toSet(),
            )
        } finally {
            Files.deleteIfExists(file)
        }
    }

    @Test
    fun municipalityCodeFollowsFromTheBuurtCode() {
        assertEquals("GM0363", LeefbaarometerImport.municipalityCode("BU03630201"))
        assertEquals("GM0010", LeefbaarometerImport.municipalityCode("BU00100221"))
    }

    @Test
    fun zipReadingStopsAtTheBuurtGeoPackage() {
        val zip = ByteArrayOutputStream().also { out ->
            ZipOutputStream(out).use { zip ->
                zip.putNextEntry(ZipEntry("Leefbaarometer 3.0/buurt 2020.gpkg")); zip.write(bytes("leefbaarometer-buurt-2020.gpkg")); zip.closeEntry()
                zip.putNextEntry(ZipEntry("Leefbaarometer 3.0/grid 2020.gpkg")); zip.write(ByteArray(1_000)); zip.closeEntry()
            }
        }.toByteArray()
        val target = Files.createTempFile("buurt", ".gpkg")
        try {
            LeefbaarometerImport.extractBuurtGeoPackage(zip.inputStream(), target)
            assertEquals(bytes("leefbaarometer-buurt-2020.gpkg").toList(), Files.readAllBytes(target).toList())
        } finally {
            Files.deleteIfExists(target)
        }
    }

    /** Runs the PostGIS tests against `TEST_DATABASE_URL` (e.g. `postgresql://stoep:stoep@127.0.0.1:5432/stoep_test`). */
    private fun withDatabase(block: suspend (javax.sql.DataSource) -> Unit) {
        val url = System.getenv("TEST_DATABASE_URL")?.takeIf { it.isNotBlank() }
        if (url == null) {
            System.err.println("TEST_DATABASE_URL is not set: the PostGIS import test did not run")
            return
        }
        connectDataSource(url).use { dataSource -> runTest { block(dataSource) } }
    }

    private fun importFixtures(dataSource: javax.sql.DataSource): Int {
        val zip = ByteArrayOutputStream().also { out ->
            ZipOutputStream(out).use { zip ->
                zip.putNextEntry(ZipEntry("Leefbaarometer 3.0/buurt 2020.gpkg")); zip.write(bytes("leefbaarometer-buurt-2020.gpkg")); zip.closeEntry()
            }
        }.toByteArray()
        return LeefbaarometerImport(
            dataSource,
            LeefbaarometerImport.Sources(
                zip = { zip.inputStream() },
                buurtCsv = { bytes("leefbaarometer-buurt-scores.csv").inputStream() },
                gemeenteCsv = { bytes("leefbaarometer-gemeente-scores.csv").inputStream() },
            ),
        ).run()
    }

    @Test
    fun importLoadsScoredBuurtenAndFindsThemByLocation() = withDatabase { dataSource ->
        // Bosplan Tuikwerderrak has no published score, so only two of the three buurten are loaded. Twice, to show a re-run replaces.
        assertEquals(2, importFixtures(dataSource))
        assertEquals(2, importFixtures(dataSource))

        val lookup = PostgisLiveability(dataSource)
        // Keizersgracht 130C lies in Leliegracht e.o.; the open scores use 2020 codes, so only the location can find it.
        val score = assertNotNull(lookup.at(52.37668716, 4.88663056))
        assertEquals(4.62, score.score)
        assertEquals(4.18, score.cityAvg)
        assertEquals(LocalDate.parse("2020-01-01"), score.asOf)
        assertNull(lookup.at(51.9244, 4.4777), "Rotterdam is outside the loaded buurten")
    }

    @Test
    fun tilesetSourceHasOneWgs84FeatureWithAScorePerBuurt() = withDatabase { dataSource ->
        importFixtures(dataSource)
        val lines = String(TilesetPublisher.liveabilityGeoJsonLines(dataSource)).lines().filter { it.isNotBlank() }
        assertEquals(2, lines.size)
        val leliegracht = lines.map { Json.parseToJsonElement(it).jsonObject }.first { it["properties"]!!.jsonObject["code"]!!.jsonPrimitive.content == "BU03630201" }
        assertEquals("Feature", leliegracht["type"]!!.jsonPrimitive.content)
        assertEquals(4.618384969476288, leliegracht["properties"]!!.jsonObject["score"]!!.jsonPrimitive.double, 1e-9)
        val geometry = leliegracht["geometry"]!!.jsonObject
        assertTrue(geometry["type"]!!.jsonPrimitive.content in setOf("Polygon", "MultiPolygon"))
        // Longitude 4.88, latitude 52.37: converted from RD.
        var first: JsonArray = geometry["coordinates"]!!.jsonArray
        while (first[0] is JsonArray) first = first[0] as JsonArray
        assertEquals(4.88, first[0].jsonPrimitive.double, 0.05)
        assertEquals(52.37, first[1].jsonPrimitive.double, 0.05)
    }
}
