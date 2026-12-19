package app.stoep

import app.stoep.cache.InMemoryReportCache
import app.stoep.cache.connectDataSource
import app.stoep.imports.Csv
import app.stoep.imports.SchoolImport
import app.stoep.report.Report
import app.stoep.report.School
import app.stoep.sources.Locatieserver
import app.stoep.sources.NearbySchools
import app.stoep.sources.PoliceSafety
import app.stoep.sources.PostgisSchools
import app.stoep.sources.SchoolLookup
import app.stoep.sources.upstreamClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import io.ktor.server.testing.testApplication
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonObject
import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

private val clock = Clock.fixed(Instant.parse("2026-12-19T12:00:00Z"), ZoneOffset.UTC)

/** Registered crime (police open data, recorded 2026-12-19) and DUO schools (excerpts of the open CSVs). No network. */
class SafetyTest {
    private val fixtures = Fixtures()
    private val police = PoliceSafety(upstreamClient(fixtures.engine), clock)

    @Test
    fun buurtFiguresAreCrimesPerThousandResidentsNextToTheCity() = runTest {
        val figures = assertNotNull(police.at("BU0363AC02"))
        val safety = figures.safety
        assertEquals("buurt", safety.level)
        assertEquals(1825, safety.residents)
        // 2025: 287 registered, 6 of them road accidents, which are not crimes: 281 over 1,825 residents.
        assertEquals(154.0, safety.per1000)
        // Amsterdam: (81,314 - 5,294 accidents) over 934,526 residents.
        assertEquals(81.3, safety.cityAvgPer1000)
        // 251 - 12 accidents = 239 in 2024; 281 is more than 10% higher.
        assertEquals("up", safety.trend)
        assertEquals(LocalDate.parse("2026-11-16"), figures.asOf)
        assertEquals(emptyList(), fixtures.unmatched)
    }

    @Test
    fun topCategoriesAreCodesWithTheirShareOfAllCrimes() = runTest {
        val top = assertNotNull(police.at("BU0363AC02")).safety.topCategories
        assertEquals(3, top.size)
        assertEquals(top.sortedByDescending { it.sharePct }, top)
        assertTrue(top.all { it.code.matches(Regex("[a-z_]+")) && it.code != "other" }, "$top")
        assertTrue(top.sumOf { it.sharePct } <= 100.0)
    }

    @Test
    fun trendNeedsEnoughCrimesAndMoreThanTenPercent() {
        assertEquals("up", PoliceSafety.trend(120, 100))
        assertEquals("down", PoliceSafety.trend(89, 100))
        assertEquals("flat", PoliceSafety.trend(105, 100))
        assertNull(PoliceSafety.trend(30, 19))
    }

    @Test
    fun categoriesMappedToTheSameCodeAreMergedAndUnknownOnesDropped() {
        val top = PoliceSafety.topCategories(
            mapOf("1.4.6" to 10, "1.4.7" to 15, "1.2.3" to 20, "2.6.4" to 90, "2.2.1" to 5),
            total = 200,
        )
        assertEquals(listOf("robbery" to 12.5, "bicycle_theft" to 10.0, "vandalism" to 2.5), top.map { it.code to it.sharePct })
    }

    /** A MockEngine for one area: crime rows per code and residents per code; everything else 404s. */
    private fun police(crime: Map<String, Int?>, residents: Map<String, Int>): PoliceSafety {
        val engine = MockEngine { request ->
            val filter = request.url.parameters["\$filter"].orEmpty()
            val code = Regex("'((?:BU|WK|GM)[0-9A-Z]+) *'").find(filter)?.groupValues?.get(1)
            val body = when (request.url.host) {
                "dataderden.cbs.nl" -> when {
                    request.url.encodedPath.endsWith("/TableInfos") -> """{"value":[{"Modified":"2026-11-16T02:00:00"}]}"""
                    else -> crime[code]?.let { total ->
                        """{"value":[{"SoortMisdrijf":"0.0.0 ","Perioden":"2025JJ00","GeregistreerdeMisdrijven_1":$total},
                            {"SoortMisdrijf":"1.2.3 ","Perioden":"2025JJ00","GeregistreerdeMisdrijven_1":${total / 2}}]}"""
                    } ?: """{"value":[{"SoortMisdrijf":"0.0.0 ","Perioden":"2025JJ00","GeregistreerdeMisdrijven_1":null}]}"""
                }
                else -> """{"value":[{"AantalInwoners_5":${residents[code] ?: "null"}}]}"""
            }
            respond(body, HttpStatusCode.OK, headersOf(HttpHeaders.ContentType, "application/json"))
        }
        return PoliceSafety(upstreamClient(engine), clock)
    }

