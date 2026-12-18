package app.stoep

import app.stoep.cache.InMemoryReportCache
import app.stoep.cache.PostgresReportCache
import app.stoep.cache.connectDataSource
import app.stoep.cache.ReportCache
import app.stoep.report.CandidatesResponse
import app.stoep.report.ReportService
import app.stoep.resolve.AddressResolver
import app.stoep.sources.BagClient
import app.stoep.sources.CbsNeighbourhoods
import app.stoep.sources.EpOnline
import app.stoep.sources.LiveabilityLookup
import app.stoep.sources.Locatieserver
import app.stoep.sources.MapboxNearby
import app.stoep.sources.PostgisLiveability
import app.stoep.sources.RceMonuments
import app.stoep.sources.RivmNoise
import app.stoep.sources.RorFlood
import app.stoep.sources.UpstreamException
import app.stoep.sources.upstreamClient
import com.zaxxer.hikari.HikariDataSource
import io.ktor.client.HttpClient
import io.ktor.http.HttpStatusCode
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.install
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.plugins.calllogging.CallLogging
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.plugins.statuspages.StatusPages
import io.ktor.server.request.path
import io.ktor.server.response.respond
import io.ktor.server.routing.get
import io.ktor.server.routing.routing
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.slf4j.LoggerFactory
import org.slf4j.event.Level

/** Responses leave out null fields; the app decodes missing optionals as nil. */
val apiJson = Json {
    explicitNulls = false
    encodeDefaults = true
    ignoreUnknownKeys = true
}

@Serializable
private data class ErrorResponse(val error: String)

fun main() {
    val config = Config.load()
    val log = LoggerFactory.getLogger("app.stoep")
    val database = connectDatabase(config)
    val cache = database?.let { PostgresReportCache(it, apiJson) } ?: InMemoryReportCache()
    val http = upstreamClient()
    log.info(
        "Energy labels {}, nearby places {}",
        if (config.epOnlineApiKey.isBlank()) "off (EP_ONLINE_API_KEY empty)" else "on",
        if (config.mapboxServerToken.isBlank()) "off (MAPBOX_SERVER_TOKEN empty)" else "on",
    )
    embeddedServer(Netty, port = config.port, host = "0.0.0.0") {
        stoep(Dependencies.create(http, config, cache, database?.let(::PostgisLiveability)))
    }.start(wait = true)
}

/** PostgreSQL when it is reachable; without it reports are cached in memory and liveability is not offered. */
private fun connectDatabase(config: Config): HikariDataSource? {
    val log = LoggerFactory.getLogger("app.stoep")
    if (config.databaseUrl.isBlank()) {
        log.warn("DATABASE_URL is empty: caching reports in memory, no liveability scores")
        return null
    }
    return try {
        connectDataSource(config.databaseUrl).also { log.info("Caching reports in PostgreSQL") }
    } catch (e: Exception) {
        log.warn("PostgreSQL unavailable ({}): caching reports in memory, no liveability scores. Start it with `docker compose up -d`.", e.message)
        null
    }
}

class Dependencies(val resolver: AddressResolver, val reports: ReportService) {
    companion object {
        fun create(
            http: HttpClient,
            config: Config,
            cache: ReportCache,
            liveability: LiveabilityLookup? = null,
        ): Dependencies {
            val locatieserver = Locatieserver(http)
            return Dependencies(
                resolver = AddressResolver(locatieserver),
                reports = ReportService(
                    locatieserver = locatieserver,
                    bag = BagClient(http),
                    monuments = RceMonuments(http),
                    cbs = CbsNeighbourhoods(http),
                    epOnline = EpOnline(http, config.epOnlineApiKey),
                    mapbox = MapboxNearby(http, config.mapboxServerToken),
                    flood = RorFlood(http),
                    noise = RivmNoise(http),
                    liveability = liveability,
                    cache = cache,
                ),
            )
        }
    }
}

fun Application.stoep(deps: Dependencies) {
    install(ContentNegotiation) { json(apiJson) }
    install(CallLogging) {
        level = Level.INFO
        filter { it.request.path().startsWith("/v1") }
    }
    install(StatusPages) {
        exception<UpstreamException> { call, cause ->
            call.application.environment.log.warn(cause.message)
            call.respond(HttpStatusCode.BadGateway, ErrorResponse("upstream_unavailable"))
        }
    }

    routing {
        get("/health") { call.respond(mapOf("status" to "ok")) }

        get("/v1/resolve") {
            val url = call.request.queryParameters["url"]
            val query = call.request.queryParameters["q"]
            val candidates = when {
                !url.isNullOrBlank() -> deps.resolver.resolveUrl(url)
                !query.isNullOrBlank() -> deps.resolver.resolveQuery(query)
                else -> return@get call.respond(HttpStatusCode.BadRequest, ErrorResponse("missing_url_or_q"))
            }
            call.respond(CandidatesResponse(candidates))
        }

        get("/v1/suggest") {
            val query = call.request.queryParameters["q"].orEmpty()
            call.respond(CandidatesResponse(deps.resolver.suggest(query)))
        }

        get("/v1/report/{bagId}") {
            val bagId = call.parameters["bagId"].orEmpty()
            val sourceUrl = call.request.queryParameters["sourceUrl"]?.takeIf { it.startsWith("http") }
            val report = deps.reports.report(bagId, sourceUrl)
                ?: return@get call.respond(HttpStatusCode.NotFound, ErrorResponse("not_found"))
            call.respond(report)
        }
    }
}
