package app.stoep.pass

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import org.slf4j.LoggerFactory
import java.io.ByteArrayInputStream
import java.security.Signature
import java.security.cert.CertPathValidator
import java.security.cert.CertificateFactory
import java.security.cert.PKIXParameters
import java.security.cert.TrustAnchor
import java.security.cert.X509Certificate
import java.time.Clock
import java.time.Instant
import java.time.ZoneOffset
import java.util.Base64
import java.util.Date

/** The two one-off Stoep Pass products. Mirrors `PassProduct` in `Stoep/Store/PassStore.swift`. */
enum class PassProduct(val id: String, val days: Long) {
    ThreeMonths("nl.stoep.pass.3m", 90),
    SixMonths("nl.stoep.pass.6m", 180),
    ;

    companion object {
        fun of(id: String) = entries.firstOrNull { it.id == id }
    }
}

data class PassPurchase(val product: PassProduct, val purchaseDate: Instant)

/**
 * Checks the `X-Stoep-Pass` header: one or more StoreKit 2 signed transactions (JWS, comma separated).
 *
 * A transaction counts when its ES256 signature verifies against the certificate chain in its `x5c` header, that
 * chain ends in one of [trustAnchors] (Apple Root CA - G3 in production), the leaf and intermediate carry Apple's
 * App Store signing extensions, and the payload is a non-revoked purchase of a Stoep Pass product for [bundleId]
 * in an allowed environment. Anything else is ignored, so a bad header means "no pass", never an error.
 */
class PassVerifier(
    private val trustAnchors: Set<X509Certificate>,
    private val bundleId: String,
    private val environments: Set<String> = setOf("Production", "Sandbox"),
    private val clock: Clock = Clock.systemUTC(),
) {
    private val log = LoggerFactory.getLogger(PassVerifier::class.java)

    /** When the pass in [header] runs out, or `null` without a valid, unexpired pass. */
    fun activeExpiry(header: String?): Instant? {
        if (header.isNullOrBlank()) return null
        val jws = header.split(',').map { it.trim() }.filter { it.isNotEmpty() }
        if (jws.size > MAX_TRANSACTIONS) return null
        val purchases = jws.mapNotNull(::verify).distinctBy { it.second }.map { it.first }
        return expiry(purchases)?.takeIf { it.isAfter(clock.instant()) }
    }

    /** The purchase in one signed transaction (and its transaction id), or `null` if it does not verify. */
    internal fun verify(jws: String): Pair<PassPurchase, String>? = try {
        verifyOrThrow(jws)
    } catch (e: Exception) {
        log.info("Ignoring pass transaction: {}", e.message)
        null
    }

    private fun verifyOrThrow(jws: String): Pair<PassPurchase, String> {
        val parts = jws.split('.')
        require(parts.size == 3) { "not a JWS" }
        val header = json(parts[0])
        require(header.string("alg") == "ES256") { "unexpected alg" }
        val chain = (header["x5c"] as? JsonArray)?.map { it.jsonPrimitive.content }.orEmpty()
        require(chain.size == 3) { "x5c must hold leaf, intermediate and root" }
        val factory = CertificateFactory.getInstance("X.509")
        val certs = chain.map { factory.generateCertificate(ByteArrayInputStream(Base64.getDecoder().decode(it))) as X509Certificate }

        val payload = json(parts[1])
        val signedAt = payload.long("signedDate")?.let(Instant::ofEpochMilli) ?: error("no signedDate")
        verifyChain(factory, certs, signedAt)

        val signature = Signature.getInstance("SHA256withECDSAinP1363Format")
        signature.initVerify(certs[0].publicKey)
        signature.update("${parts[0]}.${parts[1]}".toByteArray(Charsets.US_ASCII))
        require(signature.verify(Base64.getUrlDecoder().decode(parts[2]))) { "bad signature" }

        require(payload.string("bundleId") == bundleId) { "other app" }
        require(payload.string("environment") in environments) { "environment not allowed" }
        require(payload["revocationDate"] == null) { "revoked" }
        val product = PassProduct.of(payload.string("productId").orEmpty()) ?: error("not a pass product")
        val purchased = payload.long("purchaseDate")?.let(Instant::ofEpochMilli) ?: error("no purchaseDate")
        val id = payload.string("transactionId") ?: error("no transactionId")
        return PassPurchase(product, purchased) to id
    }

    private fun verifyChain(factory: CertificateFactory, certs: List<X509Certificate>, at: Instant) {
        // Apple's leaf and intermediate carry marker extensions; another certificate under the same root fails.
        require(certs[0].getExtensionValue(LEAF_OID) != null) { "leaf is not an App Store signing certificate" }
        require(certs[1].getExtensionValue(INTERMEDIATE_OID) != null) { "intermediate is not an App Store CA" }
        // The chain's own root must be one we trust; it is also the validation anchor.
        val anchor = trustAnchors.firstOrNull { it.encoded.contentEquals(certs[2].encoded) } ?: error("untrusted root")
        val params = PKIXParameters(setOf(TrustAnchor(anchor, null))).apply {
            isRevocationEnabled = false
            // Judged when Apple signed it, so a purchase stays valid after the signing certificate expires.
            date = Date.from(at)
        }
        CertPathValidator.getInstance("PKIX").validate(factory.generateCertPath(certs.take(2)), params)
    }

    private fun json(part: String): JsonObject =
        Json.parseToJsonElement(String(Base64.getUrlDecoder().decode(part))).jsonObject

    private fun JsonObject.string(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull
    private fun JsonObject.long(key: String) = (this[key] as? JsonPrimitive)?.longOrNull

    companion object {
        /** Each signed transaction is about 4.5 KB; the app sends the newest few that make up the current pass. */
        const val MAX_TRANSACTIONS = 4
        private const val LEAF_OID = "1.2.840.113635.100.6.11.1"
        private const val INTERMEDIATE_OID = "1.2.840.113635.100.6.2.1"

        /** Apple Root CA - G3, bundled (public; SHA-256 63:34:3A:BF:…:91:79). */
        fun appleRootCa(): X509Certificate =
            PassVerifier::class.java.getResourceAsStream("/apple/AppleRootCA-G3.cer")!!.use {
                CertificateFactory.getInstance("X.509").generateCertificate(it) as X509Certificate
            }

        /** Folds purchases in date order: a pass bought while another is active starts when that one ends. */
        fun expiry(purchases: List<PassPurchase>): Instant? =
            purchases.sortedBy { it.purchaseDate }.fold(null as Instant?) { expiry, purchase ->
                val start = maxOf(expiry ?: purchase.purchaseDate, purchase.purchaseDate)
                start.atZone(ZoneOffset.UTC).plusDays(purchase.product.days).toInstant()
            }
    }
}
