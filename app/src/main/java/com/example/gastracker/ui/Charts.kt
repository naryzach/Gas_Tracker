package com.example.gastracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gastracker.ui.theme.Gas
import com.example.gastracker.ui.theme.GasType
import java.time.YearMonth
import java.time.format.TextStyle as JavaTextStyle
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/** A smooth path through [pts] (merging points that share an x), or null with fewer than two distinct points. */
private fun smoothPath(pts: List<Offset>): Path? {
    val prepared = MonotoneCubic.prepare(pts.map { it.x to it.y })
    if (prepared.size < 2) return null
    val path = Path()
    path.moveTo(prepared[0].first, prepared[0].second)
    for (seg in MonotoneCubic.segments(prepared)) path.cubicTo(seg[0], seg[1], seg[2], seg[3], seg[4], seg[5])
    return path
}

/** One point on a line chart: [x] is 0 to 1 across the chart, [y] is null when there is no value (a gap). */
class LinePoint(val x: Float, val y: Double?)

class BarSeries(val color: Color, val values: List<Double>)

/** The gap on the left of every chart where the value labels sit. Month labels line up with the plot beside it. */
val ChartGutter = 40.dp

/** A round step (1, 2, 2.5, 5 or 10 times a power of ten) at or above [raw]. */
private fun niceStep(raw: Double): Double {
    if (raw <= 0) return 1.0
    val pow = 10.0.pow(kotlin.math.floor(log10(raw)))
    val frac = raw / pow
    return pow * when { frac <= 1 -> 1.0; frac <= 2 -> 2.0; frac <= 2.5 -> 2.5; frac <= 5 -> 5.0; else -> 10.0 }
}

/** Multiples of [step] that fall inside [lo]..[hi]. */
private fun gridValues(lo: Double, hi: Double, step: Double): List<Double> =
    generateSequence(ceil(lo / step - 1e-9) * step) { it + step }.takeWhile { it <= hi + 1e-9 }.take(6).toList()

/**
 * A smooth line chart with a soft fill, faint grid, a hollow dot at every point and a filled accent dot on the
 * last one. Gaps (null values) break the line. [referenceLine] draws a dashed line, e.g. the average.
 */
