package app.stoep.report

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.time.LocalDate

// Mirrors Stoep/Models/Report.swift and Address.swift. The API returns codes and numbers only;
// every user-facing sentence is produced by the app.

@Serializable
data class CandidatesResponse(val candidates: List<AddressCandidate>)

@Serializable
data class AddressCandidate(val bagId: String, val label: String, val lat: Double, val lon: Double)

@Serializable
data class Address(
    val bagId: String,
    val street: String,
    val number: String,
    val suffix: String? = null,
    val postcode: String? = null,
    val city: String,
    val lat: Double,
    val lon: Double,
)

@Serializable
data class Report(
    val id: String,
    @Serializable(InstantSerializer::class) val generatedAt: Instant,
    val address: Address,
    val sourceUrl: String? = null,
    val building: Building? = null,
    val energy: Energy? = null,
    val value: Value? = null,
    val neighbourhood: Neighbourhood? = null,
    val risks: Risks? = null,
    val nearby: List<NearbyPlace> = emptyList(),
    val expat: ExpatNotes? = null,
    val sources: List<SourceRef> = emptyList(),
)

@Serializable
data class Building(
    val buildYear: Int? = null,
    val areaM2: Int? = null,
    /** BAG gebruiksdoel code, e.g. `woonfunctie`. */
    val use: String? = null,
    val unitsInBuilding: Int? = null,
    val monument: Boolean? = null,
)

@Serializable
data class Energy(
    /** "A++++" … "G" */
    val label: String? = null,
    @Serializable(LocalDateSerializer::class) val registeredOn: LocalDate? = null,
)

@Serializable
data class Value(
    val woz: List<WozPoint> = emptyList(),
    val estimateLow: Int? = null,
    val estimateHigh: Int? = null,
    /** `woz_indexed` or `cbs_m2`. */
    val method: String? = null,
)

@Serializable
data class WozPoint(val year: Int, val eur: Int)

@Serializable
data class Neighbourhood(
    val code: String,
    val name: String,
    val households: Int? = null,
    val familiesPct: Double? = null,
    val ownerOccupiedPct: Double? = null,
    val avgIncomeEur: Int? = null,
    val liveability: Liveability? = null,
)

@Serializable
data class Liveability(val score: Double, val cityAvg: Double)

@Serializable
data class Risks(
    val floodDepthM: Double? = null,
    /** `low`, `medium`, `high` or `unknown`. */
    val heatStress: String? = null,
    val foundationRisk: String? = null,
    val noiseDb: Int? = null,
)

@Serializable
data class NearbyPlace(
    /** `train`, `metro`, `tram`, `bus`, `supermarket`, `school`, `park` or `other`. */
    val type: String,
    val name: String,
    val distanceM: Int,
)

@Serializable
data class ExpatNotes(val erfpacht: Boolean? = null, val vveLikely: Boolean? = null)

@Serializable
data class SourceRef(
    /** One of `building`, `energy`, `value`, `neighbourhood`, `risks`, `nearby`, `expat`. */
    val section: String,
    val name: String,
    @Serializable(LocalDateSerializer::class) val asOf: LocalDate? = null,
)

/** ISO-8601 instant, e.g. `2026-10-21T10:00:00Z`. */
object InstantSerializer : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder): Instant = Instant.parse(decoder.decodeString())
}

/** Plain `yyyy-MM-dd`. */
object LocalDateSerializer : KSerializer<LocalDate> {
    override val descriptor = PrimitiveSerialDescriptor("LocalDate", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: LocalDate) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder): LocalDate = LocalDate.parse(decoder.decodeString())
}
