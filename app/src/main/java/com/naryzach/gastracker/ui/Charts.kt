package com.naryzach.gastracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.naryzach.gastracker.ui.theme.Gas
import com.naryzach.gastracker.ui.theme.GasType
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

/** What the little bubble says when a point or bar on a chart is touched. */
class ChartTip(val title: String, val value: String, val lines: List<TipLine> = emptyList())

/** An extra line in a bubble, with a colored dot (such as one vehicle's share of a month). */
class TipLine(val color: Color, val text: String)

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

/** The index of the point with a value and a tip that is closest across to [touchX]; null when none can be touched. */
internal fun nearestTipIndex(xs: List<Float>, hasTip: List<Boolean>, touchX: Float): Int? =
    xs.indices.filter { hasTip.getOrElse(it) { false } }.minByOrNull { abs(xs[it] - touchX) }

/** Which of [count] equal columns, starting at [left] and [slot] wide, a touch at [touchX] falls in. */
internal fun columnAt(touchX: Float, left: Float, slot: Float, count: Int): Int =
    if (count <= 0 || slot <= 0f) 0 else ((touchX - left) / slot).toInt().coerceIn(0, count - 1)

private fun chartLabelStyle(color: Color, size: Float = 9.5f, weight: FontWeight = FontWeight.SemiBold) =
    TextStyle(fontFamily = GasType.family, fontSize = size.sp, fontWeight = weight, color = color)

/** Draws [tip] as a dark bubble centered above (or, when there is no room, below) [anchor], kept inside the chart. */
private fun DrawScope.drawTip(measurer: TextMeasurer, tip: ChartTip, anchor: Offset, halfWidth: Float, ink: Color, bg: Color) {
    val padX = 10.dp.toPx(); val padY = 7.dp.toPx(); val gap = 12.dp.toPx(); val dot = 4.dp.toPx(); val lineGap = 3.dp.toPx()
    val title = measurer.measure(tip.title, chartLabelStyle(bg.copy(alpha = 0.72f), 10.5f, FontWeight.SemiBold))
    val value = measurer.measure(tip.value, chartLabelStyle(bg, 13.5f, FontWeight.Bold))
    val lines = tip.lines.map { measurer.measure(it.text, chartLabelStyle(bg, 11f, FontWeight.Medium)) }
    val contentW = maxOf(title.size.width.toFloat(), value.size.width.toFloat(), lines.maxOfOrNull { it.size.width + dot * 2 + 6.dp.toPx() } ?: 0f)
    val w = contentW + padX * 2
    val h = padY * 2 + title.size.height + value.size.height + (if (lines.isEmpty()) 0f else 4.dp.toPx() + lines.sumOf { it.size.height.toDouble() }.toFloat() + lineGap * lines.size)
    // Above the point when there is room; otherwise beside it, so the bubble never hides what it describes.
    val above = anchor.y - gap - h >= 0f
    val edge = 2.dp.toPx()
    val maxX = (size.width - w - edge).coerceAtLeast(edge)
    val sideGap = halfWidth + 10.dp.toPx()
    val x = when {
        above -> (anchor.x - w / 2f).coerceIn(edge, maxX)
        anchor.x - sideGap - w >= edge -> anchor.x - sideGap - w
        anchor.x + sideGap <= maxX -> anchor.x + sideGap
        else -> (anchor.x - w / 2f).coerceIn(edge, maxX)
    }
    val y = if (above) anchor.y - gap - h else (anchor.y - h / 2f).coerceIn(0f, (size.height - h).coerceAtLeast(0f))
    drawRoundRect(ink, topLeft = Offset(x, y), size = Size(w, h), cornerRadius = CornerRadius(8.dp.toPx()))
    var cy = y + padY
    drawText(title, topLeft = Offset(x + padX, cy)); cy += title.size.height
    drawText(value, topLeft = Offset(x + padX, cy)); cy += value.size.height
    if (lines.isNotEmpty()) {
        cy += 4.dp.toPx()
        lines.forEachIndexed { i, layout ->
            drawCircle(tip.lines[i].color, radius = dot, center = Offset(x + padX + dot, cy + layout.size.height / 2f))
            drawText(layout, topLeft = Offset(x + padX + dot * 2 + 6.dp.toPx(), cy))
            cy += layout.size.height + lineGap
        }
    }
}

