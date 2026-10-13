package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EfficiencyTest {

    private fun fill(id: Long, date: String, gallons: Double, miles: Double, price: Double = 4.0, vehicle: Long = 1,
                     full: Boolean = true, skipped: Boolean = false) =
        FillUp(id = id, vehicleId = vehicle, date = date, gallons = gallons, pricePerGallon = price, tripMiles = miles,
            fullTank = full, skippedPrevious = skipped)

    @Test
    fun `every full fill-up with a trip gets its own interval`() {
        val a = fill(1, "2026-01-01", 10.0, 300.0)
        val b = fill(2, "2026-02-01", 12.0, 240.0)
        val mpg = Efficiency.mpgByFillUp(listOf(a, b))
        assertEquals(30.0, mpg[1]!!, 1e-9)
        assertEquals(20.0, mpg[2]!!, 1e-9)
    }

    @Test
    fun `a partial fill-up is folded into the next full one`() {
        val full1 = fill(1, "2026-01-01", 10.0, 300.0)
        val partial = fill(2, "2026-01-10", 4.0, 100.0, full = false)
        val full2 = fill(3, "2026-01-20", 8.0, 200.0)
        val intervals = Efficiency.intervals(listOf(full1, partial, full2))
        assertEquals(2, intervals.size)
        assertEquals(30.0, intervals[0].mpg, 1e-9)
        assertEquals(300.0, intervals[1].miles, 1e-9)   // 100 + 200
        assertEquals(12.0, intervals[1].gallons, 1e-9)  // 4 + 8
        assertEquals(25.0, intervals[1].mpg, 1e-9)
        assertNull(Efficiency.mpgByFillUp(listOf(full1, partial, full2))[2L])
    }

    @Test
    fun `a fill-up after a missed one starts a fresh chain and is not measured`() {
        val a = fill(1, "2026-01-01", 10.0, 300.0)
        val afterMissed = fill(2, "2026-02-01", 20.0, 700.0, skipped = true)
        val c = fill(3, "2026-03-01", 10.0, 250.0)
        val mpg = Efficiency.mpgByFillUp(listOf(a, afterMissed, c))
        assertTrue(1L in mpg)
        assertNull(mpg[2L])
        assertEquals(25.0, mpg[3L]!!, 1e-9)
    }

    @Test
    fun `a full fill-up with no distance is skipped without breaking the next one`() {
        val first = fill(1, "2026-01-01", 8.0, 0.0)
        val second = fill(2, "2026-02-01", 10.0, 300.0)
        val mpg = Efficiency.mpgByFillUp(listOf(first, second))
        assertNull(mpg[1L])
        assertEquals(30.0, mpg[2L]!!, 1e-9)
    }

    @Test
    fun `vehicles are measured separately and in date order`() {
        val honda1 = fill(1, "2026-02-01", 12.0, 240.0, vehicle = 1)
        val bike = fill(2, "2026-01-15", 2.0, 100.0, vehicle = 2)
        val honda0 = fill(3, "2026-01-01", 10.0, 300.0, vehicle = 1)
        val mpg = Efficiency.mpgByFillUp(listOf(honda1, bike, honda0))
        assertEquals(50.0, mpg[2L]!!, 1e-9)
        assertEquals(30.0, mpg[3L]!!, 1e-9)
        assertEquals(20.0, mpg[1L]!!, 1e-9)
    }

    @Test
    fun `stats match the numbers shown on the dashboard`() {
        // A: 30 MPG at $3.00, B: 20 MPG at $4.00, C: a first fill-up with no distance at $5.00.
        val a = fill(1, "2024-01-10", 10.0, 300.0, price = 3.0)
        val b = fill(2, "2024-02-10", 12.0, 240.0, price = 4.0)
        val c = fill(3, "2024-03-10", 8.0, 0.0, price = 5.0)
        val s = Stats.of(listOf(a, b, c))
        assertEquals(3, s.fillUps)
        assertEquals(30.0, s.totalGallons, 1e-9)
        assertEquals(540.0, s.totalMiles, 1e-9)
        assertEquals(118.0, s.totalSpend, 1e-9)
        assertEquals(540.0 / 22.0, s.averageMpg!!, 1e-9)
        assertEquals(30.0, s.bestMpg!!, 1e-9)
        assertEquals(20.0, s.worstMpg!!, 1e-9)
        assertEquals(78.0 / 540.0, s.costPerMile!!, 1e-9)
        assertEquals(118.0 / 30.0, s.averagePricePerGallon!!, 1e-9)
        assertEquals("2024-03-10", s.lastDate)
    }

    @Test
    fun `stats of nothing are empty rather than dividing by zero`() {
        val s = Stats.of(emptyList())
        assertEquals(0, s.fillUps)
        assertNull(s.averageMpg)
        assertNull(s.costPerMile)
        assertNull(s.lastDate)
    }
}
