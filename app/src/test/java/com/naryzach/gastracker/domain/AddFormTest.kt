package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class AddFormTest {
    private val honda = Vehicle(id = 1, name = "Honda", type = VehicleType.CAR)
    private val today = LocalDate.of(2026, 10, 10)
    private val us = UnitSettings()

    private fun form(volume: String = "11.2", price: String = "5.39", trip: String = "354.9", odometer: String = "",
                     mode: DistanceMode? = null, full: Boolean = true) =
        AddForm(vehicleId = 1, date = today, volume = volume, price = price, trip = trip, odometer = odometer,
            distanceMode = mode, fullTank = full)

    private fun fill(id: Long, date: String, gallons: Double, miles: Double, odo: Double? = null) =
        FillUp(id = id, vehicleId = 1, date = date, gallons = gallons, pricePerGallon = 5.0, tripMiles = miles, odometerMiles = odo)

    private fun eval(f: AddForm, existing: List<FillUp> = emptyList(), units: UnitSettings = us, v: Vehicle? = honda) =
        AddFormLogic.evaluate(f, v, existing, units, DistanceMode.TRIP)

    @Test
    fun `a complete trip-mode form saves and previews the total and mpg`() {
        val r = eval(form())
        assertTrue(r.errors.isEmpty())
        assertEquals(60.37, r.total!!, 0.01)
        assertEquals(31.7, r.mpg!!, 0.05)
        val f = r.fillUp!!
        assertEquals(11.2, f.gallons, 1e-9)
        assertEquals(354.9, f.tripMiles, 1e-9)
        assertEquals("2026-10-10", f.date)
        assertNull(f.odometerMiles)
    }

    @Test
    fun `an empty form lists what is missing and does not save`() {
        val r = eval(AddForm(vehicleId = 1, date = today))
        assertNull(r.fillUp)
        assertEquals(setOf(FormField.VOLUME, FormField.PRICE, FormField.DISTANCE), r.errors.keys)
    }

    @Test
    fun `no vehicle blocks saving`() {
        assertTrue(FormField.VEHICLE in eval(form(), v = null).errors)
    }

    @Test
    fun `junk, zero gallons and negative values are rejected`() {
        assertTrue(FormField.VOLUME in eval(form(volume = ".")).errors)
        assertTrue(FormField.VOLUME in eval(form(volume = "0")).errors)
        assertTrue(FormField.DISTANCE in eval(form(trip = "-5")).errors)
        assertTrue(FormField.PRICE in eval(form(price = "abc")).errors)
    }

    @Test
    fun `zero trip distance is fine for a first fill-up but gives no mpg`() {
        val r = eval(form(trip = "0"))
        assertNotNull(r.fillUp)
        assertNull(r.mpg)
    }

    @Test
    fun `comma decimals work`() {
        assertEquals(11.2, eval(form(volume = "11,2")).fillUp!!.gallons, 1e-9)
    }

    @Test
    fun `odometer mode subtracts the previous reading`() {
        val existing = listOf(fill(1, "2026-08-04", 10.6, 354.9, odo = 51955.0))
        val r = eval(form(odometer = "52310", mode = DistanceMode.ODOMETER), existing)
        assertTrue(r.errors.isEmpty())
        assertEquals(355.0, r.milesSinceLast!!, 1e-9)
        assertEquals(51955.0, r.previousOdometerMiles!!, 1e-9)
        assertEquals(355.0, r.fillUp!!.tripMiles, 1e-9)
        assertEquals(52310.0, r.fillUp!!.odometerMiles!!, 1e-9)
        assertEquals(31.7, r.mpg!!, 0.05)
    }

    @Test
    fun `an odometer that has not moved forward is rejected`() {
        val existing = listOf(fill(1, "2026-08-04", 10.6, 354.9, odo = 51955.0))
        assertTrue(FormField.ODOMETER in eval(form(odometer = "51955", mode = DistanceMode.ODOMETER), existing).errors)
        assertTrue(FormField.ODOMETER in eval(form(odometer = "51000", mode = DistanceMode.ODOMETER), existing).errors)
    }

    @Test
    fun `the first odometer reading is accepted as a starting point`() {
        val r = eval(form(odometer = "48000", mode = DistanceMode.ODOMETER))
        assertTrue(r.errors.isEmpty())
        assertEquals(0.0, r.fillUp!!.tripMiles, 0.0)
        assertNull(r.mpg)
    }

    @Test
    fun `a vehicle's starting odometer is the baseline when there are no readings`() {
        val withStart = honda.copy(startOdometerMiles = 48000.0)
        val r = AddFormLogic.evaluate(form(odometer = "48300", mode = DistanceMode.ODOMETER), withStart, emptyList(), us, DistanceMode.TRIP)
        assertEquals(300.0, r.fillUp!!.tripMiles, 1e-9)
    }

    @Test
    fun `entries are converted from metric units into gallons and miles`() {
        val metric = UnitPreset.METRIC.settings
        val r = eval(form(volume = "42.4", price = "1.424", trip = "571.2"), units = metric)
        val f = r.fillUp!!
        assertEquals(11.2, f.gallons, 0.01)
        assertEquals(5.39, f.pricePerGallon, 0.01)
        assertEquals(354.9, f.tripMiles, 0.05)
    }

    @Test
    fun `a partial fill gives no mpg of its own`() {
        assertNull(eval(form(full = false)).mpg)
    }

    @Test
    fun `typical trip range appears once there is enough history`() {
        val history = (1..8).map { fill(it.toLong(), "2026-0$it-10", 11.0, 330.0 + it * 10) }
        val range = AddFormLogic.typicalTrip(1, history)!!
        assertTrue(range.first in 330.0..360.0)
        assertTrue(range.second in 380.0..420.0)
        assertNull(AddFormLogic.typicalTrip(1, history.take(3)))
    }

    @Test
    fun `last fill-up is the most recent by date`() {
        val history = listOf(fill(1, "2026-08-04", 10.6, 354.9), fill(2, "2026-06-08", 11.2, 357.2))
        assertEquals(1L, AddFormLogic.lastFillUp(1, history)!!.id)
    }
}
