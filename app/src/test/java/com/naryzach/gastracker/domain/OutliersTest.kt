package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class OutliersTest {
    private var nextId = 1L
    private fun fill(vehicle: Long, date: String, gallons: Double, miles: Double, full: Boolean = true) =
        FillUp(id = nextId++, vehicleId = vehicle, date = date, gallons = gallons, pricePerGallon = 4.0, tripMiles = miles, fullTank = full)

    // A car that takes about 11 gallons and gets about 34 MPG, and a motorcycle with 3 gallon fills at about 51 MPG.
    private val car = (1..8).map { fill(1, "2026-0${it}-10", 11.0, 374.0) }
    private val bike = (1..8).map { fill(2, "2026-0${it}-15", 3.2, 163.0) }

    @Test
    fun `a motorcycle-sized fill logged against the car is flagged and pointed at the motorcycle`() {
        val odd = fill(1, "2026-09-02", 3.1, 153.1)
        val hint = Outliers.check(odd, car + bike + odd)
        assertNotNull(hint)
        assertEquals(2L, hint!!.suggestedVehicleId)
    }

    @Test
    fun `a partial fill with normal efficiency is not flagged`() {
        val partial = fill(1, "2026-09-02", 5.2, 178.0)   // about 34 MPG on a small top-up
        assertNull(Outliers.check(partial, car + bike + partial))
    }

    @Test
    fun `a normal fill-up is not flagged`() {
        val normal = fill(1, "2026-09-02", 11.4, 390.0)
        assertNull(Outliers.check(normal, car + bike + normal))
    }

    @Test
    fun `too little history means no judgement`() {
        val few = car.take(3)
        val odd = fill(1, "2026-09-02", 3.1, 153.1)
        assertNull(Outliers.check(odd, few + odd))
    }

    @Test
    fun `an odd fill-up with no better home is flagged without a suggestion`() {
        val odd = fill(1, "2026-09-02", 3.1, 153.1)
        val hint = Outliers.check(odd, car + odd)
        assertNotNull(hint)
        assertNull(hint!!.suggestedVehicleId)
    }
}
