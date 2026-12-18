package app.stoep.sources

import io.ktor.client.HttpClient
import io.ktor.client.engine.HttpClientEngine
import io.ktor.client.engine.java.Java
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.defaultRequest
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.isSuccess
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull

class UpstreamException(val source: String, val status: Int) : RuntimeException("$source responded $status")

/**
 * One HTTP client for all upstream sources. Tests pass a MockEngine. The JDK engine is used because Ktor's own CIO TLS
 * stack fails the handshake with data.rivm.nl (RIVM Atlas Leefomgeving).
 */
fun upstreamClient(engine: HttpClientEngine = Java.create(), requestTimeoutMillis: Long = 10_000): HttpClient = HttpClient(engine) {
    expectSuccess = false
    install(HttpTimeout) {
        this.requestTimeoutMillis = requestTimeoutMillis
        connectTimeoutMillis = 5_000
    }
    defaultRequest {
        header(HttpHeaders.UserAgent, "Stoep/0.1 (+https://stoep.app)")
        header(HttpHeaders.Accept, "application/json")
    }
}

internal val upstreamJson = Json { ignoreUnknownKeys = true }

/** GETs JSON. Returns `null` on 404 and throws [UpstreamException] for other failures. */
internal suspend fun HttpClient.getJson(
    source: String,
    url: String,
    block: HttpRequestBuilder.() -> Unit = {},
): JsonElement? {
    val response = get(url, block)
    if (response.status == HttpStatusCode.NotFound) return null
    if (!response.status.isSuccess()) throw UpstreamException(source, response.status.value)
    return upstreamJson.parseToJsonElement(response.bodyAsText())
}

internal operator fun JsonElement?.get(key: String): JsonElement? = (this as? JsonObject)?.get(key)
internal val JsonElement?.array: List<JsonElement> get() = (this as? JsonArray).orEmpty()
internal val JsonElement?.string: String? get() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content
internal val JsonElement?.int: Int? get() = (this as? JsonPrimitive)?.takeUnless { it is JsonNull }?.intOrNull
internal val JsonElement?.double: Double? get() = (this as? JsonPrimitive)?.takeUnless { it is JsonNull }?.doubleOrNull
