package com.naryzach.gastracker.domain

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

enum class ElectricEfficiencyUnit(val label: String, val higherIsBetter: Boolean) {
    MI_PER_KWH("mi/kWh", true),
    KM_PER_KWH("km/kWh", true),
    KWH_PER_100MI("kWh/100 mi", false),
    KWH_PER_100KM("kWh/100 km", false);

    companion object {
        /** The electric unit that goes with a fuel efficiency unit, for settings saved before electric vehicles existed. */
        fun defaultFor(efficiency: EfficiencyUnit): ElectricEfficiencyUnit = when (efficiency) {
            EfficiencyUnit.L_PER_100KM -> KWH_PER_100KM
            EfficiencyUnit.KM_PER_L -> KM_PER_KWH
            else -> MI_PER_KWH
        }
    }
}

data class UnitSettings(
    val distance: DistanceUnit = DistanceUnit.MILES,
    val volume: VolumeUnit = VolumeUnit.US_GALLON,
    val efficiency: EfficiencyUnit = EfficiencyUnit.MPG_US,
    val electricEfficiency: ElectricEfficiencyUnit = ElectricEfficiencyUnit.defaultFor(efficiency),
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

    /** The EPA's figure: the energy in a gallon of gasoline, 33.705 kWh, used to compare electric and gas efficiency. */
    const val KWH_PER_GALLON_EQUIVALENT = 33.705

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

/** Electric efficiency for [miles] driven on [kwh], in [unit]. Null when either is not positive. */
fun Units.electricEfficiency(miles: Double, kwh: Double, unit: ElectricEfficiencyUnit): Double? {
    if (miles <= 0.0 || kwh <= 0.0) return null
    val km = miles * KM_PER_MILE
    return when (unit) {
        ElectricEfficiencyUnit.MI_PER_KWH -> miles / kwh
        ElectricEfficiencyUnit.KM_PER_KWH -> km / kwh
        ElectricEfficiencyUnit.KWH_PER_100MI -> kwh / miles * 100.0
        ElectricEfficiencyUnit.KWH_PER_100KM -> kwh / km * 100.0
    }
}

/** Miles per gallon-equivalent (MPGe) for an electric vehicle's miles per kWh, so it can sit beside a gas vehicle. */
fun Units.mpgEquivalent(milesPerKwh: Double): Double = milesPerKwh * KWH_PER_GALLON_EQUIVALENT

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

    // ---- per powertrain: gas amounts are gallons or liters, electric ones are kWh and are never converted ----

    fun amount(amount: Double, p: Powertrain): String = if (p == Powertrain.ELECTRIC) number(amount, 0, 3) else volume(amount)
    fun amountWithUnit(amount: Double, p: Powertrain): String = amount(amount, p) + " " + energyUnit(p)
    fun energyUnit(p: Powertrain): String = if (p == Powertrain.ELECTRIC) "kWh" else units.volume.short

    /** Price per gallon/liter, or per kWh. */
    fun unitPrice(price: Double, p: Powertrain): String = if (p == Powertrain.ELECTRIC) symbol + number(price, 2, 3) else price(price)
    fun unitPriceValue(price: Double, p: Powertrain): Double = if (p == Powertrain.ELECTRIC) price else priceValue(price)

    /** A canonical efficiency (miles per gallon, or per kWh) as a number in the user's unit for that powertrain. */
    fun efficiencyOf(canonical: Double?, p: Powertrain): Double? {
        if (canonical == null) return null
        return if (p == Powertrain.ELECTRIC) Units.electricEfficiency(canonical, 1.0, units.electricEfficiency)
        else Units.efficiency(canonical, 1.0, units.efficiency)
    }

    fun efficiencyLabel(p: Powertrain): String = if (p == Powertrain.ELECTRIC) units.electricEfficiency.label else units.efficiency.label
    fun efficiencyHigherIsBetter(p: Powertrain): Boolean =
        if (p == Powertrain.ELECTRIC) units.electricEfficiency.higherIsBetter else units.efficiency.higherIsBetter
    fun efficiencyNumber(canonical: Double?, p: Powertrain): String = efficiencyValue(efficiencyOf(canonical, p))
    fun efficiencyFull(canonical: Double?, p: Powertrain): String =
        efficiencyOf(canonical, p)?.let { number(it, 1, 1) + " " + efficiencyLabel(p) } ?: DASH

    /** Efficiency on the gas scale, with electric vehicles shown as MPG-equivalent, so every vehicle can be ranked together. */
    fun efficiencyEquivalentOf(canonical: Double?, p: Powertrain): Double? {
        if (canonical == null) return null
        val mpg = if (p == Powertrain.ELECTRIC) Units.mpgEquivalent(canonical) else canonical
        return Units.efficiency(mpg, 1.0, units.efficiency)
    }

    companion object {
        const val DASH = "—"
    }
}
