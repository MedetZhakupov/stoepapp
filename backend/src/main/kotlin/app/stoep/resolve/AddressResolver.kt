package app.stoep.resolve

import app.stoep.report.AddressCandidate
import app.stoep.sources.Locatieserver

/** `/v1/resolve` and `/v1/suggest`: shared links and typed text to BAG address candidates. */
class AddressResolver(private val locatieserver: Locatieserver) {
    suspend fun resolveUrl(url: String): List<AddressCandidate> {
        val parsed = ListingUrlParser.parse(url) ?: return emptyList()
        val docs = locatieserver.search(parsed.query)
        return matches(docs, number = parsed.number.toIntOrNull(), suffix = parsed.suffix, city = parsed.city)
    }

    suspend fun resolveQuery(query: String): List<AddressCandidate> {
        if (query.isBlank()) return emptyList()
        return matches(locatieserver.search(query), number = houseNumber(query), suffix = null, city = null)
    }

    suspend fun suggest(partial: String): List<AddressCandidate> {
        if (partial.isBlank()) return emptyList()
        return locatieserver.suggest(partial).mapNotNull { it.candidate }
    }

    companion object {
        /**
         * Keeps results with the searched house number (and suffix/city when known), since PDOK's
         * full-text search also returns near misses. Falls back to the top results if nothing matches exactly.
         */
        fun matches(docs: List<Locatieserver.Document>, number: Int?, suffix: String?, city: String?): List<AddressCandidate> {
            var filtered = docs
            if (number != null) filtered = filtered.filter { it.huisnummer == number }
            if (city != null) {
                val sameCity = filtered.filter { it.woonplaatsnaam.equals(city, ignoreCase = true) }
                if (sameCity.isNotEmpty()) filtered = sameCity
            }
            if (suffix != null) {
                val sameSuffix = filtered.filter { normalized(it.suffix) == normalized(suffix) }
                if (sameSuffix.isNotEmpty()) filtered = sameSuffix
            }
            val pool = if (filtered.isEmpty() && number == null) docs else filtered
            return pool.mapNotNull { it.candidate }.take(5)
        }

        private val HOUSE_NUMBER = Regex("""(?:^|\D)(\d{1,5})(?!\d)(?!\s?[A-Za-z]{2}\b)""")

        /** First house number in free text, skipping the digits of a postcode ("1015 CJ" / "1015CJ"). */
        fun houseNumber(text: String): Int? =
            HOUSE_NUMBER.findAll(text).firstNotNullOfOrNull { it.groupValues[1].toIntOrNull() }

        private fun normalized(suffix: String?) = suffix.orEmpty().lowercase().filter { it.isLetterOrDigit() }
    }
}
