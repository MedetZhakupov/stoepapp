package app.stoep.sources

import app.stoep.report.School
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import javax.sql.DataSource

/** Schools around an address, nearest first, and how many of every kind are within 1 km. */
data class NearbySchools(val schools: List<School>, val within1km: Int, val asOf: LocalDate)

/** Where nearby schools come from. The PostGIS implementation reads what `importSchools` loaded. */
interface SchoolLookup {
    suspend fun near(lat: Double, lon: Double): NearbySchools?
}

/**
 * DUO open education data (CC BY 4.0): every funded primary, secondary and special school location, loaded by
 * `importSchools`. Distances are straight-line metres. Primary and special schools are listed within
 * [PRIMARY_RADIUS_M], secondary within [SECONDARY_RADIUS_M] (children cycle further to those), at most [MAX_PER_GROUP]
 * of each group. Inspection verdicts are not included: see `docs/decisions.md`.
 */
class PostgisSchools(private val dataSource: DataSource) : SchoolLookup {
    override suspend fun near(lat: Double, lon: Double): NearbySchools? = withContext(Dispatchers.IO) {
        dataSource.connection.use { connection ->
            val asOf = connection.createStatement().use { statement ->
                statement.executeQuery("SELECT as_of FROM layer_import WHERE layer = 'schools'").use { rows ->
                    if (rows.next()) rows.getDate(1).toLocalDate() else null
                }
            } ?: return@use null // never imported: the section is not offered, like liveability

            val found = connection.prepareStatement(QUERY).use { statement ->
                statement.setDouble(1, lon)
                statement.setDouble(2, lat)
                statement.setDouble(3, lon)
                statement.setDouble(4, lat)
                statement.setInt(5, SECONDARY_RADIUS_M)
                statement.executeQuery().use { rows ->
                    buildList {
                        while (rows.next()) {
                            add(
                                School(
                                    id = rows.getString(1),
                                    name = rows.getString(2),
                                    type = rows.getString(3),
                                    levels = rows.getString(4).split(',').filter { it.isNotEmpty() }.takeIf { it.isNotEmpty() },
                                    denomination = rows.getString(5),
                                    distanceM = Math.round(rows.getDouble(6)).toInt(),
                                ),
                            )
                        }
                    }
                }
            }
            NearbySchools(select(found), found.count { it.distanceM <= 1_000 }, asOf)
        }
    }

    companion object {
        const val SOURCE = "DUO Open Onderwijsdata (CC BY 4.0)"
        const val PRIMARY_RADIUS_M = 1_500
        const val SECONDARY_RADIUS_M = 3_000
        const val MAX_PER_GROUP = 6

        /** Applies the per-group radius and cap to schools sorted by distance. */
        internal fun select(sorted: List<School>): List<School> {
            val (secondary, other) = sorted.partition { it.type.startsWith("secondary") }
            return (other.filter { it.distanceM <= PRIMARY_RADIUS_M }.take(MAX_PER_GROUP) +
                secondary.take(MAX_PER_GROUP)).sortedBy { it.distanceM }
        }

        private val QUERY = """
            SELECT id, name, type, levels, denomination,
                   ST_Distance(geom::geography, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography) AS distance
            FROM school
            WHERE ST_DWithin(geom::geography, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)
            ORDER BY distance
            LIMIT 400
        """.trimIndent()
    }
}
