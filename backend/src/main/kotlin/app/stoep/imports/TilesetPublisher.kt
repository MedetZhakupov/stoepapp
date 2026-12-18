package app.stoep.imports

import io.ktor.client.HttpClient
import io.ktor.client.request.forms.formData
import io.ktor.client.request.forms.submitFormWithBinaryData
import io.ktor.client.request.get
import io.ktor.client.request.parameter
import io.ktor.client.request.patch
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.Headers
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.http.isSuccess
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import kotlinx.serialization.json.jsonObject
import org.slf4j.LoggerFactory
import javax.sql.DataSource

/**
 * Publishes a data layer as a Mapbox vector tileset through the Mapbox Tiling Service (tileset source → recipe →
 * publish), using the secret token (`tilesets:write`). The app reads `mapbox://<owner>.<tileset>` (see `MapLayerCatalog`).
 */
class TilesetPublisher(
    private val http: HttpClient,
    private val username: String,
    private val secretToken: String,
    private val baseUrl: String = "https://api.mapbox.com",
    private val pollDelayMillis: Long = 5_000,
    private val maxPolls: Int = 120,
) {
    private val log = LoggerFactory.getLogger(TilesetPublisher::class.java)

    /** Uploads [geoJsonLines] (one GeoJSON feature per line), sets the recipe and publishes. Returns the tileset ID. */
    suspend fun publish(name: String, layer: String, geoJsonLines: ByteArray, minZoom: Int, maxZoom: Int): String {
        val tilesetId = "$username.$name"
        val sourceId = name

        val upload = http.submitFormWithBinaryData(
            url = "$baseUrl/tilesets/v1/sources/$username/$sourceId",
            formData = formData {
                append("file", geoJsonLines, Headers.build {
                    append(HttpHeaders.ContentType, "application/octet-stream")
                    append(HttpHeaders.ContentDisposition, "filename=\"$sourceId.geojson.ld\"")
                })
            },
        ) { parameter("access_token", secretToken) }
        require(upload) { "Uploading the tileset source $sourceId" }

        val recipe = recipe(layer, "mapbox://tileset-source/$username/$sourceId", minZoom, maxZoom)
        val create = http.post("$baseUrl/tilesets/v1/$tilesetId") {
            parameter("access_token", secretToken)
            contentType(ContentType.Application.Json)
            setBody(buildJsonObject { put("recipe", recipe); put("name", name) }.toString())
        }
        if (!create.status.isSuccess()) {
            // An existing tileset keeps its ID; only the recipe changes.
            val message = create.bodyAsText()
            check(create.status == HttpStatusCode.BadRequest && "exist" in message) { "Creating $tilesetId: ${create.status} $message" }
            require(
                http.patch("$baseUrl/tilesets/v1/$tilesetId/recipe") {
                    parameter("access_token", secretToken)
                    contentType(ContentType.Application.Json)
                    setBody(recipe.toString())
                },
            ) { "Updating the recipe of $tilesetId" }
        }

        val publish = http.post("$baseUrl/tilesets/v1/$tilesetId/publish") { parameter("access_token", secretToken) }
        require(publish) { "Publishing $tilesetId" }
        val jobId = Json.parseToJsonElement(publish.bodyAsText()).jsonObject["jobId"]?.let { (it as? JsonPrimitive)?.content }
        checkNotNull(jobId) { "Mapbox returned no job ID for $tilesetId" }
        awaitJob(tilesetId, jobId)
        return tilesetId
    }

    private suspend fun awaitJob(tilesetId: String, jobId: String) {
        repeat(maxPolls) {
            val response = http.get("$baseUrl/tilesets/v1/$tilesetId/jobs/$jobId") { parameter("access_token", secretToken) }
            require(response) { "Reading job $jobId of $tilesetId" }
            val stage = Json.parseToJsonElement(response.bodyAsText()).jsonObject["stage"]?.let { (it as? JsonPrimitive)?.content }
            log.info("Tileset {} job {}: {}", tilesetId, jobId, stage)
            when (stage) {
                "success" -> return
                "failed" -> error("Mapbox failed to process $tilesetId (job $jobId)")
            }
            delay(pollDelayMillis)
        }
        error("Timed out waiting for $tilesetId (job $jobId)")
    }

    private suspend fun require(response: HttpResponse, what: () -> String) {
        check(response.status.isSuccess()) { "${what()}: ${response.status} ${response.bodyAsText()}" }
    }

    companion object {
        const val LIVEABILITY = "stoep-liveability"
        const val LIVEABILITY_LAYER = "liveability"

        fun recipe(layer: String, source: String, minZoom: Int, maxZoom: Int): JsonObject = buildJsonObject {
            put("version", 1)
            putJsonObject("layers") {
                putJsonObject(layer) {
                    put("source", source)
                    put("minzoom", minZoom)
                    put("maxzoom", maxZoom)
                }
            }
        }

        /** One GeoJSON feature per line (WGS84) for every loaded buurt: `code`, `name` and the Leefbaarometer `score`. */
        fun liveabilityGeoJsonLines(dataSource: DataSource): ByteArray {
            val out = StringBuilder()
            dataSource.connection.use { connection ->
                connection.createStatement().use { statement ->
                    statement.executeQuery(
                        """
                        SELECT code, name, score,
                               ST_AsGeoJSON(ST_Transform(ST_SimplifyPreserveTopology(geom, 5), 4326), 6)
                        FROM liveability_buurt ORDER BY code
                        """.trimIndent(),
                    ).use { rows ->
                        while (rows.next()) {
                            val feature = buildJsonObject {
                                put("type", "Feature")
                                putJsonObject("properties") {
                                    put("code", rows.getString(1))
                                    put("name", rows.getString(2))
                                    put("score", rows.getDouble(3))
                                }
                                put("geometry", Json.parseToJsonElement(rows.getString(4)))
                            }
                            out.append(feature).append('\n')
                        }
                    }
                }
            }
            return out.toString().toByteArray()
        }
    }
}
