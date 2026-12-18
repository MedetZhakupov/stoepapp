package app.stoep

import app.stoep.pass.PassVerifier
import java.time.Duration
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PassVerifierTest {
    private val apple = FakeApple()
    private val verifier = apple.verifier()
    private val now = apple.now

    @Test
    fun threeMonthPassExpiresNinetyDaysAfterPurchase() {
        val purchased = now.minus(Duration.ofDays(1))
        assertEquals(purchased.plus(Duration.ofDays(90)), verifier.activeExpiry(apple.transaction(purchasedAt = purchased)))
    }

    @Test
    fun sixMonthPassExpiresOneHundredEightyDaysAfterPurchase() {
        val purchased = now.minus(Duration.ofDays(1))
        val jws = apple.transaction("nl.stoep.pass.6m", purchased)
        assertEquals(purchased.plus(Duration.ofDays(180)), verifier.activeExpiry(jws))
    }

    @Test
    fun passBoughtWhileActiveStartsWhenTheFirstEnds() {
        val first = now.minus(Duration.ofDays(10))
        val second = now.minus(Duration.ofDays(5))
        val header = listOf(apple.transaction(purchasedAt = second), apple.transaction(purchasedAt = first)).joinToString(",")
        assertEquals(first.plus(Duration.ofDays(180)), verifier.activeExpiry(header))
    }

    @Test
    fun passBoughtAfterTheFirstEndedStartsOnItsPurchaseDate() {
        val old = now.minus(Duration.ofDays(200))
        val recent = now.minus(Duration.ofDays(2))
        val header = listOf(apple.transaction(purchasedAt = old), apple.transaction(purchasedAt = recent)).joinToString(",")
        assertEquals(recent.plus(Duration.ofDays(90)), verifier.activeExpiry(header))
    }

    @Test
    fun sameTransactionSentTwiceCountsOnce() {
        val jws = apple.transaction(id = "dup", purchasedAt = now.minus(Duration.ofDays(1)))
        assertEquals(now.minus(Duration.ofDays(1)).plus(Duration.ofDays(90)), verifier.activeExpiry("$jws,$jws"))
    }

    @Test
    fun expiredPassIsNoPass() {
        assertNull(verifier.activeExpiry(apple.transaction(purchasedAt = now.minus(Duration.ofDays(91)))))
    }

    @Test
    fun missingOrGarbageHeaderIsNoPass() {
        assertNull(verifier.activeExpiry(null))
        assertNull(verifier.activeExpiry(""))
        assertNull(verifier.activeExpiry("not-a-jws"))
        assertNull(verifier.activeExpiry("a.b.c"))
    }

    @Test
    fun chainFromAnotherRootIsRejected() {
        assertNull(verifier.activeExpiry(apple.forged().transaction()))
    }

    @Test
    fun tamperedPayloadIsRejected() {
        val jws = apple.transaction(productId = "nl.stoep.pass.3m").split('.')
        val payload = String(java.util.Base64.getUrlDecoder().decode(jws[1])).replace("pass.3m", "pass.6m")
        val forged = jws[0] + "." + java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(payload.toByteArray()) + "." + jws[2]
        assertNull(verifier.activeExpiry(forged))
    }

    @Test
    fun signedWithAnotherKeyIsRejected() {
        // Right chain, but signed by a key that is not the leaf's.
        val jws = apple.transaction(signingKey = java.security.KeyPairGenerator.getInstance("EC").apply { initialize(256) }.generateKeyPair())
        assertNull(verifier.activeExpiry(jws))
    }

    @Test
    fun otherAppsRevokedUnknownProductAndDisallowedEnvironmentAreRejected() {
        assertNull(verifier.activeExpiry(apple.transaction(overrides = mapOf("bundleId" to "com.example.other"))))
        assertNull(verifier.activeExpiry(apple.transaction(overrides = mapOf("revocationDate" to now.toEpochMilli()))))
        assertNull(verifier.activeExpiry(apple.transaction(productId = "nl.stoep.pass.1y")))
        assertNull(verifier.activeExpiry(apple.transaction(overrides = mapOf("environment" to "Xcode"))))
        assertNull(apple.verifier(environments = setOf("Production")).activeExpiry(apple.transaction(overrides = mapOf("environment" to "Sandbox"))))
    }

    @Test
    fun sandboxPassCountsWhenSandboxIsAllowed() {
        assertTrue(verifier.activeExpiry(apple.transaction(overrides = mapOf("environment" to "Sandbox"))) != null)
    }

    @Test
    fun oneBadTransactionDoesNotHideAGoodOne() {
        val good = apple.transaction(purchasedAt = now.minus(Duration.ofDays(1)))
        val bad = apple.forged().transaction()
        assertEquals(now.minus(Duration.ofDays(1)).plus(Duration.ofDays(90)), verifier.activeExpiry("$bad,$good"))
    }

    @Test
    fun appleRootCertificateIsBundled() {
        val root = PassVerifier.appleRootCa()
        assertTrue(root.subjectX500Principal.name.contains("Apple Root CA - G3"))
        val sha = java.security.MessageDigest.getInstance("SHA-256").digest(root.encoded).joinToString("") { "%02x".format(it) }
        assertEquals("63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179", sha)
        assertTrue(Instant.now().isBefore(root.notAfter.toInstant()))
    }

    @Test
    fun transactionSignedOutsideTheCertificateValidityIsRejected() {
        // The chain is valid for a year around `now`.
        val jws = apple.transaction(signedAt = now.plus(Duration.ofDays(800)), purchasedAt = now.plus(Duration.ofDays(800)))
        assertNull(apple.verifier(clock = now.plus(Duration.ofDays(801))).activeExpiry(jws))
    }
}
