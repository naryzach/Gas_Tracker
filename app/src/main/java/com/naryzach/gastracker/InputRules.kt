package com.naryzach.gastracker

import java.util.Locale

/**
 * Validation and normalization for user-entered and imported values.
 * Pure Kotlin (no Android types) so it can be unit tested on the JVM.
 */
object InputRules {
    private const val MAX_VEHICLE_NAME_LENGTH = 40
    private val DATE_REGEX = Regex("""(\d{4})-(\d{1,2})-(\d{1,2})""")

    /** Parses a typed number. Accepts a comma as the decimal separator; rejects NaN and Infinity. */
    fun parseNumber(text: String): Double? =
        text.trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() }

    /** Trims, collapses whitespace (including line breaks) and caps the length of a vehicle name. */
    fun cleanVehicleName(raw: String): String =
        raw.trim().replace(Regex("\\s+"), " ").take(MAX_VEHICLE_NAME_LENGTH).trim()

    /** Returns [raw] as a zero-padded yyyy-MM-dd date, or null if it isn't a real calendar date. */
    fun normalizeDate(raw: String): String? {
        val match = DATE_REGEX.matchEntire(raw.trim()) ?: return null
        val (year, month, day) = match.destructured.toList().map { it.toInt() }
        if (month !in 1..12 || day !in 1..daysInMonth(year, month)) return null
        return String.format(Locale.ROOT, "%04d-%02d-%02d", year, month, day)
    }

    private fun daysInMonth(year: Int, month: Int): Int = when (month) {
        2 -> if (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) 29 else 28
        4, 6, 9, 11 -> 30
        else -> 31
    }
}
