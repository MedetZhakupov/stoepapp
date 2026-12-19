package app.stoep

import app.stoep.imports.TilesetPublisher
import app.stoep.sources.upstreamClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.client.request.HttpRequestData
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

/** Mapbox Tiling Service calls, answered by hand-written responses in the shape the API documents (no network, no live run). */
class TilesetPublisherTest {
    private val requests = CopyOnWriteArrayList<HttpRequestData>()
    private val json = headersOf(HttpHeaders.ContentType, "application/json")

    private fun publisher(createStatus: HttpStatusCode = HttpStatusCode.OK, createBody: String = "{}", stages: List<String> = listOf("processing", "success")): TilesetPublisher {
        val remaining = stages.toMutableList()
        val engine = MockEngine { request ->
            requests += request
            val path = request.url.encodedPath
            when {
                path.startsWith("/tilesets/v1/sources/") -> respond("""{"id":"mapbox://tileset-source/stoep-owner/stoep-liveability","files":1}""", HttpStatusCode.OK, json)
                path.endsWith("/recipe") -> respond("{}", HttpStatusCode.OK, json)
                path.endsWith("/publish") -> respond("""{"message":"Processing","jobId":"job1"}""", HttpStatusCode.OK, json)
                path.contains("/jobs/") -> respond("""{"stage":"${remaining.removeFirst()}"}""", HttpStatusCode.OK, json)
                request.method == HttpMethod.Post -> respond(createBody, createStatus, json)
                else -> respond("", HttpStatusCode.NotFound)
            }
        }
        return TilesetPublisher(upstreamClient(engine), "stoep-owner", "sk.secret", pollDelayMillis = 0)
    }

    @Test
    fun uploadsTheSourceCreatesTheTilesetPublishesAndWaitsForTheJob() = runTest {
        val id = publisher().publish("stoep-liveability", "liveability", """{"type":"Feature"}""".toByteArray(), 6, 13)

        assertEquals("stoep-owner.stoep-liveability", id)
        assertEquals(
            listOf(
                "POST /tilesets/v1/sources/stoep-owner/stoep-liveability",
                "POST /tilesets/v1/stoep-owner.stoep-liveability",
                "POST /tilesets/v1/stoep-owner.stoep-liveability/publish",
                "GET /tilesets/v1/stoep-owner.stoep-liveability/jobs/job1",
                "GET /tilesets/v1/stoep-owner.stoep-liveability/jobs/job1",
            ),
            requests.map { "${it.method.value} ${it.url.encodedPath}" },
        )
        assertTrue(requests.all { it.url.parameters["access_token"] == "sk.secret" })
    }

    @Test
    fun recipePointsTheLayerAtTheUploadedSource() {
        val recipe = TilesetPublisher.recipe("liveability", "mapbox://tileset-source/stoep-owner/stoep-liveability", 6, 13)
        val layer = recipe["layers"]!!.jsonObject["liveability"]!!.jsonObject
        assertEquals("mapbox://tileset-source/stoep-owner/stoep-liveability", layer["source"]!!.jsonPrimitive.content)
        assertEquals("6", layer["minzoom"]!!.jsonPrimitive.content)
        assertEquals("13", layer["maxzoom"]!!.jsonPrimitive.content)
        assertEquals("1", recipe["version"]!!.jsonPrimitive.content)
    }

    @Test
    fun anExistingTilesetGetsItsRecipeUpdatedInstead() = runTest {
        publisher(HttpStatusCode.BadRequest, """{"message":"Tileset stoep-owner.stoep-liveability already exists"}""", listOf("success"))
            .publish("stoep-liveability", "liveability", "{}".toByteArray(), 6, 13)

        val patch = requests.single { it.method == HttpMethod.Patch }
        assertEquals("/tilesets/v1/stoep-owner.stoep-liveability/recipe", patch.url.encodedPath)
        val body = Json.parseToJsonElement(String((patch.body as io.ktor.http.content.TextContent).text.toByteArray())).jsonObject
        assertTrue(body.containsKey("layers"))
    }

    @Test
    fun aFailedJobStopsTheImport() = runTest {
        val error = assertFailsWith<IllegalStateException> {
            publisher(stages = listOf("processing", "failed")).publish("stoep-liveability", "liveability", "{}".toByteArray(), 6, 13)
        }
        assertTrue("job1" in error.message.orEmpty())
    }

    @Test
    fun otherCreateErrorsAreReportedNotRetried() = runTest {
        assertFailsWith<IllegalStateException> {
            publisher(HttpStatusCode.Unauthorized, """{"message":"Not Authorized"}""").publish("stoep-liveability", "liveability", "{}".toByteArray(), 6, 13)
        }
        assertTrue(requests.none { it.method == HttpMethod.Patch })
    }
}
