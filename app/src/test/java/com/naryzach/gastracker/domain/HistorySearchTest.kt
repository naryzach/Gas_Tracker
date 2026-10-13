package com.naryzach.gastracker.domain

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

class HistorySearchTest {
    private val fmt = Formatter(UnitSettings(), CurrencySetting("USD"), Locale.US)
    private val honda = Vehicle(1, "Honda", VehicleType.CAR)
    private val tesla = Vehicle(2, "Tesla", VehicleType.CAR, powertrain = Powertrain.ELECTRIC)
    private val gasFill = FillUp(1, 1, "2026-10-02", 3.103, 5.89, 120.0, odometerMiles = 52310.0, station = "Costco, #12", grade = "Premium", notes = "Cold morning")
    private val partial = FillUp(2, 1, "2026-08-21", 5.0, 5.04, 90.0, fullTank = false)
    private val charge = FillUp(3, 2, "2026-09-15", 42.7, 0.135, 170.0, station = "Home", grade = "Level 2")

    private fun hit(f: FillUp, v: Vehicle, q: String) = HistorySearch.matches(f, v, q, fmt, Locale.US)

    @Test
    fun `an empty search matches everything`() {
        assertTrue(hit(gasFill, honda, ""))
        assertTrue(hit(gasFill, honda, "   "))
    }

    @Test
    fun `it finds fill-ups by vehicle, station, grade and notes`() {
        assertTrue(hit(gasFill, honda, "honda"))
        assertTrue(hit(gasFill, honda, "COSTCO"))
        assertTrue(hit(gasFill, honda, "premium"))
        assertTrue(hit(gasFill, honda, "cold"))
        assertFalse(hit(gasFill, honda, "shell"))
        assertTrue(hit(charge, tesla, "level 2"))
    }

    @Test
    fun `it finds them by date in the ways people say it`() {
        assertTrue(hit(gasFill, honda, "2026-10-02"))
        assertTrue(hit(gasFill, honda, "october"))
        assertTrue(hit(gasFill, honda, "oct 2026"))
        assertFalse(hit(gasFill, honda, "august"))
        assertTrue(hit(partial, honda, "aug"))
    }

    @Test
    fun `it finds them by money and amounts`() {
        assertTrue(hit(gasFill, honda, "5.89"))
        assertTrue(hit(gasFill, honda, "\$18.28"))
        assertTrue(hit(gasFill, honda, "3.103"))
        assertTrue(hit(charge, tesla, "0.135"))
        assertTrue(hit(charge, tesla, "42.7 kwh"))
    }

    @Test
    fun `it finds them by octane or charging speed`() {
        val withOctane = gasFill.copy(rating = "95 RON")
        assertTrue(hit(withOctane, honda, "95"))
        assertTrue(hit(withOctane, honda, "octane"))
        assertFalse(hit(gasFill, honda, "octane"))
        val fast = charge.copy(rating = "150 kW")
        assertTrue(hit(fast, tesla, "150 kw"))
        assertTrue(hit(fast, tesla, "charging speed"))
    }

    @Test
    fun `every word has to match`() {
        assertTrue(hit(gasFill, honda, "honda costco october"))
        assertFalse(hit(gasFill, honda, "honda costco august"))
    }

    @Test
    fun `flags and kinds are searchable`() {
        assertTrue(hit(partial, honda, "partial"))
        assertFalse(hit(gasFill, honda, "partial"))
        assertTrue(hit(charge, tesla, "electric"))
        assertFalse(hit(gasFill, honda, "electric"))
        assertTrue(hit(gasFill, honda, "gas"))
    }
}