    @Test
    fun aTinyBuurtFallsBackToItsWijk() = runTest {
        val safety = assertNotNull(
            police(
                crime = mapOf("BU0363AC09" to 3, "WK0363AC" to 400, "GM0363" to 90_000),
                residents = mapOf("BU0363AC09" to 80, "WK0363AC" to 5_000, "GM0363" to 900_000),
            ).at("BU0363AC09"),
        ).safety
        assertEquals("wijk", safety.level)
        assertEquals(5_000, safety.residents)
        assertEquals(80.0, safety.per1000)
        assertEquals(100.0, safety.cityAvgPer1000)
        assertNull(safety.trend, "Only one year published")
    }

    @Test
    fun nothingIsReportedWhenNeitherBuurtNorWijkIsBigEnoughOrPublished() = runTest {
        assertNull(
            police(
                crime = mapOf("BU0363AC09" to 3, "WK0363AC" to 4),
                residents = mapOf("BU0363AC09" to 80, "WK0363AC" to 150),
            ).at("BU0363AC09"),
        )
        // The police hide a buurt's total (null) and the wijk has no residents figure.
        assertNull(police(crime = mapOf("BU0363AC09" to null, "WK0363AC" to null), residents = emptyMap()).at("BU0363AC09"))
        assertNull(police(crime = emptyMap(), residents = emptyMap()).at("not-a-code"))
    }
}

class SchoolImportTest {
    private fun csv(name: String) = Csv.rows(fixture(name)!!.lineSequence()).toList()

    @Test
    fun primarySchoolsKeepTheirHouseNumberAndLetterOutOfTheAddress() {
        val schools = csv("duo-vestigingenbo.csv").mapNotNull(SchoolImport::primary)
        assertEquals(4, schools.size)
        val jordaan = schools.first { it.id == "20VA00" }
        assertEquals("Openbare Basisschool Jordaan", jordaan.name)
        assertEquals("primary", jordaan.type)
        assertEquals("1016RX", jordaan.postcode)
        assertEquals(99, jordaan.houseNumber)
        // "1-A" is house number 1.
        assertEquals(1, schools.first { it.id == "13CD00" }.houseNumber)
    }

    @Test
    fun secondarySchoolsAreTypedByTheLevelsTheyTeach() {
        val schools = csv("duo-vestigingenvo.csv").mapNotNull(SchoolImport::secondary).associateBy { it.id }
        assertEquals("secondary_havo_vwo", schools.getValue("21AB00").type)
        assertEquals(listOf("vwo"), schools.getValue("21AB00").levels)
        // A broad school teaches every level and counts as havo/vwo, but says so.
        assertEquals("secondary_havo_vwo", schools.getValue("16PS18").type)
        assertEquals(listOf("vmbo", "havo", "vwo"), schools.getValue("16PS18").levels)
        assertEquals("secondary_vmbo", schools.getValue("25EF03").type)
        assertEquals("secondary_vmbo", schools.getValue("16TS06").type)
        assertEquals(listOf("bridge"), schools.getValue("16TS06").levels)
    }

    @Test
    fun specialSchoolsAndDenominationCodes() {
        assertEquals(listOf("special", "special"), csv("duo-vestigingenso.csv").mapNotNull(SchoolImport::special).map { it.type })
        assertEquals("roman_catholic", SchoolImport.denominationCode("Rooms-Katholiek"))
        assertEquals("public", SchoolImport.denominationCode("Openbaar"))
        assertEquals("reformed", SchoolImport.denominationCode("Gereformeerd vrijgemaakt / Eva"))
        assertEquals("other", SchoolImport.denominationCode("Samenwerking PC, RK"))
        assertNull(SchoolImport.denominationCode(""))
    }