@Composable
fun LineChart(
    points: List<LinePoint>,
    yLabel: (Double) -> String,
    modifier: Modifier = Modifier,
    height: Dp = 130.dp,
    lastLabel: String? = null,
    referenceLine: Double? = null,
    /** Join the line across missing values instead of breaking it (right for prices, which don't jump back to zero). */
    connectGaps: Boolean = true,
) {
    val c = Gas.colors
    val measurer = rememberTextMeasurer()
    val labelStyle = TextStyle(fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold, color = c.sub)
    Canvas(modifier.fillMaxWidth().height(height)) {
        val values = points.mapNotNull { it.y }
        if (values.isEmpty()) return@Canvas
        val padTop = 14.dp.toPx(); val padBottom = 6.dp.toPx(); val gutter = ChartGutter.toPx(); val padRight = 10.dp.toPx()
        val plotH = size.height - padTop - padBottom
        var lo = values.min(); var hi = values.max()
        if (referenceLine != null) { lo = min(lo, referenceLine); hi = max(hi, referenceLine) }
        val span = (hi - lo).takeIf { it > 1e-9 } ?: (abs(hi) * 0.1 + 1.0)
        lo -= span * 0.18; hi += span * 0.18
        fun yPos(v: Double) = padTop + plotH * (1f - ((v - lo) / (hi - lo)).toFloat())
        fun xPos(x: Float) = gutter + 8.dp.toPx() + (size.width - gutter - 8.dp.toPx() - padRight) * x

        for (v in gridValues(lo, hi, niceStep((hi - lo) / 3.0))) {
            val y = yPos(v)
            drawLine(c.line, Offset(gutter, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            val label = measurer.measure(yLabel(v), labelStyle)
            drawText(label, topLeft = Offset(gutter - label.size.width - 6.dp.toPx(), y - label.size.height / 2f))
        }
        if (referenceLine != null) {
            val y = yPos(referenceLine)
            drawLine(c.sub, Offset(gutter, y), Offset(size.width, y), strokeWidth = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
        }

        // Continuous runs of points, each drawn as its own curve.
        val runs = mutableListOf<MutableList<Offset>>()
        var current = mutableListOf<Offset>()
        for (p in points) {
            if (p.y == null) { if (!connectGaps && current.isNotEmpty()) { runs.add(current); current = mutableListOf() } }
            else current.add(Offset(xPos(p.x), yPos(p.y)))
        }
        if (current.isNotEmpty()) runs.add(current)

        val base = padTop + plotH
        for (run in runs) {
            if (run.size < 2) continue
            val line = smoothPath(run) ?: continue
            val area = Path().apply {
                addPath(line); lineTo(run.maxOf { it.x }, base); lineTo(run.minOf { it.x }, base); close()
            }
            drawPath(area, c.ink.copy(alpha = if (c.isDark) 0.08f else 0.06f))
            drawPath(line, c.ink, style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        val all = runs.flatten()
        all.dropLast(1).forEach { p ->
            drawCircle(c.bg, radius = 3.dp.toPx(), center = p)
            drawCircle(c.ink, radius = 3.dp.toPx(), center = p, style = Stroke(width = 2.dp.toPx()))
        }
        all.lastOrNull()?.let { last ->
            drawCircle(c.acc, radius = 5.5.dp.toPx(), center = last)
            if (lastLabel != null) {
                val layout = measurer.measure(lastLabel, TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Bold, color = c.ink, textAlign = TextAlign.End))
                val x = (last.x + 4.dp.toPx() - layout.size.width).coerceAtLeast(0f)
                drawText(layout, topLeft = Offset(x, (last.y - 11.dp.toPx() - layout.size.height).coerceAtLeast(0f)))
            }
        }
    }
}

/** Month stacks: one bar per month, each vehicle's spend stacked, the top segment rounded. */
@Composable
fun StackedBarChart(
    series: List<BarSeries>,
    count: Int,
    yLabel: (Double) -> String,
    modifier: Modifier = Modifier,
    height: Dp = 120.dp,
) {
    val c = Gas.colors
    val measurer = rememberTextMeasurer()
    val labelStyle = TextStyle(fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold, color = c.sub)
    Canvas(modifier.fillMaxWidth().height(height)) {
        if (count <= 0) return@Canvas
        val totals = DoubleArray(count) { i -> series.sumOf { it.values.getOrElse(i) { 0.0 } } }
        val maxTotal = totals.max().takeIf { it > 0 } ?: 1.0
        val step = niceStep(maxTotal / 3.0)
        val top = step * ceil(maxTotal / step)
        val padTop = 10.dp.toPx(); val padBottom = 4.dp.toPx()
        val gutter = ChartGutter.toPx()
        val plotH = size.height - padTop - padBottom
        fun yPos(v: Double) = padTop + plotH * (1f - (v / top).toFloat())
        drawLine(c.line, Offset(gutter, yPos(0.0)), Offset(size.width, yPos(0.0)), strokeWidth = 1.5.dp.toPx())
        for (v in gridValues(step, top, step)) {
            val y = yPos(v)
            drawLine(c.line, Offset(gutter, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            val label = measurer.measure(yLabel(v), labelStyle)
            drawText(label, topLeft = Offset(gutter - label.size.width - 6.dp.toPx(), y - label.size.height / 2f))
        }
        val plotLeft = gutter + 8.dp.toPx()
        val slot = (size.width - 10.dp.toPx() - plotLeft) / count
        val barW = min(slot * 0.62f, 22.dp.toPx())
        val gap = 1.dp.toPx()
        val radius = 4.dp.toPx()
        for (i in 0 until count) {
            val x = plotLeft + i * slot + (slot - barW) / 2f
            val topSeries = series.indexOfLast { it.values.getOrElse(i) { 0.0 } > 0 }
            var y = yPos(0.0)
            series.forEachIndexed { k, s ->
                val v = s.values.getOrElse(i) { 0.0 }
                if (v <= 0) return@forEachIndexed
                val h = max((v / top).toFloat() * plotH, 2.dp.toPx())
                y -= h
                val rect = Rect(x, y, x + barW, y + max(h - gap, 1f))
                val r = if (k == topSeries && rect.height > radius * 2) CornerRadius(radius) else CornerRadius.Zero
                drawPath(Path().apply { addRoundRect(RoundRect(rect, topLeft = r, topRight = r, bottomLeft = CornerRadius.Zero, bottomRight = CornerRadius.Zero)) }, s.color)
            }
        }
    }
}

/** Month labels under a chart: initials for up to a year, otherwise a few "Mon yy" marks. */
@Composable
fun MonthLabels(months: List<YearMonth>, modifier: Modifier = Modifier) {
    val c = Gas.colors
    val locale = LocalConfiguration.current.locales[0]
    val step = if (months.size <= 12) 1 else ceil(months.size / 6.0).toInt()
    Row(modifier.fillMaxWidth().padding(start = ChartGutter + 8.dp, end = 10.dp, top = 6.dp)) {
        months.forEachIndexed { i, ym ->
            val text = when {
                months.size <= 12 -> ym.month.getDisplayName(JavaTextStyle.NARROW, locale)
                (months.size - 1 - i) % step == 0 -> ym.month.getDisplayName(JavaTextStyle.SHORT, locale) + " " + (ym.year % 100).toString().padStart(2, '0')
                else -> ""
            }
            androidx.compose.foundation.layout.Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Text(text, style = GasType.tiny.copy(fontSize = 10.5.sp), color = c.sub, maxLines = 1, softWrap = false)
            }
        }
    }
}

@Composable
fun rememberMonthRange(months: List<YearMonth>) = remember(months) { months }
