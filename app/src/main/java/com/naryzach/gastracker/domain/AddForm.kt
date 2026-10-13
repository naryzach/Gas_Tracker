package com.naryzach.gastracker.domain

import com.naryzach.gastracker.InputRules
import java.time.LocalDate

enum class DistanceMode { TRIP, ODOMETER }

enum class FormField { VEHICLE, VOLUME, PRICE, DISTANCE, ODOMETER }

/** What the user has typed on the Add screen, as raw text in their display units. */
data class AddForm(
    val vehicleId: Long = 0,
    val date: LocalDate = LocalDate.now(),
    val volume: String = "",
    val price: String = "",
    /** Null means "use the default from Settings". */
    val distanceMode: DistanceMode? = null,
    val trip: String = "",
    val odometer: String = "",
    val fullTank: Boolean = true,
    val missedPrevious: Boolean = false,
    val station: String = "",
    val grade: String? = null,
    val rating: String? = null,
    val notes: String = "",
    /** Null means "use the default from Settings". */
    val detailsOpen: Boolean? = null,
)

/** The live result of the form: numbers for the summary block, and either a fill-up to save or the reasons it can't be saved yet. */
data class FormEvaluation(
    val fillUp: FillUp?,
    val errors: Map<FormField, String>,
    val total: Double?,
    /** Canonical miles per gallon (miles per kWh for an electric vehicle) for this fill-up, when it is a full tank with a known distance. */
    val mpg: Double?,
    /** In odometer mode: the miles since the last reading, once it can be worked out. */
    val milesSinceLast: Double?,
    val previousOdometerMiles: Double?,
)

object AddFormLogic {
    /**
     * Works out everything about [form] for [vehicle] given the existing [fillUps]. Errors are reported for any field that
     * is filled in wrongly or missing; the screen only shows them once the user has tried to save.
     */
    fun evaluate(
        form: AddForm,
        vehicle: Vehicle?,
        fillUps: List<FillUp>,
        units: UnitSettings,
        defaultMode: DistanceMode,
    ): FormEvaluation {
        val errors = linkedMapOf<FormField, String>()
        if (vehicle == null) errors[FormField.VEHICLE] = "Add a vehicle first"

        // Electricity is entered and stored in kWh and price per kWh, so there is nothing to convert.
        val electric = vehicle?.isElectric == true
        val gallons = InputRules.parseNumber(form.volume)?.let { if (electric) it else Units.gallonsOf(it, units.volume) }?.takeIf { it > 0 }
        if (gallons == null) errors[FormField.VOLUME] = if (electric) "Enter the kWh added" else "Enter the amount of fuel"

        val pricePerGallon = InputRules.parseNumber(form.price)?.takeIf { it >= 0 }?.let { if (electric) it else Units.pricePerGallonOf(it, units.volume) }
        if (pricePerGallon == null) errors[FormField.PRICE] = "Enter the price"

        val mode = form.distanceMode ?: defaultMode
        val previousOdo = if (vehicle != null) previousOdometer(vehicle, fillUps, form.date) else null

        var tripMiles: Double? = null
        var odometerMiles: Double? = null
        var sinceLast: Double? = null
        if (mode == DistanceMode.TRIP) {
            tripMiles = InputRules.parseNumber(form.trip)?.takeIf { it >= 0 }?.let { Units.milesOf(it, units.distance) }
            if (tripMiles == null) errors[FormField.DISTANCE] = "Enter the distance driven (0 or more)"
        } else {
            odometerMiles = InputRules.parseNumber(form.odometer)?.takeIf { it > 0 }?.let { Units.milesOf(it, units.distance) }
            when {
                odometerMiles == null -> errors[FormField.ODOMETER] = "Enter the odometer reading"
                previousOdo != null && odometerMiles <= previousOdo ->
                    errors[FormField.ODOMETER] = "Must be higher than the last reading"
                previousOdo != null -> {
                    sinceLast = odometerMiles - previousOdo
                    tripMiles = sinceLast
                }
                else -> tripMiles = 0.0 // the first reading is a starting point, with no distance yet
            }
        }

        val total = if (gallons != null && pricePerGallon != null) gallons * pricePerGallon else null

        val fillUp = if (errors.isEmpty() && vehicle != null && gallons != null && pricePerGallon != null && tripMiles != null) {
            FillUp(
                vehicleId = vehicle.id,
                date = form.date.toString(),
                gallons = gallons,
                pricePerGallon = pricePerGallon,
                tripMiles = tripMiles,
                odometerMiles = odometerMiles,
                fullTank = form.fullTank,
                skippedPrevious = form.missedPrevious,
                station = form.station.trim().ifEmpty { null },
                grade = form.grade,
                rating = form.rating,
                notes = form.notes.trim().ifEmpty { null },
            )
        } else null

        // The efficiency this fill-up would have, worked out as if it were already saved.
        val mpg = if (vehicle != null && gallons != null && pricePerGallon != null && tripMiles != null && form.fullTank && !form.missedPrevious) {
            val candidate = FillUp(
                id = Long.MAX_VALUE, vehicleId = vehicle.id, date = form.date.toString(), gallons = gallons,
                pricePerGallon = pricePerGallon, tripMiles = tripMiles, fullTank = true,
            )
            Efficiency.mpgByFillUp(fillUps.filter { it.vehicleId == vehicle.id } + candidate)[Long.MAX_VALUE]
        } else null

        return FormEvaluation(fillUp, errors, total, mpg, sinceLast, previousOdo)
    }

    /** The latest odometer reading on or before [date], falling back to the vehicle's starting odometer. */
    fun previousOdometer(vehicle: Vehicle, fillUps: List<FillUp>, date: LocalDate): Double? =
        fillUps.filter { it.vehicleId == vehicle.id && it.odometerMiles != null && it.date <= date.toString() }
            .maxWithOrNull(compareBy({ it.date }, { it.id }))?.odometerMiles
            ?: vehicle.startOdometerMiles

    /** The most recent fill-up for the vehicle, for "Last: 10.6 gal" hints. */
    fun lastFillUp(vehicleId: Long, fillUps: List<FillUp>): FillUp? =
        fillUps.filter { it.vehicleId == vehicleId }.maxWithOrNull(compareBy({ it.date }, { it.id }))

    /**
     * The range most of this vehicle's trips fall in (10th to 90th percentile, in miles), once there are enough
     * full-tank trips to say; null otherwise.
     */
    fun typicalTrip(vehicleId: Long, fillUps: List<FillUp>, minSamples: Int = 6): Pair<Double, Double>? {
        val trips = Efficiency.intervals(fillUps.filter { it.vehicleId == vehicleId }).map { it.miles }.sorted()
        if (trips.size < minSamples) return null
        fun percentile(p: Double): Double = trips[((trips.size - 1) * p).toInt().coerceIn(0, trips.size - 1)]
        return percentile(0.10) to percentile(0.90)
    }
}
