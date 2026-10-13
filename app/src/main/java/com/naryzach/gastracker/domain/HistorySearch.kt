package com.naryzach.gastracker.domain

import java.time.format.TextStyle
import java.util.Locale

/**
 * Finds fill-ups from words typed in the History search box. Every word has to match something about the
 * fill-up (its vehicle, station, notes, grade, date, amounts or flags), so "honda shell oct" narrows as you type.
 */
object HistorySearch {
    /** Lower-case text a fill-up can be found by. */
    fun haystack(fillUp: FillUp, vehicle: Vehicle?, fmt: Formatter, locale: Locale = Locale.getDefault()): String {
        val date = Analytics.parseDate(fillUp.date)
        val power = vehicle?.powertrain ?: Powertrain.GAS
        val parts = buildList {
            vehicle?.let { add(it.name); add(it.typeLabel) }
            fillUp.station?.let(::add)
            fillUp.grade?.let(::add)
            fillUp.rating?.let { add(it); add(power.ratingLabel) }
            fillUp.notes?.let(::add)
            add(fillUp.date)
            if (date != null) {
                add(date.month.getDisplayName(TextStyle.FULL, locale))
                add(date.month.getDisplayName(TextStyle.SHORT, locale))
                add(date.dayOfMonth.toString())
                add(date.year.toString())
                add(date.dayOfWeek.getDisplayName(TextStyle.FULL, locale))
            }
            add(fmt.money(fillUp.cost))
            add(String.format(Locale.US, "%.2f", fillUp.cost))
            add(fmt.unitPrice(fillUp.pricePerGallon, power))
            add(String.format(Locale.US, "%.3f", fillUp.pricePerGallon).trimEnd('0').trimEnd('.'))
            add(fmt.amountWithUnit(fillUp.gallons, power))
            fillUp.odometerMiles?.let { add(fmt.distance(it, 0)) }
            if (!fillUp.fullTank) add("partial")
            if (fillUp.skippedPrevious) add("missed")
            add(if (power == Powertrain.ELECTRIC) "electric" else "gas")
        }
        return parts.joinToString(" ").lowercase(locale)
    }

    /** The words in [query], lower-cased; empty when there is nothing to search for. */
    fun words(query: String, locale: Locale = Locale.getDefault()): List<String> =
        query.trim().lowercase(locale).split(Regex("\\s+")).filter { it.isNotEmpty() }

    fun matches(fillUp: FillUp, vehicle: Vehicle?, query: String, fmt: Formatter, locale: Locale = Locale.getDefault()): Boolean {
        val words = words(query, locale)
        if (words.isEmpty()) return true
        val text = haystack(fillUp, vehicle, fmt, locale)
        return words.all { it in text }
    }
}
