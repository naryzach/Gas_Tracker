package com.example.gastracker.domain

import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

/*
 * Everything is stored in US gallons and miles. These types convert to and from whatever the user picked
 * for display, so switching units never rewrites the data. Pure Kotlin, covered by unit tests.
 */

enum class DistanceUnit(val short: String, val long: String, val perMile: Double) {
    MILES("mi", "miles", 1.0),
    KILOMETERS("km", "kilometers", 1.609344),
}

enum class VolumeUnit(val short: String, val long: String, val liters: Double) {
    US_GALLON("gal", "gallons", 3.785411784),
    IMPERIAL_GALLON("gal", "gallons (imperial)", 4.54609),
    LITER("L", "liters", 1.0),
}

enum class EfficiencyUnit(val label: String, val higherIsBetter: Boolean) {
    MPG_US("MPG", true),
    MPG_IMPERIAL("MPG (imp)", true),
    L_PER_100KM("L/100 km", false),
    KM_PER_L("km/L", true),
}

data class UnitSettings(
    val distance: DistanceUnit = DistanceUnit.MILES,
    val volume: VolumeUnit = VolumeUnit.US_GALLON,
    val efficiency: EfficiencyUnit = EfficiencyUnit.MPG_US,
)

enum class UnitPreset(val label: String, val detail: String, val settings: UnitSettings) {
    US("US", "miles · gallons · MPG", UnitSettings(DistanceUnit.MILES, VolumeUnit.US_GALLON, EfficiencyUnit.MPG_US)),
    UK("UK", "miles · liters · MPG (imperial)", UnitSettings(DistanceUnit.MILES, VolumeUnit.LITER, EfficiencyUnit.MPG_IMPERIAL)),
    METRIC("Metric", "kilometers · liters · L/100 km", UnitSettings(DistanceUnit.KILOMETERS, VolumeUnit.LITER, EfficiencyUnit.L_PER_100KM)),
    METRIC_KML("Metric, km per liter", "kilometers · liters · km/L", UnitSettings(DistanceUnit.KILOMETERS, VolumeUnit.LITER, EfficiencyUnit.KM_PER_L));

    companion object {
        fun matching(settings: UnitSettings): UnitPreset? = entries.firstOrNull { it.settings == settings }
    }
}

object Units {
    const val LITERS_PER_US_GALLON = 3.785411784
    const val KM_PER_MILE = 1.609344

    fun distanceOf(miles: Double, unit: DistanceUnit) = miles * unit.perMile
    fun milesOf(distance: Double, unit: DistanceUnit) = distance / unit.perMile

    fun volumeOf(gallons: Double, unit: VolumeUnit) = gallons * LITERS_PER_US_GALLON / unit.liters
    fun gallonsOf(volume: Double, unit: VolumeUnit) = volume * unit.liters / LITERS_PER_US_GALLON

    /** Price per US gallon to price per [unit]. */
    fun priceOf(pricePerGallon: Double, unit: VolumeUnit) = pricePerGallon * unit.liters / LITERS_PER_US_GALLON
    fun pricePerGallonOf(pricePerUnit: Double, unit: VolumeUnit) = pricePerUnit * LITERS_PER_US_GALLON / unit.liters

    fun costPerDistance(costPerMile: Double, unit: DistanceUnit) = costPerMile / unit.perMile

    /** Fuel efficiency for [miles] driven on [gallons] (US), in [unit]. Null when either is not positive. */
    fun efficiency(miles: Double, gallons: Double, unit: EfficiencyUnit): Double? {
        if (miles <= 0.0 || gallons <= 0.0) return null
        val liters = gallons * LITERS_PER_US_GALLON
        val km = miles * KM_PER_MILE
        return when (unit) {
            EfficiencyUnit.MPG_US -> miles / gallons
            EfficiencyUnit.MPG_IMPERIAL -> miles / (liters / VolumeUnit.IMPERIAL_GALLON.liters)
            EfficiencyUnit.L_PER_100KM -> liters / km * 100.0
            EfficiencyUnit.KM_PER_L -> km / liters
        }
    }
}

/** Currency shown next to amounts. Amounts are never converted, only labelled. */
data class CurrencySetting(val code: String = "USD") {
    fun symbol(locale: Locale = Locale.getDefault()): String =
        runCatching { Currency.getInstance(code).getSymbol(locale) }.getOrDefault(code)

    companion object {
        val choices = listOf("USD", "EUR", "GBP", "CAD", "AUD", "JPY", "CHF", "MXN", "INR")
    }
}

/** Turns stored values into the text shown on screen, using the user's units and currency. */
class Formatter(
    val units: UnitSettings = UnitSettings(),
    val currency: CurrencySetting = CurrencySetting(),
    val locale: Locale = Locale.US,
) {
    private val symbol = currency.symbol(locale)

    private fun number(value: Double, minDecimals: Int, maxDecimals: Int): String =
        NumberFormat.getNumberInstance(locale).apply {
            minimumFractionDigits = minDecimals
            maximumFractionDigits = maxDecimals
        }.format(value)

    fun money(amount: Double): String = symbol + number(amount, 2, 2)

    /** A short amount for chart axes: "$120", "$4.50". */
    fun axisAmount(amount: Double, decimals: Int = 0): String = symbol + number(amount, decimals, decimals)

    /** Price per volume unit as a plain number for charts (already converted to the display unit). */
    fun priceValue(pricePerGallon: Double): Double = Units.priceOf(pricePerGallon, units.volume)

    /** Price per volume unit; shows a third decimal only when the price has one (e.g. 3.999). */
    fun price(pricePerGallon: Double): String {
        val v = Units.priceOf(pricePerGallon, units.volume)
        return symbol + number(v, 2, 3)
    }

    fun costPerDistance(costPerMile: Double): String =
        symbol + number(Units.costPerDistance(costPerMile, units.distance), 3, 3)

    fun volume(gallons: Double): String = number(Units.volumeOf(gallons, units.volume), 0, 3)
    fun volumeWithUnit(gallons: Double): String = volume(gallons) + " " + units.volume.short

    fun distance(miles: Double, decimals: Int = 1): String = number(Units.distanceOf(miles, units.distance), 0, decimals)
    fun distanceWithUnit(miles: Double, decimals: Int = 1): String = distance(miles, decimals) + " " + units.distance.short

    /** Efficiency number only, or an em dash when it cannot be computed. */
    fun efficiency(miles: Double, gallons: Double): String =
        Units.efficiency(miles, gallons, units.efficiency)?.let { number(it, 1, 1) } ?: DASH

    fun efficiencyWithUnit(miles: Double, gallons: Double): String =
        Units.efficiency(miles, gallons, units.efficiency)?.let { number(it, 1, 1) + " " + units.efficiency.label } ?: DASH

    fun efficiencyValue(value: Double?): String = value?.let { number(it, 1, 1) } ?: DASH

    companion object {
        const val DASH = "—"
    }
}
