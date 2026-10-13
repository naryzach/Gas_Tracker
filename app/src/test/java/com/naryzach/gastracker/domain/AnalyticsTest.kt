package com.naryzach.gastracker.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.YearMonth

class AnalyticsTest {

    private fun fill(id: Long, date: String, gallons: Double, miles: Double, price: Double, vehicle: Long = 1) =
        FillUp(id = id, vehicleId = vehicle, date = date, gallons = gallons, pricePerGallon = price, tripMiles = miles)

    private val months = Analytics.lastMonths(3, YearMonth.of(2026, 8)) // June, July, August

    @Test
    fun `lastMonths ends at the given month`() {
        assertEquals(listOf(YearMonth.of(2026, 6), YearMonth.of(2026, 7), YearMonth.of(2026, 8)), months)
    }

    @Test
    fun `monthly spend is totalled per vehicle and month`() {
        val data = listOf(
            fill(1, "2026-06-08", 11.186, 357.2, 5.19),
            fill(2, "2026-06-11", 3.288, 166.9, 4.87, vehicle = 2),
            fill(3, "2026-08-04", 10.646, 354.9, 5.29),
            fill(4, "2026-05-30", 9.0, 300.0, 5.0), // outside the window
        )
        val spend = Analytics.monthlySpend(data, months)
        assertEquals(58.06, spend[1]!![0], 0.01)
        assertEquals(0.0, spend[1]!![1], 0.0)
        assertEquals(56.32, spend[1]!![2], 0.01)
        assertEquals(16.01, spend[2]!![0], 0.01)
    }

    @Test
    fun `average price is weighted by gallons and missing months are null`() {
        val data = listOf(fill(1, "2026-06-01", 10.0, 300.0, 4.0), fill(2, "2026-06-15", 30.0, 900.0, 5.0))
        val prices = Analytics.monthlyAveragePrice(data, months)
        assertEquals(4.75, prices[0]!!, 1e-9)
        assertNull(prices[1])
        assertNull(prices[2])
    }

    @Test
    fun `percent change handles no previous value`() {
        assertEquals(48.2, Analytics.percentChange(5.23, 3.53)!!, 0.1)
        assertNull(Analytics.percentChange(10.0, 0.0))
    }

    @Test
    fun `months covering the data stop at the first fill-up`() {
        val data = listOf(fill(1, "2026-07-10", 10.0, 300.0, 4.0))
        assertEquals(listOf(YearMonth.of(2026, 7), YearMonth.of(2026, 8)), Analytics.monthsCovering(data, YearMonth.of(2026, 8)))
    }

    @Test
    fun `inRange keeps only fill-ups inside the months`() {
        val data = listOf(fill(1, "2026-05-31", 1.0, 1.0, 1.0), fill(2, "2026-06-01", 1.0, 1.0, 1.0), fill(3, "2026-08-31", 1.0, 1.0, 1.0))
        assertEquals(listOf(2L, 3L), Analytics.inRange(data, months).map { it.id })
    }

    @Test
    fun `unparseable dates are ignored instead of crashing`() {
        val spend = Analytics.monthlySpend(listOf(fill(1, "not-a-date", 1.0, 1.0, 1.0)), months)
        assertEquals(true, spend.isEmpty())
        assertNotNull(Analytics.lastMonths(1, YearMonth.of(2026, 1)))
    }
}
