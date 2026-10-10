package com.example.gastracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.Locale

class FillUpStatsTest {

    // A: 30 MPG at $3.00 (spend 30)   B: 20 MPG at $4.00 (spend 48)   C: first fill-up, 0 miles at $5.00 (spend 40)
    private val a = FillUp(1, "Civic", 10.0, 300.0, 3.0, "2024-01-10")
    private val b = FillUp(2, "Civic", 12.0, 240.0, 4.0, "2024-02-10")
    private val c = FillUp(3, "Civic", 8.0, 0.0, 5.0, "2024-03-10")

    @Test
    fun `totals use every fill-up`() {
        val s = FillUpStats.of(listOf(a, b, c))
        assertEquals(3, s.fillUps)
        assertEquals(30.0, s.totalGallons, 1e-9)
        assertEquals(540.0, s.totalMiles, 1e-9)
        assertEquals(118.0, s.totalSpend, 1e-9)
        assertEquals(118.0 / 30.0, s.averagePricePerGallon!!, 1e-9)
        assertEquals("2024-03-10", s.lastFillUpDate)
    }

    @Test
    fun `mpg and cost per mile ignore fill-ups with 0 miles`() {
        val s = FillUpStats.of(listOf(a, b, c))
        assertEquals(540.0 / 22.0, s.averageMpg!!, 1e-9)   // weighted: total miles / total gallons
        assertEquals(30.0, s.bestMpg!!, 1e-9)
        assertEquals(20.0, s.worstMpg!!, 1e-9)
        assertEquals(78.0 / 540.0, s.costPerMile!!, 1e-9)  // c's $40 is not counted against 0 miles
    }

    @Test
    fun `no fill-ups gives nulls instead of dividing by zero`() {
        val s = FillUpStats.of(emptyList())
        assertEquals(0, s.fillUps)
        assertNull(s.averageMpg)
        assertNull(s.bestMpg)
        assertNull(s.costPerMile)
        assertNull(s.averagePricePerGallon)
        assertNull(s.lastFillUpDate)
    }

    @Test
    fun `only zero-mile fill-ups has price stats but no mpg`() {
        val s = FillUpStats.of(listOf(c))
        assertNull(s.averageMpg)
        assertNull(s.costPerMile)
        assertEquals(5.0, s.averagePricePerGallon!!, 1e-9)
    }

    @Test
    fun `formatter produces readable rows and dashes for missing values`() {
        val rows = StatsFormatter.rows(FillUpStats.of(listOf(a, b, c)), Locale.US).toMap()
        assertEquals("3", rows["Fill-ups"])
        assertEquals("24.5", rows["Average MPG"])
        assertEquals("30.0", rows["Best MPG"])
        assertEquals("540.0", rows["Total miles"])
        assertEquals("\$118.00", rows["Total spend"])
        assertEquals("\$3.933", rows["Avg price per gallon"])
        assertEquals("\$0.144", rows["Cost per mile"])

        val empty = StatsFormatter.rows(FillUpStats.of(emptyList()), Locale.US).toMap()
        assertEquals("—", empty["Average MPG"])
        assertEquals("—", empty["Last fill-up"])
    }
}