    @Test
    fun aRowWithoutAUsableAddressIsSkipped() {
        assertNull(SchoolImport.primary(mapOf("VESTIGINGSCODE" to "00AA00", "VESTIGINGSNAAM" to "X", "POSTCODE" to "", "HUISNUMMER-TOEVOEGING" to "1")))
        assertNull(SchoolImport.primary(mapOf("VESTIGINGSCODE" to "00AA00", "VESTIGINGSNAAM" to "X", "POSTCODE" to "1015CW", "HUISNUMMER-TOEVOEGING" to "A")))
    }

    // PostGIS tests: set TEST_DATABASE_URL (e.g. `postgresql://stoep:stoep@127.0.0.1:5432/stoep_test`).
    private fun withDatabase(block: suspend (javax.sql.DataSource) -> Unit) {
        val url = System.getenv("TEST_DATABASE_URL")?.takeIf { it.isNotBlank() }
        if (url == null) {
            System.err.println("TEST_DATABASE_URL is not set: the PostGIS school test did not run")
            return
        }
        connectDataSource(url).use { dataSource -> runTest { block(dataSource) } }
    }

    private fun loadSchools(dataSource: javax.sql.DataSource, extraPrimary: String = ""): Int {
        val fixtures = Fixtures()
        val sources = SchoolImport.Sources(
            primary = { (fixture("duo-vestigingenbo.csv")!! + extraPrimary).byteInputStream() },
            secondary = { fixture("duo-vestigingenvo.csv")!!.byteInputStream() },
            special = { fixture("duo-vestigingenso.csv")!!.byteInputStream() },
        )
        var loaded = 0
        runTest { loaded = SchoolImport(dataSource, Locatieserver(upstreamClient(fixtures.engine)), sources, LocalDate.parse("2026-12-19")).run() }
        return loaded
    }

    @Test
    fun importLocatesSchoolsAndLookupFindsThemByDistance() = withDatabase { dataSource ->
        // Ten vestigingen, all in Amsterdam; the unplaced one is dropped, so a re-run replaces rather than adds.
        assertEquals(10, loadSchools(dataSource))
        assertEquals(10, loadSchools(dataSource))

        // Keizersgracht 130C.
        val nearby = assertNotNull(PostgisSchools(dataSource).near(52.37668716, 4.88663056))
        assertEquals(LocalDate.parse("2026-12-19"), nearby.asOf)
        val byId = nearby.schools.associateBy { it.id }
        // Theo Thijssen is 3-400 m away, Jordaan about 700 m; Barlaeus (secondary) is further out but within 3 km.
        assertTrue(byId.getValue("20YA00").distanceM in 100..500, "${byId["20YA00"]}")
        assertTrue(byId.getValue("20VA00").distanceM in 500..1000)
        assertEquals("secondary_havo_vwo", byId.getValue("21AB00").type)
        assertEquals(listOf("vwo"), byId.getValue("21AB00").levels)
        assertEquals("public", byId.getValue("20YA00").denomination)
        assertEquals(nearby.schools.sortedBy { it.distanceM }, nearby.schools)
        assertEquals(nearby.schools.count { it.distanceM <= 1000 }, nearby.within1km)
        // Far outside the Jordaan, only the closest group is within reach: nothing.
        assertEquals(emptyList(), assertNotNull(PostgisSchools(dataSource).near(53.2, 6.5)).schools)
    }

    @Test
    fun unplacedVestigingenAreSkipped() = withDatabase { dataSource ->
        val unplaced = "\"X\",\"1\",\"99ZZ\",\"99ZZ00\",\"Nergens\",\"Straat\",\"1\",\"9999ZZ\",\"X\",\"1\",\"X\",\"Openbaar\"" + ",\"\"".repeat(19) + "\n"
        assertEquals(10, loadSchools(dataSource, unplaced))
    }

