package app.stoep.sources

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import javax.sql.DataSource

/** Leefbaarometer score of the buurt around an address and of its municipality, both on the 1–5 scale. */
data class LiveabilityScore(val score: Double, val cityAvg: Double, val asOf: LocalDate)

/** Where liveability scores come from. The PostGIS implementation reads what `importLayers` loaded. */
interface LiveabilityLookup {
    /** `null` when no buurt covers the point or its score is not published (areas with under 100 residents). */
    suspend fun at(lat: Double, lon: Double): LiveabilityScore?
}

/**
 * Leefbaarometer 3.0 (Ministerie van BZK, CC0), measurement 2020. Matches by location, not by buurt code: the open
 * scores use the 2020 CBS buurt boundaries and codes, which have since changed (Amsterdam was renumbered), so the
 * code in the address does not find them.
 */
class PostgisLiveability(private val dataSource: DataSource) : LiveabilityLookup {
    override suspend fun at(lat: Double, lon: Double): LiveabilityScore? = withContext(Dispatchers.IO) {
        dataSource.connection.use { connection ->
            connection.prepareStatement(QUERY).use { statement ->
                statement.setDouble(1, lon)
                statement.setDouble(2, lat)
                statement.executeQuery().use { rows ->
                    if (!rows.next()) return@use null
                    LiveabilityScore(
                        score = round2(rows.getDouble(1)),
                        cityAvg = round2(rows.getDouble(2)),
                        asOf = rows.getDate(3).toLocalDate(),
                    )
                }
            }
        }
    }

    companion object {
        /** Two decimals are all the scale resolves; the app shows one. */
        private fun round2(value: Double) = Math.round(value * 100) / 100.0

        const val SOURCE = "Leefbaarometer 3.0 (BZK)"

        private val QUERY = """
            SELECT b.score, m.score, i.as_of
            FROM liveability_buurt b
            JOIN liveability_municipality m ON m.code = b.municipality_code
            JOIN layer_import i ON i.layer = 'liveability'
            WHERE ST_Contains(b.geom, ST_Transform(ST_SetSRID(ST_MakePoint(?, ?), 4326), 28992))
            LIMIT 1
        """.trimIndent()
    }
}
