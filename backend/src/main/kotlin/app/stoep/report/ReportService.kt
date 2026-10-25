package app.stoep.report

import app.stoep.cache.ReportCache
import app.stoep.sources.BagClient
import app.stoep.sources.CbsNeighbourhoods
import app.stoep.sources.EpOnline
import app.stoep.sources.Locatieserver
import app.stoep.sources.MapboxNearby
import app.stoep.sources.RceMonuments
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import org.slf4j.LoggerFactory
import java.time.Clock
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Builds `/v1/report/{bagId}` from the data sources. Each section is fetched on its own: a failing or
 * unconfigured source leaves its section out instead of failing the report. Reports with a failed
 * section are not cached, so the next request tries again.
 */
class ReportService(
    private val locatieserver: Locatieserver,
    private val bag: BagClient,
    private val monuments: RceMonuments,
    private val cbs: CbsNeighbourhoods,
    private val epOnline: EpOnline,
    private val mapbox: MapboxNearby,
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

        suspend fun <T> section(name: String, block: suspend () -> T): T? = try {
            block()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            failed.set(true)
            log.warn("Section {} failed for {}: {}", name, bagId, e.message)
            null
        }

        val report = coroutineScope {
            val facts = async { section("building") { bag.facts(bagId) } }
            val monument = async { facts.await()?.let { section("monument") { monuments.isMonument(it.footprint) } } }
            val figures = async { doc.buurtcode?.let { section("neighbourhood") { cbs.figures(it) } } }
            val label = async { section("energy") { epOnline.label(bagId) } }
            val places = async { section("nearby") { mapbox.places(address.lat, address.lon) } }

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
            val neighbourhood = doc.buurtcode?.let { code ->
                val cbsFigures = figures.await()
                if (cbsFigures != null) {
                    sources += SourceRef("neighbourhood", CbsNeighbourhoods.SOURCE, cbsFigures.asOf)
                } else {
                    sources += SourceRef("neighbourhood", Locatieserver.SOURCE, today)
                }
                Neighbourhood(
                    code = code,
                    name = doc.buurtnaam.orEmpty(),
                    households = cbsFigures?.households,
                    familiesPct = cbsFigures?.familiesPct,
                    ownerOccupiedPct = cbsFigures?.ownerOccupiedPct,
                    avgIncomeEur = cbsFigures?.avgIncomeEur,
                )
            }
            val energy = label.await()?.let {
                sources += SourceRef("energy", EpOnline.SOURCE, today)
                Energy(it.label, it.registeredOn)
            }
            val nearby = places.await().orEmpty()
            if (nearby.isNotEmpty()) sources += SourceRef("nearby", MapboxNearby.SOURCE, today)

            Report(
                id = "rpt_" + UUID.randomUUID().toString().replace("-", ""),
                generatedAt = clock.instant(),
                address = address,
                building = building,
                energy = energy,
                neighbourhood = neighbourhood,
                nearby = nearby,
                expat = expat,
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
        private val SECTION_ORDER = listOf("building", "energy", "value", "neighbourhood", "risks", "nearby", "expat")
    }
}
