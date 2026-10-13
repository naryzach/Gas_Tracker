package com.naryzach.gastracker.domain

/** One stretch between full tanks: the distance driven, fuel burned and money spent over it. */
data class Interval(
    val fillUpId: Long,
    val vehicleId: Long,
    val date: String,
    val miles: Double,
    val gallons: Double,
    val cost: Double,
) {
    /** Miles per US gallon, the canonical efficiency (miles per kWh for an electric vehicle). */
    val mpg: Double get() = miles / gallons
}

object Efficiency {
    /**
     * Efficiency intervals for any mix of vehicles. Each interval ends at a full-tank fill-up and
     * includes every partial fill-up since the previous full one, so topping up halfway never skews the result.
     * A fill-up flagged as following a missed one starts a fresh chain and is not itself measured.
     */
    fun intervals(fillUps: List<FillUp>): List<Interval> {
        val result = mutableListOf<Interval>()
        fillUps.groupBy { it.vehicleId }.forEach { (_, ofVehicle) ->
            var miles = 0.0
            var gallons = 0.0
            var cost = 0.0
            for (e in ofVehicle.sortedWith(compareBy({ it.date }, { it.id }))) {
                if (e.skippedPrevious) {
                    miles = 0.0; gallons = 0.0; cost = 0.0
                    continue
                }
                miles += e.tripMiles
                gallons += e.gallons
                cost += e.cost
                if (e.fullTank) {
                    if (miles > 0 && gallons > 0) result.add(Interval(e.id, e.vehicleId, e.date, miles, gallons, cost))
                    miles = 0.0; gallons = 0.0; cost = 0.0
                }
            }
        }
        return result.sortedWith(compareBy({ it.date }, { it.fillUpId }))
    }

    /** Efficiency for each full-tank fill-up that has one, keyed by fill-up id (canonical MPG). */
    fun mpgByFillUp(fillUps: List<FillUp>): Map<Long, Double> = intervals(fillUps).associate { it.fillUpId to it.mpg }
}

/** Summary numbers for a set of fill-ups. Efficiency values are canonical (miles per US gallon). */
data class Stats(
    val fillUps: Int,
    val totalGallons: Double,
    val totalMiles: Double,
    val totalSpend: Double,
    val averageMpg: Double?,
    val bestMpg: Double?,
    val worstMpg: Double?,
    val costPerMile: Double?,
    val averagePricePerGallon: Double?,
    val lastDate: String?,
) {
    companion object {
        fun of(fillUps: List<FillUp>): Stats {
            val intervals = Efficiency.intervals(fillUps)
            val intervalMiles = intervals.sumOf { it.miles }
            val intervalGallons = intervals.sumOf { it.gallons }
            val totalGallons = fillUps.sumOf { it.gallons }
            val totalSpend = fillUps.sumOf { it.cost }
            return Stats(
                fillUps = fillUps.size,
                totalGallons = totalGallons,
                totalMiles = fillUps.sumOf { it.tripMiles },
                totalSpend = totalSpend,
                averageMpg = if (intervalGallons > 0) intervalMiles / intervalGallons else null,
                bestMpg = intervals.maxOfOrNull { it.mpg },
                worstMpg = intervals.minOfOrNull { it.mpg },
                costPerMile = if (intervalMiles > 0) intervals.sumOf { it.cost } / intervalMiles else null,
                averagePricePerGallon = if (totalGallons > 0) totalSpend / totalGallons else null,
                lastDate = fillUps.map { it.date }.filter { it.isNotEmpty() }.maxOrNull(),
            )
        }
    }
}
