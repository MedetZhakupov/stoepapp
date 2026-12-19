package app.stoep.report

import app.stoep.cache.ReportCache
import app.stoep.sources.BagClient
import app.stoep.sources.CbsNeighbourhoods
import app.stoep.sources.CbsPriceIndex
import app.stoep.sources.EpOnline
import app.stoep.sources.LiveabilityLookup
import app.stoep.sources.Locatieserver
import app.stoep.sources.MapboxNearby
import app.stoep.sources.PoliceSafety
import app.stoep.sources.PostgisSchools
import app.stoep.sources.PostgisLiveability
import app.stoep.sources.RceMonuments
import app.stoep.sources.RivmNoise
import app.stoep.sources.RorFlood
import app.stoep.sources.SchoolLookup
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import org.slf4j.LoggerFactory
import java.time.Clock
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Builds `/v1/report/{bagId}` from the data sources. Each section is fetched on its own: a failing or
 * unconfigured source leaves its section `null` instead of failing the report; a failed one is listed in
 * `sources` with `status: unavailable`. Reports with a failed lookup are not cached, so the next request tries again.
 */
class ReportService(
    private val locatieserver: Locatieserver,
    private val bag: BagClient,
    private val monuments: RceMonuments,
    private val cbs: CbsNeighbourhoods,
    private val priceIndex: CbsPriceIndex,
    private val epOnline: EpOnline,
    private val mapbox: MapboxNearby,
    private val flood: RorFlood,
    private val noise: RivmNoise,
    /** `null` without PostgreSQL: the liveability section is then not offered. */
    private val liveability: LiveabilityLookup?,
    private val police: PoliceSafety,
    /** `null` without PostgreSQL: the schools section is then not offered. */
    private val schoolLookup: SchoolLookup?,
    private val cache: ReportCache,
    private val clock: Clock = Clock.systemUTC(),
) {
    private val log = LoggerFactory.getLogger(ReportService::class.java)

    /** `null` when the BAG ID is not a known address. */
    suspend fun report(bagId: String, sourceUrl: String?): Report? {
        if (!BAG_ID.matches(bagId)) return null
        val cached = try {
            cache.get(bagId)
        } catch (e: Exception) {
            log.warn("Could not read cached report for {}: {}", bagId, e.message)
            null
        }
        cached?.let { return it.copy(sourceUrl = sourceUrl) }

        val doc = locatieserver.address(bagId) ?: return null
        val address = doc.address ?: return null
        val failed = AtomicBoolean(false)
        val unavailable = ConcurrentHashMap<String, String>()

        /** Runs one section's lookup; on failure the section is `null` and listed as unavailable. */
        suspend fun <T> section(name: String, source: String, alsoFor: String? = null, block: suspend () -> T): T? = try {
            block()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            failed.set(true)
            unavailable.putIfAbsent(name, source)
            alsoFor?.let { unavailable.putIfAbsent(it, source) }
            log.warn("Section {} ({}) failed for {}: {}", name, source, bagId, e.message)
            null
        }

        val report = coroutineScope {
            val facts = async { section("building", BagClient.SOURCE) { bag.facts(bagId) } }
            // A failed monument lookup leaves only that field empty, but still skips the cache.
            val monument = async {
                facts.await()?.let { section("monument", RceMonuments.SOURCE) { monuments.isMonument(it.footprint) } }
            }
            // The value section reads the same buurt row, so a failure here makes both sections unavailable.
            val figures = async {
                doc.buurtcode?.let { section("neighbourhood", CbsNeighbourhoods.SOURCE, alsoFor = "value") { cbs.figures(it) } }
            }
            val index = async {
                figures.await()?.let { f ->
                    f.avgWozEur?.let { _ ->
                        f.avgWozValueYear?.let { year -> section("value", CbsPriceIndex.SOURCE) { priceIndex.change(year) } }
                    }
                }
            }
            val label = async { section("energy", EpOnline.SOURCE) { epOnline.label(bagId) } }
            val floodDepth = async { section("flood", RorFlood.SOURCE) { flood.depthAt(address.lat, address.lon) } }
            val noiseDb = async { section("noise", RivmNoise.SOURCE) { noise.lden(address.lat, address.lon) } }
            val score = async {
                liveability?.let { section("liveability", PostgisLiveability.SOURCE) { it.at(address.lat, address.lon) } }
            }
            val nearbySchools = async {
                schoolLookup?.let { section("schools", PostgisSchools.SOURCE) { it.near(address.lat, address.lon) } }
            }
            val crime = async {
                doc.buurtcode?.let { section("safety", PoliceSafety.SOURCE) { police.at(it) } }
            }
            val places = async {
                if (mapbox.isEnabled) section("nearby", MapboxNearby.SOURCE) { mapbox.places(address.lat, address.lon) } else null
            }

            val today = LocalDate.now(clock.withZone(ZoneOffset.UTC))
            val sources = mutableListOf<SourceRef>()

            val building = facts.await()?.let {
                sources += SourceRef("building", BagClient.SOURCE, it.asOf)
                Building(it.buildYear, it.areaM2, it.use, it.unitsInBuilding, monument.await())
            }
            val expat = building?.unitsInBuilding?.let { units ->
                sources += SourceRef("expat", BagClient.SOURCE, facts.await()?.asOf)
                ExpatNotes(vveLikely = units > 1)
            }
            val neighbourhood = figures.await()?.let {
                sources += SourceRef("neighbourhood", CbsNeighbourhoods.SOURCE, it.asOf)
                NeighbourhoodStats(
                    name = doc.buurtnaam,
                    households = it.households,
                    familiesPct = it.familiesPct,
                    ownerOccupiedPct = it.ownerOccupiedPct,
                    avgIncomeEur = it.avgIncomeEur,
                )
            }
            val value = figures.await()?.let { f ->
                val change = index.await()
                if (f.avgWozEur == null || change == null) return@let null
                val (low, high) = ValueEstimate.range(f.avgWozEur, change.factor)
                sources += SourceRef("value", "${CbsNeighbourhoods.SOURCE} ${f.avgWozValueYear}; ${CbsPriceIndex.SOURCE}", change.asOf)
                Value(estimateLow = low, estimateHigh = high, method = ValueEstimate.METHOD)
            }
            val energy = label.await()?.let {
                sources += SourceRef("energy", EpOnline.SOURCE, today)
                Energy(it.label, it.registeredOn)
            }
            val liveabilityScore = score.await()?.also {
                sources += SourceRef("liveability", PostgisLiveability.SOURCE, it.asOf)
            }
            // Flood and noise are one section. It is there when either lookup worked (an address outside every flood
            // cell has no depth); it is unavailable only when both failed. A half-failed section is not cached.
            val depth = floodDepth.await()
            val noiseLevel = noiseDb.await()
            val risksFailed = listOf("flood", "noise").filter { unavailable.containsKey(it) }
            val risks = if (risksFailed.size < 2) {
                sources += SourceRef("risks", RISKS_SOURCE)
                Risks(floodDepthM = depth, noiseDb = noiseLevel)
            } else {
                sources += SourceRef("risks", RISKS_SOURCE, status = UNAVAILABLE)
                null
            }
            val schools = nearbySchools.await()?.also {
                sources += SourceRef("schools", PostgisSchools.SOURCE, it.asOf)
            }
            val safety = crime.await()?.also {
                sources += SourceRef("safety", PoliceSafety.SOURCE, it.asOf)
            }
            val nearby = places.await()?.also {
                sources += SourceRef("nearby", MapboxNearby.SOURCE, today)
                // A kind that failed is shown as unavailable; retry on the next request rather than caching it.
                if (it.isPartial) failed.set(true)
            }

            unavailable.filterKeys { it in SECTION_ORDER }.forEach { (section, source) ->
                sources += SourceRef(section, source, status = UNAVAILABLE)
            }

            Report(
                id = "rpt_" + UUID.randomUUID().toString().replace("-", ""),
                generatedAt = clock.instant(),
                address = address,
                free = FreePart(
                    building = building,
                    energy = energy,
                    liveability = liveabilityScore?.let { Liveability(it.score, it.cityAvg) },
                    nearby = nearby?.places,
                    nearbySearched = nearby?.searched,
                    expat = expat,
                    // No per-home WOZ source is allowed, so `valueLatest` stays empty. The works section has no source yet.
                    // Risk teasers wait for heat and foundation: the levels (low/medium/high) are decided in the app, and
                    // two of four risks have no data. Schools and safety teasers are counts of what the pass part holds.
                    teasers = Teasers(
                        schoolsWithin1km = schools?.within1km,
                        safetyAvailable = safety?.let { true },
                    ),
                ),
                // Phase 1 (spec v2 §10.1): always included; the app gates what it shows.
                pass = PassPart(value = value, neighbourhood = neighbourhood, risks = risks, schools = schools?.schools, safety = safety?.safety),
                sources = sources.sortedBy { SECTION_ORDER.indexOf(it.section) },
            )
        }

        if (!failed.get()) {
            try {
                cache.put(report)
            } catch (e: Exception) {
                log.warn("Could not cache report for {}: {}", bagId, e.message)
            }
        }
        return report.copy(sourceUrl = sourceUrl)
    }

    companion object {
        /** A BAG verblijfsobject (or ligplaats/standplaats) ID: 16 digits. */
        val BAG_ID = Regex("\\d{16}")
        private val SECTION_ORDER = listOf(
            "building", "energy", "value", "neighbourhood", "liveability", "risks", "works", "schools", "safety", "nearby", "expat",
        )
        private const val UNAVAILABLE = "unavailable"
        private val RISKS_SOURCE = "${RorFlood.SOURCE}; ${RivmNoise.SOURCE}"
    }
}
