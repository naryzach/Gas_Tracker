package com.naryzach.gastracker.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ChartTouchTest {
    @Test
    fun `a touch picks the closest point that has something to show`() {
        val xs = listOf(100f, 200f, 300f, 400f)
        val all = listOf(true, true, true, true)
        assertEquals(0, nearestTipIndex(xs, all, 10f))
        assertEquals(1, nearestTipIndex(xs, all, 160f))
        assertEquals(2, nearestTipIndex(xs, all, 260f))
        assertEquals(3, nearestTipIndex(xs, all, 900f))
    }

    @Test
    fun `points without a tip are skipped`() {
        val xs = listOf(100f, 200f, 300f)
        val tips = listOf(true, false, true)
        assertEquals(0, nearestTipIndex(xs, tips, 140f))
        assertEquals(0, nearestTipIndex(xs, tips, 190f)) // 200 is closest but has nothing to show
        assertEquals(2, nearestTipIndex(xs, tips, 260f))
        assertNull(nearestTipIndex(xs, listOf(false, false, false), 120f))
        assertNull(nearestTipIndex(emptyList(), emptyList(), 120f))
    }

    @Test
    fun `a touch on a bar chart lands in the right column and never outside`() {
        // Twelve columns, each 20 wide, starting at x = 50.
        assertEquals(0, columnAt(55f, 50f, 20f, 12))
        assertEquals(0, columnAt(10f, 50f, 20f, 12))
        assertEquals(1, columnAt(70f, 50f, 20f, 12))
        assertEquals(11, columnAt(289f, 50f, 20f, 12))
        assertEquals(11, columnAt(900f, 50f, 20f, 12))
        assertEquals(0, columnAt(100f, 50f, 20f, 0))
    }
}
