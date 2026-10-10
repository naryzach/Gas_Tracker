package com.example.gastracker

import java.util.Locale

/**
 * Summary numbers for a set of fill-ups. Pure Kotlin (no Android types) so it can be unit tested.
 *
 * "Miles" on a fill-up is the distance driven on that tank, and "price" is the price per gallon.
 * A fill-up with 0 miles (e.g. the first one for a new vehicle) has no MPG, so MPG and cost-per-mile
 * only use fill-ups that have miles; totals and the average price use every fill-up.
 */
data class FillUpStats(
    val fillUps: Int,
    val totalGallons: Double,
    val totalMiles: Double,
    val totalSpend: Double,
    val averageMpg: Double?,
    val bestMpg: Double?,
    val worstMpg: Double?,
    val costPerMile: Double?,
    val averagePricePerGallon: Double?,
    val lastFillUpDate: String?
) {
    companion object {
        fun of(entries: List<FillUp>): FillUpStats {
            val measured = entries.filter { it.miles > 0 && it.gallons > 0 }
            val measuredMiles = measured.sumOf { it.miles }
            val measuredGallons = measured.sumOf { it.gallons }
            val measuredSpend = measured.sumOf { it.gallons * it.price }

            val totalGallons = entries.sumOf { it.gallons }
            val totalSpend = entries.sumOf { it.gallons * it.price }
            val mpgs = measured.map { it.miles / it.gallons }

            return FillUpStats(
                fillUps = entries.size,
                totalGallons = totalGallons,
                totalMiles = entries.sumOf { it.miles },
                totalSpend = totalSpend,
                averageMpg = if (measuredGallons > 0) measuredMiles / measuredGallons else null,
                bestMpg = mpgs.maxOrNull(),
                worstMpg = mpgs.minOrNull(),
                costPerMile = if (measuredMiles > 0) measuredSpend / measuredMiles else null,
                averagePricePerGallon = if (totalGallons > 0) totalSpend / totalGallons else null,
                lastFillUpDate = entries.map { it.date }.filter { it.isNotEmpty() }.maxOrNull()
            )
        }
    }
}

/** Turns [FillUpStats] into the (label, value) rows shown on the stats screen. */
object StatsFormatter {
    private const val NONE = "—"

    fun rows(stats: FillUpStats, locale: Locale = Locale.getDefault()): List<Pair<String, String>> {
        fun format(pattern: String, value: Double?) =
            if (value == null) NONE else String.format(locale, pattern, value)

        return listOf(
            "Fill-ups" to stats.fillUps.toString(),
            "Average MPG" to format("%.1f", stats.averageMpg),
            "Best MPG" to format("%.1f", stats.bestMpg),
            "Worst MPG" to format("%.1f", stats.worstMpg),
            "Total miles" to format("%,.1f", stats.totalMiles),
            "Total gallons" to format("%,.1f", stats.totalGallons),
            "Total spend" to format("\$%,.2f", stats.totalSpend),
            "Avg price per gallon" to format("\$%.3f", stats.averagePricePerGallon),
            "Cost per mile" to format("\$%.3f", stats.costPerMile),
            "Last fill-up" to (stats.lastFillUpDate ?: NONE)
        )
    }
}
