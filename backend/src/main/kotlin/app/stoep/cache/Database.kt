package app.stoep.cache

import com.zaxxer.hikari.HikariConfig
import com.zaxxer.hikari.HikariDataSource
import java.net.URI

/**
 * Connects to PostgreSQL + PostGIS and applies `db/schema.sql`. Accepts `postgresql://user:pass@host:port/db`
 * or a `jdbc:` URL. Shared by the report cache, the layer lookups and the import job.
 */
fun connectDataSource(databaseUrl: String): HikariDataSource {
    val config = HikariConfig().apply {
        if (databaseUrl.startsWith("jdbc:")) {
            jdbcUrl = databaseUrl
        } else {
            val uri = URI(databaseUrl)
            val port = if (uri.port > 0) uri.port else 5432
            jdbcUrl = "jdbc:postgresql://${uri.host}:$port${uri.path}"
            uri.userInfo?.split(":", limit = 2)?.let { parts ->
                username = parts[0]
                if (parts.size > 1) password = parts[1]
            }
        }
        maximumPoolSize = 5
        connectionTimeout = 3_000
        initializationFailTimeout = 3_000
    }
    val dataSource = HikariDataSource(config)
    val schema = Schema::class.java.getResource("/db/schema.sql")!!.readText()
    dataSource.connection.use { connection -> connection.createStatement().use { it.execute(schema) } }
    return dataSource
}

private object Schema
