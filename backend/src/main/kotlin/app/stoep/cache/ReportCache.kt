package app.stoep.cache

import app.stoep.report.Report
import com.zaxxer.hikari.HikariDataSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.sql.Timestamp
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap

/** Generated reports by BAG ID, kept for [ttl] (7 days by default). */
interface ReportCache {
    suspend fun get(bagId: String): Report?
    suspend fun put(report: Report)
}

class InMemoryReportCache(
    private val ttl: Duration = Duration.ofDays(7),
    private val clock: Clock = Clock.systemUTC(),
) : ReportCache {
    private val entries = ConcurrentHashMap<String, Pair<Report, Instant>>()

    override suspend fun get(bagId: String): Report? {
        val (report, expiresAt) = entries[bagId] ?: return null
        return report.takeIf { clock.instant() < expiresAt }
    }

    override suspend fun put(report: Report) {
        entries[report.address.bagId] = report to report.generatedAt.plus(ttl)
    }
}

/** The `report` table in PostgreSQL (see `src/main/resources/db/schema.sql`). */
class PostgresReportCache(
    private val dataSource: HikariDataSource,
    private val json: Json,
    private val ttl: Duration = Duration.ofDays(7),
    private val clock: Clock = Clock.systemUTC(),
) : ReportCache {
    override suspend fun get(bagId: String): Report? = withContext(Dispatchers.IO) {
        dataSource.connection.use { connection ->
            connection.prepareStatement("SELECT json FROM report WHERE bag_id = ? AND expires_at > ?").use { statement ->
                statement.setString(1, bagId)
                statement.setTimestamp(2, Timestamp.from(clock.instant()))
                statement.executeQuery().use { rows ->
                    if (rows.next()) json.decodeFromString(Report.serializer(), rows.getString(1)) else null
                }
            }
        }
    }

    override suspend fun put(report: Report): Unit = withContext(Dispatchers.IO) {
        dataSource.connection.use { connection ->
            connection.prepareStatement(
                """
                INSERT INTO report (id, bag_id, json, generated_at, expires_at) VALUES (?, ?, ?::jsonb, ?, ?)
                ON CONFLICT (bag_id) DO UPDATE SET id = EXCLUDED.id, json = EXCLUDED.json,
                    generated_at = EXCLUDED.generated_at, expires_at = EXCLUDED.expires_at
                """.trimIndent(),
            ).use { statement ->
                statement.setString(1, report.id)
                statement.setString(2, report.address.bagId)
                statement.setString(3, json.encodeToString(Report.serializer(), report))
                statement.setTimestamp(4, Timestamp.from(report.generatedAt))
                statement.setTimestamp(5, Timestamp.from(report.generatedAt.plus(ttl)))
                statement.executeUpdate()
            }
        }
    }

    companion object {
        /** Connects and creates the schema. Accepts `postgresql://user:pass@host:port/db` or a `jdbc:` URL. */
        fun connect(databaseUrl: String, json: Json): PostgresReportCache =
            PostgresReportCache(connectDataSource(databaseUrl), json)
    }
}
