package app.stoep.sources

import app.stoep.report.Address
import app.stoep.report.AddressCandidate
import io.ktor.client.HttpClient
import io.ktor.client.request.parameter
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.decodeFromJsonElement

/**
 * PDOK Locatieserver: the national address search (BAG-based). Public, free, no API key.
 * Mirrors `Stoep/Networking/PDOKLocatieserver.swift`.
 */
class Locatieserver(
    private val http: HttpClient,
    private val baseUrl: String = "https://api.pdok.nl/bzk/locatieserver/search/v3_1",
) {
    /** One address result. Field names follow PDOK's Dutch schema. */
    @Suppress("PropertyName")
    @Serializable
    data class Document(
        val weergavenaam: String,
        val adresseerbaarobject_id: String? = null,
        val centroide_ll: String? = null,
        val straatnaam: String? = null,
        val huisnummer: Int? = null,
        val huisletter: String? = null,
        val huisnummertoevoeging: String? = null,
        val postcode: String? = null,
        val woonplaatsnaam: String? = null,
        val buurtcode: String? = null,
        val buurtnaam: String? = null,
    ) {
        /** `centroide_ll` is WKT, `POINT(lon lat)`. */
        val coordinate: Pair<Double, Double>?
            get() {
                val match = POINT.matchEntire(centroide_ll ?: return null) ?: return null
                val lon = match.groupValues[1].toDoubleOrNull() ?: return null
                val lat = match.groupValues[2].toDoubleOrNull() ?: return null
                return lat to lon
            }

        /** House letter and addition as one suffix: "A", "2", "A-2". */
        val suffix: String?
            get() = listOfNotNull(huisletter, huisnummertoevoeging).filter { it.isNotEmpty() }
                .takeIf { it.isNotEmpty() }?.joinToString("-")

        val candidate: AddressCandidate?
            get() {
                val bagId = adresseerbaarobject_id ?: return null
                val (lat, lon) = coordinate ?: return null
                return AddressCandidate(bagId, weergavenaam, lat, lon)
            }

        val address: Address?
            get() {
                val bagId = adresseerbaarobject_id ?: return null
                val (lat, lon) = coordinate ?: return null
                return Address(
                    bagId = bagId, street = straatnaam ?: return null, number = (huisnummer ?: return null).toString(),
                    suffix = suffix, postcode = postcode, city = woonplaatsnaam.orEmpty(), lat = lat, lon = lon,
                    buurtCode = buurtcode, buurtName = buurtnaam,
                )
            }
    }

    /** Typeahead, tuned for partial input. */
    suspend fun suggest(text: String, rows: Int = 8): List<Document> =
        get("suggest", listOf("q" to text, "fq" to "type:adres", "rows" to "$rows", "fl" to FIELDS))

    /** Full-text search for a complete address. */
    suspend fun search(text: String, rows: Int = 10): List<Document> =
        get("free", listOf("q" to text, "fq" to "type:adres", "rows" to "$rows", "fl" to FIELDS))

    /** The address for a BAG verblijfsobject ID. */
    suspend fun address(bagId: String): Document? = get(
        "free",
        listOf("q" to "*:*", "fq" to "type:adres", "fq" to "adresseerbaarobject_id:$bagId", "rows" to "1", "fl" to FIELDS),
    ).firstOrNull()

    private suspend fun get(path: String, query: List<Pair<String, String>>): List<Document> {
        val body = http.getJson(SOURCE, "$baseUrl/$path") {
            query.forEach { (name, value) -> parameter(name, value) }
        } ?: return emptyList()
        return body["response"]["docs"].array.map { upstreamJson.decodeFromJsonElement<Document>(it) }
    }

    companion object {
        const val SOURCE = "PDOK Locatieserver"
        private val POINT = Regex("""POINT\(([-\d.]+) ([-\d.]+)\)""")
        private val FIELDS = listOf(
            "weergavenaam", "adresseerbaarobject_id", "centroide_ll", "straatnaam", "huisnummer", "huisletter",
            "huisnummertoevoeging", "postcode", "woonplaatsnaam", "buurtcode", "buurtnaam",
        ).joinToString(",")
    }
}