    @Test
    fun radiusAndCapPerGroup() {
        fun school(id: String, type: String, m: Int) = School(id, id, type, distanceM = m)
        val sorted = listOf(
            school("p1", "primary", 200), school("s1", "secondary_vmbo", 800), school("p2", "primary", 1400),
            school("p3", "primary", 1600), school("s2", "secondary_havo_vwo", 2900), school("sp", "special", 1499),
        )
        assertEquals(listOf("p1", "s1", "p2", "sp", "s2"), PostgisSchools.select(sorted).map { it.id })
        val many = (1..10).map { school("p$it", "primary", it * 100) } + (1..10).map { school("s$it", "secondary_vmbo", it * 100 + 50) }
        assertEquals(12, PostgisSchools.select(many.sortedBy { it.distanceM }).size)
    }
}

class SchoolsSafetyReportTest {
    private val bagId = "0363010001025354"
    private val apple = FakeApple()

    private val schools = object : SchoolLookup {
        override suspend fun near(lat: Double, lon: Double) = NearbySchools(
            listOf(
                School("20YA00", "Theo Thijssen", "primary", denomination = "public", distanceM = 350),
                School("21AB00", "Barlaeus Gymnasium", "secondary_havo_vwo", levels = listOf("vwo"), distanceM = 1600),
            ),
            within1km = 1,
            asOf = LocalDate.parse("2026-12-19"),
        )
    }

    private fun api(fixtures: Fixtures = Fixtures(), schools: SchoolLookup? = this.schools, block: suspend io.ktor.server.testing.ApplicationTestBuilder.() -> Unit) = testApplication {
        application { stoep(Dependencies.create(upstreamClient(fixtures.engine), Config(), InMemoryReportCache(), null, apple.verifier(), schools, clock)) }
        block()
        assertEquals(emptyList(), fixtures.unmatched)
    }

    private suspend fun io.ktor.client.statement.HttpResponse.report() = apiJson.decodeFromString<Report>(bodyAsText())

    @Test
    fun withAPassTheReportHoldsSchoolsAndSafetyAndTheTeasersCountThem() = api {
        val report = client.get("/v1/report/$bagId") { header(PASS_HEADER, apple.transaction()) }.report()
        assertEquals(listOf("20YA00", "21AB00"), report.pass?.schools?.map { it.id })
        assertEquals(154.0, report.pass?.safety?.per1000)
        assertEquals(1, report.free.teasers.schoolsWithin1km)
        assertEquals(true, report.free.teasers.safetyAvailable)
        assertEquals(listOf("schools", "safety"), report.sources.map { it.section }.filter { it == "schools" || it == "safety" })
        assertEquals(LocalDate.parse("2026-12-19"), report.sources.single { it.section == "schools" }.asOf)
        assertEquals(LocalDate.parse("2026-11-16"), report.sources.single { it.section == "safety" }.asOf)
    }

    @Test
    fun withoutAPassNeitherSectionLeavesTheServerButTheSourcesAndTeasersDo() = api {
        val response = client.get("/v1/report/$bagId")
        val body = response.bodyAsText()
        val json = apiJson.parseToJsonElement(body).jsonObject
        assertTrue(!json.containsKey("pass"))
        assertTrue("Theo Thijssen" !in body && "per1000" !in body && "topCategories" !in body)
        val report = apiJson.decodeFromString<Report>(body)
        assertEquals(1, report.free.teasers.schoolsWithin1km)
        assertEquals(true, report.free.teasers.safetyAvailable)
        assertTrue(report.sources.any { it.section == "schools" } && report.sources.any { it.section == "safety" })
    }

    @Test
    fun withoutADatabaseThereAreNoSchools() = api(schools = null) {
        val report = client.get("/v1/report/$bagId") { header(PASS_HEADER, apple.transaction()) }.report()
        assertNull(report.pass?.schools)
        assertNull(report.free.teasers.schoolsWithin1km)
        assertTrue(report.sources.none { it.section == "schools" })
    }

    @Test
    fun anOutageAtThePoliceLeavesSafetyUnavailableAndTheRestIntact() = api(Fixtures(failingHosts = setOf("dataderden.cbs.nl"))) {
        val report = client.get("/v1/report/$bagId") { header(PASS_HEADER, apple.transaction()) }.report()
        assertNull(report.pass?.safety)
        assertNull(report.free.teasers.safetyAvailable)
        assertEquals("unavailable", report.sources.single { it.section == "safety" }.status)
        assertEquals(2, report.pass?.schools?.size)
    }
}
