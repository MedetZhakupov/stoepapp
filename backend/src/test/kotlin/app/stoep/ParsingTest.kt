package app.stoep

import app.stoep.resolve.AddressResolver
import app.stoep.resolve.ListingUrlParser
import app.stoep.resolve.ParsedListingAddress
import app.stoep.sources.BagClient
import app.stoep.sources.Locatieserver
import app.stoep.sources.RceMonuments
import app.stoep.sources.upstreamClient
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonObject
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Same cases as StoepTests/ListingURLParserTests.swift and OpenDataStoepAPITests.swift. */
class ParsingTest {
    @Test
    fun parsesDetailUrlWithSuffix() {
        val address = ListingUrlParser.parse("https://www.example.nl/detail/koop/amsterdam/appartement-van-baerlestraat-45-2/43123456/")
        assertEquals(ParsedListingAddress("Van Baerlestraat", "45", "2", "Amsterdam"), address)
        assertEquals("Van Baerlestraat 45 2, Amsterdam", address?.query)
    }

    @Test
    fun parsesLegacyUrlWithLeadingId() {
        val address = ListingUrlParser.parse("https://www.example.nl/koop/amstelveen/huis-43123456-dorpsstraat-20/")
        assertEquals(ParsedListingAddress("Dorpsstraat", "20", null, "Amstelveen"), address)
    }

    @Test
    fun parsesMultiWordCity() {
        val address = ListingUrlParser.parse("https://example.com/koop/den-haag/huis-laan-van-meerdervoort-100/")
        assertEquals("Den Haag", address?.city)
        assertEquals("Laan Van Meerdervoort", address?.street)
    }

    @Test
    fun returnsNullWithoutAddress() {
        assertNull(ListingUrlParser.parse("https://www.example.nl/zoeken/koop?selected_area=amsterdam"))
        assertNull(ListingUrlParser.parse("ftp://example.nl/koop/amsterdam/keizersgracht-1/"))
    }

    @Test
    fun findsHouseNumberButNotPostcode() {
        assertEquals(123, AddressResolver.houseNumber("Keizersgracht 123, 1015CJ Amsterdam"))
        assertEquals(123, AddressResolver.houseNumber("1015 CJ Keizersgracht 123A"))
        assertEquals(45, AddressResolver.houseNumber("Van Baerlestraat 45-2 Amsterdam"))
        assertNull(AddressResolver.houseNumber("Keizersgracht Amsterdam"))
    }

    private fun doc(id: String, number: Int, letter: String? = null, addition: String? = null, city: String = "Amsterdam") =
        Locatieserver.Document(
            weergavenaam = "x", adresseerbaarobject_id = id, centroide_ll = "POINT(4.87815 52.35795)",
            straatnaam = "Van Baerlestraat", huisnummer = number, huisletter = letter, huisnummertoevoeging = addition,
            postcode = "1071AP", woonplaatsnaam = city,
        )

    @Test
    fun combinesLetterAndAddition() {
        assertEquals("A-2", doc("1", 45, "A", "2").suffix)
        assertEquals("H", doc("1", 45, addition = "H").suffix)
        assertNull(doc("1", 45).suffix)
    }

    @Test
    fun filtersNearMissesByHouseNumberAndSuffix() {
        val docs = listOf(
            doc("a", 45, addition = "H"),
            doc("b", 45, addition = "1"),
            doc("c", 20, "A", "2"),
            doc("d", 45, city = "Haarlem"),
        )
        assertEquals(listOf("a", "b", "d"), AddressResolver.matches(docs, 45, null, null).map { it.bagId })
        assertEquals(listOf("b"), AddressResolver.matches(docs, 45, "1", "Amsterdam").map { it.bagId })
    }

    @Test
    fun primaryUsePrefersHomes() {
        assertEquals("woonfunctie", BagClient.primaryUse("kantoorfunctie,woonfunctie"))
        assertEquals("kantoorfunctie", BagClient.primaryUse("kantoorfunctie"))
        assertNull(BagClient.primaryUse(null))
    }

    @Test
    fun monumentPointMustLieInsideTheFootprint() = runTest {
        val pand123 = apiJson.parseToJsonElement(fixture("bag-pand-9500a3cb-f56a-577c-b1dd-dc95d5d907fd.json")!!).jsonObject
        val footprint = BagClient.outerRings(pand123["geometry"])
        assertEquals(1, footprint.size)

        val matching = RceMonuments(upstreamClient(Fixtures(rceFixture = "rce-points-keizersgracht-123.json").engine))
        assertEquals(true, matching.isMonument(footprint))

        // Keizersgracht 130's monument point lies outside Keizersgracht 123's footprint.
        val elsewhere = RceMonuments(upstreamClient(Fixtures(rceFixture = "rce-points-keizersgracht-130.json").engine))
        assertEquals(false, elsewhere.isMonument(footprint))
    }

    @Test
    fun dotEnvFillsInMissingEnvironment() {
        val file = File.createTempFile("stoep", ".env").apply {
            writeText("# comment\nEP_ONLINE_API_KEY=from-file\nMAPBOX_SERVER_TOKEN=\"pk.quoted\"\nPORT=9090\n")
            deleteOnExit()
        }
        val config = Config.load(env = mapOf("EP_ONLINE_API_KEY" to "from-env", "BAG_API_KEY" to ""), dotEnv = file)
        assertEquals("from-env", config.epOnlineApiKey)
        assertEquals("pk.quoted", config.mapboxServerToken)
        assertEquals(9090, config.port)
        assertTrue(config.bagApiKey.isEmpty())
        assertFalse(Config.load(env = emptyMap(), dotEnv = File("does-not-exist")).epOnlineApiKey.isNotEmpty())
    }
}
