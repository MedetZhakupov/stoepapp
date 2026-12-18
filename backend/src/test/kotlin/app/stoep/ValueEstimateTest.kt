package app.stoep

import app.stoep.report.ValueEstimate
import app.stoep.sources.CbsPriceIndex
import app.stoep.sources.upstreamClient
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class ValueEstimateTest {
    @Test
    fun rangeIsRoundedToFiveThousand() {
        assertEquals(940_000 to 1_150_000, ValueEstimate.range(871_000, 156.7 / 130.5))
        assertEquals(450_000 to 550_000, ValueEstimate.range(500_000, 1.0))
    }

    @Test
    fun priceIndexUsesWholeMonthsOnly() = runTest {
        val change = CbsPriceIndex(upstreamClient(Fixtures().engine)).change(2024)!!
        assertEquals(130.5, change.atValueDate)
        // The fixture also holds a later quarter (2026KW03 = 156.4); the newest month wins.
        assertEquals(156.7, change.latest)
        assertEquals("2026MM10", change.latestMonth)
    }

    @Test
    fun priceIndexIsNullWithoutTheValueMonth() = runTest {
        assertNull(CbsPriceIndex(upstreamClient(Fixtures().engine)).change(2010))
    }
}
