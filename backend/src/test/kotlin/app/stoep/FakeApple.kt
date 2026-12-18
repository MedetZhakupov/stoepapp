package app.stoep

import app.stoep.pass.PassVerifier
import org.bouncycastle.asn1.ASN1ObjectIdentifier
import org.bouncycastle.asn1.DERNull
import org.bouncycastle.cert.X509v3CertificateBuilder
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.asn1.x509.BasicConstraints
import org.bouncycastle.asn1.x509.Extension
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import java.math.BigInteger
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.cert.X509Certificate
import java.security.spec.ECGenParameterSpec
import java.time.Clock
import java.time.Instant
import java.time.ZoneOffset
import java.util.Base64
import java.util.Date

/**
 * A stand-in for Apple's App Store signing chain: a root, an intermediate and a leaf with the same marker
 * extensions as the real ones, and a way to sign StoreKit 2 transaction payloads as ES256 JWS.
 * Real signed transactions can only be minted by Apple, so tests use this and trust [root] instead of Apple's.
 */
class FakeApple(val now: Instant = NOW) {
    private val rootKeys = keys()
    private val intermediateKeys = keys()
    private val leafKeys = keys()
    val root = cert("CN=Fake Apple Root", rootKeys, rootKeys, ca = true)
    private val intermediate = cert("CN=Fake Apple WWDR", intermediateKeys, rootKeys, ca = true, marker = "1.2.840.113635.100.6.2.1")
    private val leaf = cert("CN=Fake Prod ECC Mac App Store", leafKeys, intermediateKeys, marker = "1.2.840.113635.100.6.11.1")

    fun verifier(bundleId: String = BUNDLE_ID, environments: Set<String> = setOf("Production", "Sandbox"), clock: Instant = now) =
        PassVerifier(setOf(root), bundleId, environments, Clock.fixed(clock, ZoneOffset.UTC))

    /** A signed transaction. Fields in [overrides] replace the defaults; a `null` value removes the field. */
    fun transaction(
        productId: String = "nl.stoep.pass.3m",
        purchasedAt: Instant = now.minusSeconds(86_400),
        id: String = "tx${counter++}",
        overrides: Map<String, Any?> = emptyMap(),
        chain: List<X509Certificate> = listOf(leaf, intermediate, root),
        signingKey: KeyPair = leafKeys,
        signedAt: Instant = now,
    ): String {
        val fields = linkedMapOf<String, Any?>(
            "transactionId" to id,
            "originalTransactionId" to id,
            "bundleId" to BUNDLE_ID,
            "productId" to productId,
            "purchaseDate" to purchasedAt.toEpochMilli(),
            "type" to "Non-Renewing Subscription",
            "environment" to "Production",
            "signedDate" to signedAt.toEpochMilli(),
        ) + overrides
        val payload = fields.entries.filter { it.value != null }.joinToString(",", "{", "}") { (k, v) ->
            "\"$k\":" + if (v is Number) "$v" else "\"$v\""
        }
        val x5c = chain.joinToString(",", "[", "]") { "\"" + Base64.getEncoder().encodeToString(it.encoded) + "\"" }
        val signingInput = b64("""{"alg":"ES256","x5c":$x5c}""".toByteArray()) + "." + b64(payload.toByteArray())
        val signature = Signature.getInstance("SHA256withECDSAinP1363Format").apply {
            initSign(signingKey.private)
            update(signingInput.toByteArray())
        }.sign()
        return signingInput + "." + b64(signature)
    }

    /** A chain that looks right but hangs off another root, as a forger would build. */
    fun forged(): FakeApple = FakeApple(now)

    private fun cert(
        subject: String,
        subjectKeys: KeyPair,
        issuerKeys: KeyPair,
        ca: Boolean = false,
        marker: String? = null,
    ): X509Certificate {
        val issuer = if (subjectKeys === issuerKeys) subject else if (ca) "CN=Fake Apple Root" else "CN=Fake Apple WWDR"
        val builder: X509v3CertificateBuilder = JcaX509v3CertificateBuilder(
            org.bouncycastle.asn1.x500.X500Name(issuer),
            BigInteger.valueOf(serial++),
            Date.from(now.minusSeconds(86_400L * 365)),
            Date.from(now.plusSeconds(86_400L * 365)),
            org.bouncycastle.asn1.x500.X500Name(subject),
            subjectKeys.public,
        )
        builder.addExtension(Extension.basicConstraints, true, BasicConstraints(ca))
        marker?.let { builder.addExtension(ASN1ObjectIdentifier(it), false, DERNull.INSTANCE) }
        val signer = JcaContentSignerBuilder("SHA256withECDSA").build(issuerKeys.private)
        return JcaX509CertificateConverter().getCertificate(builder.build(signer))
    }

    companion object {
        const val BUNDLE_ID = "com.medetzhakupov.stoep"
        val NOW: Instant = Instant.parse("2026-12-01T12:00:00Z")
        private var counter = 1
        private var serial = 1L
        private fun keys() = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp256r1")) }.generateKeyPair()
        private fun b64(bytes: ByteArray) = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    }
}
