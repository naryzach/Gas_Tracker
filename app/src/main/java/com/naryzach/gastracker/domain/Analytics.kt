package com.naryzach.gastracker.domain

import java.time.LocalDate
import java.time.YearMonth

/** How far back the Insights screen looks. */
enum class InsightRange(val label: String, val months: Int?) {
    MONTHS_3("3 months", 3),
    MONTHS_6("6 months", 6),
    MONTHS_12("12 months", 12),
    ALL("All time", null),
}

object Analytics {
    fun parseDate(date: String): LocalDate? = runCatching { LocalDate.parse(date) }.getOrNull()

    /** The [count] calendar months ending at the month of [end], oldest first. */
    fun lastMonths(count: Int, end: YearMonth): List<YearMonth> = (count - 1 downTo 0).map { end.minusMonths(it.toLong()) }

    /** Months spanned by the data, oldest first, capped to the most recent [limit]. */
    fun monthsCovering(fillUps: List<FillUp>, end: YearMonth, limit: Int = 24): List<YearMonth> {
        val first = fillUps.mapNotNull { parseDate(it.date) }.minOrNull()?.let { YearMonth.from(it) } ?: return listOf(end)
        val span = (java.time.temporal.ChronoUnit.MONTHS.between(first, end) + 1).toInt().coerceIn(1, limit)
        return lastMonths(span, end)
    }

    fun inRange(fillUps: List<FillUp>, months: List<YearMonth>): List<FillUp> {
        if (months.isEmpty()) return emptyList()
        val first = months.first().atDay(1)
        val last = months.last().atEndOfMonth()
        return fillUps.filter { f -> parseDate(f.date)?.let { it in first..last } ?: false }
    }

    /** Total spent per month for each vehicle: vehicleId to one amount per month in [months]. */
    fun monthlySpend(fillUps: List<FillUp>, months: List<YearMonth>): Map<Long, List<Double>> {
        val index = months.withIndex().associate { it.value to it.index }
        val out = mutableMapOf<Long, DoubleArray>()
        for (f in fillUps) {
            val ym = parseDate(f.date)?.let { YearMonth.from(it) } ?: continue
            val i = index[ym] ?: continue
            out.getOrPut(f.vehicleId) { DoubleArray(months.size) }[i] += f.cost
        }
        return out.mapValues { it.value.toList() }
    }

    /** Average price per gallon in each month (weighted by gallons); null when nothing was bought. */
    fun monthlyAveragePrice(fillUps: List<FillUp>, months: List<YearMonth>): List<Double?> =
        months.map { ym ->
            val ofMonth = fillUps.filter { f -> parseDate(f.date)?.let { YearMonth.from(it) == ym } ?: false }
            val gallons = ofMonth.sumOf { it.gallons }
            if (gallons > 0) ofMonth.sumOf { it.cost } / gallons else null
        }

    /** Percent change from [previous] to [current]; null when there is nothing to compare against. */
    fun percentChange(current: Double, previous: Double): Double? =
        if (previous > 0) (current / previous - 1.0) * 100.0 else null
}

/** Why a fill-up looks out of place, and where it probably belongs. */
data class OutlierHint(val fillUpId: Long, val typicalGallons: Double, val typicalMpg: Double, val suggestedVehicleId: Long?)

object Outliers {
    private fun median(values: List<Double>): Double? {
        if (values.isEmpty()) return null
        val s = values.sorted()
        return if (s.size % 2 == 1) s[s.size / 2] else (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0
    }

    /**
     * Flags a fill-up that is much smaller than the vehicle's usual one AND whose efficiency is far from usual,
     * which usually means it was logged against the wrong vehicle. Partial fills with normal efficiency are fine.
     * Needs at least [minHistory] other fill-ups for the vehicle to judge by.
     */
    fun check(fillUp: FillUp, all: List<FillUp>, minHistory: Int = 5, mpgById: Map<Long, Double> = Efficiency.mpgByFillUp(all)): OutlierHint? {
        val mine = mpgById[fillUp.id] ?: return null
        val others = all.filter { it.vehicleId == fillUp.vehicleId && it.id != fillUp.id }
        if (others.size < minHistory) return null
        val typicalGallons = median(others.map { it.gallons }) ?: return null
        val typicalMpg = median(others.mapNotNull { mpgById[it.id] }) ?: return null
        val smallFill = fillUp.gallons < typicalGallons * 0.5
        val oddEfficiency = typicalMpg > 0 && kotlin.math.abs(mine / typicalMpg - 1.0) > 0.30
        if (!(smallFill && oddEfficiency)) return null

        // Which other vehicle has fill-ups like this one?
        val suggestion = all.filter { it.vehicleId != fillUp.vehicleId }.groupBy { it.vehicleId }
            .mapNotNull { (vid, entries) ->
                if (entries.size < minHistory) return@mapNotNull null
                val g = median(entries.map { it.gallons }) ?: return@mapNotNull null
                val m = median(entries.mapNotNull { mpgById[it.id] }) ?: return@mapNotNull null
                val gallonsClose = fillUp.gallons in (g * 0.5)..(g * 2.0)
                val mpgClose = kotlin.math.abs(mine / m - 1.0) <= 0.20
                if (gallonsClose && mpgClose) vid to kotlin.math.abs(mine / m - 1.0) else null
            }
            .minByOrNull { it.second }?.first
        return OutlierHint(fillUp.id, typicalGallons, typicalMpg, suggestion)
    }

    /** Fill-ups that can be compared with [vehicleId]'s: those of vehicles that run on the same thing. */
    fun sameKind(all: List<FillUp>, vehicles: List<Vehicle>, vehicleId: Long): List<FillUp> {
        val electricIds = vehicles.filter { it.isElectric }.map { it.id }.toSet()
        val electric = vehicleId in electricIds
        return all.filter { (it.vehicleId in electricIds) == electric }
    }

    /** Like [checkAll], but gas and electric vehicles are judged separately, since their amounts and efficiencies don't compare. */
    fun checkAll(all: List<FillUp>, vehicles: List<Vehicle>, minHistory: Int = 5): Map<Long, OutlierHint> {
        val electricIds = vehicles.filter { it.isElectric }.map { it.id }.toSet()
        val (electric, gas) = all.partition { it.vehicleId in electricIds }
        return checkAll(gas, minHistory) + checkAll(electric, minHistory)
    }

    /** Hints for every fill-up that looks out of place, keyed by fill-up id. */
    fun checkAll(all: List<FillUp>, minHistory: Int = 5): Map<Long, OutlierHint> {
        val mpgById = Efficiency.mpgByFillUp(all)
        return all.mapNotNull { f -> check(f, all, minHistory, mpgById)?.let { f.id to it } }.toMap()
    }
}
