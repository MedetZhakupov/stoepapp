package app.stoep.resolve

import java.net.URI
import java.net.URLDecoder
import java.nio.charset.StandardCharsets

/** The address part of a shared listing link. */
data class ParsedListingAddress(
    val street: String,
    val number: String,
    val suffix: String? = null,
    val city: String? = null,
) {
    /** Free-text query for address search, e.g. "Keizersgracht 123 A, Amsterdam". */
    val query: String
        get() = buildString {
            append("$street $number")
            suffix?.let { append(" ${it.uppercase()}") }
            city?.let { append(", $it") }
        }
}

/**
 * Extracts street, house number and city from the path of a listing URL.
 * Stoep never requests the listing page: everything here comes from the URL path alone.
 * Port of `Shared/ListingURLParser.swift`; keep the two in step.
 */
object ListingUrlParser {
    fun parse(url: String): ParsedListingAddress? {
        val uri = runCatching { URI(url.trim()) }.getOrNull() ?: return null
        if (uri.scheme?.startsWith("http") != true) return null
        val segments = (uri.rawPath ?: return null).split('/')
            .filter { it.isNotEmpty() }
            .map { runCatching { URLDecoder.decode(it, StandardCharsets.UTF_8) }.getOrDefault(it).lowercase() }

        for (index in segments.indices.reversed()) {
            val address = parseAddressSegment(segments[index]) ?: continue
            return address.copy(city = city(before = index, segments = segments))
        }
        return null
    }

    private val propertyTypePrefixes = listOf(
        "appartement", "huis", "woning", "studio", "kamer", "penthouse", "benedenwoning", "bovenwoning",
        "maisonnette", "woonboot", "apartment", "house", "room", "parkeergelegenheid", "bouwgrond",
    )

    private val nonCitySegments = setOf(
        "detail", "koop", "huur", "te-koop", "te-huur", "for-sale", "for-rent", "nl", "en", "aanbod",
        "apartment-for-rent", "house-for-rent", "apartments", "houses", "woningen", "listing", "listings",
    )

    private val addressPattern = Regex("""(?<street>[\p{L}'.]+(?:-[\p{L}'.]+)*)-(?<number>\d{1,5})(?:-(?<suffix>[\p{L}\d]{1,4}))?""")
    private val cityPattern = Regex("""\p{L}+(?:-\p{L}+)*""")

    private fun parseAddressSegment(segment: String): ParsedListingAddress? {
        var slug = segment
        propertyTypePrefixes.firstOrNull { slug.startsWith("$it-") }?.let { slug = slug.removePrefix("$it-") }
        // Listing IDs sit before or after the address slug.
        slug = slug.replace(Regex("""^\d{5,}-"""), "").replace(Regex("""-\d{5,}$"""), "")

        val match = addressPattern.matchEntire(slug) ?: return null
        val streetWords = match.groups["street"]!!.value.split('-')
        // A bare number after a property type ("huis-12345") is an ID, not an address.
        if (streetWords.isEmpty() || streetWords.all { it in propertyTypePrefixes }) return null

        return ParsedListingAddress(
            street = titleCased(streetWords),
            number = match.groups["number"]!!.value,
            suffix = match.groups["suffix"]?.value,
        )
    }

    private fun city(before: Int, segments: List<String>): String? {
        for (candidate in segments.subList(0, before).asReversed()) {
            if (candidate in nonCitySegments) continue
            if (!cityPattern.matches(candidate)) continue
            return titleCased(candidate.split('-'))
        }
        return null
    }

    private fun titleCased(words: List<String>) = words.joinToString(" ") { word ->
        word.replaceFirstChar { it.uppercase() }
    }
}
