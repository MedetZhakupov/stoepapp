package app.stoep

import java.io.File

/**
 * Settings and secrets, read from environment variables with `backend/.env` as a fallback.
 * See `.env.example` for what each one is for. Empty keys switch the matching report section off.
 */
data class Config(
    val port: Int = 8080,
    val bagApiKey: String = "",
    val epOnlineApiKey: String = "",
    val mapboxServerToken: String = "",
    /** Import job only (tileset publishing); the API server never uses it. */
    val mapboxSecretToken: String = "",
    /** Mapbox account that owns the published tilesets (the part before the dot in `owner.tileset`). */
    val mapboxUsername: String = "",
    val databaseUrl: String = "",
    /** The app's bundle ID; a signed transaction for any other app is ignored. */
    val bundleId: String = "com.medetzhakupov.stoep",
    /** App Store environments whose purchases unlock the pass (`Production`, `Sandbox`; TestFlight is Sandbox). */
    val passEnvironments: Set<String> = setOf("Production", "Sandbox"),
) {
    companion object {
        fun load(env: Map<String, String> = System.getenv(), dotEnv: File = File(".env")): Config {
            val values = readDotEnv(dotEnv) + env.filterValues { it.isNotBlank() }
            fun value(name: String) = values[name]?.trim().orEmpty()
            return Config(
                port = value("PORT").toIntOrNull() ?: 8080,
                bagApiKey = value("BAG_API_KEY"),
                epOnlineApiKey = value("EP_ONLINE_API_KEY"),
                mapboxServerToken = value("MAPBOX_SERVER_TOKEN"),
                mapboxSecretToken = value("MAPBOX_SECRET_TOKEN"),
                mapboxUsername = value("MAPBOX_USERNAME"),
                databaseUrl = value("DATABASE_URL"),
                bundleId = value("STOEP_BUNDLE_ID").ifEmpty { "com.medetzhakupov.stoep" },
                passEnvironments = value("STOEP_PASS_ENVIRONMENTS").split(',').map { it.trim() }.filter { it.isNotEmpty() }
                    .toSet().ifEmpty { setOf("Production", "Sandbox") },
            )
        }

        internal fun readDotEnv(file: File): Map<String, String> {
            if (!file.isFile) return emptyMap()
            return file.readLines()
                .map { it.trim() }
                .filter { it.isNotEmpty() && !it.startsWith("#") && "=" in it }
                .associate { line ->
                    val (key, raw) = line.split("=", limit = 2)
                    key.trim().removePrefix("export ").trim() to raw.trim().removeSurrounding("\"").removeSurrounding("'")
                }
        }
    }
}
