package com.naryzach.gastracker.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MonotoneCubicTest {

    @Test
    fun `points that share a position are merged instead of breaking the curve`() {
        val merged = MonotoneCubic.prepare(listOf(0f to 10f, 5f to 20f, 5f to 30f, 9f to 15f))
        assertEquals(listOf(0f to 10f, 5f to 25f, 9f to 15f), merged)
        val segments = MonotoneCubic.segments(merged)
        assertEquals(2, segments.size)
        assertTrue(segments.all { seg -> seg.all { it.isFinite() } })
    }

    @Test
    fun `unsorted points are sorted`() {
        assertEquals(listOf(1f to 1f, 2f to 2f, 3f to 3f), MonotoneCubic.prepare(listOf(3f to 3f, 1f to 1f, 2f to 2f)))
    }

    @Test
    fun `the curve never overshoots rising data`() {
        val pts = listOf(0f to 0f, 10f to 1f, 20f to 10f, 30f to 11f)
        val segs = MonotoneCubic.segments(MonotoneCubic.prepare(pts))
        segs.forEachIndexed { i, s ->
            val lo = minOf(pts[i].second, pts[i + 1].second)
            val hi = maxOf(pts[i].second, pts[i + 1].second)
            assertTrue("control point 1 stays between neighbours", s[1] in lo..hi)
            assertTrue("control point 2 stays between neighbours", s[3] in lo..hi)
        }
    }

    @Test
    fun `a flat stretch stays flat`() {
        val segs = MonotoneCubic.segments(MonotoneCubic.prepare(listOf(0f to 5f, 10f to 5f, 20f to 5f)))
        assertTrue(segs.all { it[1] == 5f && it[3] == 5f })
    }

    @Test
    fun `fewer than two points give no segments`() {
        assertTrue(MonotoneCubic.segments(listOf(1f to 1f)).isEmpty())
        assertFalse(MonotoneCubic.prepare(emptyList()).isNotEmpty())
    }
}
