package com.naryzach.gastracker.ui

import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Smooth curve through chart points that never overshoots them (monotone cubic interpolation).
 * Pure math, so it is unit tested without Compose.
 */
object MonotoneCubic {
    /**
     * Sorts points by x and merges any that share an x position (averaging their y), because the
     * interpolation divides by the gap between neighbours and breaks when that gap is zero.
     */
    fun prepare(points: List<Pair<Float, Float>>, minGap: Float = 1e-3f): List<Pair<Float, Float>> {
        val sorted = points.sortedBy { it.first }
        val out = mutableListOf<Pair<Float, Float>>()
        var i = 0
        while (i < sorted.size) {
            var j = i
            var sum = 0f
            while (j < sorted.size && abs(sorted[j].first - sorted[i].first) < minGap) { sum += sorted[j].second; j++ }
            out.add(sorted[i].first to sum / (j - i))
            i = j
        }
        return out
    }

    /**
     * Bezier segments between consecutive [points] (already prepared: at least two, strictly increasing x).
     * Each segment is [c1x, c1y, c2x, c2y, x1, y1], starting from the previous segment's end point.
     */
    fun segments(points: List<Pair<Float, Float>>): List<FloatArray> {
        val n = points.size
        if (n < 2) return emptyList()
        val dx = FloatArray(n - 1) { points[it + 1].first - points[it].first }
        val m = FloatArray(n - 1) { (points[it + 1].second - points[it].second) / dx[it] }
        val t = FloatArray(n)
        t[0] = m[0]
        t[n - 1] = m[n - 2]
        for (i in 1 until n - 1) t[i] = if (m[i - 1] * m[i] <= 0f) 0f else (m[i - 1] + m[i]) / 2f
        for (i in 0 until n - 1) {
            if (m[i] == 0f) { t[i] = 0f; t[i + 1] = 0f; continue }
            val a = t[i] / m[i]
            val b = t[i + 1] / m[i]
            val s = a * a + b * b
            if (s > 9f) {
                val k = 3f / sqrt(s)
                t[i] = k * a * m[i]
                t[i + 1] = k * b * m[i]
            }
        }
        return (0 until n - 1).map { i ->
            val h = dx[i] / 3f
            floatArrayOf(
                points[i].first + h, points[i].second + t[i] * h,
                points[i + 1].first - h, points[i + 1].second - t[i + 1] * h,
                points[i + 1].first, points[i + 1].second,
            )
        }
    }
}
