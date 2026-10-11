package com.example.gastracker.domain

/*
 * Core data. Volumes are US gallons and distances are miles no matter what units are shown;
 * see Units.kt for converting at the edges.
 */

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
) {
    /** "2018 Honda Accord" style line, built from whatever has been filled in. */
    val description: String
        get() = listOfNotNull(year?.toString(), make, model).joinToString(" ")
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
) {
    val cost: Double get() = gallons * pricePerGallon
}
