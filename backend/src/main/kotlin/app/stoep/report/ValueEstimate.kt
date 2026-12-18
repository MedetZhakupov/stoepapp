package app.stoep.report

import kotlin.math.roundToInt

/**
 * The indicative value range. There is no open, licence-clean WOZ value per home (see `docs/decisions.md`),
 * and CBS publishes no price per m², so the range is the buurt's average WOZ value moved to today with the CBS
 * price index, plus and minus [SPREAD]. It describes a typical home in the buurt, not this one.
 */
object ValueEstimate {
    const val METHOD = "cbs_buurt_woz_indexed"
    const val SPREAD = 0.10
    private const val ROUND_TO = 5_000

    fun range(buurtAvgWozEur: Int, indexFactor: Double): Pair<Int, Int> {
        val centre = buurtAvgWozEur * indexFactor
        return roundTo(centre * (1 - SPREAD)) to roundTo(centre * (1 + SPREAD))
    }

    private fun roundTo(euros: Double) = (euros / ROUND_TO).roundToInt() * ROUND_TO
}