/**
 * A smooth line chart with a soft fill, faint grid, a hollow dot at every point and a filled accent dot on the
 * last one. Gaps (null values) break the line. [referenceLine] draws a dashed line, e.g. the average.
 * Touch or drag across it and a bubble from [tips] (one per point, null for none) shows that point's exact value.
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
    tips: List<ChartTip?> = emptyList(),
) {
    val c = Gas.colors
    val measurer = rememberTextMeasurer()
    val labelStyle = chartLabelStyle(c.sub)
    var selected by remember(points, tips) { mutableStateOf<Int?>(null) }
    val touchable = tips.isNotEmpty()

    Canvas(
        modifier.fillMaxWidth().height(height)
            .pointerInput(points, tips) {
                if (!touchable) return@pointerInput
                val left = ChartGutter.toPx() + 8.dp.toPx()
                val span = size.width - left - 10.dp.toPx()
                fun nearest(x: Float) = nearestTipIndex(points.map { left + span * it.x }, points.indices.map { points[it].y != null && tips.getOrNull(it) != null }, x)
                detectTapGestures { o -> val i = nearest(o.x); selected = if (i == selected) null else i }
            }
            .pointerInput(points, tips) {
                if (!touchable) return@pointerInput
                val left = ChartGutter.toPx() + 8.dp.toPx()
                val span = size.width - left - 10.dp.toPx()
                fun nearest(x: Float) = nearestTipIndex(points.map { left + span * it.x }, points.indices.map { points[it].y != null && tips.getOrNull(it) != null }, x)
                detectHorizontalDragGestures(
                    onDragStart = { o -> nearest(o.x)?.let { selected = it } },
                    onHorizontalDrag = { change, _ -> nearest(change.position.x)?.let { selected = it } },
                )
            },
    ) {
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
        val sel = selected?.takeIf { points.getOrNull(it)?.y != null }
        all.lastOrNull()?.let { last ->
            drawCircle(c.acc, radius = 5.5.dp.toPx(), center = last)
            if (lastLabel != null && sel == null) {
                val layout = measurer.measure(lastLabel, chartLabelStyle(c.ink, 12f, FontWeight.Bold).copy(textAlign = TextAlign.End))
                val x = (last.x + 4.dp.toPx() - layout.size.width).coerceAtLeast(0f)
                drawText(layout, topLeft = Offset(x, (last.y - 11.dp.toPx() - layout.size.height).coerceAtLeast(0f)))
            }
        }
        if (sel != null) {
            val p = points[sel]
            val at = Offset(xPos(p.x), yPos(p.y!!))
            drawLine(c.ink.copy(alpha = 0.28f), Offset(at.x, padTop), Offset(at.x, base), strokeWidth = 1.5.dp.toPx())
            drawCircle(c.bg, radius = 8.dp.toPx(), center = at)
            drawCircle(c.acc, radius = 5.5.dp.toPx(), center = at)
            tips.getOrNull(sel)?.let { drawTip(measurer, it, at, 8.dp.toPx(), c.ink, c.bg) }
        }
    }
}

/**
 * Month stacks: one bar per month, each vehicle's spend stacked, the top segment rounded. Touch or drag across the
 * bars and a bubble from [tips] (one per month, null for none) shows that month's figures.
 */
@Composable
fun StackedBarChart(
    series: List<BarSeries>,
    count: Int,
    yLabel: (Double) -> String,
    modifier: Modifier = Modifier,
    height: Dp = 120.dp,
    tips: List<ChartTip?> = emptyList(),
) {
    val c = Gas.colors
    val measurer = rememberTextMeasurer()
    val labelStyle = chartLabelStyle(c.sub)
    var selected by remember(series, count, tips) { mutableStateOf<Int?>(null) }
    val touchable = tips.isNotEmpty()

    Canvas(
        modifier.fillMaxWidth().height(height)
            .pointerInput(series, count, tips) {
                if (!touchable) return@pointerInput
                val left = ChartGutter.toPx() + 8.dp.toPx()
                val slot = (size.width - 10.dp.toPx() - left) / count
                detectTapGestures { o -> val i = columnAt(o.x, left, slot, count).takeIf { tips.getOrNull(it) != null }; selected = if (i == selected) null else i }
            }
            .pointerInput(series, count, tips) {
                if (!touchable) return@pointerInput
                val left = ChartGutter.toPx() + 8.dp.toPx()
                val slot = (size.width - 10.dp.toPx() - left) / count
                detectHorizontalDragGestures(
                    onDragStart = { o -> columnAt(o.x, left, slot, count).takeIf { tips.getOrNull(it) != null }?.let { selected = it } },
                    onHorizontalDrag = { change, _ -> columnAt(change.position.x, left, slot, count).takeIf { tips.getOrNull(it) != null }?.let { selected = it } },
                )
            },
    ) {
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
        val sel = selected?.takeIf { it in 0 until count }
        for (i in 0 until count) {
            val x = plotLeft + i * slot + (slot - barW) / 2f
            val topSeries = series.indexOfLast { it.values.getOrElse(i) { 0.0 } > 0 }
            val alpha = if (sel == null || sel == i) 1f else 0.38f
            var y = yPos(0.0)
            series.forEachIndexed { k, s ->
                val v = s.values.getOrElse(i) { 0.0 }
                if (v <= 0) return@forEachIndexed
                val h = max((v / top).toFloat() * plotH, 2.dp.toPx())
                y -= h
                val rect = Rect(x, y, x + barW, y + max(h - gap, 1f))
                val r = if (k == topSeries && rect.height > radius * 2) CornerRadius(radius) else CornerRadius.Zero
                drawPath(Path().apply { addRoundRect(RoundRect(rect, topLeft = r, topRight = r, bottomLeft = CornerRadius.Zero, bottomRight = CornerRadius.Zero)) }, s.color, alpha = alpha)
            }
        }
        if (sel != null) {
            tips.getOrNull(sel)?.let { tip ->
                val centerX = plotLeft + sel * slot + slot / 2f
                drawTip(measurer, tip, Offset(centerX, yPos(totals[sel])), barW / 2f, c.ink, c.bg)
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
