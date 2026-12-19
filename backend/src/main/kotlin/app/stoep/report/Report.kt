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
    /** CBS buurt code, e.g. `BU0363AC02`. */
    val buurtCode: String? = null,
    /** Buurt name as published; a place name, not a sentence. */
    val buurtName: String? = null,
)

/**
 * Spec v2 §11. `free` is always present; `pass` holds the Stoep Pass sections and becomes `null`
 * without a verified pass in phase 2. Inside either part a `null` section means its source failed
 * (its `sources` entry then has `status: unavailable`) or isn't built yet (no `sources` entry).
 */
@Serializable
data class Report(
    val id: String,
    @Serializable(InstantSerializer::class) val generatedAt: Instant,
    val address: Address,
    val sourceUrl: String? = null,
    val free: FreePart = FreePart(),
    val pass: PassPart? = PassPart(),
    val sources: List<SourceRef> = emptyList(),
)

@Serializable
data class FreePart(
    val building: Building? = null,
    val energy: Energy? = null,
    val valueLatest: ValueLatest? = null,
    val liveability: Liveability? = null,
    val nearby: List<NearbyPlace>? = null,
    /** The kinds of place looked up for `nearby` and how far; a kind with no places means none within the radius. */
    val nearbySearched: List<NearbySearch>? = null,
    val expat: ExpatNotes? = null,
    val teasers: Teasers = Teasers(),
)

@Serializable
data class PassPart(
    val value: Value? = null,
    val neighbourhood: NeighbourhoodStats? = null,
    val risks: Risks? = null,
    val works: List<WorkItem>? = null,
    val schools: List<School>? = null,
    val internationalSchools: List<InternationalSchool>? = null,
    val safety: Safety? = null,
)

/** Counts from the pass part, shown on locked sections. `null` when the source isn't available. */
@Serializable
data class Teasers(
    val risksMediumOrHigh: Int? = null,
    val worksWithin250m: Int? = null,
    val schoolsWithin1km: Int? = null,
    val safetyAvailable: Boolean? = null,
)

@Serializable
data class ValueLatest(val year: Int, val wozEur: Int)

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
    /** `cbs_buurt_woz_indexed` (see `ValueEstimate`); `woz_indexed` and `cbs_m2` are reserved for sources not used yet. */
    val method: String? = null,
)

@Serializable
data class WozPoint(val year: Int, val eur: Int)

@Serializable
data class NeighbourhoodStats(
    val name: String? = null,
    val households: Int? = null,
    val familiesPct: Double? = null,
    val ownerOccupiedPct: Double? = null,
    val avgIncomeEur: Int? = null,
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
    val lat: Double? = null,
    val lon: Double? = null,
)

@Serializable
data class NearbySearch(
    /** A `NearbyPlace.type`. */
    val type: String,
    val radiusM: Int,
    /** `unavailable` when this kind's lookup failed; absent when it ran. */
    val status: String? = null,
) {
    companion object {
        const val UNAVAILABLE = "unavailable"
    }
}

@Serializable
data class WorkItem(
    val id: String,
    /** `building_permit`, `demolition`, `zoning_plan`, `infrastructure`, `other`. */
    val type: String,
    /** `applied`, `granted`, `objection_period`, `in_progress`, `planned`. */
    val status: String,
    @Serializable(LocalDateSerializer::class) val date: LocalDate? = null,
    val distanceM: Int,
    val lat: Double,
    val lon: Double,
    /** Notice title as published by the government. */
    val title: String,
    val url: String? = null,
)

@Serializable
data class School(
    val id: String,
    val name: String,
    /** `primary`, `secondary_vmbo`, `secondary_havo_vwo`, `special`. */
    val type: String,
    /** `public`, `roman_catholic`, `protestant`, `reformed`, `islamic`, `anthroposophic`, `interconfessional`, `general_special` or `other`. */
    val denomination: String? = null,
    /** Secondary only: the levels the school teaches, from `vmbo` (VBO/MAVO), `pro`, `havo`, `vwo`, `bridge` (brugklas). `type` is `secondary_havo_vwo` if any of `havo`/`vwo` is among them. */
    val levels: List<String>? = null,
    val distanceM: Int,
    /** `good`, `sufficient`, `insufficient`, `very_weak`, `none`. */
    val inspection: String? = null,
    @Serializable(LocalDateSerializer::class) val inspectedOn: LocalDate? = null,
)

@Serializable
data class InternationalSchool(
    val id: String,
    val name: String,
    val curriculum: String,
    val ageFrom: Int? = null,
    val ageTo: Int? = null,
    val distanceM: Int,
    val url: String? = null,
)

@Serializable
data class Safety(
    /** `buurt` or `wijk`. */
    val level: String,
    val residents: Int,
    val per1000: Double,
    val cityAvgPer1000: Double,
    /** `up`, `down` or `flat`. */
    val trend: String? = null,
    val topCategories: List<CrimeCategory> = emptyList(),
)

@Serializable
data class CrimeCategory(val code: String, val sharePct: Double)

@Serializable
data class ExpatNotes(val erfpacht: Boolean? = null, val vveLikely: Boolean? = null)

@Serializable
data class SourceRef(
    /** One of `building`, `energy`, `value`, `neighbourhood`, `risks`, `works`, `schools`, `safety`, `nearby`, `expat`. */
    val section: String,
    val name: String,
    @Serializable(LocalDateSerializer::class) val asOf: LocalDate? = null,
    /** `unavailable` when the source failed and the section is `null`. */
    val status: String? = null,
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
