package app.stoep.imports

import app.stoep.Config
import app.stoep.cache.connectDataSource
import app.stoep.sources.upstreamClient
import kotlinx.coroutines.runBlocking
import org.slf4j.LoggerFactory
import kotlin.system.exitProcess

/**
 * The layer import job, run on demand or on a schedule (`./gradlew importLayers`, `./gradlew importTilesets`).
 *
 * - `layers`: loads the Leefbaarometer buurt scores and shapes into PostGIS (needs `DATABASE_URL`).
 * - `tilesets`: publishes the liveability tileset from PostGIS to Mapbox (needs `MAPBOX_SECRET_TOKEN`, `MAPBOX_USERNAME`).
 * - `all`: both, in that order.
 */
fun main(args: Array<String>) {
    val log = LoggerFactory.getLogger("app.stoep.imports")
    val steps = when (args.firstOrNull()) {
        "layers" -> setOf("layers")
        "tilesets" -> setOf("tilesets")
        "all" -> setOf("layers", "tilesets")
        else -> {
            System.err.println("Usage: import <layers|tilesets|all>")
            exitProcess(2)
        }
    }
    val config = Config.load()
    if (config.databaseUrl.isBlank()) {
        System.err.println("DATABASE_URL is empty: the import job needs PostgreSQL + PostGIS (docker compose up -d)")
        exitProcess(1)
    }
    try {
        val dataSource = connectDataSource(config.databaseUrl)
        if ("layers" in steps) {
            val loaded = LeefbaarometerImport(dataSource).run()
            log.info("Leefbaarometer: {} buurten loaded", loaded)
        }
        if ("tilesets" in steps) {
            check(config.mapboxSecretToken.startsWith("sk.")) { "MAPBOX_SECRET_TOKEN (sk.…, tilesets:write) is not set" }
            check(config.mapboxUsername.isNotBlank()) { "MAPBOX_USERNAME is not set" }
            val http = upstreamClient(requestTimeoutMillis = 600_000)
            val publisher = TilesetPublisher(http, config.mapboxUsername, config.mapboxSecretToken)
            val id = runBlocking {
                publisher.publish(
                    name = TilesetPublisher.LIVEABILITY,
                    layer = TilesetPublisher.LIVEABILITY_LAYER,
                    geoJsonLines = TilesetPublisher.liveabilityGeoJsonLines(dataSource),
                    minZoom = 6,
                    maxZoom = 13,
                )
            }
            log.info("Published mapbox://{}", id)
        }
    } catch (e: Exception) {
        log.error("Import failed: {}", e.message, e)
        exitProcess(1)
    }
    exitProcess(0)
}
