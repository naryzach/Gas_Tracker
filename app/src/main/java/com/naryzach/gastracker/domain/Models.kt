package com.naryzach.gastracker.domain

/*
 * Core data. Volumes are US gallons and distances are miles no matter what units are shown;
 * see Units.kt for converting at the edges.
 *
 * Electric vehicles reuse the same fields: a fill-up's "gallons" is then the kWh added, its "pricePerGallon" the
 * price per kWh, a vehicle's "tankGallons" its battery size in kWh, and efficiency is miles per kWh. Nothing
 * is converted for electricity. The vehicle's [Powertrain] says which meaning applies, so anything that adds up
 * amounts or averages prices must keep gas and electric fill-ups apart.
 */

/** What a vehicle runs on. */
enum class Powertrain(
    val key: String,
    val label: String,
    /** What to call a place where it is refuelled or charged. */
    val stationLabel: String,
    /** What to call the choice made at that place: fuel grade, or kind of charger. */
    val gradeLabel: String,
    val defaultGrades: List<String>,
    /** What the second choice is called: octane for gas, charging speed for electric. */
    val ratingLabel: String,
    val defaultRatings: List<String>,
) {
    GAS("gas", "Gas", "Station", "Fuel grade", listOf("Regular", "Midgrade", "Premium", "Diesel"), "Octane", listOf("87", "89", "91", "93")),
    ELECTRIC(
        "electric", "Electric", "Charger", "Charge type", listOf("Home", "Level 2", "DC fast"),
        "Charging speed", listOf("7 kW", "11 kW", "22 kW", "50 kW", "150 kW", "250 kW"),
    );

    companion object {
        fun fromKey(key: String?): Powertrain = entries.firstOrNull { it.key == key } ?: GAS
    }
}

enum class VehicleType(val label: String, val key: String) {
    CAR("Car", "car"),
    SUV("SUV", "suv"),
    TRUCK("Truck", "truck"),
    VAN("Van", "van"),
    MOTORCYCLE("Motorcycle", "motorcycle"),
    SCOOTER("Scooter", "scooter");

    companion object {
        fun fromKey(key: String?): VehicleType = entries.firstOrNull { it.key == key } ?: CAR

        /** Guess a type from how much fuel a typical fill-up takes (used when importing vehicles that have no type). */
        fun inferFromAverageGallons(avgGallons: Double): VehicleType = when {
            avgGallons <= 0.0 -> CAR
            avgGallons < 2.0 -> SCOOTER
            avgGallons < 6.0 -> MOTORCYCLE
            else -> CAR
        }
    }
}

object VehicleColors {
    /** ARGB colors offered in the vehicle editor, and handed out in order to new vehicles. */
    val choices: List<Long> = listOf(
        0xFF3B82C4, // blue
        0xFFF2A33A, // amber
        0xFF33B24A, // green
        0xFFD9453B, // red
        0xFF7C5CC4, // purple
        0xFF0F9D7A, // teal
        0xFF6B7480, // gray
        0xFF2A2F36, // black
    )

    fun forIndex(index: Int): Long = choices[index.mod(choices.size)]
}

data class Vehicle(
    val id: Long = 0,
    val name: String,
    val type: VehicleType = VehicleType.CAR,
    val color: Long = VehicleColors.choices[0],
    val make: String? = null,
    val model: String? = null,
    val year: Int? = null,
    val tankGallons: Double? = null,
    val fuelType: String? = null,
    val startOdometerMiles: Double? = null,
    val powertrain: Powertrain = Powertrain.GAS,
) {
    val isElectric: Boolean get() = powertrain == Powertrain.ELECTRIC

    /** "2018 Honda Accord" style line, built from whatever has been filled in. */
    val description: String
        get() = listOfNotNull(year?.toString(), make, model).joinToString(" ")

    /** "Car", or "Electric car" for an electric one. */
    val typeLabel: String
        get() = if (isElectric) "Electric " + (if (type == VehicleType.SUV) type.label else type.label.lowercase()) else type.label
}

data class FillUp(
    val id: Long = 0,
    val vehicleId: Long,
    /** yyyy-MM-dd */
    val date: String,
    val gallons: Double,
    val pricePerGallon: Double,
    /** Miles driven since the previous fill-up; 0 when unknown (e.g. the first one). */
    val tripMiles: Double,
    val odometerMiles: Double? = null,
    /** True when the tank was filled to the top, which is what makes the efficiency figure honest. */
    val fullTank: Boolean = true,
    /** True when the previous fill-up was never logged, so this one's distance covers an unknown amount of fuel. */
    val skippedPrevious: Boolean = false,
    val station: String? = null,
    val grade: String? = null,
    val notes: String? = null,
    /** Octane for a gas fill-up, charging speed for a charge: free text so any place's wording fits ("95", "E85", "50 kW"). */
    val rating: String? = null,
) {
    val cost: Double get() = gallons * pricePerGallon
}
